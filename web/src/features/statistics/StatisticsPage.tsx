import type { ReactNode } from 'react';
import { Stack, Tabs } from '@mantine/core';
import { useQuery } from '@tanstack/react-query';
import { useNavigate, useSearchParams } from 'react-router';
import { paths } from '@/app/paths';
import { getStudio, scheduleKeys } from '@/features/schedule/scheduleApi';
import { DEFAULT_TIME_ZONE, todayIn } from '@/features/schedule/studioTime';
import { pl } from '@/shared/i18n/pl';
import { InfoHint } from '@/shared/ui/InfoHint';
import { PageHeader } from '@/shared/ui/PageHeader';
import { BookingOutcomesPanel } from './BookingOutcomesPanel';
import { ClassAttendancePanel } from './ClassAttendancePanel';
import { CustomerActivityPanel } from './CustomerActivityPanel';
import { LapsedCustomersPanel } from './LapsedCustomersPanel';
import { OverviewPanel } from './OverviewPanel';
import { reportScreens, screenOfTab, type ReportScreen } from './reportScreens';
import { SalesPanel } from './SalesPanel';
import { StatisticsFilterBar } from './StatisticsFilterBar';
import type { StatisticsTab } from './statisticsTabs';
import { TrainerHoursPanel } from './TrainerHoursPanel';
import { HoursRules } from './TrainerHoursRules';
import { useStatisticsFilters, type StatisticsFilters } from './useStatisticsFilters';

const texts = pl.statistics;

type PanelProps = { filters: StatisticsFilters; open: (tab: StatisticsTab) => void };

/** The panel of each tab; every one gets the page's filters. */
const panels: Record<StatisticsTab, (props: PanelProps) => ReactNode> = {
  overview: (props) => <OverviewPanel {...props} />,
  attendance: ({ filters }) => <ClassAttendancePanel filters={filters} />,
  outcomes: ({ filters }) => <BookingOutcomesPanel filters={filters} />,
  hours: () => <TrainerHoursPanel />,
  customers: ({ filters }) => <CustomerActivityPanel filters={filters} />,
  lapsed: () => <LapsedCustomersPanel />,
  sales: ({ filters }) => <SalesPanel filters={filters} />,
};

/** How a report counts, shown on demand next to the screen's title. */
function rulesOf(tab: StatisticsTab): ReactNode {
  switch (tab) {
    case 'overview':
    case 'attendance':
    case 'outcomes':
      return texts.heldOnly;
    case 'hours':
      return <HoursRules />;
    case 'sales':
      return texts.sales.rules;
    default:
      return null;
  }
}

/** Where each report screen lives in the menu. */
const screenPaths: Record<ReportScreen, string> = {
  overview: paths.reports,
  attendance: paths.reportsAttendance,
  customers: paths.reportsCustomers,
  hours: paths.reportsHours,
  sales: paths.reportsSales,
};

/**
 * One report screen of the menu: its reports, as tabs when there are several, for the period
 * and events chosen above them. The filters and the tab live in the address, so a view can be
 * linked and the filters stay when another report screen is opened.
 */
export function StatisticsPage({ screen = 'overview' }: { screen?: ReportScreen }) {
  const studio = useQuery({
    queryKey: scheduleKeys.studio,
    queryFn: getStudio,
    staleTime: Infinity,
  });
  const filters = useStatisticsFilters(todayIn(studio.data?.timeZone ?? DEFAULT_TIME_ZONE));
  const navigate = useNavigate();
  const [searchParams, setSearchParams] = useSearchParams();
  const tabs: readonly StatisticsTab[] = reportScreens[screen];
  const requested = searchParams.get('tab');
  const tab = tabs.find((value) => value === requested) ?? tabs[0];

  function select(value: string | null) {
    setSearchParams(
      (current) => {
        const next = new URLSearchParams(current);
        if (value && value !== tabs[0]) {
          next.set('tab', value);
        } else {
          next.delete('tab');
        }
        return next;
      },
      { replace: true },
    );
  }

  /** Opens a report, also one on another screen, with the same filters. */
  function open(value: StatisticsTab) {
    const target = screenOfTab(value);
    if (target === screen) {
      select(value);
      return;
    }
    const next = new URLSearchParams(searchParams);
    if (value === reportScreens[target][0]) {
      next.delete('tab');
    } else {
      next.set('tab', value);
    }
    const query = next.toString();
    navigate(query ? `${screenPaths[target]}?${query}` : screenPaths[target]);
  }

  return (
    <Stack gap="lg">
      <PageHeader
        title={texts.screens[screen]}
        actions={rulesOf(tab) && <InfoHint label={texts.rulesButton}>{rulesOf(tab)}</InfoHint>}
      />
      {/* Lapsed customers are as of today; hours have their own period and event kinds. */}
      {tab !== 'lapsed' && tab !== 'hours' && <StatisticsFilterBar filters={filters} />}
      {tabs.length > 1 ? (
        // Only the open tab is mounted, so only its reports are loaded.
        <Tabs value={tab} onChange={select} keepMounted={false}>
          <Tabs.List>
            {tabs.map((value) => (
              <Tabs.Tab key={value} value={value}>
                {texts.tabs[value]}
              </Tabs.Tab>
            ))}
          </Tabs.List>
          {tabs.map((value) => (
            <Tabs.Panel key={value} value={value} pt="md">
              {panels[value]({ filters, open })}
            </Tabs.Panel>
          ))}
        </Tabs>
      ) : (
        panels[tab]({ filters, open })
      )}
    </Stack>
  );
}
