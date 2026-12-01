import { ApiError } from '@/shared/api/ApiError';
import { pl } from '@/shared/i18n/pl';
import { isoWeekday, toZoned } from '@/features/schedule/studioTime';
import type { GroupSlot, MissingReason } from './groupsApi';

const texts = pl.trainingGroups;

/** `18:00` of a `HH:mm[:ss]` local time. */
export function shortTime(localTime: string): string {
  return localTime.slice(0, 5);
}

/** `HH:mm` after `minutes` past a `HH:mm[:ss]` local time. */
export function endTime(localTime: string, minutes: number): string {
  const [hours, mins] = localTime.split(':').map(Number);
  const total = (hours * 60 + mins + minutes) % (24 * 60);
  return `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`;
}

/** `wt 18:00, czw 18:00` */
export function slotsLabel(slots: GroupSlot[]): string {
  return slots
    .map((slot) => `${texts.weekdaysShort[slot.weekday - 1]} ${shortTime(slot.localStartTime)}`)
    .join(', ');
}

/** `27.12` of a studio-local date. */
export function dayMonth(date: string): string {
  const [, month, day] = date.split('-');
  return `${day}.${month}`;
}

/** Studio-local date of an instant. */
export function localDate(instant: string, timeZone: string): string {
  return toZoned(instant, timeZone).date;
}

/** `wt 02.12` of a studio-local date. */
export function weekdayDayMonth(date: string): string {
  return `${texts.weekdaysShort[isoWeekday(date) - 1]} ${dayMonth(date)}`;
}

/** The message for a failed change, by the server's error code. */
export function groupErrorMessage(error: unknown): string {
  const code = error instanceof ApiError ? error.code : null;
  const messages: Record<string, string> = texts.errors;
  return (code && messages[code]) || texts.errors.unknown;
}

/** `brak karnetu, zajęcia pełne (2)` */
export function missingReasons(missing: Map<MissingReason, number>): string {
  return [...missing.entries()]
    .map(
      ([reason, count]) => `${pl.trainingGroups.reasons[reason]}${count > 1 ? ` (${count})` : ''}`,
    )
    .join(', ');
}
