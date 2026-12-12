import { Stack } from '@mantine/core';
import { useParams } from 'react-router';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import { GroupDetails } from './groups/GroupDetails';
import { GroupsPanel } from './groups/GroupsPanel';
import { ServiceTypesPanel } from './services/ServiceTypesPanel';

/** Oferta → Rodzaje zajęć: kinds of classes and services with their participation rules. */
export function ServiceTypesPage() {
  return (
    <Stack gap={0}>
      <PageHeader title={pl.nav.services} />
      <ServiceTypesPanel />
    </Stack>
  );
}

/** Ludzie → Stałe grupy: the studio's fixed groups. */
export function TrainingGroupsPage() {
  return <GroupsPanel />;
}

/** Ludzie → Stałe grupy → a group: its members, classes and upcoming bookings. */
export function TrainingGroupPage() {
  const { groupId = '' } = useParams();
  return <GroupDetails key={groupId} groupId={groupId} />;
}
