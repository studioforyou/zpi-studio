import { useState } from 'react';
import {
  Alert,
  Badge,
  Button,
  Checkbox,
  Group,
  Paper,
  Stack,
  Switch,
  Table,
  Text,
} from '@mantine/core';
import { IconPlus } from '@tabler/icons-react';
import { useMutation, useQuery, useQueryClient, type UseQueryResult } from '@tanstack/react-query';
import { addDays, formatDate, todayIn } from '@/features/schedule/studioTime';
import { pl } from '@/shared/i18n/pl';
import { InfoHint } from '@/shared/ui/InfoHint';
import { AddMemberModal } from './AddMemberModal';
import { groupErrorMessage, missingReasons } from './groupFormat';
import {
  changeMember,
  groupKeys,
  listMembers,
  type AutoBookingMember,
  type GroupAutoBooking,
  type GroupMember,
  type MissingReason,
  type TrainingGroup,
} from './groupsApi';
import { RemoveMemberModal } from './RemoveMemberModal';

type Props = {
  group: TrainingGroup;
  overview: UseQueryResult<GroupAutoBooking>;
  timeZone: string;
};

/** The group's members: when they joined, whether they are booked automatically, how their upcoming classes look. */
export function MembersTab({ group, overview, timeZone }: Props) {
  const texts = pl.trainingGroups.members;
  const queryClient = useQueryClient();
  const [includeFormer, setIncludeFormer] = useState(false);
  const [adding, setAdding] = useState(false);
  const [removing, setRemoving] = useState<GroupMember | null>(null);
  const today = todayIn(timeZone);

  const members = useQuery({
    queryKey: groupKeys.members(group.id, includeFormer),
    queryFn: () => listMembers(group.id, includeFormer),
  });

  const autoBook = useMutation({
    mutationFn: ({ member, value }: { member: GroupMember; value: boolean }) =>
      changeMember(group.id, member.membershipId, value),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: groupKeys.all }),
  });

  const rowOf = (member: GroupMember) =>
    overview.data?.members.find((row) => row.membershipId === member.membershipId);

  return (
    <Stack>
      <Group justify="space-between" align="center" wrap="wrap">
        <Checkbox
          label={texts.showFormer}
          checked={includeFormer}
          onChange={(event) => setIncludeFormer(event.currentTarget.checked)}
        />
        <Group gap="sm" wrap="nowrap">
          <InfoHint label={pl.trainingGroups.howItWorks}>{texts.intro}</InfoHint>
          <Button
            leftSection={<IconPlus size={17} />}
            onClick={() => setAdding(true)}
            disabled={!group.isActive}
          >
            {texts.add}
          </Button>
        </Group>
      </Group>
      {autoBook.isError && <Alert color="red">{groupErrorMessage(autoBook.error)}</Alert>}
      {members.isPending ? (
        <Text>{pl.trainingGroups.loading}</Text>
      ) : members.isError ? (
        <Alert color="red" title={texts.loadError}>
          <Button variant="subtle" onClick={() => void members.refetch()}>
            {pl.trainingGroups.retry}
          </Button>
        </Alert>
      ) : members.data.length === 0 ? (
        <Text c="dimmed">{texts.empty}</Text>
      ) : (
        <Paper withBorder radius="lg" style={{ overflow: 'hidden' }}>
          <Table.ScrollContainer minWidth={820}>
            <Table>
              <Table.Thead>
                <Table.Tr>
                  <Table.Th>{texts.columns.person}</Table.Th>
                  <Table.Th>{texts.columns.since}</Table.Th>
                  <Table.Th>{texts.columns.autoBook}</Table.Th>
                  <Table.Th>{texts.columns.upcoming(group.effectiveAutoBookWeeks)}</Table.Th>
                  <Table.Th />
                </Table.Tr>
              </Table.Thead>
              <Table.Tbody>
                {members.data.map((member) => {
                  const name = `${member.firstName} ${member.lastName}`;
                  const former = member.leftOn !== null && member.leftOn <= today;
                  return (
                    <Table.Tr key={member.membershipId} c={former ? 'dimmed' : undefined}>
                      <Table.Td>
                        <Group gap="xs">
                          <Text fw={600} size="sm">
                            {name}
                          </Text>
                          {member.kind === 'CHILD' && (
                            <Badge color="gray" size="sm">
                              {texts.child}
                            </Badge>
                          )}
                          {!member.customerActive && (
                            <Badge color="red" size="sm">
                              {texts.inactiveProfile}
                            </Badge>
                          )}
                          {former && member.leftOn && (
                            <Text size="xs" c="dimmed">
                              {texts.formerUntil(
                                formatDate(lastDay(member.joinedOn, member.leftOn)),
                              )}
                            </Text>
                          )}
                          {!former && member.joinedOn > today && (
                            <Text size="xs" c="dimmed">
                              {texts.futureFrom(formatDate(member.joinedOn))}
                            </Text>
                          )}
                        </Group>
                      </Table.Td>
                      <Table.Td>{formatDate(member.joinedOn)}</Table.Td>
                      <Table.Td>
                        <Switch
                          aria-label={texts.autoBookLabel(name)}
                          checked={member.autoBook}
                          disabled={former || autoBook.isPending}
                          onChange={(event) =>
                            autoBook.mutate({ member, value: event.currentTarget.checked })
                          }
                        />
                      </Table.Td>
                      <Table.Td>
                        {!former && <UpcomingSummary row={rowOf(member)} member={member} />}
                      </Table.Td>
                      <Table.Td ta="right">
                        {!former && (
                          <Button
                            size="xs"
                            variant="subtle"
                            color="red"
                            onClick={() => setRemoving(member)}
                          >
                            {texts.remove}
                          </Button>
                        )}
                      </Table.Td>
                    </Table.Tr>
                  );
                })}
              </Table.Tbody>
            </Table>
          </Table.ScrollContainer>
        </Paper>
      )}
      {adding && (
        <AddMemberModal group={group} timeZone={timeZone} onClose={() => setAdding(false)} />
      )}
      {removing && (
        <RemoveMemberModal
          groupId={group.id}
          member={removing}
          autoPlaces={
            rowOf(removing)?.cells.filter(
              (cell) => cell.state === 'BOOKED' && cell.source === 'GROUP_AUTO',
            ).length ?? 0
          }
          onClose={() => setRemoving(null)}
        />
      )}
    </Stack>
  );
}

