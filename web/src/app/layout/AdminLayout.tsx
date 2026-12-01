import { useEffect, useState, type CSSProperties } from 'react';
import {
  Anchor,
  AppShell,
  Avatar,
  Badge,
  Breadcrumbs,
  Burger,
  Collapse,
  Menu,
  NavLink,
  ScrollArea,
  Text,
  UnstyledButton,
} from '@mantine/core';
import { useDisclosure, useLocalStorage } from '@mantine/hooks';
import { IconChevronDown, IconKey, IconLogout, IconSelector } from '@tabler/icons-react';
import { useQuery } from '@tanstack/react-query';
import {
  Link,
  NavLink as RouterNavLink,
  Outlet,
  useLocation,
  useMatch,
  useMatches,
  useNavigate,
} from 'react-router';
import { paths } from '@/app/paths';
import { pageBackground } from '@/app/theme';
import { useAuth } from '@/features/auth/AuthProvider';
import { ChangePasswordModal } from '@/features/auth/ChangePasswordModal';
import { countOpenDisputes, disputeKeys } from '@/features/disputes/disputesApi';
import { countPendingTimeOff, timeOffKeys } from '@/features/staff/timeOffApi';
import { pingBackend } from '@/features/system/pingApi';
import { env } from '@/shared/config/env';
import { pl } from '@/shared/i18n/pl';
import { Logo } from '@/shared/ui/Logo';
import { PageCrumbContext } from '@/shared/ui/pageCrumb';
import classes from './AdminLayout.module.css';
import {
  homeItem,
  navigationGroups,
  type NavigationBadge,
  type NavigationGroup,
  type NavigationItem,
} from './navigation';
import { crumbsOf } from './routeHandle';

export function AdminLayout() {
  const [navOpened, { toggle: toggleNav, close: closeNav }] = useDisclosure(false);
  const [pageCrumb, setPageCrumb] = useState<string | null>(null);
  const location = useLocation();

  // The mobile menu closes once a page is chosen.
  useEffect(() => closeNav(), [location.pathname, closeNav]);

  return (
    <AppShell
      layout="alt"
      header={{ height: 64 }}
      navbar={{ width: 280, breakpoint: 'sm', collapsed: { mobile: !navOpened } }}
      padding={0}
    >
      <AppShell.Header withBorder>
        <div className={classes.header}>
          <Burger
            opened={navOpened}
            onClick={toggleNav}
            hiddenFrom="sm"
            size="sm"
            aria-label={pl.layout.openMenu}
          />
          <PageBreadcrumbs pageCrumb={pageCrumb} />
        </div>
      </AppShell.Header>
      <AppShell.Navbar aria-label={pl.layout.navigation}>
        <AppShell.Section>
          <Link to={paths.dashboard} className={classes.brand}>
            <Logo size={38} />
            <span className={classes.brandName}>{pl.appName}</span>
          </Link>
        </AppShell.Section>
        <AppShell.Section grow component={ScrollArea} scrollbarSize={6}>
          <SidebarNavigation />
        </AppShell.Section>
        <AppShell.Section className={classes.footer}>
          <ConnectionStatus />
          <UserMenu />
        </AppShell.Section>
      </AppShell.Navbar>
      <AppShell.Main
        className={classes.main}
        style={{ '--page-background': pageBackground } as CSSProperties}
      >
        <div className={classes.content}>
          <PageCrumbContext.Provider value={setPageCrumb}>
            <Outlet />
          </PageCrumbContext.Provider>
        </div>
      </AppShell.Main>
    </AppShell>
  );
}

function PageBreadcrumbs({ pageCrumb }: { pageCrumb: string | null }) {
  const crumbs = crumbsOf(useMatches());
  const all = pageCrumb ? [...crumbs, { label: pageCrumb }] : crumbs;
  const current = all.at(-1)?.label;

  useEffect(() => {
    document.title = current ? `${current} · ${pl.appName}` : pl.appName;
  }, [current]);

  return (
    <Breadcrumbs
      aria-label={pl.layout.breadcrumbs}
      separator="/"
      separatorMargin={6}
      styles={{ separator: { color: 'var(--mantine-color-gray-4)' } }}
    >
      {all.map((crumb, index) =>
        index === all.length - 1 ? (
          <Text key={crumb.label} size="sm" fw={600} aria-current="page">
            {crumb.label}
          </Text>
        ) : crumb.to ? (
          <Anchor key={crumb.label} component={Link} to={crumb.to} size="sm" c="dimmed">
            {crumb.label}
          </Anchor>
        ) : (
          <Text key={crumb.label} size="sm" c="dimmed">
            {crumb.label}
          </Text>
        ),
      )}
    </Breadcrumbs>
  );
}

function SidebarNavigation() {
  const [collapsed, setCollapsed] = useLocalStorage<string[]>({
    key: 'studio4u-nav-collapsed',
    defaultValue: [],
  });

  function toggle(key: string) {
    setCollapsed((current) =>
      current.includes(key) ? current.filter((value) => value !== key) : [...current, key],
    );
  }

  return (
    <nav className={classes.nav}>
      <NavigationLink item={homeItem} />
      {navigationGroups.map((group) => (
        <SidebarGroup
          key={group.key}
          group={group}
          collapsed={collapsed.includes(group.key)}
          onToggle={() => toggle(group.key)}
        />
      ))}
    </nav>
  );
}

