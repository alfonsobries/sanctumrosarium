/**
 * Writes the design and the interface copy for both native apps from their one source:
 * `shared/design/*.json` and `shared/copy/*.json`. Each platform gets its own format, so a
 * missing key or colour fails to compile instead of showing up on screen.
 *
 * pnpm native:generate writes; pnpm native:check fails when a committed file is stale.
 */
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';

type Copy = { [key: string]: string | string[] | Copy };
type Palette = Record<string, string>;
type Skin = {
  id: string;
  fonts: { display: string; prayer: string; prayerItalic: string; ui?: string };
  artwork: string;
  texture?: string;
  radius: number;
  dropCap: boolean;
  textScale?: number;
  light: Palette;
  dark: Palette;
};
type Artwork = { file: string; color: string; title: string; artist: string; fill: 'cover' | 'contain' };

const root = join(import.meta.dirname, '..');
const read = <T,>(path: string): T => JSON.parse(readFileSync(join(root, path), 'utf8')) as T;

const languages = ['es', 'en'] as const;
type Language = (typeof languages)[number];

// Copy

function flatten(copy: Copy, prefix = ''): Map<string, string> {
  const flat = new Map<string, string>();
  for (const [key, value] of Object.entries(copy)) {
    const path = `${prefix}${key}`;
    if (typeof value === 'string') {
      flat.set(path, value);
    } else {
      const nested = Array.isArray(value) ? Object.fromEntries(value.map((item, i) => [i, item])) : value;
      flatten(nested, `${path}.`).forEach((text, name) => flat.set(name, text));
    }
  }
  return flat;
}

const copy = Object.fromEntries(
  languages.map((language) => [language, flatten(read<Copy>(`shared/copy/${language}.json`))]),
) as Record<Language, Map<string, string>>;

const missing = [...copy.es.keys()]
  .filter((key) => !copy.en.has(key))
  .concat([...copy.en.keys()].filter((key) => !copy.es.has(key)));
if (missing.length > 0) {
  throw new Error(`Copy that is not in both languages: ${missing.join(', ')}`);
}

/** Placeholders that hold a number; every other one holds text. */
const numbers = new Set(['count', 'index', 'total', 'decade']);

type Message = { key: string; names: string[]; forms: Record<Language, { one?: string; other: string }> };

const messages: Message[] = [...copy.es.keys()]
  .filter((key) => !key.endsWith('_one'))
  .map((full) => {
    const key = full.replace(/_other$/, '');
    const names = [
      ...new Set([...(copy.es.get(full) ?? '').matchAll(/\{\{(\w+)\}\}/g)].map((m) => m[1] ?? '')),
    ];
    const form = (language: Language) => {
      const one = copy[language].get(`${key}_one`);
      const other = copy[language].get(full) ?? '';
      for (const text of [one ?? '', other]) {
        for (const [, name] of text.matchAll(/\{\{(\w+)\}\}/g)) {
          if (!names.includes(name ?? '')) {
            throw new Error(`${key} uses {{${name}}} only in ${language}`);
          }
        }
      }
      return full.endsWith('_other') ? { one: one ?? other, other } : { other };
    };
    return { key, names, forms: { es: form('es'), en: form('en') } };
  });

function stringCatalog(): string {
  const text = (value: string, names: string[]) =>
    value.replace(/%/g, '%%').replace(/\{\{(\w+)\}\}/g, (_match, name: string) => {
      const position = names.length > 1 ? `${names.indexOf(name) + 1}$` : '';
      return `%${position}${numbers.has(name) ? 'lld' : '@'}`;
    });
  const unit = (value: string) => ({ stringUnit: { state: 'translated', value } });
  const strings = Object.fromEntries(
    messages
      .toSorted((a, b) => (a.key < b.key ? -1 : 1))
      .map(({ key, names, forms }) => [
        key,
        {
          extractionState: 'manual',
          localizations: Object.fromEntries(
            [...languages].sort().map((language) => {
              const { one, other } = forms[language];
              const plain = names.length === 0;
              const value = (raw: string) => unit(plain ? raw : text(raw, names));
              return [
                language,
                one === undefined
                  ? value(other)
                  : { variations: { plural: { one: value(one), other: value(other) } } },
              ];
            }),
          ),
        },
      ]),
  );
  return `${JSON.stringify({ sourceLanguage: 'es', strings, version: '1.0' }, null, 2)}\n`;
}