/** The last day of a membership that ended: the day before `leftOn`, or the day it would have started. */
function lastDay(joinedOn: string, leftOn: string): string {
  const before = addDays(leftOn, -1);
  return before < joinedOn ? joinedOn : before;
}

function UpcomingSummary({ row, member }: { row?: AutoBookingMember; member: GroupMember }) {
  const texts = pl.trainingGroups.members;
  if (!row) return null;
  const cells = row.cells.filter(
    (cell) => cell.state !== 'NOT_MEMBER' && cell.state !== 'CLASS_CANCELLED',
  );
  const booked = cells.filter((cell) => cell.state === 'BOOKED').length;
  if (!member.autoBook) {
    return (
      <Text size="sm" c="dimmed">
        {texts.selfBooks(booked)}
      </Text>
    );
  }
  if (cells.length === 0) {
    return (
      <Text size="sm" c="dimmed">
        {texts.noClasses}
      </Text>
    );
  }
  const cancelled = cells.filter((cell) => cell.state === 'CANCELLED').length;
  const missing = new Map<MissingReason, number>();
  for (const cell of cells) {
    if (cell.state === 'MISSING' && cell.reason) {
      missing.set(cell.reason, (missing.get(cell.reason) ?? 0) + 1);
    }
  }
  const label = texts.booked(booked, cells.length);
  if (missing.size > 0) {
    const onlyPending = missing.size === 1 && missing.has('PENDING');
    return (
      <Badge color={onlyPending ? 'gray' : 'orange'}>
        {`${label} · ${missingReasons(missing)}`}
      </Badge>
    );
  }
  return (
    <Group gap="xs">
      <Badge color="green">{label}</Badge>
      {cancelled > 0 && (
        <Text size="sm" c="dimmed">
          {texts.cancelledCount(cancelled)}
        </Text>
      )}
    </Group>
  );
}
