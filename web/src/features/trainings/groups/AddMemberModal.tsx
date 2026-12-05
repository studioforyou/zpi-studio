import { useState, type FormEvent } from 'react';
import {
  Alert,
  Button,
  Checkbox,
  Group,
  Modal,
  Paper,
  Select,
  Stack,
  Text,
  TextInput,
} from '@mantine/core';
import { useDebouncedValue } from '@mantine/hooks';
import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  reservationKeys,
  searchParticipants,
  type Participant,
} from '@/features/schedule/reservationsApi';
import { todayIn } from '@/features/schedule/studioTime';
import { pl } from '@/shared/i18n/pl';
import { groupErrorMessage } from './groupFormat';
import { addMember, groupKeys, type TrainingGroup } from './groupsApi';

type Props = { group: TrainingGroup; timeZone: string; onClose: () => void };

function participantLabel(participant: Participant): string {
  return participant.kind === 'CHILD'
    ? `${participant.displayName} (${pl.trainingGroups.members.child})`
    : participant.displayName;
}

/** Adds a participant to the group; with automatic booking on, they are booked on its upcoming classes. */
export function AddMemberModal({ group, timeZone, onClose }: Props) {
  const texts = pl.trainingGroups.addMember;
  const queryClient = useQueryClient();
  const [search, setSearch] = useState('');
  const [debouncedSearch] = useDebouncedValue(search, 300);
  const [participant, setParticipant] = useState<Participant | null>(null);
  const [joinedOn, setJoinedOn] = useState(() => todayIn(timeZone));
  const [autoBook, setAutoBook] = useState(true);
  const [submitted, setSubmitted] = useState(false);

  const participants = useQuery({
    queryKey: reservationKeys.participants(debouncedSearch),
    queryFn: () => searchParticipants(debouncedSearch),
    placeholderData: keepPreviousData,
  });
  // The chosen participant stays an option even when the current search no longer matches them.
  const found = participants.data ?? [];
  const options =
    participant && !found.some((item) => item.id === participant.id)
      ? [participant, ...found]
      : found;

  const add = useMutation({
    mutationFn: () =>
      addMember(group.id, { customerId: participant!.id, joinedOn: joinedOn || null, autoBook }),
    onSuccess: async () => {
      await queryClient.invalidateQueries({ queryKey: groupKeys.all });
      onClose();
    },
  });

  function submit(event: FormEvent) {
    event.preventDefault();
    setSubmitted(true);
    if (participant === null || add.isPending) return;
    add.mutate();
  }

  return (
    <Modal opened onClose={onClose} title={texts.title} size="lg">
      <form onSubmit={submit} noValidate>
        <Stack>
          <Select
            label={texts.person}
            placeholder={texts.personPlaceholder}
            required
            searchable
            clearable
            searchValue={search}
            onSearchChange={setSearch}
            // The server filters by name, phone and e-mail; the options are not filtered again here.
            filter={({ options: all }) => all}
            data={options.map((item) => ({ value: item.id, label: participantLabel(item) }))}
            renderOption={({ option }) => {
              const item = options.find((candidate) => candidate.id === option.value);
              return (
                <Stack gap={0}>
                  <Text size="sm">{option.label}</Text>
                  {item?.email && (
                    <Text size="xs" c="dimmed">
                      {item.email}
                    </Text>
                  )}
                </Stack>
              );
            }}
            value={participant?.id ?? null}
            onChange={(id) => setParticipant(options.find((item) => item.id === id) ?? null)}
            nothingFoundMessage={participants.isError ? texts.searchError : texts.noPeople}
            error={submitted && participant === null ? texts.required : undefined}
            data-autofocus
          />
          <TextInput
            type="date"
            label={texts.since}
            value={joinedOn}
            onChange={(event) => setJoinedOn(event.currentTarget.value)}
            w={200}
          />
          <Checkbox
            label={texts.autoBook}
            description={texts.autoBookHint}
            checked={autoBook}
            onChange={(event) => setAutoBook(event.currentTarget.checked)}
          />
          {autoBook && (
            <Paper withBorder p="sm" bg="var(--app-surface-muted)">
              <Text size="sm">{texts.summary(group.effectiveAutoBookWeeks)}</Text>
            </Paper>
          )}
          {add.isError && <Alert color="red">{groupErrorMessage(add.error)}</Alert>}
          <Group justify="flex-end">
            <Button variant="default" onClick={onClose}>
              {texts.cancel}
            </Button>
            <Button type="submit" loading={add.isPending}>
              {texts.submit}
            </Button>
          </Group>
        </Stack>
      </form>
    </Modal>
  );
}
