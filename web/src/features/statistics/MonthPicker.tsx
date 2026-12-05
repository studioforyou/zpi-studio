import { ActionIcon, Group, Select, Stack, Text } from '@mantine/core';
import { IconChevronLeft, IconChevronRight } from '@tabler/icons-react';
import { addMonths, formatMonth } from '@/features/schedule/studioTime';
import { pl } from '@/shared/i18n/pl';
import { monthlyPeriod } from './trainerHoursExport';

const texts = pl.statistics.period;

/** Calendar month selection shared by the report, settlements and their exports. */
export function MonthPicker({
  value,
  onChange,
  max,
  min = '1900-01',
  disabled = false,
  navigation = true,
  error,
}: {
  value: string;
  onChange: (month: string) => void;
  max: string;
  min?: string;
  disabled?: boolean;
  navigation?: boolean;
  error?: string;
}) {
  const year = /^\d{4}-/.test(value) ? value.slice(0, 4) : max.slice(0, 4);
  const month = monthlyPeriod(value) ? value.slice(5, 7) : null;
  const valid = !!monthlyPeriod(value) && value >= min && value <= max;
  const firstYear = Number(min.slice(0, 4));
  const lastYear = Number(max.slice(0, 4));
  const previous = valid ? addMonths(value + '-01', -1).slice(0, 7) : min;
  const next = valid ? addMonths(value + '-01', 1).slice(0, 7) : max;

  return (
    <Stack gap={4}>
      <Group gap="xs" align="flex-end" wrap="nowrap">
        {navigation && (
          <ActionIcon
            variant="default"
            size={36}
            aria-label={texts.previousMonth}
            disabled={disabled || !valid || previous < min}
            onClick={() => onChange(previous)}
          >
            <IconChevronLeft size={18} />
          </ActionIcon>
        )}
        <Select
          label={texts.month}
          value={month}
          data={Array.from({ length: 12 }, (_, index) => {
            const number = String(index + 1).padStart(2, '0');
            return {
              value: number,
              label: formatMonth(`2000-${number}-01`).split(' ')[0],
              disabled: `${year}-${number}` < min || `${year}-${number}` > max,
            };
          })}
          onChange={(number) => number && onChange(`${year}-${number}`)}
          disabled={disabled}
          allowDeselect={false}
          w={150}
        />
        <Select
          label={texts.year}
          value={year}
          data={Array.from({ length: Math.max(0, lastYear - firstYear + 1) }, (_, index) =>
            String(lastYear - index),
          )}
          onChange={(selected) => {
            if (!selected) return;
            const candidate = `${selected}-${month ?? '01'}`;
            onChange(candidate < min ? min : candidate > max ? max : candidate);
          }}
          searchable
          allowDeselect={false}
          disabled={disabled}
          w={100}
        />
        {navigation && (
          <ActionIcon
            variant="default"
            size={36}
            aria-label={texts.nextMonth}
            disabled={disabled || !valid || next > max}
            onClick={() => onChange(next)}
          >
            <IconChevronRight size={18} />
          </ActionIcon>
        )}
      </Group>
      {error && (
        <Text size="xs" c="red" role="alert">
          {error}
        </Text>
      )}
    </Stack>
  );
}
