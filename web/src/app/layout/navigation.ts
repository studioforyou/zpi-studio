import {
  IconArrowsExchange,
  IconBarbell,
  IconBeach,
  IconBellCog,
  IconCalendarEvent,
  IconChartBar,
  IconChartLine,
  IconChartPie,
  IconClockHour4,
  IconDoor,
  IconHistory,
  IconIdBadge2,
  IconLayoutDashboard,
  IconListSearch,
  IconReportMoney,
  IconRotateClockwise2,
  IconScale,
  IconShieldLock,
  IconSpeakerphone,
  IconTags,
  IconTicket,
  IconUsers,
  IconUsersGroup,
  IconWallet,
  type Icon,
} from '@tabler/icons-react';
import { paths } from '@/app/paths';
import type { pl } from '@/shared/i18n/pl';

/** A counter shown next to a menu item: how many matters wait for a decision there. */
export type NavigationBadge = 'timeOff' | 'disputes';

export type NavigationItem = {
  path: string;
  labelKey: keyof typeof pl.nav;
  icon: Icon;
  badge?: NavigationBadge;
  /** Only the exact address marks the item as active, not the addresses below it. */
  end?: boolean;
};

export type NavigationGroup = {
  key: keyof typeof pl.navGroups;
  items: NavigationItem[];
};

export const homeItem: NavigationItem = {
  path: paths.dashboard,
  labelKey: 'dashboard',
  icon: IconLayoutDashboard,
  end: true,
};

/** The sidebar: day-to-day work at the top, the studio's configuration below. */
export const navigationGroups: NavigationGroup[] = [
  {
    key: 'planning',
    items: [
      { path: paths.schedule, labelKey: 'schedule', icon: IconCalendarEvent },
      { path: paths.substitutions, labelKey: 'substitutions', icon: IconArrowsExchange },
      { path: paths.timeOff, labelKey: 'timeOff', icon: IconBeach, badge: 'timeOff' },
    ],
  },
  {
    key: 'people',
    items: [
      { path: paths.clients, labelKey: 'clients', icon: IconUsers },
      { path: paths.staff, labelKey: 'staff', icon: IconIdBadge2 },
      { path: paths.trainingGroups, labelKey: 'trainingGroups', icon: IconUsersGroup },
    ],
  },
  {
    key: 'passes',
    items: [
      { path: paths.customerPasses, labelKey: 'customerPasses', icon: IconTicket },
      { path: paths.disputes, labelKey: 'disputes', icon: IconScale, badge: 'disputes' },
      { path: paths.trainerSettlements, labelKey: 'trainerSettlements', icon: IconWallet },
    ],
  },
  {
    key: 'communication',
    items: [
      { path: paths.announcements, labelKey: 'announcements', icon: IconSpeakerphone },
      { path: paths.notifications, labelKey: 'notifications', icon: IconBellCog },
      { path: paths.sendHistory, labelKey: 'sendHistory', icon: IconHistory },
    ],
  },
  {
    key: 'reports',
    items: [
      { path: paths.reports, labelKey: 'reportsOverview', icon: IconChartPie, end: true },
      { path: paths.reportsAttendance, labelKey: 'reportsAttendance', icon: IconChartBar },
      { path: paths.reportsCustomers, labelKey: 'reportsCustomers', icon: IconChartLine },
      { path: paths.reportsHours, labelKey: 'reportsHours', icon: IconClockHour4 },
      { path: paths.reportsSales, labelKey: 'reportsSales', icon: IconReportMoney },
    ],
  },
  {
    key: 'offer',
    items: [
      { path: paths.services, labelKey: 'services', icon: IconBarbell },
      { path: paths.passProducts, labelKey: 'passProducts', icon: IconTags },
      { path: paths.makeupPolicies, labelKey: 'makeupPolicies', icon: IconRotateClockwise2 },
    ],
  },
  {
    key: 'settings',
    items: [
      { path: paths.rooms, labelKey: 'rooms', icon: IconDoor },
      { path: paths.roles, labelKey: 'roles', icon: IconShieldLock },
      { path: paths.accountHistory, labelKey: 'accountHistory', icon: IconListSearch },
    ],
  },
];
