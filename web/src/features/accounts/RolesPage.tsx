import { Alert, Card, Group, Loader, Stack, Table, Text } from '@mantine/core';
import { useQuery } from '@tanstack/react-query';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import { accessKeys, listPermissions, listRoles } from './accessApi';
import { enforcedPermissions, groupByCategory } from './accessRows';
import { NotEnforcedBadge } from './NotEnforcedBadge';

/** Read-only table of the permissions each role gives by default. */
export function RolesPage() {
  const texts = pl.accounts.access;
  const roles = useQuery({ queryKey: accessKeys.roles(), queryFn: listRoles });
  const permissions = useQuery({ queryKey: accessKeys.permissions(), queryFn: listPermissions });

  return (
    <Stack>
      <PageHeader title={pl.nav.roles} />
      {roles.isPending || permissions.isPending ? (
        <Loader />
      ) : roles.isError || permissions.isError ? (
        <Alert color="red">{texts.loadError}</Alert>
      ) : (
        <Card withBorder radius="md" padding="lg">
          <Table>
            <Table.Thead>
              <Table.Tr>
                <Table.Th>{texts.permissions.columns.permission}</Table.Th>
                {roles.data.map((role) => (
                  <Table.Th key={role.code} ta="center">
                    {role.displayName}
                  </Table.Th>
                ))}
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {groupByCategory(permissions.data, (permission) => permission.category).map(
                (group) => [
                  <Table.Tr key={group.category} bg="var(--app-surface-muted)">
                    <Table.Td colSpan={roles.data.length + 1}>
                      <Text size="xs" fw={700} c="dimmed" tt="uppercase">
                        {texts.categories[group.category as keyof typeof texts.categories] ??
                          group.category}
                      </Text>
                    </Table.Td>
                  </Table.Tr>,
                  ...group.rows.map((permission) => (
                    <Table.Tr key={permission.code}>
                      <Table.Td>
                        <Group gap="xs" wrap="nowrap">
                          <Text size="sm">
                            {texts.names[permission.code as keyof typeof texts.names] ??
                              permission.description}
                          </Text>
                          {!enforcedPermissions.has(permission.code) && <NotEnforcedBadge />}
                        </Group>
                      </Table.Td>
                      {roles.data.map((role) =>
                        role.permissions.includes(permission.code) ? (
                          <Table.Td key={role.code} ta="center" c="green.8" fw={600}>
                            ✓
                          </Table.Td>
                        ) : (
                          <Table.Td key={role.code} ta="center" c="var(--app-faint)">
                            –
                          </Table.Td>
                        ),
                      )}
                    </Table.Tr>
                  )),
                ],
              )}
            </Table.Tbody>
          </Table>
          <Text size="sm" c="dimmed" mt="md">
            {texts.matrix.adminNote}
          </Text>
        </Card>
      )}
    </Stack>
  );
}
