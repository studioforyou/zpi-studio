import type { PersonSection } from '@/app/paths';
import { AccountDetailsPage, type ProfileTab } from '@/features/accounts/AccountDetailsPage';
import type { AccountDetails, AccountProfile } from '@/features/accounts/accountsApi';
import { CustomerPassesPanel } from '@/features/passes/CustomerPassesPanel';
import { CustomerTrainers } from '@/features/trainings/trainees/CustomerTrainers';
import { pl } from '@/shared/i18n/pl';

/** A client's or child's profile also shows their passes and their trainers. */
function clientTabs(account: AccountDetails, profile: AccountProfile): ProfileTab[] {
  if (profile.kind === 'STAFF') {
    return [];
  }
  const child = profile.kind === 'CHILD';
  const holder = {
    id: profile.id,
    kind: child ? ('CHILD' as const) : ('ADULT' as const),
    firstName: profile.firstName,
    lastName: profile.lastName,
    displayName: `${profile.firstName} ${profile.lastName}`,
    email: account.email,
    emailOfGuardian: child,
  };
  return [
    {
      value: 'passes',
      label: pl.profile.passes,
      content: <CustomerPassesPanel key={profile.id} holder={holder} />,
    },
    {
      value: 'trainers',
      label: pl.profile.trainers,
      content: <CustomerTrainers key={profile.id} customerId={profile.id} />,
    },
  ];
}

/** Ludzie → a person: the account's data and access, with what other modules know of them. */
export function PersonProfilePage({ section }: { section: PersonSection }) {
  return <AccountDetailsPage section={section} extraTabs={clientTabs} />;
}
