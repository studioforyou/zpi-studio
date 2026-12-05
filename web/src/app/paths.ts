/** Which list a person's profile belongs to: clients (adults and children) or staff. */
export type PersonSection = 'clients' | 'staff';

export const paths = {
  login: '/login',
  invite: '/invite',
  resetPassword: '/reset-password',
  dashboard: '/',
  schedule: '/schedule',
  substitutions: '/substitutions',
  timeOff: '/time-off',
  clients: '/clients',
  staff: '/staff',
  /** A person's profile, under the list it belongs to; `?profile=` picks one of the account's profiles. */
  accountDetails: (
    accountId: string,
    profileId?: string | null,
    section: PersonSection = 'clients',
  ) => {
    const base = `/${section}/${accountId}`;
    return profileId ? `${base}?profile=${profileId}` : base;
  },
  trainingGroups: '/groups',
  trainingGroup: (groupId: string) => `/groups/${groupId}`,
  customerPasses: '/passes',
  disputes: '/disputes',
  trainerSettlements: '/settlements',
  announcements: '/communication/announcements',
  notifications: '/communication/notifications',
  sendHistory: '/communication/history',
  reports: '/reports',
  reportsAttendance: '/reports/attendance',
  reportsCustomers: '/reports/customers',
  reportsHours: '/reports/hours',
  reportsSales: '/reports/sales',
  services: '/offer/services',
  passProducts: '/offer/passes',
  makeupPolicies: '/offer/makeup-policies',
  rooms: '/settings/rooms',
  roles: '/settings/roles',
  accountHistory: '/settings/account-history',
  system: '/system',
} as const;

/**
 * Addresses of the previous panel layout, still opened from bookmarks and old links. Each one
 * is redirected to its new place.
 */
export const legacyPaths = {
  accounts: '/accounts',
  accountDetails: '/accounts/:accountId',
  roles: '/accounts/roles',
  accountHistory: '/accounts/history',
  rooms: '/rooms',
  trainings: '/trainings',
  trainingGroup: '/trainings/groups/:groupId',
  communication: '/communication',
  statistics: '/statistics',
} as const;
