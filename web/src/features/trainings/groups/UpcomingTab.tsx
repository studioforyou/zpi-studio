import { Alert, Button, Group, Paper, Stack, Table, Text, ThemeIcon, Tooltip } from '@mantine/core';
import type { UseQueryResult } from '@tanstack/react-query';
import { pl } from '@/shared/i18n/pl';
import { InfoHint } from '@/shared/ui/InfoHint';
import { dayMonth, localDate, missingReasons, weekdayDayMonth } from './groupFormat';
import type { AutoBookingCell, GroupAutoBooking, MissingReason } from './groupsApi';

type Props = { overview: UseQueryResult<GroupAutoBooking>; timeZone: string };

type Look = { symbol: string; color: string; variant: 'light' | 'transparent'; label: string };

/** How a cell of the matrix looks, and what it says to a screen reader and in its tooltip. */
function look(cell: AutoBookingCell): Look {
  const texts = pl.trainingGroups.upcoming;
  switch (cell.state) {
    case 'BOOKED':
      return cell.source === 'GROUP_AUTO'
        ? { symbol: '✓', color: 'green', variant: 'light', label: texts.cell.BOOKED_AUTO }
        : { symbol: '✓', color: 'brand', variant: 'light', label: texts.cell.BOOKED_OWN };
    case 'MISSING': {
      const reason = cell.reason ?? 'PENDING';
      return {
        symbol: reason === 'PENDING' ? '…' : '!',
        color: reason === 'CLASS_FULL' ? 'red' : reason === 'PENDING' ? 'gray' : 'orange',
        variant: 'light',
        label: pl.trainingGroups.reasons[reason],
      };
    }
    case 'CANCELLED':
      return { symbol: '✕', color: 'gray', variant: 'light', label: texts.cell.CANCELLED };
    default:
      return { symbol: '–', color: 'gray', variant: 'transparent', label: texts.cell[cell.state] };
  }
}

const legend: { cell: AutoBookingCell; text: string }[] = (() => {
  const texts = pl.trainingGroups.upcoming.legend;
  const cell = (
    state: AutoBookingCell['state'],
    source: string | null,
    reason: MissingReason | null,
  ) => ({
    eventId: '',
    state,
    source,
    reason,
  });
  return [
    { cell: cell('BOOKED', 'GROUP_AUTO', null), text: texts.auto },
    { cell: cell('BOOKED', 'SELF', null), text: texts.own },
    { cell: cell('CANCELLED', null, null), text: texts.cancelled },
    { cell: cell('MISSING', null, 'NO_ELIGIBLE_PASS'), text: texts.missing },
    { cell: cell('MISSING', null, 'CLASS_FULL'), text: texts.full },
    { cell: cell('NOT_BOOKED', null, null), text: texts.none },
  ];
})();

function Cell({ cell, describe }: { cell: AutoBookingCell; describe?: string }) {
  const { symbol, color, variant, label } = look(cell);
  return (
    <Tooltip label={label} disabled={!describe}>
      <ThemeIcon
        radius="xl"
        size="md"
        color={color}
        variant={variant}
        aria-label={describe ? `${describe}: ${label}` : undefined}
        aria-hidden={describe ? undefined : true}
      >
        <Text span size="sm" fw={700}>
          {symbol}
        </Text>
      </ThemeIcon>
    </Tooltip>
  );
}

/** Members against the group's classes within the horizon: who is booked, who is missing and why. */
export function UpcomingTab({ overview, timeZone }: Props) {
  const texts = pl.trainingGroups.upcoming;

  if (overview.isPending) {
    return <Text>{pl.trainingGroups.loading}</Text>;
  }
  if (overview.isError) {
    return (
      <Alert color="red" title={texts.loadError}>
        <Button variant="subtle" onClick={() => void overview.refetch()}>
          {pl.trainingGroups.retry}
        </Button>
      </Alert>
    );
  }

  const { classes, members, autoBookWeeks, bookUntil } = overview.data;
  const dates = classes.map((item) => weekdayDayMonth(localDate(item.startsAt, timeZone)));
  const warnings = members.flatMap((member) => {
    const missing = new Map<MissingReason, number>();
    for (const cell of member.cells) {
      if (cell.state === 'MISSING' && cell.reason && cell.reason !== 'PENDING') {
        missing.set(cell.reason, (missing.get(cell.reason) ?? 0) + 1);
      }
    }
    const count = [...missing.values()].reduce((sum, value) => sum + value, 0);
    return count > 0
      ? [texts.warning(`${member.firstName} ${member.lastName}`, count, missingReasons(missing))]
      : [];
  });

  return (
    <Stack>
      <Group justify="flex-end">
        <InfoHint label={pl.trainingGroups.howItWorks}>
          {texts.intro(dayMonth(localDate(bookUntil, timeZone)), autoBookWeeks)}
        </InfoHint>
      </Group>
      {classes.length === 0 ? (
        <Text c="dimmed">{texts.empty}</Text>
      ) : members.length === 0 ? (
        <Text c="dimmed">{texts.noMembers}</Text>
      ) : (
        <Paper withBorder radius="lg" style={{ overflow: 'hidden' }}>
          <Table.ScrollContainer minWidth={200 + classes.length * 90}>
            <Table>
              <Table.Thead>
                <Table.Tr>
                  <Table.Th>{texts.person}</Table.Th>
                  {classes.map((item, index) => (
                    <Table.Th key={item.eventId} ta="center">
                      <Text size="sm" fw={600}>
                        {dates[index]}
                      </Text>
                      <Text size="xs" c="dimmed" fw={400}>
                        {item.status === 'CANCELLED'
                          ? texts.cancelledClass
                          : item.capacity !== null
                            ? `${item.booked}/${item.capacity}`
                            : item.booked}
                      </Text>
                    </Table.Th>
                  ))}
                </Table.Tr>
              </Table.Thead>
              <Table.Tbody>
                {members.map((member) => {
                  const name = `${member.firstName} ${member.lastName}`;
                  return (
                    <Table.Tr key={member.membershipId}>
                      <Table.Td>
                        <Text fw={600} size="sm">
                          {name}
                        </Text>
                      </Table.Td>
                      {member.cells.map((cell, index) => (
                        <Table.Td key={cell.eventId} ta="center">
                          <Group justify="center">
                            <Cell cell={cell} describe={`${name}, ${dates[index]}`} />
                          </Group>
                        </Table.Td>
                      ))}
                    </Table.Tr>
                  );
                })}
              </Table.Tbody>
            </Table>
          </Table.ScrollContainer>
        </Paper>
      )}
      <Group gap="lg">
        {legend.map((item) => (
          <Group key={item.text} gap="xs" wrap="nowrap">
            <Cell cell={item.cell} />
            <Text size="sm">{item.text}</Text>
          </Group>
        ))}
      </Group>
      {warnings.length > 0 && <Alert color="yellow">{warnings.join(' ')}</Alert>}
    </Stack>
  );
}
