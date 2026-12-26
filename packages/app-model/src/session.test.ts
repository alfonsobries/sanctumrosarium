import type { MysteryRef } from '@sanctamaria/rosary';
import { describe, expect, it } from 'vitest';

import { decadesPrayed, journalEntryFor, moveSession, planSession, stepsFor } from './session';

const mysteries: MysteryRef[] = [1, 2, 3, 4, 5].map((order) => ({
  id: `s${order}`,
  set: 'sorrowful',
  order,
  readings: [
    { book: 'Matthew', ref: `Mt ${order}` },
    { book: 'Luke', ref: `Lk ${order}` },
  ],
}));

const plan = (overrides: Partial<Parameters<typeof planSession>[0]> = {}) =>
  planSession({
    id: 'p1',
    set: 'sorrowful',
    scope: { kind: 'full' },
    locale: 'es-MX',
    openingForm: 'standard',
    fatimaPrayer: true,
    litany: false,
    prayerForThePope: true,
    reading: true,
    gospel: 'rotate',
    readingCounts: { s1: 1 },
    mysteries,
    now: new Date('2026-10-07T04:30:00Z'),
    prayedOn: '2026-10-06',
    ...overrides,
  });

describe('planSession', () => {
  it('rotates each mystery to its next Gospel', () => {
    expect(plan().readings).toMatchObject({ s1: { ref: 'Lk 1' }, s2: { ref: 'Mt 2' } });
  });

  it('skips readings when they are off', () => {
    expect(plan({ reading: false }).readings).toBeNull();
  });

  it('keeps the opening form, and reads an older plan without one as standard', () => {
    const virtues = plan({ openingForm: 'three-virtues' });
    const { openingForm: _openingForm, ...older } = virtues;
    const prayerOf = (steps: ReturnType<typeof stepsFor>) =>
      steps.find((step) => step.id === 'opening-hail-mary-1');

    expect(prayerOf(stepsFor(virtues, mysteries))).toMatchObject({ prayer: 'hail-mary-faith' });
    expect(prayerOf(stepsFor(older, mysteries))).toMatchObject({ prayer: 'hail-mary' });
  });
});

describe('journalEntryFor', () => {
  const p = plan();
  const steps = stepsFor(p, mysteries);
  const at = (id: string) => steps.findIndex((step) => step.id === id);

  it('records nothing when no decade was finished', () => {
    expect(journalEntryFor(p, steps, { position: at('d1-hail-mary-9') }, new Date(), 120)).toBeNull();
  });

  it('records the decades prayed and the readings heard when stopping midway', () => {
    const entry = journalEntryFor(
      p,
      steps,
      { position: at('d3-announce') },
      new Date('2026-10-07T04:45:00Z'),
      900,
    );
    expect(entry).toMatchObject({
      kind: 'rosary',
      decades: 2,
      completedAt: null,
      prayedOn: '2026-10-06',
      readings: { s1: 'Lk 1', s2: 'Mt 2' },
    });
  });

  it('records a complete Rosary at the last step', () => {
    const entry = journalEntryFor(
      p,
      steps,
      { position: steps.length - 1 },
      new Date('2026-10-07T04:52:00Z'),
      1320,
    );
    expect(entry).toMatchObject({
      decades: 5,
      completedAt: '2026-10-07T04:52:00.000Z',
      durationSeconds: 1320,
    });
  });
});

describe('moveSession', () => {
  const p = plan();
  const steps = stepsFor(p, mysteries);
  const at = (id: string) => steps.findIndex((step) => step.id === id);

  it('counts a decade gone on from, and not one jumped past', () => {
    const jumped = moveSession(steps, { position: 0 }, { to: at('d3-announce') });
    expect(decadesPrayed(steps, jumped)).toEqual([]);

    const last = at('d3-glory-be');
    const prayed = moveSession(steps, { ...jumped, position: last }, { to: last + 1 });
    expect(prayed.prayedDecades).toEqual([3]);

    const end = moveSession(steps, prayed, { to: steps.length - 1 });
    expect(journalEntryFor(p, steps, end, new Date(), 60)).toMatchObject({
      decades: 1,
      readings: { s3: 'Mt 3' },
    });
  });

  it('counts a decade whose end was swiped past quickly', () => {
    const swiped = moveSession(
      steps,
      { position: at('d1-glory-be'), prayedDecades: [] },
      { to: at('d1-glory-be') + 2, turning: true },
    );
    expect(swiped.prayedDecades).toEqual([1]);
  });
});
