import { useState } from 'react';
import { Alert, Badge, Button, Paper, Stack, Switch, Table, Text } from '@mantine/core';
import { IconPlus } from '@tabler/icons-react';
import { useQuery } from '@tanstack/react-query';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import { listResources, resourceKeys, type Resource } from './resourcesApi';
import { RoomFormModal } from './RoomFormModal';

type OpenDialog = { type: 'create' } | { type: 'edit'; room: Resource };

export function RoomsPage() {
  const texts = pl.rooms;
  const [showInactive, setShowInactive] = useState(false);
  const [dialog, setDialog] = useState<OpenDialog | null>(null);
  const rooms = useQuery({ queryKey: resourceKeys.list(), queryFn: listResources });

  const allRooms = rooms.data ?? [];
  const visibleRooms = showInactive ? allRooms : allRooms.filter((room) => room.isActive);
  const roomNames = new Map(allRooms.map((room) => [room.id, room.name]));

  return (
    <Stack>
      <PageHeader
        title={pl.nav.rooms}
        actions={
          <Button
            leftSection={<IconPlus size={17} />}
            onClick={() => setDialog({ type: 'create' })}
          >
            {texts.add}
          </Button>
        }
      />
      <Switch
        label={texts.showInactive}
        checked={showInactive}
        onChange={(event) => setShowInactive(event.currentTarget.checked)}
      />
      {rooms.isPending ? (
        <Text>{texts.loading}</Text>
      ) : rooms.isError ? (
        <Alert color="red">{texts.loadError}</Alert>
      ) : visibleRooms.length === 0 ? (
        <Text c="dimmed">{texts.empty}</Text>
      ) : (
        <Paper withBorder radius="lg" style={{ overflow: 'hidden' }}>
          <Table striped highlightOnHover>
            <Table.Thead>
              <Table.Tr>
                <Table.Th>{texts.columns.name}</Table.Th>
                <Table.Th>{texts.columns.kind}</Table.Th>
                <Table.Th>{texts.columns.parent}</Table.Th>
                <Table.Th>{texts.columns.maxPeople}</Table.Th>
                <Table.Th>{texts.columns.status}</Table.Th>
                <Table.Th>{texts.columns.actions}</Table.Th>
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {visibleRooms.map((room) => (
                <Table.Tr key={room.id}>
                  <Table.Td>
                    <Text fw={500}>{room.name}</Text>
                    {room.description && (
                      <Text size="xs" c="dimmed">
                        {room.description}
                      </Text>
                    )}
                  </Table.Td>
                  <Table.Td>{texts.kinds[room.kind]}</Table.Td>
                  <Table.Td>
                    {room.parentResourceId ? roomNames.get(room.parentResourceId) : '—'}
                  </Table.Td>
                  <Table.Td>{room.maxPeople ?? texts.noLimit}</Table.Td>
                  <Table.Td>
                    <Badge color={room.isActive ? 'green' : 'gray'} variant="light">
                      {room.isActive ? texts.active : texts.inactive}
                    </Badge>
                  </Table.Td>
                  <Table.Td>
                    <Button
                      size="xs"
                      variant="subtle"
                      onClick={() => setDialog({ type: 'edit', room })}
                    >
                      {texts.edit}
                    </Button>
                  </Table.Td>
                </Table.Tr>
              ))}
            </Table.Tbody>
          </Table>
        </Paper>
      )}
      {dialog && (
        <RoomFormModal
          key={dialog.type === 'edit' ? dialog.room.id : 'new'}
          opened
          onClose={() => setDialog(null)}
          room={dialog.type === 'edit' ? dialog.room : undefined}
          rooms={allRooms}
        />
      )}
    </Stack>
  );
}
