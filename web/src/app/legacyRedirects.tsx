import { Navigate, useLocation, useParams } from 'react-router';
import { paths } from './paths';

/** The old account address: the account opens at the same profile, among the clients. */
export function LegacyAccountRedirect() {
  const { accountId = '' } = useParams();
  const { search } = useLocation();
  return <Navigate to={`${paths.clients}/${accountId}${search}`} replace />;
}

/** The old trainings address: its groups tab is now Ludzie → Stałe grupy, the rest is the offer. */
export function LegacyTrainingsRedirect() {
  const { search } = useLocation();
  const tab = new URLSearchParams(search).get('tab');
  return <Navigate to={tab === 'groups' ? paths.trainingGroups : paths.services} replace />;
}

/** The old address of a group's details. */
export function LegacyTrainingGroupRedirect() {
  const { groupId = '' } = useParams();
  return <Navigate to={paths.trainingGroup(groupId)} replace />;
}

const statisticsTabScreens: Record<string, string> = {
  attendance: paths.reportsAttendance,
  outcomes: paths.reportsAttendance,
  customers: paths.reportsCustomers,
  lapsed: paths.reportsCustomers,
  hours: paths.reportsHours,
  settlements: paths.trainerSettlements,
  sales: paths.reportsSales,
};

/** Tabs that are the first one of their screen, so they need no `tab` parameter there. */
const firstTabs = new Set(['overview', 'attendance', 'customers', 'hours', 'settlements', 'sales']);

/** The old statistics address: its tab becomes a report screen, the filters stay. */
export function LegacyStatisticsRedirect() {
  const { search } = useLocation();
  const params = new URLSearchParams(search);
  const tab = params.get('tab') ?? '';
  const target = statisticsTabScreens[tab] ?? paths.reports;
  if (firstTabs.has(tab)) {
    params.delete('tab');
  }
  const query = params.toString();
  return <Navigate to={query ? `${target}?${query}` : target} replace />;
}
