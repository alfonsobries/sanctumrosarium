import {
  buildSequence,
  chooseReading,
  decadesCompleted,
  type MysteryRef,
  type MysterySet,
  type OpeningForm,
  type Reading,
  type ReadingPreference,
  type Scope,
  type Step,
} from '@sanctamaria/rosary';

import type { Locale } from '@sanctamaria/content';

/** Everything needed to rebuild the same steps after the app restarts. */
export type SessionPlan = {
  id: string;
  set: MysterySet;
  scope: Scope;
  locale: Locale;
  /** Absent in plans saved before the opening had forms. */
  openingForm?: OpeningForm;
  fatimaPrayer: boolean;
  litany: boolean;
  prayerForThePope: boolean;
  /** Reading chosen per mystery when the session began; absent when readings are off. */
  readings: Record<string, Reading> | null;
  startedAt: string;
  /** Local calendar date the session belongs to. */
  prayedOn: string;
};

export type PlanInput = {
  id: string;
  set: MysterySet;
  scope: Scope;
  locale: Locale;
  openingForm: OpeningForm;
  fatimaPrayer: boolean;
  litany: boolean;
  prayerForThePope: boolean;
  reading: boolean;
  gospel: ReadingPreference;
  readingCounts: Record<string, number>;
  mysteries: readonly MysteryRef[];
  now: Date;
  prayedOn: string;
};

export function planSession(input: PlanInput): SessionPlan {
  let readings: Record<string, Reading> | null = null;
  if (input.reading) {
    readings = {};
    for (const mystery of input.mysteries) {
      const reading = chooseReading(mystery, input.gospel, input.readingCounts[mystery.id] ?? 0);
      if (reading !== null) {
        readings[mystery.id] = reading;
      }
    }
  }
  return {
    id: input.id,
    set: input.set,
    scope: input.scope,
    locale: input.locale,
    openingForm: input.openingForm,
    fatimaPrayer: input.fatimaPrayer,
    litany: input.litany,
    prayerForThePope: input.prayerForThePope,
    readings,
    startedAt: input.now.toISOString(),
    prayedOn: input.prayedOn,
  };
}

export function stepsFor(plan: SessionPlan, mysteries: readonly MysteryRef[]): Step[] {
  const readings = plan.readings;
  return buildSequence({
    set: plan.set,
    mysteries,
    scope: plan.scope,
    opening: true,
    openingForm: plan.openingForm ?? 'standard',
    readingFor: readings === null ? null : (mystery) => readings[mystery.id] ?? null,
    fatimaPrayer: plan.fatimaPrayer,
    prayerForThePope: plan.prayerForThePope ?? true,
    hailHolyQueen: true,
    litany: plan.litany,
    closingPrayer: true,
  });
}

/** Where a session is and which decades were prayed to their end. */
export type SessionProgress = {
  position: number;
  /** Absent in sessions from versions that did not keep it: every decade before the position. */
  prayedDecades?: readonly number[];
};

export type SessionMove = {
  to: number;
  /** Every step between was gone through, as with quick swipes. */
  turning?: boolean;
};

const decadeEnding = (steps: readonly Step[], index: number): number | null =>
  index in steps && decadesCompleted(steps, index + 1) > decadesCompleted(steps, index)
    ? (steps[index]?.decade ?? null)
    : null;

export function decadesPrayed(steps: readonly Step[], progress: SessionProgress): number[] {
  if (progress.prayedDecades !== undefined) {
    return [...progress.prayedDecades];
  }
  const passed = progress.position >= steps.length - 1 ? steps.length : progress.position;
  return steps.slice(0, passed).flatMap((_, index) => decadeEnding(steps, index) ?? []);
}

/** Going on from the end of a decade completes it; jumping past one does not. */
export function moveSession(
  steps: readonly Step[],
  progress: SessionProgress,
  { to, turning = false }: SessionMove,
): Required<SessionProgress> {
  const prayed = new Set(decadesPrayed(steps, progress));
  if (to === progress.position + 1 || turning) {
    for (let index = progress.position; index < to; index += 1) {
      const decade = decadeEnding(steps, index);
      if (decade !== null) {
        prayed.add(decade);
      }
    }
  }
  return {
    position: Math.min(to, steps.length - 1),
    prayedDecades: [...prayed].sort((a, b) => a - b),
  };
}

/** What goes into the journal when a session ends, or null if nothing was prayed. */
export function journalEntryFor(
  plan: SessionPlan,
  steps: readonly Step[],
  progress: SessionProgress,
  now: Date,
  activeSeconds: number,
) {
  const { position } = progress;
  const finished = position >= steps.length - 1;
  const prayed = decadesPrayed(steps, progress);
  if (prayed.length === 0) {
    return null;
  }
  const current = steps[position]?.decade ?? null;
  const readingsHeard: Record<string, string> = {};
  for (const step of steps.slice(0, position + 1)) {
    if (step.kind === 'reading' && (step.decade === current || prayed.includes(step.decade))) {
      readingsHeard[step.mystery.id] = step.reading.ref;
    }
  }
  return {
    id: plan.id,
    kind: plan.scope.kind === 'full' ? ('rosary' as const) : ('decade' as const),
    mysterySet: plan.set,
    locale: plan.locale,
    prayedOn: plan.prayedOn,
    startedAt: plan.startedAt,
    completedAt: finished ? now.toISOString() : null,
    decades: prayed.length,
    durationSeconds: Math.max(0, Math.round(activeSeconds)),
    readings: Object.keys(readingsHeard).length === 0 ? null : readingsHeard,
  };
}
