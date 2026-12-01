import { useState, type FormEvent } from 'react';
import { Alert, Button, Group, Modal, NumberInput, Stack, Text } from '@mantine/core';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { pl } from '@/shared/i18n/pl';
import { groupErrorMessage } from './groupFormat';
import { changeGroupSettings, groupKeys } from './groupsApi';

/** Changes how many weeks ahead members of groups without their own setting are booked. */
export function DefaultHorizonModal({ weeks, onClose }: { weeks: number; onClose: () => void }) {
  const texts = pl.trainingGroups.defaults;
  const queryClient = useQueryClient();
  const [value, setValue] = useState<number | string>(weeks);
  const [error, setError] = useState<string>();

  const save = useMutation({
    mutationFn: () => changeGroupSettings(Number(value)),
    onSuccess: async () => {
      await queryClient.invalidateQueries({ queryKey: groupKeys.all });
      onClose();
    },
  });

  function submit(event: FormEvent) {
    event.preventDefault();
    if (save.isPending) return;
    if (typeof value !== 'number' || !Number.isInteger(value) || value < 1 || value > 12) {
      setError(pl.trainingGroups.form.weeksRange);
      return;
    }
    save.mutate();
  }

  return (
    <Modal opened onClose={onClose} title={texts.title}>
      <form onSubmit={submit} noValidate>
        <Stack>
          <Group gap="sm" align="flex-end">
            <NumberInput
              label={texts.label}
              w={200}
              min={1}
              max={12}
              clampBehavior="none"
              allowDecimal={false}
              value={value}
              onChange={(next) => {
                setValue(next);
                setError(undefined);
              }}
              error={error}
              data-autofocus
            />
            <Text size="sm" pb={8}>
              {texts.unit}
            </Text>
          </Group>
          <Text size="sm" c="dimmed">
            {texts.hint}
          </Text>
          {save.isError && <Alert color="red">{groupErrorMessage(save.error)}</Alert>}
          <Group justify="flex-end">
            <Button variant="default" onClick={onClose}>
              {texts.cancel}
            </Button>
            <Button type="submit" loading={save.isPending}>
              {texts.save}
            </Button>
          </Group>
        </Stack>
      </form>
    </Modal>
  );
}
