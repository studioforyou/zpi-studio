/**
 * Colours of the statistics charts. Occupancy uses the brand's dark teal; it differs from the other
 * categorical colours in lightness, so each pair stays apart also with colour vision deficiencies.
 * The light scale steps are below 3:1 against the background, so every chart also has a legend and
 * a table with the same numbers. The panel uses the light colour scheme only.
 */
export const chartColors = {
  occupancy: '#235b68',
  attendance: '#1baf7a',
  /** Context, not a finding: attended places next to the lost ones. */
  attended: '#c3c2b7',
  absent: '#eb6834',
  cancelledLate: '#6250d6',
  cancelledInTime: '#1baf7a',
  /** Unfilled part of an occupancy meter: a light step of the occupancy teal. */
  track: '#e0eced',
  /** Background of a heatmap cell with classes without a limit of places. */
  noLimit: '#f0efec',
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

/** Occupancy scale, light to dark, for below 20%, 20-40%, 40-60%, 60-80% and 80% or more. */
export const occupancyScale = ['#e0eced', '#badddc', '#85c5c3', '#438f95', '#235b68'];

/** Text readable on each occupancy scale step. */
export const occupancyScaleText = ['#0b0b0b', '#0b0b0b', '#0b0b0b', '#0b0b0b', '#ffffff'];
