import { useState } from 'react';
import { Alert, Badge, Button, Paper, SimpleGrid, Stack, Tabs, Text } from '@mantine/core';
import { IconPencil, IconPlayerPlay, IconPlayerStop } from '@tabler/icons-react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { getStudio, scheduleKeys } from '@/features/schedule/scheduleApi';
import { DEFAULT_TIME_ZONE } from '@/features/schedule/studioTime';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import { usePageCrumb } from '@/shared/ui/pageCrumb';
import { listServiceTypes, serviceTypeKeys } from '../services/serviceTypesApi';
import { ClassesTab } from './ClassesTab';
import { GroupFormModal } from './GroupFormModal';
import { dayMonth, groupErrorMessage, localDate, slotsLabel } from './groupFormat';
import { changeGroupStatus, getAutoBooking, getGroup, groupKeys, listSeries } from './groupsApi';
import { MembersTab } from './MembersTab';
import { UpcomingTab } from './UpcomingTab';

/** One group: its members, its classes and who is booked on the upcoming ones. */
export function GroupDetails({ groupId }: { groupId: string }) {
  const texts = pl.trainingGroups;
  const queryClient = useQueryClient();
  const [section, setSection] = useState<string | null>('members');
  const [editing, setEditing] = useState(false);

  const group = useQuery({ queryKey: groupKeys.detail(groupId), queryFn: () => getGroup(groupId) });
  const series = useQuery({
    queryKey: groupKeys.series(groupId),
    queryFn: () => listSeries(groupId),
  });
  const overview = useQuery({
    queryKey: groupKeys.autoBooking(groupId),
    queryFn: () => getAutoBooking(groupId),
  });
  const services = useQuery({ queryKey: serviceTypeKeys.all, queryFn: listServiceTypes });
  const studio = useQuery({ queryKey: scheduleKeys.studio, queryFn: getStudio });
  const timeZone = studio.data?.timeZone ?? DEFAULT_TIME_ZONE;
  usePageCrumb(group.data?.name);

  const status = useMutation({
    mutationFn: (isActive: boolean) => changeGroupStatus(groupId, isActive),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: groupKeys.all }),
  });

  if (group.isPending) {
    return <Text>{texts.loading}</Text>;
  }
  if (group.isError) {
    return (
      <Alert color="red" title={texts.details.notFound}>
        <Button variant="subtle" onClick={() => void group.refetch()}>
          {texts.retry}
        </Button>
      </Alert>
    );
  }

  const data = group.data;
  const serviceName =
    services.data?.find((service) => service.id === data.serviceTypeId)?.name ?? '';
  const until = overview.data ? dayMonth(localDate(overview.data.bookUntil, timeZone)) : '…';
  const facts: [string, string][] = [
    [texts.columns.service, serviceName || '—'],
    [texts.columns.slots, data.slots.length > 0 ? slotsLabel(data.slots) : texts.noSlots],
    [
      texts.columns.horizon,
      texts.details.horizon(data.effectiveAutoBookWeeks, data.autoBookWeeks === null, until),
    ],
  ];

  return (
    <Stack gap="md">
      <PageHeader
        title={data.name}
        aside={
          <Badge color={data.isActive ? 'green' : 'gray'}>
            {data.isActive ? texts.active : texts.inactive}
          </Badge>
        }
        actions={
          <>
            <Button
              variant="default"
              leftSection={<IconPencil size={16} />}
              onClick={() => setEditing(true)}
            >
              {texts.details.edit}
            </Button>
            <Button
              variant="default"
              leftSection={
                data.isActive ? <IconPlayerStop size={16} /> : <IconPlayerPlay size={16} />
              }
              loading={status.isPending}
              onClick={() => status.mutate(!data.isActive)}
            >
              {data.isActive ? texts.details.deactivate : texts.details.activate}
            </Button>
          </>
        }
      />
      {status.isError && <Alert color="red">{groupErrorMessage(status.error)}</Alert>}
      {!data.isActive && <Alert color="gray">{texts.details.inactiveNote}</Alert>}
      <Paper withBorder radius="lg" p="md">
        <SimpleGrid cols={{ base: 1, sm: 3 }} spacing="lg">
          {facts.map(([label, value]) => (
            <Stack key={label} gap={2}>
              <Text size="xs" c="dimmed">
                {label}
              </Text>
              <Text size="sm" fw={500}>
                {value}
              </Text>
            </Stack>
          ))}
        </SimpleGrid>
      </Paper>
      <Tabs value={section} onChange={setSection} keepMounted={false}>
        <Tabs.List aria-label={texts.details.sectionsLabel}>
          <Tabs.Tab value="members">{texts.details.tabs.members(data.memberCount)}</Tabs.Tab>
          <Tabs.Tab value="classes">
            {texts.details.tabs.classes(series.data?.length ?? data.slots.length)}
          </Tabs.Tab>
          <Tabs.Tab value="upcoming">{texts.details.tabs.upcoming}</Tabs.Tab>
        </Tabs.List>
        <Tabs.Panel value="members" pt="md">
          <MembersTab group={data} overview={overview} timeZone={timeZone} />
        </Tabs.Panel>
        <Tabs.Panel value="classes" pt="md">
          <ClassesTab group={data} serviceName={serviceName} series={series} until={until} />
        </Tabs.Panel>
        <Tabs.Panel value="upcoming" pt="md">
          <UpcomingTab overview={overview} timeZone={timeZone} />
        </Tabs.Panel>
      </Tabs>
      {editing && <GroupFormModal group={data} onClose={() => setEditing(false)} />}
    </Stack>
  );
}
