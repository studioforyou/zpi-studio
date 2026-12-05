import type { StatisticsTab } from './statisticsTabs';

/**
 * Report screens of the menu and the reports each one shows; a screen with several reports
 * shows them as tabs. Every report belongs to exactly one screen.
 */
export const reportScreens = {
  overview: ['overview'],
  attendance: ['attendance', 'outcomes'],
  customers: ['customers', 'lapsed'],
  hours: ['hours'],
  sales: ['sales'],
} as const satisfies Record<string, readonly StatisticsTab[]>;

export type ReportScreen = keyof typeof reportScreens;

export function screenOfTab(tab: StatisticsTab): ReportScreen {
  const screens = Object.keys(reportScreens) as ReportScreen[];
  return (
    screens.find((screen) => (reportScreens[screen] as readonly StatisticsTab[]).includes(tab)) ??
    'overview'
  );
}
