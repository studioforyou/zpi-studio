import { useState } from 'react';
import { Alert, Button, Group, Modal, Paper, Select, Stack, Text } from '@mantine/core';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { pl } from '@/shared/i18n/pl';
import { endTime, groupErrorMessage, shortTime } from './groupFormat';
import {
  groupKeys,
  linkSeries,
  listSeriesCandidates,
  type GroupSeries,
  type TrainingGroup,
} from './groupsApi';

type Props = { group: TrainingGroup; serviceName: string; until: string; onClose: () => void };

function seriesLabel(series: GroupSeries, groupId: string): string {
  const texts = pl.trainingGroups;
  const parts = [
    `${texts.weekdaysLong[series.weekday - 1]} ${shortTime(series.localStartTime)}–${endTime(series.localStartTime, series.durationMinutes)}`,
    series.title,
    series.roomName,
    series.staffName,
  ].filter(Boolean);
  const label = parts.join(' · ');
  return series.trainingGroupName && series.trainingGroupId !== groupId
    ? `${label} (${texts.classes.inOtherGroup(series.trainingGroupName)})`
    : label;
}

/** Links a running series of the group's kind of classes; its upcoming occurrences become the group's classes. */
export function LinkSeriesModal({ group, serviceName, until, onClose }: Props) {
  const texts = pl.trainingGroups.classes;
  const queryClient = useQueryClient();
  const [seriesId, setSeriesId] = useState<string | null>(null);

  const candidates = useQuery({
    queryKey: groupKeys.candidates(group.id),
    queryFn: () => listSeriesCandidates(group.id),
  });
  // Series already in this group are not offered; those of another group are shown but cannot be picked.
  const options = (candidates.data ?? [])
    .filter((series) => series.trainingGroupId !== group.id)
    .map((series) => ({
      value: series.seriesId,
      label: seriesLabel(series, group.id),
      disabled: series.trainingGroupId !== null,
    }));

  const link = useMutation({
    mutationFn: () => linkSeries(group.id, seriesId!),
    onSuccess: async () => {
      await queryClient.invalidateQueries({ queryKey: groupKeys.all });
      onClose();
    },
  });

  return (
    <Modal opened onClose={onClose} title={texts.linkTitle} size="lg">
      <Stack>
        {candidates.isSuccess && options.length === 0 ? (
          <Text c="dimmed">{texts.noCandidates}</Text>
        ) : (
          <Select
            label={texts.linkLabel(serviceName)}
            placeholder={texts.linkPlaceholder}
            data={options}
            value={seriesId}
            onChange={setSeriesId}
            disabled={candidates.isPending}
            error={candidates.isError ? pl.trainingGroups.classes.loadError : undefined}
            data-autofocus
          />
        )}
        <Paper withBorder p="sm" bg="var(--app-surface-muted)">
          <Text size="sm">{texts.linkSummary(until)}</Text>
        </Paper>
        {link.isError && <Alert color="red">{groupErrorMessage(link.error)}</Alert>}
        <Group justify="flex-end">
          <Button variant="default" onClick={onClose}>
            {texts.cancel}
          </Button>
          <Button
            disabled={seriesId === null}
            loading={link.isPending}
            onClick={() => link.mutate()}
          >
            {texts.submit}
          </Button>
        </Group>
      </Stack>
    </Modal>
  );
}