const androidName = (key: string) =>
  key
    .replace(/([a-z])([A-Z])/g, '$1_$2')
    .replace(/[.-]/g, '_')
    .toLowerCase();

function androidStrings(language: Language): string {
  const text = (value: string, names: string[]) =>
    (names.length === 0 ? value : value.replace(/%/g, '%%'))
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/(['"])/g, '\\$1')
      .replace(
        /\{\{(\w+)\}\}/g,
        (_match, name: string) => `%${names.indexOf(name) + 1}$${numbers.has(name) ? 'd' : 's'}`,
      );
  const lines = messages.map(({ key, names, forms }) => {
    const { one, other } = forms[language];
    const name = androidName(key);
    if (one === undefined) {
      const formatted = names.length === 0 && other.includes('%') ? ' formatted="false"' : '';
      return `    <string name="${name}"${formatted}>${text(other, names)}</string>`;
    }
    const items = [
      `        <item quantity="one">${text(one, names)}</item>`,
      // Spanish has a separate form for millions, which reads the same here.
      ...(language === 'es' ? [`        <item quantity="many">${text(other, names)}</item>`] : []),
      `        <item quantity="other">${text(other, names)}</item>`,
    ];
    return [`    <plurals name="${name}">`, ...items, '    </plurals>'].join('\n');
  });
  return `<?xml version="1.0" encoding="utf-8"?>\n<!-- Generated by pnpm native:generate from shared/copy. -->\n<resources>\n${lines.join('\n')}\n</resources>\n`;
}

// Design

const { skins } = read<{ skins: Skin[] }>('shared/design/skins.json');
const artworks = read<Record<string, Record<string, Artwork>>>('shared/design/artworks.json');
const roles = Object.keys(skins[0]?.light ?? {});
const camel = (value: string) => value.replace(/-(\w)/g, (_match, letter: string) => letter.toUpperCase());
const hex = (color: string) => `0x${color.slice(1).toUpperCase()}`;
const quoted = (value: string) => JSON.stringify(value);
const styles = [...new Set(skins.map((skin) => skin.artwork))].filter((style) => style !== 'none');

for (const style of styles) {
  if (Object.keys(artworks[style] ?? {}).length !== 20) {
    throw new Error(`The ${style} artwork does not cover the twenty mysteries`);
  }
}

function swiftDesign(): string {
  const palette = (colors: Palette) =>
    `Palette(\n${roles.map((role) => `      ${camel(role)}: ${hex(colors[role] ?? '')}`).join(',\n')}\n    )`;
  const skin = (value: Skin) => `  .${value.id}: Skin(
    id: .${value.id},
    fonts: .init(display: ${quoted(value.fonts.display)}, prayer: ${quoted(value.fonts.prayer)}, prayerItalic: ${quoted(value.fonts.prayerItalic)}, ui: ${value.fonts.ui === undefined ? 'nil' : quoted(value.fonts.ui)}),
    artwork: ${value.artwork === 'none' ? 'nil' : `.${value.artwork}`},
    texture: ${value.texture === undefined ? 'nil' : quoted(value.texture)},
    radius: ${value.radius},
    dropCap: ${value.dropCap},
    textScale: ${value.textScale ?? 1},
    light: ${palette(value.light)},
    dark: ${palette(value.dark)}
  ),`;
  const art = (id: string, work: Artwork) =>
    `    ${quoted(id)}: Artwork(file: ${quoted(work.file)}, color: ${hex(work.color)}, title: ${quoted(work.title)}, artist: ${quoted(work.artist)}, fillsFrame: ${work.fill === 'cover'}),`;
  return `// Generated by pnpm native:generate from shared/design. Do not edit.

public enum ArtworkStyle: String, CaseIterable, Sendable {
  case ${styles.join(', ')}
}

let skinTable: [SkinID: Skin] = [
${skins.map(skin).join('\n')}
]

let artworkTable: [ArtworkStyle: [String: Artwork]] = [
${styles
  .map(
    (style) =>
      `  .${style}: [\n${Object.entries(artworks[style] ?? {})
        .map(([id, work]) => art(id, work))
        .join('\n')}\n  ],`,
  )
  .join('\n')}
]
`;
}

function kotlinDesign(): string {
  const enumName = (id: string) => id.toUpperCase().replace(/-/g, '_');
  const palette = (colors: Palette, indent: string) =>
    `Palette(\n${roles.map((role) => `${indent}    ${camel(role)} = ${hex(colors[role] ?? '').replace('0x', '0xFF')},`).join('\n')}\n${indent})`;
  const skin = (value: Skin) => `    Skin(
        id = SkinId.${enumName(value.id)},
        fonts = SkinFonts(${quoted(value.fonts.display)}, ${quoted(value.fonts.prayer)}, ${quoted(value.fonts.prayerItalic)}, ${value.fonts.ui === undefined ? 'null' : quoted(value.fonts.ui)}),
        artwork = ${value.artwork === 'none' ? 'null' : `ArtworkStyle.${enumName(value.artwork)}`},
        texture = ${value.texture === undefined ? 'null' : quoted(value.texture)},
        radius = ${value.radius},
        dropCap = ${value.dropCap},
        textScale = ${value.textScale ?? 1}f,
        light = ${palette(value.light, '        ')},
        dark = ${palette(value.dark, '        ')},
    ),`;
  const ids = Object.keys(artworks[styles[0] ?? ''] ?? {});
  const art = (work: Artwork) =>
    `Artwork(${quoted(work.file)}, ${hex(work.color).replace('0x', '0xFF')}, ${quoted(work.title)}, ${quoted(work.artist)}, ${work.fill === 'cover'})`;
  return `// Generated by pnpm native:generate from shared/design. Do not edit.
@file:Suppress("ktlint", "MaxLineLength")

package app.sanctamaria.core.design

import app.sanctamaria.core.data.SkinId

public enum class ArtworkStyle { ${styles.map(enumName).join(', ')} }

internal val skinTable: List<Skin> = listOf(
${skins.map(skin).join('\n')}
)

internal val artworkTable: Map<ArtworkStyle, Map<String, Artwork>> = mapOf(
${styles
  .map(
    (style) =>
      `    ArtworkStyle.${enumName(style)} to mapOf(\n${ids
        .map((id) => `        ${quoted(id)} to ${art((artworks[style] ?? {})[id] as Artwork)},`)
        .join('\n')}\n    ),`,
  )
  .join('\n')}
)
`;
}

// Output

const outputs: Record<string, string> = {
  'ios/App/Resources/Localizable.xcstrings': stringCatalog(),
  'ios/RosaryKit/Sources/RosaryKit/Design/Design+Generated.swift': swiftDesign(),
  'android/app/src/main/res/values/strings.xml': androidStrings('es'),
  'android/app/src/main/res/values-en/strings.xml': androidStrings('en'),
  'android/core/src/main/kotlin/app/sanctamaria/core/design/GeneratedDesign.kt': kotlinDesign(),
};

const current = (path: string) => {
  try {
    return readFileSync(join(root, path), 'utf8');
  } catch {
    return null;
  }
};

if (process.argv.includes('--check')) {
  const stale = Object.entries(outputs).filter(([path, text]) => current(path) !== text);
  if (stale.length > 0) {
    console.error(`Out of date, run pnpm native:generate:\n${stale.map(([path]) => path).join('\n')}`);
    process.exit(1);
  }
  console.log(`Native design and copy are up to date (${messages.length} messages)`);
} else {
  for (const [path, text] of Object.entries(outputs)) {
    mkdirSync(dirname(join(root, path)), { recursive: true });
    writeFileSync(join(root, path), text);
  }
  console.log(`Wrote the design and ${messages.length} messages for both apps`);
}
