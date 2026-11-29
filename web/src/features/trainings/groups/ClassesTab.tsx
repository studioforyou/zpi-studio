import { useState } from 'react';
import { Alert, Anchor, Badge, Button, Group, Paper, Stack, Text } from '@mantine/core';
import { useMutation, useQueryClient, type UseQueryResult } from '@tanstack/react-query';
import { formatDate } from '@/features/schedule/studioTime';
import { pl } from '@/shared/i18n/pl';
import { endTime, groupErrorMessage, shortTime } from './groupFormat';
import { groupKeys, unlinkSeries, type GroupSeries, type TrainingGroup } from './groupsApi';
import { LinkSeriesModal } from './LinkSeriesModal';

type Props = {
  group: TrainingGroup;
  serviceName: string;
  series: UseQueryResult<GroupSeries[]>;
  /** The end of the booking horizon, `dd.mm`. */
  until: string;
};

/** The recurring series whose occurrences are the group's classes. */
export function ClassesTab({ group, serviceName, series, until }: Props) {
  const texts = pl.trainingGroups.classes;
  const queryClient = useQueryClient();
  const [linking, setLinking] = useState(false);

  const unlink = useMutation({
    mutationFn: (seriesId: string) => unlinkSeries(group.id, seriesId),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: groupKeys.all }),
  });

  return (
    <Stack>
      <Group justify="space-between" align="center" wrap="wrap">
        <Text size="sm" c="dimmed" maw={820}>
          {texts.intro}
        </Text>
        <Button
          onClick={() => setLinking(true)}
          disabled={!group.isActive}
          style={{ whiteSpace: 'nowrap' }}
        >
          + {texts.link}
        </Button>
      </Group>
      {unlink.isError && <Alert color="red">{groupErrorMessage(unlink.error)}</Alert>}
      {series.isPending ? (
        <Text>{pl.trainingGroups.loading}</Text>
      ) : series.isError ? (
        <Alert color="red" title={texts.loadError}>
          <Button variant="subtle" onClick={() => void series.refetch()}>
            {pl.trainingGroups.retry}
          </Button>
        </Alert>
      ) : series.data.length === 0 ? (
        <Text c="dimmed">{texts.empty}</Text>
      ) : (
        series.data.map((item) => (
          <Paper key={item.seriesId} withBorder p="md" radius="md">
            <Group justify="space-between" wrap="wrap" gap="md">
              <Group gap="xl" wrap="nowrap" align="center">
                <Text fw={600} w={130}>
                  {pl.trainingGroups.weekdaysLong[item.weekday - 1]}
                </Text>
                <Stack gap={2}>
                  <Text size="sm">
                    <Text span fw={600}>
                      {shortTime(item.localStartTime)}–
                      {endTime(item.localStartTime, item.durationMinutes)}
                    </Text>
                    {` · ${item.title ?? serviceName}`}
                  </Text>
                  <Text size="sm" c="dimmed">
                    {[
                      item.roomName,
                      item.staffName,
                      item.capacity !== null ? texts.places(item.capacity) : null,
                    ]
                      .filter(Boolean)
                      .join(' · ')}
                  </Text>
                </Stack>
              </Group>
              <Group gap="lg">
                {item.status === 'ENDED' && (
                  <Badge variant="light" color="gray">
                    {texts.ended}
                  </Badge>
                )}
                <Text size="sm" c="dimmed">
                  {item.intervalWeeks === 1
                    ? texts.everyWeek
                    : texts.everyWeeks(item.intervalWeeks)}
                  , {item.endsOn ? texts.until(formatDate(item.endsOn)) : texts.noEnd}
                </Text>
                <Anchor
                  component="button"
                  type="button"
                  c="red"
                  size="sm"
                  disabled={unlink.isPending}
                  onClick={() => unlink.mutate(item.seriesId)}
                >
                  {texts.unlink}
                </Anchor>
              </Group>
            </Group>
          </Paper>
        ))
      )}
      {linking && (
        <LinkSeriesModal
          group={group}
          serviceName={serviceName}
          until={until}
          onClose={() => setLinking(false)}
        />
      )}
    </Stack>
  );
}
