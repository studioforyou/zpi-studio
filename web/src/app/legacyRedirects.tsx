import { Navigate, useLocation, useParams } from 'react-router';
import { paths } from './paths';

/** The old account address: the account opens at the same profile, among the clients. */
export function LegacyAccountRedirect() {
  const { accountId = '' } = useParams();
  const { search } = useLocation();
  return <Navigate to={`${paths.clients}/${accountId}${search}`} replace />;
}

const statisticsTabScreens: Record<string, string> = {
  attendance: paths.reportsAttendance,
  outcomes: paths.reportsAttendance,
  customers: paths.reportsCustomers,
  lapsed: paths.reportsCustomers,
  sales: paths.reportsSales,
};

/** The old statistics address: its tab becomes a report screen, the filters stay. */
export function LegacyStatisticsRedirect() {
  const { search } = useLocation();
  const params = new URLSearchParams(search);
  const tab = params.get('tab') ?? '';
  const target = statisticsTabScreens[tab] ?? paths.reports;
  // A tab that is the first one of its screen needs no `tab` parameter there.
  if (tab === 'attendance' || tab === 'customers' || tab === 'sales' || tab === 'overview') {
    params.delete('tab');
  }
  const query = params.toString();
  return <Navigate to={query ? `${target}?${query}` : target} replace />;
}