function SidebarGroup({
  group,
  collapsed,
  onToggle,
}: {
  group: NavigationGroup;
  collapsed: boolean;
  onToggle: () => void;
}) {
  const location = useLocation();
  // The group of the open page always stays expanded.
  const containsCurrent = group.items.some((item) => location.pathname.startsWith(item.path));
  const opened = containsCurrent || !collapsed;
  const label = pl.navGroups[group.key];

  return (
    <div>
      <UnstyledButton
        className={classes.groupTitle}
        onClick={onToggle}
        aria-expanded={opened}
        disabled={containsCurrent}
      >
        {label}
        <IconChevronDown
          size={14}
          className={`${classes.chevron} ${opened ? '' : classes.chevronCollapsed}`}
        />
      </UnstyledButton>
      <Collapse expanded={opened}>
        {group.items.map((item) => (
          <NavigationLink key={item.path} item={item} />
        ))}
      </Collapse>
    </div>
  );
}

function NavigationLink({ item }: { item: NavigationItem }) {
  // Mantine styles the active link from its `active` prop, so the match is passed on explicitly.
  const match = useMatch({ path: item.path, end: item.end ?? false });
  const Icon = item.icon;
  return (
    <NavLink
      component={RouterNavLink}
      to={item.path}
      end={item.end}
      label={pl.nav[item.labelKey]}
      active={match !== null}
      className={classes.link}
      classNames={{ label: classes.linkLabel }}
      leftSection={<Icon size={18} stroke={1.75} className={classes.linkIcon} />}
      rightSection={item.badge ? <NavigationCount badge={item.badge} /> : undefined}
    />
  );
}

function NavigationCount({ badge }: { badge: NavigationBadge }) {
  return badge === 'timeOff' ? <PendingTimeOffBadge /> : <OpenDisputesBadge />;
}

/** How many time-off requests wait for a decision, next to the menu item. */
function PendingTimeOffBadge() {
  const pending = useQuery({
    queryKey: timeOffKeys.pendingCount(),
    queryFn: countPendingTimeOff,
    refetchInterval: 60_000,
  });
  return <CountBadge count={pending.data ?? 0} label={pl.timeOff.pendingBadge} />;
}

/** How many personal-training disputes wait for a decision, next to the menu item. */
function OpenDisputesBadge() {
  const open = useQuery({
    queryKey: disputeKeys.openCount(),
    queryFn: countOpenDisputes,
    refetchInterval: 60_000,
  });
  return <CountBadge count={open.data ?? 0} label={pl.disputes.openBadge} />;
}

function CountBadge({ count, label }: { count: number; label: (count: number) => string }) {
  if (count === 0) {
    return null;
  }
  return (
    <Badge size="sm" color="red" variant="filled" circle aria-label={label(count)}>
      {count}
    </Badge>
  );
}

/** Whether the panel reaches the backend, checked every minute, with the environment name. */
function ConnectionStatus() {
  const ping = useQuery({
    queryKey: ['system', 'connection'],
    queryFn: pingBackend,
    refetchInterval: 60_000,
    retry: false,
  });
  const state = ping.isSuccess
    ? { label: pl.layout.connected, className: classes.dotOk }
    : ping.isError
      ? { label: pl.layout.disconnected, className: classes.dotError }
      : { label: pl.layout.checking, className: '' };

  return (
    <div className={classes.statusLine}>
      <span className={`${classes.dot} ${state.className}`} aria-hidden />
      <span>
        {state.label} · {env.appFlavor}
      </span>
      <Anchor component={Link} to={paths.system} size="xs" ml="auto">
        {pl.layout.status}
      </Anchor>
    </div>
  );
}

function UserMenu() {
  const { session, logout } = useAuth();
  const navigate = useNavigate();
  const [changingPassword, setChangingPassword] = useState(false);

  async function handleLogout() {
    await logout();
    navigate(paths.login, { replace: true });
  }

  const name = session?.displayName ?? '';
  return (
    <>
      <Menu position="top-start" width="target" withinPortal>
        <Menu.Target>
          <UnstyledButton className={classes.user}>
            <Avatar color="brand" radius="xl" size={34} name={name} />
            <div style={{ flex: 1, minWidth: 0, lineHeight: 1.25 }}>
              <Text size="sm" fw={600} truncate>
                {name}
              </Text>
              <Text size="xs" c="dimmed">
                {pl.layout.administrator}
              </Text>
            </div>
            <IconSelector size={16} color="var(--mantine-color-gray-6)" />
          </UnstyledButton>
        </Menu.Target>
        <Menu.Dropdown>
          <Menu.Label style={{ overflowWrap: 'anywhere' }}>{session?.email}</Menu.Label>
          <Menu.Item leftSection={<IconKey size={16} />} onClick={() => setChangingPassword(true)}>
            {pl.auth.changePassword.menuItem}
          </Menu.Item>
          <Menu.Divider />
          <Menu.Item
            color="red"
            leftSection={<IconLogout size={16} />}
            onClick={() => void handleLogout()}
          >
            {pl.auth.logout}
          </Menu.Item>
        </Menu.Dropdown>
      </Menu>
      <ChangePasswordModal opened={changingPassword} onClose={() => setChangingPassword(false)} />
    </>
  );
}
