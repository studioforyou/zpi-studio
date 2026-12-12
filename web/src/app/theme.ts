import {
  ActionIcon,
  Badge,
  Button,
  Card,
  Checkbox,
  createTheme,
  defaultVariantColorsResolver,
  Drawer,
  Modal,
  NavLink,
  Pagination,
  Paper,
  Radio,
  SegmentedControl,
  Table,
  Tabs,
  type CSSVariablesResolver,
  type MantineColorsTuple,
  type VariantColorsResolver,
} from '@mantine/core';
import classes from './theme.module.css';

/** The teal of the studio logo (mobile/lib/app/theme/brand_colors.dart), light to dark. */
const brand: MantineColorsTuple = [
  '#eff6f6',
  '#e0eced',
  '#badddc',
  '#9fd1cf',
  '#85c5c3',
  '#62aaac',
  '#438f95',
  '#235b68',
  '#1e4a55',
  '#193a43',
];

/**
 * Neutral greys with a trace of the brand teal, as in the mobile app's light palette
 * (mobile/lib/app/theme/client/client_theme_config.dart): surface, line, faint and muted.
 */
const gray: MantineColorsTuple = [
  '#f4f7f7',
  '#eef2f2',
  '#e4eaea',
  '#d5dddd',
  '#b3bec0',
  '#95a4a6',
  '#76878a',
  '#5a6b6e',
  '#3f4f52',
  '#26363a',
];

/**
 * The dark scheme of the mobile app: text, muted text, faint, borders, surfaces and the
 * background, from the lightest to the darkest, in the order Mantine reads them.
 */
const dark: MantineColorsTuple = [
  '#ecf3f2',
  '#c3d0d1',
  '#7e9396',
  '#5b6e71',
  '#2c3e42',
  '#1f3034',
  '#16262a',
  '#101c1f',
  '#0b1416',
  '#060d0f',
];

/**
 * Colours of the panel's own surfaces in each scheme, used by its CSS as `--app-*` variables
 * next to Mantine's. Both schemes take the mobile app's palette: background, surface, line,
 * faint, muted, accent, highlight and the soft primary.
 */
export const cssVariablesResolver: CSSVariablesResolver = () => ({
  variables: {},
  light: {
    '--mantine-primary-color-contrast': '#ffffff',
    '--app-page': '#f4f7f7',
    '--app-surface-muted': '#f4f7f7',
    '--app-chip': '#eef2f2',
    '--app-line': '#e4eaea',
    '--app-line-strong': '#d5dddd',
    '--app-text-soft': '#3f4f52',
    '--app-faint': '#95a4a6',
    '--app-accent': '#438f95',
    '--app-highlight': '#193a43',
    '--app-active-bg': '#dceeed',
    '--app-ok': '#2a8c55',
    '--app-ok-soft': 'rgba(42, 140, 85, 0.15)',
    '--app-today': '#f2f9f9',
    '--app-weekend': '#fafbfb',
    '--app-block-a': '#eef1f1',
    '--app-block-b': '#e3e8e8',
    '--app-tile-tint': '14%',
    '--app-danger-soft': '#fbe6e2',
    '--app-danger-text': '#b33a12',
    '--app-warning-soft': '#fcf0d8',
    '--app-warning-text': '#9a6410',
    '--app-chart-occupancy': '#235b68',
    '--app-chart-track': '#e0eced',
    '--app-chart-no-limit': '#f0efec',
    '--app-heat-0': '#e0eced',
    '--app-heat-1': '#badddc',
    '--app-heat-2': '#85c5c3',
    '--app-heat-3': '#438f95',
    '--app-heat-4': '#235b68',
    '--app-heat-text-0': '#0f1d20',
    '--app-heat-text-1': '#0f1d20',
    '--app-heat-text-2': '#0f1d20',
    '--app-heat-text-3': '#0f1d20',
    '--app-heat-text-4': '#ffffff',
    '--app-auth-page': '#fcfcfa',
    '--app-brand-gradient': 'linear-gradient(150deg, #e0eced 0%, #f7fbfb 55%, #fcfcfa 100%)',
    '--app-logo-u-start': '#235b68',
    '--app-logo-u-end': '#193a43',
  },
  dark: {
    '--mantine-primary-color-contrast': '#0f1d20',
    '--app-page': '#0b1416',
    '--app-surface-muted': '#142427',
    '--app-chip': '#1f3034',
    '--app-line': '#1b292c',
    '--app-line-strong': '#2c3e42',
    '--app-text-soft': '#c3d0d1',
    '--app-faint': '#5b6e71',
    '--app-accent': '#6fc0c2',
    '--app-highlight': '#85c5c3',
    '--app-active-bg': '#132c31',
    '--app-ok': '#5cc98a',
    '--app-ok-soft': 'rgba(92, 201, 138, 0.18)',
    '--app-today': '#0f2428',
    '--app-weekend': '#0d181b',
    '--app-block-a': '#16262a',
    '--app-block-b': '#1d3034',
    '--app-tile-tint': '24%',
    '--app-danger-soft': 'rgba(255, 122, 77, 0.14)',
    '--app-danger-text': '#ff7a4d',
    '--app-warning-soft': 'rgba(232, 180, 90, 0.14)',
    '--app-warning-text': '#e8b45a',
    '--app-chart-occupancy': '#6fc0c2',
    '--app-chart-track': '#1f3034',
    '--app-chart-no-limit': '#1a2427',
    '--app-heat-0': '#132c31',
    '--app-heat-1': '#1e4a55',
    '--app-heat-2': '#2e6f78',
    '--app-heat-3': '#4f9da0',
    '--app-heat-4': '#85c5c3',
    '--app-heat-text-0': '#ecf3f2',
    '--app-heat-text-1': '#ecf3f2',
    '--app-heat-text-2': '#ecf3f2',
    '--app-heat-text-3': '#0b1416',
    '--app-heat-text-4': '#0b1416',
    '--app-auth-page': '#0b1416',
    '--app-brand-gradient': 'linear-gradient(150deg, #132c31 0%, #0e1b1e 55%, #0b1416 100%)',
    '--app-logo-u-start': '#438f95',
    '--app-logo-u-end': '#235b68',
  },
});

