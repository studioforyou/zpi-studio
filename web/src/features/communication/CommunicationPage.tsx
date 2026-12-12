import { Stack } from '@mantine/core';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import { AnnouncementsPanel } from './announcements/AnnouncementsPanel';
import { SendHistoryPanel } from './history/SendHistoryPanel';
import { NotificationTypesPanel } from './notifications/NotificationTypesPanel';

/** Komunikacja → Komunikaty: messages sent by the studio and their templates. */
export function AnnouncementsPage() {
  return (
    <Stack gap={0}>
      <PageHeader title={pl.nav.announcements} />
      <AnnouncementsPanel />
    </Stack>
  );
}

/** Komunikacja → Powiadomienia automatyczne: which push notifications go out, when and how. */
export function NotificationTypesPage() {
  return (
    <Stack gap={0}>
      <PageHeader title={pl.nav.notifications} />
      <NotificationTypesPanel />
    </Stack>
  );
}

/** Komunikacja → Historia wysyłek: everything the studio sent, announcements and notifications. */
export function SendHistoryPage() {
  return (
    <Stack gap={0}>
      <PageHeader title={pl.nav.sendHistory} />
      <SendHistoryPanel />
    </Stack>
  );
}
