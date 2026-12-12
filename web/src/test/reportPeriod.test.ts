import { expect, test } from 'vitest';
import {
  isReportMonth,
  monthPeriod,
  periodError,
  periodLength,
  presetPeriod,
} from '@/features/statistics/reportPeriod';

test('a month is reported whole, the current one up to today', () => {
  expect(monthPeriod('2026-09', '2026-10-25')).toEqual({ from: '2026-09-01', to: '2026-09-30' });
  expect(monthPeriod('2024-02', '2026-10-25')).toEqual({ from: '2024-02-01', to: '2024-02-29' });
  expect(monthPeriod('2026-10', '2026-10-25')).toEqual({ from: '2026-10-01', to: '2026-10-25' });
  expect(monthPeriod('2026-10', '2026-10-31')).toEqual({ from: '2026-10-01', to: '2026-10-31' });
});

test('only a real month up to the current one can be chosen', () => {
  expect(isReportMonth('2026-10', '2026-10-25')).toBe(true);
  expect(isReportMonth('2026-11', '2026-10-25')).toBe(false);
  expect(isReportMonth('2026-13', '2026-10-25')).toBe(false);
  expect(isReportMonth('', '2026-10-25')).toBe(false);
});

test('presets end today and include it', () => {
  expect(presetPeriod('last7', '2026-10-25')).toEqual({ from: '2026-10-19', to: '2026-10-25' });
  expect(presetPeriod('last30', '2026-10-25')).toEqual({ from: '2026-09-26', to: '2026-10-25' });
  expect(presetPeriod('last90', '2026-03-01')).toEqual({ from: '2025-12-02', to: '2026-03-01' });
  expect(presetPeriod('thisMonth', '2026-10-25')).toEqual({ from: '2026-10-01', to: '2026-10-25' });
  expect(presetPeriod('thisYear', '2026-10-25')).toEqual({ from: '2026-01-01', to: '2026-10-25' });
  expect(periodLength(presetPeriod('last30', '2026-10-25'))).toBe(30);
});

test('rejects incomplete, reversed and too long custom periods', () => {
  expect(periodError({ from: '', to: '2026-10-25' })).toBe('incomplete');
  expect(periodError({ from: '2026-10-25', to: '2026-10-24' })).toBe('reversed');
  expect(periodError({ from: '2026-10-25', to: '2026-10-25' })).toBeNull();
  // 2023 and the leap year 2024 together are exactly the 731 allowed days.
  expect(periodError({ from: '2023-01-01', to: '2024-12-31' })).toBeNull();
  expect(periodError({ from: '2023-01-01', to: '2025-01-01' })).toBe('tooLong');
});
