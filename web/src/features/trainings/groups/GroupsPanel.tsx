import { useState } from 'react';
import {
  Alert,
  Badge,
  Button,
  Group,
  Paper,
  SegmentedControl,
  Stack,
  Table,
  Text,
  UnstyledButton,
} from '@mantine/core';
import { IconPlus } from '@tabler/icons-react';
import { useQuery } from '@tanstack/react-query';
import { useNavigate } from 'react-router';
import { paths } from '@/app/paths';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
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
  const navigate = useNavigate();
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
  const open = (group: TrainingGroup) => void navigate(paths.trainingGroup(group.id));

  return (
    <Stack>
      <PageHeader
        title={pl.nav.trainingGroups}
        actions={
          <Button leftSection={<IconPlus size={17} />} onClick={() => setCreating(true)}>
            {texts.add}
          </Button>
        }
      />
      <Group justify="space-between" align="center" gap="md" wrap="wrap">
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
          <Group gap="xs">
            <Text size="sm" c="dimmed">
              {texts.defaultHorizon(settings.data)}
            </Text>
            <Button variant="default" size="compact-sm" onClick={() => setChangingDefault(true)}>
              {texts.changeDefault}
            </Button>
          </Group>
        )}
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
        <Paper withBorder radius="lg" style={{ overflow: 'hidden' }}>
          <Table.ScrollContainer minWidth={900}>
            <Table highlightOnHover>
              <Table.Thead>
                <Table.Tr>
                  <Table.Th>{texts.columns.name}</Table.Th>
                  <Table.Th>{texts.columns.service}</Table.Th>
                  <Table.Th>{texts.columns.slots}</Table.Th>
                  <Table.Th ta="right" w={110}>
                    {texts.columns.members}
                  </Table.Th>
                  <Table.Th w={150}>{texts.columns.horizon}</Table.Th>
                  <Table.Th w={190}>{texts.columns.bookings}</Table.Th>
                </Table.Tr>
              </Table.Thead>
              <Table.Tbody>
                {groups.data.map((group) => (
                  <Table.Tr
                    key={group.id}
                    onClick={() => open(group)}
                    style={{ cursor: 'pointer' }}
                  >
                    <Table.Td>
                      <Group gap="xs" wrap="nowrap">
                        {/* The row is clickable with a mouse; the button makes it reachable from the keyboard. */}
                        <UnstyledButton
                          onClick={(event) => {
                            event.stopPropagation();
                            open(group);
                          }}
                        >
                          <Text fw={600} size="sm">
                            {group.name}
                          </Text>
                        </UnstyledButton>
                        {!group.isActive && (
                          <Badge color="gray" size="sm">
                            {texts.inactive}
                          </Badge>
                        )}
                      </Group>
                    </Table.Td>
                    <Table.Td>
                      <Text size="sm">{serviceName(group.serviceTypeId)}</Text>
                    </Table.Td>
                    <Table.Td>
                      {group.slots.length > 0 ? (
                        <Text size="sm">{slotsLabel(group.slots)}</Text>
                      ) : (
                        <Text size="sm" c="orange.7">
                          {texts.noSlots}
                        </Text>
                      )}
                    </Table.Td>
                    <Table.Td ta="right">{group.memberCount}</Table.Td>
                    <Table.Td>
                      <Text size="sm">
                        {texts.weeks(group.effectiveAutoBookWeeks)}{' '}
                        {group.autoBookWeeks === null && (
                          <Text span size="sm" c="dimmed">
                            {texts.byDefault}
                          </Text>
                        )}
                      </Text>
                    </Table.Td>
                    <Table.Td>
                      <BookingsBadge group={group} summary={summaryOf(group.id)} />
                    </Table.Td>
                  </Table.Tr>
                ))}
              </Table.Tbody>
            </Table>
          </Table.ScrollContainer>
        </Paper>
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
    return <Badge color="gray">{texts.noClasses}</Badge>;
  }
  if (!summary) return null;
  return summary.membersMissing > 0 ? (
    <Badge color="orange">{texts.membersMissing(summary.membersMissing)}</Badge>
  ) : (
    <Badge color="green">{texts.allBooked}</Badge>
  );
}
