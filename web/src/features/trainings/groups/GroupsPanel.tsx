import { useState } from 'react';
import {
  Alert,
  Anchor,
  Badge,
  Button,
  Group,
  SegmentedControl,
  Stack,
  Table,
  Text,
} from '@mantine/core';
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { paths } from '@/app/paths';
import { pl } from '@/shared/i18n/pl';
import { listServiceTypes, serviceTypeKeys } from '../services/serviceTypesApi';
import { DefaultHorizonModal } from './DefaultHorizonModal';
import { GroupFormModal } from './GroupFormModal';
import { slotsLabel } from './groupFormat';
import {
  getGroupSettings,
  groupKeys,
  listAutoBookingSummaries,
  listGroups,
  type AutoBookingSummary,
  type TrainingGroup,
} from './groupsApi';

type Filter = 'active' | 'inactive' | 'all';
const filterValue: Record<Filter, boolean | null> = { active: true, inactive: false, all: null };

/** The studio's fixed groups, with a warning where members are not booked on upcoming classes. */
export function GroupsPanel() {
  const texts = pl.trainingGroups;
  const [filter, setFilter] = useState<Filter>('active');
  const [creating, setCreating] = useState(false);
  const [changingDefault, setChangingDefault] = useState(false);

  const groups = useQuery({
    queryKey: groupKeys.list(filterValue[filter]),
    queryFn: () => listGroups(filterValue[filter]),
  });
  const summaries = useQuery({ queryKey: groupKeys.summaries, queryFn: listAutoBookingSummaries });
  const settings = useQuery({ queryKey: groupKeys.settings, queryFn: getGroupSettings });
  const services = useQuery({ queryKey: serviceTypeKeys.all, queryFn: listServiceTypes });

  const serviceName = (id: string) =>
    services.data?.find((service) => service.id === id)?.name ?? '';
  const summaryOf = (id: string) =>
    summaries.data?.find((summary) => summary.trainingGroupId === id);

  return (
    <Stack>
      <Group justify="space-between" wrap="wrap">
        <Group gap="md" wrap="wrap">
          <SegmentedControl
            aria-label={texts.filterLabel}
            value={filter}
            onChange={(value) => setFilter(value as Filter)}
            data={[
              { value: 'active', label: texts.filters.active },
              { value: 'inactive', label: texts.filters.inactive },
              { value: 'all', label: texts.filters.all },
            ]}
          />
          {settings.data !== undefined && (
            <Text size="sm" c="dimmed">
              {texts.defaultHorizon(settings.data)} ·{' '}
              <Anchor
                component="button"
                type="button"
                size="sm"
                onClick={() => setChangingDefault(true)}
              >
                {texts.changeDefault}
              </Anchor>
            </Text>
          )}
        </Group>
        <Button onClick={() => setCreating(true)} style={{ whiteSpace: 'nowrap' }}>
          + {texts.add}
        </Button>
      </Group>
      {groups.isPending ? (
        <Text>{texts.loading}</Text>
      ) : groups.isError ? (
        <Alert color="red" title={texts.loadError}>
          <Button variant="subtle" onClick={() => void groups.refetch()}>
            {texts.retry}
          </Button>
        </Alert>
      ) : groups.data.length === 0 ? (
        <Text c="dimmed">{filter === 'active' ? texts.empty : texts.emptyFiltered}</Text>
      ) : (
        <Table.ScrollContainer minWidth={900}>
          <Table highlightOnHover>
            <Table.Thead>
              <Table.Tr>
                <Table.Th>{texts.columns.name}</Table.Th>
                <Table.Th>{texts.columns.service}</Table.Th>
                <Table.Th>{texts.columns.slots}</Table.Th>
                <Table.Th>{texts.columns.members}</Table.Th>
                <Table.Th>{texts.columns.horizon}</Table.Th>
                <Table.Th>{texts.columns.bookings}</Table.Th>
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {groups.data.map((group) => (
                <Table.Tr key={group.id}>
                  <Table.Td>
                    <Group gap="xs" wrap="nowrap">
                      <Anchor
                        component={Link}
                        to={paths.trainingGroup(group.id)}
                        fw={600}
                        c="inherit"
                      >
                        {group.name}
                      </Anchor>
                      {!group.isActive && (
                        <Badge variant="light" color="gray" size="sm">
                          {texts.inactive}
                        </Badge>
                      )}
                    </Group>
                  </Table.Td>
                  <Table.Td>{serviceName(group.serviceTypeId)}</Table.Td>
                  <Table.Td>
                    {group.slots.length > 0 ? (
                      slotsLabel(group.slots)
                    ) : (
                      <Text span c="orange.7">
                        {texts.noSlots}
                      </Text>
                    )}
                  </Table.Td>
                  <Table.Td>{group.memberCount}</Table.Td>
                  <Table.Td>
                    {texts.weeks(group.effectiveAutoBookWeeks)}{' '}
                    {group.autoBookWeeks === null && (
                      <Text span size="sm" c="dimmed">
                        {texts.byDefault}
                      </Text>
                    )}
                  </Table.Td>
                  <Table.Td>
                    <BookingsBadge group={group} summary={summaryOf(group.id)} />
                  </Table.Td>
                </Table.Tr>
              ))}
            </Table.Tbody>
          </Table>
        </Table.ScrollContainer>
      )}
      {creating && <GroupFormModal onClose={() => setCreating(false)} />}
      {changingDefault && settings.data !== undefined && (
        <DefaultHorizonModal weeks={settings.data} onClose={() => setChangingDefault(false)} />
      )}
    </Stack>
  );
}

function BookingsBadge({ group, summary }: { group: TrainingGroup; summary?: AutoBookingSummary }) {
  const texts = pl.trainingGroups;
  if (!group.isActive) return null;
  if (group.slots.length === 0) {
    return (
      <Badge variant="light" color="gray">
        {texts.noClasses}
      </Badge>
    );
  }
  if (!summary) return null;
  return summary.membersMissing > 0 ? (
    <Badge variant="light" color="orange">
      {texts.membersMissing(summary.membersMissing)}
    </Badge>
  ) : (
    <Badge variant="light" color="green">
      {texts.allBooked}
    </Badge>
  );
}
