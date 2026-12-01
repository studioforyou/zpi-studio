import { Alert, Button, Group, Modal, Stack, Text } from '@mantine/core';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { pl } from '@/shared/i18n/pl';
import { groupErrorMessage } from './groupFormat';
import { groupKeys, removeMember, type GroupMember } from './groupsApi';

type Props = {
  groupId: string;
  member: GroupMember;
  /** The member's automatic places within the horizon, which removing cancels. */
  autoPlaces: number;
  onClose: () => void;
};

/** Confirms ending a membership today; the member's automatic places are cancelled with entries returned. */
export function RemoveMemberModal({ groupId, member, autoPlaces, onClose }: Props) {
  const texts = pl.trainingGroups.removeMember;
  const queryClient = useQueryClient();
  const remove = useMutation({
    mutationFn: () => removeMember(groupId, member.membershipId),
    onSuccess: async () => {
      await queryClient.invalidateQueries({ queryKey: groupKeys.all });
      onClose();
    },
  });

  return (
    <Modal opened onClose={onClose} title={texts.title(`${member.firstName} ${member.lastName}`)}>
      <Stack>
        <Text size="sm">{texts.body(autoPlaces)}</Text>
        <Text size="sm" c="dimmed">
          {texts.history}
        </Text>
        {remove.isError && <Alert color="red">{groupErrorMessage(remove.error)}</Alert>}
        <Group justify="flex-end">
          <Button variant="default" onClick={onClose}>
            {texts.cancel}
          </Button>
          <Button color="red" loading={remove.isPending} onClick={() => remove.mutate()}>
            {texts.submit}
          </Button>
        </Group>
      </Stack>
    </Modal>
  );
}
