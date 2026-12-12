import { Stack, Text } from '@mantine/core';
import { pl } from '@/shared/i18n/pl';

const texts = pl.statistics.hours;

/** How the instructor hours report counts, shown behind the rules button of its screen. */
export function HoursRules() {
  return (
    <Stack gap="xs">
      <Text size="sm">{texts.rules}</Text>
      <Text size="sm">{texts.counting}</Text>
      <Text size="sm">{texts.confirmationRule}</Text>
    </Stack>
  );
}
