import { Anchor, Stack, Title } from '@mantine/core';
import { createBrowserRouter, Link, Navigate, type RouteObject } from 'react-router';
import { AccountHistoryPage } from '@/features/accounts/AccountHistoryPage';
import { AccountsPage } from '@/features/accounts/AccountsPage';
import { RolesPage } from '@/features/accounts/RolesPage';
import { LoginPage } from '@/features/auth/LoginPage';
import { RequireAuth } from '@/features/auth/RequireAuth';
import { ResetPasswordPage } from '@/features/auth/ResetPasswordPage';
import {
  AnnouncementsPage,
  NotificationTypesPage,
  SendHistoryPage,
} from '@/features/communication/CommunicationPage';
import { DisputesPage } from '@/features/disputes/DisputesPage';
import { InvitePage } from '@/features/invitations/InvitePage';
import {
  CustomerPassesPage,
  MakeupPoliciesPage,
  PassProductsPage,
} from '@/features/passes/PassesPage';
import { RoomsPage } from '@/features/schedule/RoomsPage';
import { SchedulePage } from '@/features/schedule/SchedulePage';
import { SubstitutionsPage } from '@/features/staff/SubstitutionsPage';
import { TimeOffPage } from '@/features/staff/TimeOffPage';
import type { ReportScreen } from '@/features/statistics/reportScreens';
import { SystemStatusPage } from '@/features/system/SystemStatusPage';
import {
  ServiceTypesPage,
  TrainingGroupPage,
  TrainingGroupsPage,
} from '@/features/trainings/TrainingsPage';
import { pl } from '@/shared/i18n/pl';
import { FullPageLoader } from '@/shared/ui/FullPageLoader';
import { DashboardPage } from './dashboard/DashboardPage';
import { AdminLayout } from './layout/AdminLayout';
import {
  LegacyAccountRedirect,
  LegacyStatisticsRedirect,
  LegacyTrainingGroupRedirect,
  LegacyTrainingsRedirect,
} from './legacyRedirects';
import { PersonProfilePage } from './people/PersonProfilePage';
import type { Crumb, RouteHandle } from './layout/routeHandle';
import { legacyPaths, paths } from './paths';

const groups = pl.navGroups;
const nav = pl.nav;

function handle(...crumbs: Crumb[]): RouteHandle {
  return { crumbs };
}

const notFoundPage = (
  <Stack align="flex-start">
    <Title order={2}>{pl.common.notFoundTitle}</Title>
    <Anchor component={Link} to={paths.dashboard}>
      {pl.common.backToPanel}
    </Anchor>
  </Stack>
);

/** A report screen, loaded when first opened: its chart library would otherwise enlarge every page. */
function reportRoute(path: string, screen: ReportScreen, label: string): RouteObject {
  return {
    path,
    handle: handle({ label: groups.reports }, { label }),
    lazy: async () => {
      const { StatisticsPage } = await import('@/features/statistics/StatisticsPage');
      return { Component: () => <StatisticsPage screen={screen} /> };
    },
    hydrateFallbackElement: <FullPageLoader />,
  };
}

/** Instructor settlements share their hours and exports with the reports, so they load the same way. */
const settlementsRoute: RouteObject = {
  path: paths.trainerSettlements,
  handle: handle({ label: groups.passes }, { label: nav.trainerSettlements }),
  lazy: async () => {
    const { TrainerSettlementsPage } = await import('@/features/statistics/TrainerSettlementsPage');
    return { Component: TrainerSettlementsPage };
  },
  hydrateFallbackElement: <FullPageLoader />,
};