/**
 * Text on the filled teal: white on the dark teal of the light scheme and ink on the light teal of
 * the dark scheme. Mantine picks the contrast colour from the light scheme's shade only, so on the
 * dark scheme it would put white text on the light teal.
 */
const primaryContrast = 'var(--mantine-primary-color-contrast)';

const variantColorResolver: VariantColorsResolver = (input) => {
  const colors = defaultVariantColorsResolver(input);
  const primary = !input.color || input.color === input.theme.primaryColor;
  return input.variant === 'filled' && primary ? { ...colors, color: primaryContrast } : colors;
};

export const theme = createTheme({
  colors: { brand, gray, dark },
  primaryColor: 'brand',
  // Light: white text on the logo teal (shade 6) is too faint, so buttons use the darker shade.
  // Dark: the light teal of the logo stands out on the dark background, with dark text.
  primaryShade: { light: 7, dark: 4 },
  autoContrast: true,
  variantColorResolver,
  black: '#0f1d20',
  white: '#ffffff',
  fontFamily: "'Inter Variable', Inter, system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
  headings: {
    fontFamily: "'Inter Variable', Inter, system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif",
    fontWeight: '700',
    sizes: {
      h1: { fontSize: '1.5rem', lineHeight: '1.25' },
      h2: { fontSize: '1.375rem', lineHeight: '1.25' },
      h3: { fontSize: '1rem', lineHeight: '1.3' },
      h4: { fontSize: '0.9375rem', lineHeight: '1.35' },
    },
  },
  defaultRadius: 'md',
  radius: { xs: '4px', sm: '6px', md: '8px', lg: '10px', xl: '14px' },
  shadows: {
    xs: '0 1px 2px rgba(22, 41, 46, 0.05), 0 1px 3px rgba(22, 41, 46, 0.05)',
    sm: '0 1px 3px rgba(22, 41, 46, 0.08), 0 1px 2px rgba(22, 41, 46, 0.04)',
    md: '0 4px 12px rgba(22, 41, 46, 0.1)',
    lg: '0 12px 32px rgba(22, 41, 46, 0.16)',
    xl: '0 18px 48px rgba(22, 41, 46, 0.22)',
  },
  cursorType: 'pointer',
  components: {
    Button: Button.extend({ defaultProps: { radius: 'md' } }),
    ActionIcon: ActionIcon.extend({ defaultProps: { radius: 'md' } }),
    Badge: Badge.extend({ defaultProps: { variant: 'light', radius: 'sm', tt: 'none' } }),
    // On the dark scheme Mantine draws cards a step lighter than other surfaces; here they share
    // the surface colour with papers and tables, as in the mobile app.
    Checkbox: Checkbox.extend({
      vars: (_, props) =>
        props.color || props.iconColor
          ? { root: {} }
          : { root: { '--checkbox-icon-color': primaryContrast } },
    }),
    Radio: Radio.extend({
      vars: (_, props) =>
        props.color || props.iconColor
          ? { root: {} }
          : { root: { '--radio-icon-color': primaryContrast } },
    }),
    Pagination: Pagination.extend({
      vars: (_, props) =>
        props.color ? { root: {} } : { root: { '--pagination-active-color': primaryContrast } },
    }),
    Card: Card.extend({
      defaultProps: { withBorder: true, radius: 'lg', shadow: 'xs' },
      classNames: { root: classes.card },
    }),
    Paper: Paper.extend({ defaultProps: { radius: 'lg' } }),
    Modal: Modal.extend({ defaultProps: { radius: 'lg', overlayProps: { blur: 1 } } }),
    Drawer: Drawer.extend({ defaultProps: { overlayProps: { blur: 1 } } }),
    NavLink: NavLink.extend({ defaultProps: { variant: 'light' } }),
    SegmentedControl: SegmentedControl.extend({ defaultProps: { radius: 'md' } }),
    Table: Table.extend({ defaultProps: { verticalSpacing: 'sm', highlightOnHover: true } }),
    Tabs: Tabs.extend({ defaultProps: { color: 'brand' } }),
  },
});
