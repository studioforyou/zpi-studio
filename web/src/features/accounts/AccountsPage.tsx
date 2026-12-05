import { useState } from 'react';
import { Button } from '@mantine/core';
import { IconUserPlus } from '@tabler/icons-react';
import type { PersonSection } from '@/app/paths';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import type { AccountRole } from './accountsApi';
import { AccountsList } from './AccountsList';
import { InviteAccountModal } from './InviteAccountModal';

const sectionRoles: Record<PersonSection, readonly AccountRole[]> = {
  clients: ['CLIENT', 'CHILD'],
  staff: ['TRAINER', 'ADMIN'],
};

/** Ludzie → Klienci or Kadra: the people of one part of the studio and the invitation. */
export function AccountsPage({ section }: { section: PersonSection }) {
  const [inviteOpened, setInviteOpened] = useState(false);

  return (
    <>
      <PageHeader
        title={pl.nav[section]}
        actions={
          <Button leftSection={<IconUserPlus size={17} />} onClick={() => setInviteOpened(true)}>
            {pl.accounts.inviteButton}
          </Button>
        }
      />
      <AccountsList key={section} roles={sectionRoles[section]} section={section} />
      <InviteAccountModal opened={inviteOpened} onClose={() => setInviteOpened(false)} />
    </>
  );
}
