import { useState } from 'react';
import { Alert, Anchor, Badge, Button, Group, Stack, Tabs, Text, Title } from '@mantine/core';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link } from 'react-router';
import { paths } from '@/app/paths';
import { getStudio, scheduleKeys } from '@/features/schedule/scheduleApi';
import { DEFAULT_TIME_ZONE } from '@/features/schedule/studioTime';
import { pl } from '@/shared/i18n/pl';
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

  const status = useMutation({
    mutationFn: (isActive: boolean) => changeGroupStatus(groupId, isActive),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: groupKeys.all }),
  });

  const back = (
    <Anchor component={Link} to={paths.trainingGroups} size="sm">
      ← {texts.details.back}
    </Anchor>
  );

  if (group.isPending) {
    return <Text>{texts.loading}</Text>;
  }
  if (group.isError) {
    return (
      <Stack align="flex-start">
        {back}
        <Alert color="red" title={texts.details.notFound}>
          <Button variant="subtle" onClick={() => void group.refetch()}>
            {texts.retry}
          </Button>
        </Alert>
      </Stack>
    );
  }

  const data = group.data;
  const serviceName =
    services.data?.find((service) => service.id === data.serviceTypeId)?.name ?? '';
  const until = overview.data ? dayMonth(localDate(overview.data.bookUntil, timeZone)) : '…';

  return (
    <Stack gap="sm">
      {back}
      <Group justify="space-between" align="flex-start" wrap="wrap">
        <Stack gap={4}>
          <Group gap="sm">
            <Title order={3}>{data.name}</Title>
            <Badge variant="light" color={data.isActive ? 'green' : 'gray'}>
              {data.isActive ? texts.active : texts.inactive}
            </Badge>
          </Group>
          <Group gap="lg" c="dimmed">
            {serviceName && <Text size="sm">{serviceName}</Text>}
            {data.slots.length > 0 && <Text size="sm">{slotsLabel(data.slots)}</Text>}
            <Text size="sm">
              {texts.details.horizon(
                data.effectiveAutoBookWeeks,
                data.autoBookWeeks === null,
                until,
              )}
            </Text>
          </Group>
        </Stack>
        <Group gap="sm">
          <Button variant="default" onClick={() => setEditing(true)}>
            {texts.details.edit}
          </Button>
          <Button
            variant="default"
            loading={status.isPending}
            onClick={() => status.mutate(!data.isActive)}
          >
            {data.isActive ? texts.details.deactivate : texts.details.activate}
          </Button>
        </Group>
      </Group>
      {status.isError && <Alert color="red">{groupErrorMessage(status.error)}</Alert>}
      {!data.isActive && <Alert color="gray">{texts.details.inactiveNote}</Alert>}
      <Tabs value={section} onChange={setSection} variant="pills" mt="xs">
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
