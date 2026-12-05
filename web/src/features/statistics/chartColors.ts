/**
 * Colours of the statistics charts. Occupancy uses the brand's dark teal; it differs from the other
 * categorical colours in lightness, so each pair stays apart also with colour vision deficiencies.
 * The light scale steps are below 3:1 against the background, so every chart also has a legend and
 * a table with the same numbers. The colours that depend on the light or dark scheme are CSS
 * variables set in `app/theme.ts`.
 */
export const chartColors = {
  occupancy: 'var(--app-chart-occupancy)',
  attendance: '#1baf7a',
  /** Context, not a finding: attended places next to the lost ones. */
  attended: '#c3c2b7',
  absent: '#eb6834',
  cancelledLate: '#6250d6',
  cancelledInTime: '#1baf7a',
  /** Unfilled part of an occupancy meter: a light step of the occupancy teal. */
  track: 'var(--app-chart-track)',
  /** Background of a heatmap cell with classes without a limit of places. */
  noLimit: 'var(--app-chart-no-limit)',
};

/**
 * Colour of each kind of pass on the sales charts, from the same validated categorical set; the
 * voucher, rarely sold, gets the neutral context colour.
 */
export const passKindColors = {
  ENTRY_PASS: chartColors.occupancy,
  SINGLE_ENTRY: chartColors.absent,
  TIME_PASS: chartColors.attendance,
  PT_PACKAGE: chartColors.cancelledLate,
  VOUCHER: chartColors.attended,
} as const;

const steps = [0, 1, 2, 3, 4];

/**
 * Occupancy scale for below 20%, 20-40%, 40-60%, 60-80% and 80% or more: from the background to
 * the strongest teal, so light to dark on the light scheme and dark to light on the dark one.
 */
export const occupancyScale = steps.map((step) => `var(--app-heat-${step})`);

/** Text readable on each occupancy scale step. */
export const occupancyScaleText = steps.map((step) => `var(--app-heat-text-${step})`);
