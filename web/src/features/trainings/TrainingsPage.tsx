import { Stack } from '@mantine/core';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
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
