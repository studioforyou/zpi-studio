import {
  ActionIcon,
  Badge,
  Button,
  Card,
  createTheme,
  Drawer,
  Modal,
  NavLink,
  Paper,
  SegmentedControl,
  Table,
  Tabs,
  type MantineColorsTuple,
} from '@mantine/core';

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

/** Neutral greys with a trace of the brand teal, so borders and muted text match the logo. */
const gray: MantineColorsTuple = [
  '#f7f9f9',
  '#eef3f3',
  '#e1e8e8',
  '#d3dcdd',
  '#c9d4d5',
  '#a3b1b4',
  '#6c7f84',
  '#4f6268',
  '#43585d',
  '#2b3d42',
];

/** Background of the area around the cards. */
export const pageBackground = '#f2f5f5';

export const theme = createTheme({
  colors: { brand, gray },
  primaryColor: 'brand',
  // White text on the logo teal (shade 6) is too faint; buttons and links use the darker shade.
  primaryShade: 7,
  black: '#16292e',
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
    Card: Card.extend({ defaultProps: { withBorder: true, radius: 'lg', shadow: 'xs' } }),
    Paper: Paper.extend({ defaultProps: { radius: 'lg' } }),
    Modal: Modal.extend({ defaultProps: { radius: 'lg', overlayProps: { blur: 1 } } }),
    Drawer: Drawer.extend({ defaultProps: { overlayProps: { blur: 1 } } }),
    NavLink: NavLink.extend({ defaultProps: { variant: 'light' } }),
    SegmentedControl: SegmentedControl.extend({ defaultProps: { radius: 'md' } }),
    Table: Table.extend({ defaultProps: { verticalSpacing: 'sm', highlightOnHover: true } }),
    Tabs: Tabs.extend({ defaultProps: { color: 'brand' } }),
  },
});
