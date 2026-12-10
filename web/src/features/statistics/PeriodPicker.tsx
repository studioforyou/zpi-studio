import { Alert, Group, SegmentedControl, Stack, Text, TextInput } from '@mantine/core';
import { formatDate } from '@/features/schedule/studioTime';
import { pl } from '@/shared/i18n/pl';
import { MonthPicker } from './MonthPicker';
import { MAX_PERIOD_DAYS, periodLength, type PeriodError } from './reportPeriod';
import type { PeriodMode, ReportPeriodState } from './useStatisticsFilters';

const texts = pl.statistics.period;

/**
 * A calendar month, moved a month at a time, or a range of days chosen by hand, with the days
 * reported or why they cannot be.
 */
export function PeriodPicker({ state }: { state: ReportPeriodState }) {
  const { mode, setMode, month, setMonth, maxMonth, custom, setCustom, period, error } = state;
  return (
    <Stack gap={6}>
      <Group align="flex-end" gap="sm">
        <SegmentedControl
          aria-label={texts.label}
          value={mode}
          onChange={(value) => setMode(value as PeriodMode)}
          data={[
            { value: 'month', label: texts.month },
            { value: 'custom', label: texts.custom },
          ]}
        />
        {mode === 'month' ? (
          <MonthPicker value={month} onChange={setMonth} max={maxMonth} />
        ) : (
          <>
            <TextInput
              type="date"
              label={texts.from}
              value={custom.from}
              onChange={(event) => setCustom({ ...custom, from: event.currentTarget.value })}
              w={165}
            />
            <TextInput
              type="date"
              label={texts.to}
              value={custom.to}
              onChange={(event) => setCustom({ ...custom, to: event.currentTarget.value })}
              w={165}
            />
          </>
        )}
      </Group>
      {error ? (
        <Alert color="orange">{errorMessage(error)}</Alert>
      ) : (
        <Text size="sm" c="dimmed">
          {texts.summary(formatDate(period.from), formatDate(period.to), periodLength(period))}
        </Text>
      )}
    </Stack>
  );
}

function errorMessage(error: PeriodError): string {
  return error === 'tooLong' ? texts.errors.tooLong(MAX_PERIOD_DAYS) : texts.errors[error];
}
