import { useState, type FormEvent } from 'react';
import {
  Alert,
  Button,
  Group,
  Modal,
  NumberInput,
  Paper,
  Radio,
  Select,
  Stack,
  Text,
  TextInput,
} from '@mantine/core';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useNavigate } from 'react-router';
import { paths } from '@/app/paths';
import { ApiError } from '@/shared/api/ApiError';
import { pl } from '@/shared/i18n/pl';
import { listServiceTypes, serviceTypeKeys } from '../services/serviceTypesApi';
import { groupErrorMessage } from './groupFormat';
import {
  createGroup,
  getGroupSettings,
  groupKeys,
  updateGroup,
  type TrainingGroup,
} from './groupsApi';

type Props = { onClose: () => void; group?: TrainingGroup };
type Errors = { name?: string; serviceTypeId?: string; weeks?: string };

/** Creates a group, or changes the name and horizon of `group`. */
export function GroupFormModal({ onClose, group }: Props) {
  const texts = pl.trainingGroups.form;
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const [name, setName] = useState(group?.name ?? '');
  const [serviceTypeId, setServiceTypeId] = useState<string | null>(group?.serviceTypeId ?? null);
  const [ownHorizon, setOwnHorizon] = useState(group ? group.autoBookWeeks !== null : false);
  const [weeks, setWeeks] = useState<number | string>(group?.autoBookWeeks ?? '');
  const [errors, setErrors] = useState<Errors>({});

  const settings = useQuery({ queryKey: groupKeys.settings, queryFn: getGroupSettings });
  const services = useQuery({
    queryKey: serviceTypeKeys.all,
    queryFn: listServiceTypes,
    enabled: !group,
  });
  const serviceOptions = (services.data ?? [])
    .filter((service) => service.isActive && service.category !== 'PERSONAL_TRAINING')
    .map((service) => ({ value: service.id, label: service.name }));

  const save = useMutation({
    mutationFn: () => {
      const input = { name: name.trim(), autoBookWeeks: ownHorizon ? Number(weeks) : null };
      return group
        ? updateGroup(group.id, input)
        : createGroup({ ...input, serviceTypeId: serviceTypeId ?? '' });
    },
    onSuccess: async (saved) => {
      await queryClient.invalidateQueries({ queryKey: groupKeys.all });
      onClose();
      if (!group) void navigate(paths.trainingGroup(saved.id));
    },
    onError: (error) => {
      if (error instanceof ApiError && error.code === 'TRAINING_GROUP_NAME_ALREADY_USED') {
        setErrors({ name: pl.trainingGroups.errors.TRAINING_GROUP_NAME_ALREADY_USED });
      }
    },
  });

  function submit(event: FormEvent) {
    event.preventDefault();
    if (save.isPending) return;
    const next: Errors = {};
    if (!name.trim()) next.name = texts.required;
    if (!group && !serviceTypeId) next.serviceTypeId = texts.required;
    if (
      ownHorizon &&
      (typeof weeks !== 'number' || !Number.isInteger(weeks) || weeks < 1 || weeks > 12)
    ) {
      next.weeks = texts.weeksRange;
    }
    setErrors(next);
    if (Object.keys(next).length === 0) save.mutate();
  }

  const nameTaken =
    save.error instanceof ApiError && save.error.code === 'TRAINING_GROUP_NAME_ALREADY_USED';

  return (
    <Modal opened onClose={onClose} title={group ? texts.editTitle : texts.createTitle} size="lg">
      <form onSubmit={submit} noValidate>
        <Stack>
          <TextInput
            label={texts.name}
            value={name}
            maxLength={120}
            onChange={(event) => {
              setName(event.currentTarget.value);
              setErrors((current) => ({ ...current, name: undefined }));
            }}
            error={errors.name}
            required
            data-autofocus
          />
          {!group && (
            <Select
              label={texts.service}
              placeholder={texts.servicePlaceholder}
              description={texts.serviceHint}
              inputWrapperOrder={['label', 'input', 'description', 'error']}
              data={serviceOptions}
              value={serviceTypeId}
              onChange={(value) => {
                setServiceTypeId(value);
                setErrors((current) => ({ ...current, serviceTypeId: undefined }));
              }}
              error={errors.serviceTypeId}
              searchable
              required
            />
          )}
          <Radio.Group
            label={texts.horizon}
            value={ownHorizon ? 'own' : 'studio'}
            onChange={(value) => {
              setOwnHorizon(value === 'own');
              setErrors((current) => ({ ...current, weeks: undefined }));
            }}
          >
            <Stack gap="xs" mt="xs">
              <Radio value="studio" label={texts.studioHorizon(settings.data ?? 4)} />
              <Group gap="sm" align="center">
                <Radio value="own" label={texts.ownHorizon} />
                <NumberInput
                  aria-label={texts.horizon}
                  w={90}
                  min={1}
                  max={12}
                  clampBehavior="none"
                  allowDecimal={false}
                  value={weeks}
                  onChange={(value) => {
                    setWeeks(value);
                    setOwnHorizon(true);
                    setErrors((current) => ({ ...current, weeks: undefined }));
                  }}
                  error={errors.weeks}
                />
                <Text size="sm">{texts.weeksUnit}</Text>
              </Group>
            </Stack>
          </Radio.Group>
          {!group && (
            <Paper withBorder p="sm" bg="var(--app-surface-muted)">
              <Text size="sm">{texts.createSummary}</Text>
            </Paper>
          )}
          {save.isError && !nameTaken && <Alert color="red">{groupErrorMessage(save.error)}</Alert>}
          <Group justify="flex-end">
            <Button variant="default" onClick={onClose}>
              {texts.cancel}
            </Button>
            <Button type="submit" loading={save.isPending}>
              {group ? texts.save : texts.create}
            </Button>
          </Group>
        </Stack>
      </form>
    </Modal>
  );
}
