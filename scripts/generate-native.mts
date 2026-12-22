/**
 * Writes what the native apps share, from the same content and engine as the website:
 * the texts with every fallback already resolved (`shared/content/`), and the cases both
 * engines must reproduce exactly (`shared/vectors/`).
 *
 * pnpm native:generate writes; pnpm native:check fails when a committed file is stale.
 */
import { mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

import {
  allMysteries,
  auxiliumLinks,
  auxiliumText,
  allPrayers,
  hasPrayerText,
  lesson,
  litany,
  locales,
  mysteryRefsOf,
  mysteryTitle,
  openingFormsFor,
  passagesOf,
  prayerText,
  prayerTitle,
  rosaryPromises,
  type Locale,
} from '../content/src/index';
import {
  buildSequence,
  chooseReading,
  decadesCompleted,
  formatLocalDate,
  mysterySetFor,
  mysterySets,
  nextDecadeStart,
  openingForms,
  previousDecadeStart,
  type Bead,
  type MysterySet,
  type ReadingPreference,
  type RosaryOptions,
  type Step,
} from '../packages/rosary/src/index';
import { coverMysteries } from '../app/src/domains/audio/now-playing';
import { buildQueue, readingSilenceMs, type AudioManifest } from '../app/src/domains/audio/queue';
import { beadState, decadeFills } from '../app/src/domains/prayer/bead-state';
import { guideFor } from '../app/src/domains/prayer/guide';
import { sectionsOf } from '../app/src/domains/prayer/sections';

const root = join(import.meta.dirname, '..');
const check = process.argv.includes('--check');
const outputs = new Map<string, string>();

function emit(path: string, data: unknown): void {
  outputs.set(path, `${JSON.stringify(data, null, 1)}\n`);
}

function readJson<T>(path: string): T {
  return JSON.parse(readFileSync(join(root, path), 'utf8')) as T;
}

// Content

const setTitles = readJson<{ sets: { id: MysterySet; titles: Partial<Record<Locale, string>> }[] }>(
  'content/mysteries.json',
).sets;

function setTitle(set: MysterySet, locale: Locale): string {
  const titles = setTitles.find((candidate) => candidate.id === set)?.titles ?? {};
  const fallback = locale === 'es-MX' ? 'es-ES' : locale === 'es-ES' ? 'es-MX' : locale;
  const title = titles[locale] ?? titles[fallback];
  if (title === undefined) {
    throw new Error(`No title for the ${set} set in ${locale}`);
  }
  return title;
}

const perLocale = <T,>(value: (locale: Locale) => T): Record<Locale, T> =>
  Object.fromEntries(locales.map((locale) => [locale, value(locale)])) as Record<Locale, T>;

emit('content/mysteries.json', {
  sets: mysterySets.map((id) => ({ id, titles: perLocale((locale) => setTitle(id, locale)) })),
  mysteries: allMysteries().map((mystery) => ({
    id: mystery.id,
    set: mystery.set,
    order: mystery.order,
    titles: perLocale((locale) => mysteryTitle(mystery.id, locale)),
    readings: mysteryRefsOf(mystery.set).find((ref) => ref.id === mystery.id)?.readings ?? [],
    primary: mystery.readings.find((reading) => reading.kind === 'primary')?.ref ?? null,
  })),
});

for (const locale of locales) {
  emit(`content/prayers-${locale}.json`, {
    locale,
    openingForms: openingFormsFor(locale),
    litany: litany(locale).pairs,
    prayers: allPrayers()
      // The prayer for the Pope is only a composition of other prayers, with no text of its own.
      .filter((prayer) => 'texts' in prayer && hasPrayerText(prayer.id, locale))
      .map((prayer) => {
        const { lines, responseFrom, source } = prayerText(prayer.id, locale);
        return {
          id: prayer.id,
          category: prayer.category,
          title: prayerTitle(prayer.id, locale),
          lines,
          responseFrom,
          source: { publisher: source.publisher, title: source.title, url: source.url },
        };
      }),
  });
  emit(`content/auxilium-${locale}.json`, { locale, links: auxiliumLinks, ...auxiliumText(locale) });
}

for (const language of ['es', 'en', 'la'] as const) {
  emit(`content/passages-${language}.json`, {
    language,
    passages: Object.fromEntries(
      Object.entries(passagesOf(language)).map(([ref, { displayRef, text }]) => [
        ref,
        { displayRef, text, silenceMs: readingSilenceMs(text) },
      ]),
    ),
  });
}

for (const language of ['es', 'en'] as const) {
  emit(`content/learn-${language}.json`, {
    language,
    howToPray: lesson('how-to-pray', language),
    promises: rosaryPromises(language),
  });
}

// Vectors

const everything = {
  opening: true,
  fatimaPrayer: true,
  prayerForThePope: true,
  hailHolyQueen: true,
  litany: true,
  closingPrayer: true,
} as const;

function sequence(set: MysterySet, changes: Partial<RosaryOptions> = {}): Step[] {
  return buildSequence({
    set,
    mysteries: mysteryRefsOf(set),
    scope: { kind: 'full' },
    openingForm: 'standard',
    readingFor: (mystery) => chooseReading(mystery, 'rotate', 0),
    ...everything,
    ...changes,
  });
}

function beadName(bead: Bead | null): string | null {
  if (bead === null) {
    return null;
  }
  return [
    bead.kind,
    ...('decade' in bead ? [bead.decade] : []),
    ...('index' in bead ? [bead.index] : []),
  ].join(':');
}

function describe(steps: readonly Step[]) {
  const covers = coverMysteries(steps);
  return steps.map((step, index) => ({
    id: step.id,
    kind: step.kind,
    section: step.section,
    decade: step.decade,
    prayer: step.kind === 'prayer' ? step.prayer : null,
    mystery: step.kind === 'prayer' ? null : step.mystery.id,
    reading: step.kind === 'reading' ? step.reading.ref : null,
    count: step.kind === 'prayer' && step.count !== null ? `${step.count.index}/${step.count.total}` : null,
    intention: step.kind === 'prayer' ? (step.intention ?? null) : null,
    bead: beadName(step.bead),
    cover: covers[index] ?? null,
    guide: guideFor(steps, index),
    beads: beadState(steps, index),
    decadesCompleted: decadesCompleted(steps, index),
    nextDecade: nextDecadeStart(steps, index),
    previousDecade: previousDecadeStart(steps, index),
  }));
}

emit(
  'vectors/sequences.json',
  mysterySets.flatMap((set) =>
    openingForms.map((openingForm) => {
      const steps = sequence(set, { openingForm });
      return {
        set,
        openingForm,
        steps: describe(steps),
        sections: sectionsOf(steps),
        finalFills: decadeFills(steps, steps.length),
        middleFills: decadeFills(steps, Math.floor(steps.length / 2)),
      };
    }),
  ),
);

const flags = [false, true];
emit('vectors/sequence-options.json', {
  full: openingForms.flatMap((openingForm) =>
    flags.flatMap((reading) =>
      flags.flatMap((fatimaPrayer) =>
        flags.flatMap((prayerForThePope) =>
          flags.map((withLitany) => ({
            openingForm,
            reading,
            fatimaPrayer,
            prayerForThePope,
            litany: withLitany,
            ids: sequence('sorrowful', {
              openingForm,
              fatimaPrayer,
              prayerForThePope,
              litany: withLitany,
              ...(reading ? {} : { readingFor: null }),
            })
              .map((step) => step.id)
              .join(' '),
          })),
        ),
      ),
    ),
  ),
  decades: mysterySets.flatMap((set) =>
    [1, 2, 3, 4, 5].map((decade) => ({
      set,
      decade,
      steps: describe(sequence(set, { scope: { kind: 'decade', decade } })),
    })),
  ),
});

// Two leap years and the turn of a century, every day of each.
const days: string[] = [];
for (const year of [2024, 2027, 2028, 2100]) {
  for (
    let instant = Date.UTC(year, 0, 1);
    new Date(instant).getUTCFullYear() === year;
    instant += 86_400_000
  ) {
    const day = new Date(instant);
    const date = { year, month: day.getUTCMonth() + 1, day: day.getUTCDate() };
    days.push(`${formatLocalDate(date)} ${mysterySetFor(date)} ${mysterySetFor(date, { luminous: false })}`);
  }
}
emit('vectors/calendar.json', days);

const preferences: ReadingPreference[] = ['rotate', 'matthew', 'mark', 'luke', 'john'];
emit(
  'vectors/readings.json',
  mysterySets.flatMap((set) =>
    mysteryRefsOf(set).flatMap((mystery) =>
      preferences.map((preference) => ({
        mystery: mystery.id,
        preference,
        byTimesPrayed: Array.from(
          { length: 8 },
          (_, times) => chooseReading(mystery, preference, times)?.ref ?? null,
        ),
      })),
    ),
  ),
);

const scriptureOf: Record<Locale, string> = { 'es-MX': 'es', 'es-ES': 'es', 'en-US': 'en', la: 'la' };
emit(
  'vectors/queues.json',
  locales.flatMap((locale) => {
    const manifest = readJson<AudioManifest>(`app/assets/audio/${locale}/manifest.json`);
    const scripture = readJson<Pick<AudioManifest, 'tracks'>>(
      `app/assets/audio/scripture-${scriptureOf[locale]}/manifest.json`,
    );
    const texts = passagesOf(scriptureOf[locale] as 'es' | 'en' | 'la');
    return [0, 1, 5].flatMap((pauseSeconds) =>
      flags.map((recorded) => {
        const steps = sequence('glorious', { fatimaPrayer: hasPrayerText('fatima-prayer', locale) });
        const queue = buildQueue(
          steps,
          manifest,
          { pauseMs: pauseSeconds * 1000, responseGapMs: 450, afterAnnounceMs: 4000 },
          (ref) => texts[ref]?.text ?? '',
          (ref) => (recorded ? scripture.tracks[ref] : undefined),
        );
        return {
          locale,
          pauseSeconds,
          recordedReadings: recorded,
          steps:
            queue?.map(
              (step) =>
                `${step.id} ${step.parts.map((p) => `${p.file ?? '-'}+${p.gapAfterMs}/${p.durationMs}`).join(' ')}`,
            ) ?? null,
        };
      }),
    );
  }),
);

// Output

const outDir = join(root, 'shared');
const generated = ['content', 'vectors'];

if (check) {
  const existing = generated.flatMap((folder) => {
    try {
      return readdirSync(join(outDir, folder)).map((file) => `${folder}/${file}`);
    } catch {
      return [];
    }
  });
  const stale = [
    ...[...outputs].filter(
      ([path, text]) => !existing.includes(path) || readFileSync(join(outDir, path), 'utf8') !== text,
    ),
  ].map(([path]) => path);
  const extra = existing.filter((path) => !outputs.has(path));
  if (stale.length > 0 || extra.length > 0) {
    console.error(`Out of date, run pnpm native:generate:\n${[...stale, ...extra].join('\n')}`);
    process.exit(1);
  }
  console.log(`shared/ is up to date (${outputs.size} files)`);
} else {
  for (const folder of generated) {
    rmSync(join(outDir, folder), { recursive: true, force: true });
    mkdirSync(join(outDir, folder), { recursive: true });
  }
  for (const [path, text] of outputs) {
    writeFileSync(join(outDir, path), text);
    console.log(`${path}: ${Math.round(text.length / 1024)} KB`);
  }
}
