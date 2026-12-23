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
  auxiliumFor,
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
  passage,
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
import { coverMysteries } from '../packages/app-model/src/covers';
import {
  buildQueue,
  readingSilenceMs,
  type AudioManifest,
  type ManifestTrack,
} from '../packages/app-model/src/queue';
import { watchAudioPack, watchReadings } from '../packages/app-model/src/watch-pack';
import { buildAuxiliumQueue, type AuxiliumManifest } from '../packages/app-model/src/auxilium-queue';
import { beadState, decadeFills } from '../packages/app-model/src/bead-state';
import { guideFor } from '../packages/app-model/src/guide';
import { sectionsOf } from '../packages/app-model/src/sections';
import {
  journalEntryFor,
  moveSession,
  planSession,
  type SessionMove,
  type SessionProgress,
  stepsFor,
} from '../packages/app-model/src/session';
import { Journal, type JournalEntry } from '../packages/app-model/src/journal';
import { memoryDatabase } from '../packages/app-model/src/node-sql';
import { defaultSettings, normalizeSettings } from '../packages/app-model/src/settings';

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
  const { intro, promises, understanding } = rosaryPromises(language);
  emit(`content/learn-${language}.json`, {
    language,
    howToPray: lesson('how-to-pray', language),
    promises: {
      intro,
      promises,
      // Some notes cite one source and others several.
      understanding: understanding.map(({ topic, text, source }) => ({
        topic,
        text,
        sources: [source].flat(),
      })),
    },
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
    const manifest = readJson<AudioManifest>(`shared/audio/${locale}/manifest.json`);
    const scripture = readJson<Pick<AudioManifest, 'tracks'>>(
      `shared/audio/scripture-${scriptureOf[locale]}/manifest.json`,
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

emit(
  'vectors/auxilium.json',
  locales.flatMap((locale) => {
    const manifest = readJson<AuxiliumManifest>(`shared/audio/auxilium-${scriptureOf[locale]}/manifest.json`);
    const rosary = readJson<AudioManifest>(`shared/audio/${locale}/manifest.json`);
    const timing = { pauseMs: 3000, responseGapMs: 450, afterAnnounceMs: 4000 };
    return [0, 1, 2, 3, 4, 5, 6].map((weekday) => ({
      locale,
      weekday,
      steps:
        buildAuxiliumQueue(auxiliumFor(locale, weekday), manifest, rosary, timing)?.map(
          (step) => `${step.id} ${step.parts.map((p) => `${p.file}+${p.gapAfterMs}`).join(' ')}`,
        ) ?? null,
    }));
  }),
);

const scriptureText = (locale: Locale) => (ref: string) => passage(ref, locale)?.text ?? '';
emit(
  'vectors/watch-packs.json',
  locales.flatMap((locale) => {
    const manifest = readJson<AudioManifest>(`shared/audio/${locale}/manifest.json`);
    const { tracks } = readJson<{ tracks: Record<string, ManifestTrack> }>(
      `shared/audio/scripture-${scriptureOf[locale]}/manifest.json`,
    );
    const turns: (Record<string, number> | null)[] = [null, {}, { 'luminous-1-baptism': 1 }];
    return turns.map((counts) => {
      const readings = counts === null ? null : watchReadings('rotate', counts);
      const pack = watchAudioPack(
        locale,
        manifest,
        readings && { readings, track: (ref) => tracks[ref], text: scriptureText(locale) },
      );
      return { locale, counts, version: pack?.version, files: pack?.files.length };
    });
  }),
);

// What the published app keeps on a device, as it stores it

const chosenSettings = {
  ...defaultSettings,
  prayerLocale: 'la',
  skin: 'kids',
  appearance: 'dark',
  mode: 'tap',
  guided: true,
  reading: false,
  gospel: 'john',
  pauseSeconds: 5,
  rate: 1.5,
  openingForm: 'three-virtues',
  luminous: false,
  fatimaPrayer: false,
  prayerForThePope: false,
  litany: true,
  textSize: 'larger',
  rosaryReminder: true,
  rosaryReminderAt: 1290,
  auxilium: true,
  auxiliumReminder: true,
  auxiliumReminderAt: 0,
  onboarded: true,
};
const storedSettings: unknown[] = [
  null,
  'broken',
  {},
  defaultSettings,
  chosenSettings,
  { ...chosenSettings, unknownKey: 'from another version' },
  { onboarded: true, rate: 0.8, prayerLocale: 'en-US' },
  { onboarded: 'yes', rate: '1.5', litany: 1, skin: 4, pauseSeconds: null, prayerLocale: 'es-ES' },
  { rosaryReminderAt: 1440, auxiliumReminderAt: -1, rosaryReminder: true },
  { rosaryReminderAt: 7.5, openingForm: 'another', auxiliumReminderAt: 1439 },
];
emit(
  'vectors/settings.json',
  storedSettings.map((state) => ({
    stored: JSON.stringify({ state, version: 1 }),
    expected: normalizeSettings(state),
  })),
);

const began = new Date('2026-10-20T04:55:10.123Z');
const ended = new Date('2026-10-20T05:14:02.400Z');
const plans = (['full', 'decade'] as const).flatMap((kind) =>
  flags.map((reading) => {
    const set = kind === 'full' ? 'glorious' : 'luminous';
    return planSession({
      id: `session-${kind}-${reading}`,
      set,
      scope: kind === 'full' ? { kind } : { kind, decade: 3 },
      locale: 'es-MX',
      openingForm: reading ? 'three-virtues' : 'standard',
      fatimaPrayer: reading,
      litany: !reading,
      prayerForThePope: true,
      reading,
      gospel: 'rotate',
      readingCounts: { 'glorious-1-resurrection': 2 },
      mysteries: mysteryRefsOf(set),
      now: began,
      prayedOn: '2026-10-19',
    });
  }),
);
const [firstPlan] = plans;
if (firstPlan === undefined) {
  throw new Error('No plans to export');
}
const { openingForm: _form, prayerForThePope: _pope, ...olderPlan } = firstPlan;
emit(
  'vectors/sessions.json',
  [...plans, olderPlan as typeof firstPlan].flatMap((plan) => {
    const steps = stepsFor(plan, mysteryRefsOf(plan.set));
    return [0, Math.floor(steps.length / 2), steps.length - 2, steps.length - 1].map((position) => ({
      stored: JSON.stringify({ state: { plan, position, activeSeconds: 754.6 }, version: 1 }),
      ids: steps.map((step) => step.id).join(' '),
      endedAt: ended.toISOString(),
      entry: journalEntryFor(plan, steps, { position }, ended, 754.6),
    }));
  }),
);

{
  const plan = plans.find(({ scope, readings }) => scope.kind === 'full' && readings !== null);
  if (plan === undefined) {
    throw new Error('No plan to move through');
  }
  const steps = stepsFor(plan, mysteryRefsOf(plan.set));
  const start = (decade: number) => steps.findIndex((step) => step.decade === decade);
  const through = (from: number, to: number): SessionMove[] =>
    Array.from({ length: to - from }, (_, index) => ({ to: from + index + 1 }));
  const last = steps.length - 1;
  const gloryBe = steps.findIndex((step) => step.id === 'd1-glory-be');
  const cases: { from: SessionProgress; moves: SessionMove[] }[] = [
    { from: { position: 0 }, moves: through(0, last) },
    { from: { position: 0 }, moves: [{ to: last }] },
    { from: { position: 0 }, moves: [{ to: start(3) }, ...through(start(3), start(4)), { to: last }] },
    {
      from: { position: gloryBe, prayedDecades: [] },
      moves: [{ to: gloryBe + 2, turning: true }, { to: start(5) }],
    },
    { from: { position: gloryBe, prayedDecades: [] }, moves: [{ to: gloryBe + 2 }] },
    { from: { position: start(4) }, moves: [{ to: 0 }, { to: start(5) }, ...through(start(5), last)] },
    { from: { position: start(3), prayedDecades: [2] }, moves: [{ to: start(3) - 1 }, { to: start(3) }] },
  ];
  emit(
    'vectors/moves.json',
    cases.map(({ from, moves }) => {
      const end = moves.reduce<SessionProgress>((at, move) => moveSession(steps, at, move), from);
      return {
        stored: JSON.stringify({ state: { plan, ...from, activeSeconds: 754.6 }, version: 1 }),
        moves: moves.map(({ to, turning = false }) => ({ to, turning })),
        endedAt: ended.toISOString(),
        prayed: end.prayedDecades,
        entry: journalEntryFor(plan, steps, end, ended, 754.6),
      };
    }),
  );
}

const journalEntries: Omit<JournalEntry, 'clientUpdatedAt' | 'deletedAt'>[] = [
  ['a', 'rosary', 'joyful', '2026-10-19', 5, true, { 'joyful-1-annunciation': 'Lk 1:26-38' }],
  ['b', 'decade', 'sorrowful', '2026-10-19', 1, true, null],
  ['c', 'rosary', 'glorious', '2026-10-18', 3, false, { 'joyful-1-annunciation': 'Lk 1:26-38' }],
  ['d', 'rosary', 'glorious', '2026-10-11', 5, true, { 'glorious-1-resurrection': 'Mt 28:1-10' }],
  ['e', 'rosary', 'luminous', '2026-09-30', 5, true, null],
].map(([id, kind, mysterySet, prayedOn, decades, finished, readings]) => ({
  id,
  kind,
  mysterySet,
  locale: 'es-MX',
  prayedOn,
  startedAt: `${String(prayedOn)}T18:0${String(id).charCodeAt(0) - 97}:00.000Z`,
  completedAt: finished === true ? `${String(prayedOn)}T18:20:00.000Z` : null,
  decades,
  durationSeconds: Number(decades) * 200,
  readings,
})) as Omit<JournalEntry, 'clientUpdatedAt' | 'deletedAt'>[];
const journalDatabase = memoryDatabase();
const journal = new Journal(journalDatabase, () => ended);
await journal.migrate();
for (const entry of journalEntries) {
  await journal.save(entry);
}
await journal.remove('e');
emit('vectors/journal.json', {
  schema: (
    await journalDatabase.getAllAsync<{ sql: string }>(
      'SELECT sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY rowid',
      [],
    )
  ).map((row) => row.sql),
  rows: await journalDatabase.getAllAsync('SELECT * FROM prayers ORDER BY id', []),
  october: await journal.between('2026-10-01', '2026-10-31'),
  days: await journal.days('2026-10-01', '2026-10-31'),
  totals: await journal.totals(),
  readingCounts: await journal.readingCounts(),
});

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
