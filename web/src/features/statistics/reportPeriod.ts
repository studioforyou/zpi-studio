import { addDays, daysBetween, startOfMonth } from '@/features/schedule/studioTime';
import { monthlyPeriod } from './trainerHoursExport';

/** Same limit as the backend's report: two years, so a whole year can be compared with the one before. */
export const MAX_PERIOD_DAYS = 731;

/** Periods of the earlier selector, still opened from saved links. */
export const periodPresets = ['last7', 'last30', 'last90', 'thisMonth', 'thisYear'] as const;
export type PeriodPreset = (typeof periodPresets)[number];

/** Studio dates, `yyyy-MM-dd`, both inclusive. */
export type Period = { from: string; to: string };

/** The period of a preset, ending today. */
export function presetPeriod(preset: PeriodPreset, today: string): Period {
  switch (preset) {
    case 'last7':
      return { from: addDays(today, -6), to: today };
    case 'last30':
      return { from: addDays(today, -29), to: today };
    case 'last90':
      return { from: addDays(today, -89), to: today };
    case 'thisMonth':
      return { from: startOfMonth(today), to: today };
    case 'thisYear':
      return { from: `${today.slice(0, 4)}-01-01`, to: today };
  }
}

/** The first month the month selector offers. */
export const FIRST_MONTH = '1900-01';

/** Whether `month` (`yyyy-MM`) can be reported: a real month, not after the current one. */
export function isReportMonth(month: string, today: string): boolean {
  return monthlyPeriod(month) !== null && month >= FIRST_MONTH && month <= today.slice(0, 7);
}

/** The days of a month to report: the whole month, or up to today while it lasts. */
export function monthPeriod(month: string, today: string): Period {
  const whole = monthlyPeriod(month) ?? { from: startOfMonth(today), to: today };
  return whole.to > today ? { from: whole.from, to: today } : whole;
}

export type PeriodError = 'incomplete' | 'reversed' | 'tooLong';

/** Why a custom period cannot be reported, or `null` when it can. */
export function periodError(period: Period): PeriodError | null {
  if (!period.from || !period.to) {
    return 'incomplete';
  }
  if (period.to < period.from) {
    return 'reversed';
  }
  return daysBetween(period.from, period.to) + 1 > MAX_PERIOD_DAYS ? 'tooLong' : null;
}

/** Number of days in the period, both ends included. */
export function periodLength(period: Period): number {
  return daysBetween(period.from, period.to) + 1;
}
