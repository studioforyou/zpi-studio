import { Stack, Tabs, Title } from '@mantine/core';
import { useNavigate, useParams, useSearchParams } from 'react-router';
import { paths } from '@/app/paths';
import { pl } from '@/shared/i18n/pl';
import { GroupDetails } from './groups/GroupDetails';
import { GroupsPanel } from './groups/GroupsPanel';
import { ServiceTypesPanel } from './services/ServiceTypesPanel';
import { TraineesPanel } from './trainees/TraineesPanel';

const tabs = ['services', 'trainees', 'groups'] as const;
type Tab = (typeof tabs)[number];

export function TrainingsPage() {
  const texts = pl.trainings;
  const navigate = useNavigate();
  const { groupId } = useParams();
  const [searchParams] = useSearchParams();
  const requested = searchParams.get('tab');
  // A group's details are a page of the groups tab.
  const tab: Tab = groupId ? 'groups' : (tabs.find((value) => value === requested) ?? 'services');

  function open(value: string | null) {
    if (!value) return;
    void navigate(value === 'services' ? paths.trainings : `${paths.trainings}?tab=${value}`);
  }

  return (
    <Stack>
      <Title order={2}>{texts.title}</Title>
      <Tabs value={tab} onChange={open}>
        <Tabs.List aria-label={texts.sectionsLabel}>
          <Tabs.Tab value="services">{texts.tabs.services}</Tabs.Tab>
          <Tabs.Tab value="trainees">{texts.tabs.trainees}</Tabs.Tab>
          <Tabs.Tab value="groups">{texts.tabs.groups}</Tabs.Tab>
        </Tabs.List>
        <Tabs.Panel value="services" pt="md">
          <ServiceTypesPanel />
        </Tabs.Panel>
        <Tabs.Panel value="trainees" pt="md">
          <TraineesPanel />
        </Tabs.Panel>
        <Tabs.Panel value="groups" pt="md">
          {tab === 'groups' && (groupId ? <GroupDetails groupId={groupId} /> : <GroupsPanel />)}
        </Tabs.Panel>
      </Tabs>
    </Stack>
  );
}