export const appRoutes: RouteObject[] = [
  { path: paths.login, element: <LoginPage /> },
  // Public: opened by invited clients and trainers from the invitation e-mail.
  { path: paths.invite, element: <InvitePage /> },
  { path: paths.resetPassword, element: <ResetPasswordPage /> },
  {
    element: <RequireAuth />,
    children: [
      {
        element: <AdminLayout />,
        children: [
          { index: true, element: <DashboardPage />, handle: handle({ label: nav.dashboard }) },
          {
            path: paths.schedule,
            element: <SchedulePage />,
            handle: handle({ label: groups.planning }, { label: nav.schedule }),
          },
          {
            path: paths.substitutions,
            element: <SubstitutionsPage />,
            handle: handle({ label: groups.planning }, { label: nav.substitutions }),
          },
          {
            path: paths.timeOff,
            element: <TimeOffPage />,
            handle: handle({ label: groups.planning }, { label: nav.timeOff }),
          },
          {
            path: paths.clients,
            element: <AccountsPage section="clients" />,
            handle: handle({ label: groups.people }, { label: nav.clients }),
          },
          {
            path: `${paths.clients}/:accountId`,
            element: <PersonProfilePage section="clients" />,
            handle: handle({ label: groups.people }, { label: nav.clients, to: paths.clients }),
          },
          {
            path: paths.staff,
            element: <AccountsPage section="staff" />,
            handle: handle({ label: groups.people }, { label: nav.staff }),
          },
          {
            path: `${paths.staff}/:accountId`,
            element: <PersonProfilePage section="staff" />,
            handle: handle({ label: groups.people }, { label: nav.staff, to: paths.staff }),
          },
          {
            path: paths.trainingGroups,
            element: <TrainingGroupsPage />,
            handle: handle({ label: groups.people }, { label: nav.trainingGroups }),
          },
          {
            path: `${paths.trainingGroups}/:groupId`,
            element: <TrainingGroupPage />,
            handle: handle(
              { label: groups.people },
              { label: nav.trainingGroups, to: paths.trainingGroups },
            ),
          },
          {
            path: paths.customerPasses,
            element: <CustomerPassesPage />,
            handle: handle({ label: groups.passes }, { label: nav.customerPasses }),
          },
          {
            path: paths.disputes,
            element: <DisputesPage />,
            handle: handle({ label: groups.passes }, { label: nav.disputes }),
          },
          settlementsRoute,
          {
            path: paths.announcements,
            element: <AnnouncementsPage />,
            handle: handle({ label: groups.communication }, { label: nav.announcements }),
          },
          {
            path: paths.notifications,
            element: <NotificationTypesPage />,
            handle: handle({ label: groups.communication }, { label: nav.notifications }),
          },
          {
            path: paths.sendHistory,
            element: <SendHistoryPage />,
            handle: handle({ label: groups.communication }, { label: nav.sendHistory }),
          },
          reportRoute(paths.reports, 'overview', nav.reportsOverview),
          reportRoute(paths.reportsAttendance, 'attendance', nav.reportsAttendance),
          reportRoute(paths.reportsCustomers, 'customers', nav.reportsCustomers),
          reportRoute(paths.reportsHours, 'hours', nav.reportsHours),
          reportRoute(paths.reportsSales, 'sales', nav.reportsSales),
          {
            path: paths.services,
            element: <ServiceTypesPage />,
            handle: handle({ label: groups.offer }, { label: nav.services }),
          },
          {
            path: paths.passProducts,
            element: <PassProductsPage />,
            handle: handle({ label: groups.offer }, { label: nav.passProducts }),
          },
          {
            path: paths.makeupPolicies,
            element: <MakeupPoliciesPage />,
            handle: handle({ label: groups.offer }, { label: nav.makeupPolicies }),
          },
          {
            path: paths.rooms,
            element: <RoomsPage />,
            handle: handle({ label: groups.settings }, { label: nav.rooms }),
          },
          {
            path: paths.roles,
            element: <RolesPage />,
            handle: handle({ label: groups.settings }, { label: nav.roles }),
          },
          {
            path: paths.accountHistory,
            element: <AccountHistoryPage />,
            handle: handle({ label: groups.settings }, { label: nav.accountHistory }),
          },
          {
            path: paths.system,
            element: <SystemStatusPage />,
            handle: handle({ label: nav.system }),
          },
          // Addresses of the previous layout.
          { path: legacyPaths.accounts, element: <Navigate to={paths.clients} replace /> },
          { path: legacyPaths.roles, element: <Navigate to={paths.roles} replace /> },
          {
            path: legacyPaths.accountHistory,
            element: <Navigate to={paths.accountHistory} replace />,
          },
          { path: legacyPaths.accountDetails, element: <LegacyAccountRedirect /> },
          { path: legacyPaths.rooms, element: <Navigate to={paths.rooms} replace /> },
          { path: legacyPaths.trainings, element: <LegacyTrainingsRedirect /> },
          { path: legacyPaths.trainingGroup, element: <LegacyTrainingGroupRedirect /> },
          {
            path: legacyPaths.communication,
            element: <Navigate to={paths.announcements} replace />,
          },
          { path: legacyPaths.statistics, element: <LegacyStatisticsRedirect /> },
          { path: '*', element: notFoundPage },
        ],
      },
    ],
  },
];

export function createAppRouter() {
  return createBrowserRouter(appRoutes);
}
