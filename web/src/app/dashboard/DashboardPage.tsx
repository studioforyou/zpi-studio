import type { ReactNode } from 'react';
import {
  Avatar,
  Badge,
  Box,
  Button,
  Card,
  Grid,
  Group,
  Loader,
  Stack,
  Text,
  Title,
} from '@mantine/core';
import {
  IconArrowRight,
  IconArrowsExchange,
  IconBeach,
  IconCalendarEvent,
  IconChevronRight,
  IconScale,
  IconUserCheck,
  type Icon,
} from '@tabler/icons-react';
import { useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router';
import { paths } from '@/app/paths';
import { disputeKeys, listDisputes } from '@/features/disputes/disputesApi';
import {
  listScheduleEvents,
  scheduleKeys,
  type ScheduleEvent,
} from '@/features/schedule/scheduleApi';
import { staffingGapsOf } from '@/features/schedule/scheduleFilters';
import { eventColor, eventTitle, formatTimeRange } from '@/features/schedule/scheduleFormat';
import {
  addDays,
  formatDayLong,
  formatDayShort,
  formatTime,
  toInstant,
  todayIn,
  toZoned,
} from '@/features/schedule/studioTime';
import { useScheduleLookups, type ScheduleLookups } from '@/features/schedule/useScheduleLookups';
import { listSubstitutions, substitutionKeys } from '@/features/staff/substitutionApi';
import { listTimeOff, timeOffKeys, type TimeOff } from '@/features/staff/timeOffApi';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import { useNow } from '@/shared/ui/useNow';
import classes from './DashboardPage.module.css';

const texts = pl.dashboard;

/**
 * The start page: what waits for a decision, today's schedule, the coming week's gaps and who
 * of the staff works today. Built only from data the other pages already load.
 */
export function DashboardPage() {
  const lookups = useScheduleLookups();
  const timeZone = lookups.timeZone;
  const today = todayIn(timeZone);
  const todayStart = toInstant(today, '00:00', timeZone).toISOString();
  const tomorrowStart = toInstant(addDays(today, 1), '00:00', timeZone).toISOString();
  const weekEnd = toInstant(addDays(today, 8), '00:00', timeZone).toISOString();

  const todayEvents = useQuery({
    queryKey: scheduleKeys.events(todayStart, tomorrowStart),
    queryFn: () => listScheduleEvents(todayStart, tomorrowStart),
  });
  const weekEvents = useQuery({
    queryKey: scheduleKeys.events(tomorrowStart, weekEnd),
    queryFn: () => listScheduleEvents(tomorrowStart, weekEnd),
  });

  return (
    <>
      <PageHeader
        title={formatDayLong(today)}
        actions={
          <Button
            component={Link}
            to={paths.schedule}
            variant="default"
            leftSection={<IconCalendarEvent size={17} />}
          >
            {texts.openSchedule}
          </Button>
        }
      />
      <Grid gap="lg">
        <Grid.Col span={{ base: 12, lg: 8 }}>
          <Stack gap="lg">
            <Decisions today={today} timeZone={timeZone} />
            <TodaySchedule events={todayEvents} lookups={lookups} />
          </Stack>
        </Grid.Col>
        <Grid.Col span={{ base: 12, lg: 4 }}>
          <Stack gap="lg">
            <NextDays events={weekEvents} lookups={lookups} />
            <StaffToday
              events={todayEvents.data ?? []}
              lookups={lookups}
              todayStart={todayStart}
              tomorrowStart={tomorrowStart}
            />
          </Stack>
        </Grid.Col>
      </Grid>
    </>
  );
}

function SectionCard({
  title,
  aside,
  action,
  children,
}: {
  title: string;
  aside?: ReactNode;
  action?: ReactNode;
  children: ReactNode;
}) {
  return (
    <Card padding={0}>
      <Group justify="space-between" px="lg" py="md" className={classes.cardHead}>
        <Group gap="xs">
          <Title order={3}>{title}</Title>
          {aside}
        </Group>
        {action}
      </Group>
      {children}
    </Card>
  );
}

function LinkButton({ to, children }: { to: string; children: ReactNode }) {
  return (
    <Button
      component={Link}
      to={to}
      variant="subtle"
      size="compact-sm"
      rightSection={<IconArrowRight size={15} />}
    >
      {children}
    </Button>
  );
}

function EmptyText({ children }: { children: ReactNode }) {
  return (
    <Text c="dimmed" size="sm" px="lg" py="md">
      {children}
    </Text>
  );
}

function Loading() {
  return (
    <Group px="lg" py="md">
      <Loader size="sm" />
    </Group>
  );
}

type Decision = {
  key: string;
  icon: Icon;
  tone: 'red' | 'amber' | 'teal';
  title: string;
  detail: string;
  count: number;
  urgent: boolean;
  to: string;
};

/** What waits for the administrator: one row per kind of decision, the most urgent first. */
function Decisions({ today, timeZone }: { today: string; timeZone: string }) {
  const nowMs = useNow();
  const now = new Date(Math.floor(nowMs / 60000) * 60000).toISOString();
  const from = toInstant(today, '00:00', timeZone).toISOString();
  const to = toInstant(addDays(today, 60), '00:00', timeZone).toISOString();
  const soon = new Date(nowMs + 48 * 3600 * 1000).toISOString();

  const substitutions = useQuery({
    queryKey: [...substitutionKeys.all, 'dashboard', from, to],
    queryFn: () => listSubstitutions(from, to),
  });
  const timeOff = useQuery({
    queryKey: [...timeOffKeys.all, 'dashboard', now],
    queryFn: () => listTimeOff({ statuses: ['REQUESTED'], from: now }),
  });
  const disputes = useQuery({
    queryKey: [...disputeKeys.all, 'dashboard'],
    queryFn: () => listDisputes('OPEN', 0, 3),
  });

  const loading = substitutions.isPending || timeOff.isPending || disputes.isPending;
  const upcoming = (substitutions.data ?? [])
    .filter((item) => item.endsAt > now)
    .sort((a, b) => a.startsAt.localeCompare(b.startsAt));
  const open = upcoming.filter((item) => item.status === 'OPEN');
  const claimed = upcoming.filter((item) => item.status === 'CLAIMED');
  const pending = [...(timeOff.data ?? [])].sort((a, b) => a.startsAt.localeCompare(b.startsAt));
  const openDisputes = disputes.data?.items ?? [];

  const when = (instant: string) =>
    `${formatDayShort(toZoned(instant, timeZone).date)}, ${formatTime(instant, timeZone)}`;

  const rows: Decision[] = [
    {
      key: 'open',
      icon: IconArrowsExchange,
      tone: 'red',
      title: texts.openSubstitutions,
      detail: open[0]
        ? [when(open[0].startsAt), open[0].title, open[0].rooms].filter(Boolean).join(' · ')
        : '',
      count: open.length,
      urgent: open.some((item) => item.startsAt < soon),
      to: paths.substitutions,
    },
    {
      key: 'claimed',
      icon: IconUserCheck,
      tone: 'teal',
      title: texts.claimedSubstitutions,
      detail: claimed[0]
        ? [when(claimed[0].startsAt), claimed[0].title, claimed[0].substituteTrainer]
            .filter(Boolean)
            .join(' · ')
        : '',
      count: claimed.length,
      urgent: false,
      to: paths.substitutions,
    },
    {
      key: 'timeOff',
      icon: IconBeach,
      tone: 'amber',
      title: texts.pendingTimeOff,
      detail: pending
        .slice(0, 2)
        .map((item) => `${item.staffDisplayName} ${period(item, timeZone)}`)
        .join(' · '),
      count: pending.length,
      urgent: false,
      to: paths.timeOff,
    },
    {
      key: 'disputes',
      icon: IconScale,
      tone: 'amber',
      title: texts.openDisputes,
      detail: openDisputes[0]
        ? `${openDisputes[0].customerName} · ${openDisputes[0].title} · ${formatDayShort(
            toZoned(openDisputes[0].startsAt, timeZone).date,
          )}`
        : '',
      count: disputes.data?.totalItems ?? 0,
      urgent: false,
      to: paths.disputes,
    },
  ];
  const shown = rows
    .filter((row) => row.count > 0)
    .sort((a, b) => Number(b.urgent) - Number(a.urgent));
  const total = shown.reduce((sum, row) => sum + row.count, 0);

  return (
    <SectionCard
      title={texts.decisions}
      aside={
        total > 0 ? (
          <Badge color="red" variant="filled" circle={total < 10}>
            {total}
          </Badge>
        ) : undefined
      }
    >
      {loading ? (
        <Loading />
      ) : shown.length === 0 ? (
        <EmptyText>{texts.noDecisions}</EmptyText>
      ) : (
        shown.map((row) => (
          <Link key={row.key} to={row.to} className={classes.decision}>
            <span className={classes.icon} data-tone={row.tone}>
              <row.icon size={18} stroke={1.75} />
            </span>
            <Box style={{ flex: 1, minWidth: 0 }}>
              <Text fw={600} size="sm">
                {row.title}
              </Text>
              <Text size="xs" c="dimmed" truncate>
                {row.detail}
              </Text>
            </Box>
            <span className={classes.count} data-urgent={row.urgent || undefined}>
              {row.count}
            </span>
            <IconChevronRight size={16} color="var(--mantine-color-gray-5)" />
          </Link>
        ))
      )}
    </SectionCard>
  );
}

/** `7.12–11.12` or `19.12, 9:00–14:00` of a time off, in the studio's time zone. */
function period(item: TimeOff, timeZone: string): string {
  const start = toZoned(item.startsAt, timeZone);
  // `endsAt` is exclusive: leave until midnight ends the day before.
  const end = toZoned(new Date(new Date(item.endsAt).getTime() - 60000), timeZone);
  const day = (date: string) => `${Number(date.slice(8, 10))}.${date.slice(5, 7)}`;
  if (start.date === end.date) {
    return start.minutes === 0 && end.minutes >= 24 * 60 - 1
      ? day(start.date)
      : `${day(start.date)}, ${formatTimeRange(item.startsAt, item.endsAt, timeZone)}`;
  }
  return `${day(start.date)}–${day(end.date)}`;
}

type EventsQuery = { data?: ScheduleEvent[]; isPending: boolean; isError: boolean };

function statusOf(event: ScheduleEvent, now: string): keyof typeof texts.status {
  if (event.status === 'CANCELLED') {
    return 'cancelled';
  }
  if (event.endsAt <= now) {
    return 'past';
  }
  return event.startsAt <= now ? 'now' : 'upcoming';
}

const statusColors: Record<keyof typeof texts.status, string> = {
  cancelled: 'gray',
  past: 'gray',
  now: 'brand',
  upcoming: 'green',
};

function TodaySchedule({ events, lookups }: { events: EventsQuery; lookups: ScheduleLookups }) {
  const navigate = useNavigate();
  const now = new Date(useNow()).toISOString();
  const sorted = [...(events.data ?? [])].sort((a, b) => a.startsAt.localeCompare(b.startsAt));

  return (
    <SectionCard
      title={texts.today}
      action={<LinkButton to={paths.schedule}>{texts.wholeSchedule}</LinkButton>}
    >
      {events.isPending ? (
        <Loading />
      ) : events.isError ? (
        <EmptyText>{texts.loadError}</EmptyText>
      ) : sorted.length === 0 ? (
        <EmptyText>{texts.noEventsToday}</EmptyText>
      ) : (
        sorted.map((event) => {
          const status = statusOf(event, now);
          const gaps = staffingGapsOf(event);
          const color = eventColor(event, 'service', lookups.serviceTypeById, lookups.staffById);
          const who = event.staff.map((member) => member.displayName).join(', ');
          const where = event.resources.map((resource) => resource.name).join(', ');
          return (
            <button
              key={event.id}
              type="button"
              className={classes.agendaRow}
              data-past={status === 'past' || status === 'cancelled' || undefined}
              data-now={status === 'now' || undefined}
              onClick={() => void navigate(paths.schedule)}
            >
              <Text className={classes.time}>
                {formatTimeRange(event.startsAt, event.endsAt, lookups.timeZone)}
              </Text>
              <span className={classes.bar} style={{ background: color }} />
              <Box style={{ flex: 1, minWidth: 0 }}>
                <Text
                  fw={600}
                  size="sm"
                  truncate
                  td={status === 'cancelled' ? 'line-through' : undefined}
                >
                  {eventTitle(event)}
                </Text>
                <Text size="xs" c="dimmed" truncate>
                  {[who, where].filter(Boolean).join(' · ')}
                </Text>
              </Box>
              <Text size="xs" c="dimmed" w={70} ta="right">
                {event.kind === 'BLOCK'
                  ? texts.block
                  : event.capacity !== null
                    ? texts.capacity(event.capacity)
                    : ''}
              </Text>
              <Group gap={6} w={190} justify="flex-end" wrap="nowrap">
                {gaps.map((gap) => (
                  <Badge key={gap} color="red">
                    {pl.schedule.filters.gapOptions[gap]}
                  </Badge>
                ))}
                {gaps.length === 0 && (
                  <Badge color={statusColors[status]}>{texts.status[status]}</Badge>
                )}
              </Group>
            </button>
          );
        })
      )}
    </SectionCard>
  );
}

/** The coming week's events that need attention: without a lead or a room, and room blocks. */
function NextDays({ events, lookups }: { events: EventsQuery; lookups: ScheduleLookups }) {
  const items = [...(events.data ?? [])]
    .filter((event) => event.kind === 'BLOCK' || staffingGapsOf(event).length > 0)
    .sort((a, b) => a.startsAt.localeCompare(b.startsAt))
    .slice(0, 6);

  return (
    <SectionCard
      title={texts.nextDays}
      action={<LinkButton to={paths.schedule}>{pl.nav.schedule}</LinkButton>}
    >
      {events.isPending ? (
        <Loading />
      ) : items.length === 0 ? (
        <EmptyText>{texts.nothingAhead}</EmptyText>
      ) : (
        items.map((event) => {
          const gaps = staffingGapsOf(event);
          const color = eventColor(event, 'service', lookups.serviceTypeById, lookups.staffById);
          const day = formatDayShort(toZoned(event.startsAt, lookups.timeZone).date);
          return (
            <Link
              key={event.id}
              to={gaps.length ? paths.substitutions : paths.schedule}
              className={classes.listRow}
            >
              <span className={classes.dot} style={{ background: color }} />
              <Box style={{ flex: 1, minWidth: 0 }}>
                <Text fw={600} size="sm" truncate>
                  {eventTitle(event)}
                </Text>
                <Text size="xs" c="dimmed" truncate>
                  {`${day}, ${formatTimeRange(event.startsAt, event.endsAt, lookups.timeZone)}`}
                  {event.kind === 'BLOCK' && event.resources.length > 0
                    ? ` · ${event.resources.map((resource) => resource.name).join(', ')}`
                    : ''}
                </Text>
              </Box>
              {gaps.length > 0 ? (
                <Badge color="red">{pl.schedule.filters.gapOptions[gaps[0]]}</Badge>
              ) : (
                <Badge color="gray">{texts.block}</Badge>
              )}
            </Link>
          );
        })
      )}
    </SectionCard>
  );
}

type StaffDay = { id: string; name: string; first: string; last: string; count: number };

/** Who of the staff runs something today, and who is away. */
function StaffToday({
  events,
  lookups,
  todayStart,
  tomorrowStart,
}: {
  events: ScheduleEvent[];
  lookups: ScheduleLookups;
  todayStart: string;
  tomorrowStart: string;
}) {
  const away = useQuery({
    queryKey: [...timeOffKeys.all, 'dashboard', 'away', todayStart],
    queryFn: () => listTimeOff({ statuses: ['APPROVED'], from: todayStart, to: tomorrowStart }),
  });

  const working = new Map<string, StaffDay>();
  for (const event of events) {
    if (event.status === 'CANCELLED') {
      continue;
    }
    for (const member of event.staff) {
      const current = working.get(member.staffId);
      working.set(member.staffId, {
        id: member.staffId,
        name: member.displayName ?? lookups.staffById.get(member.staffId)?.displayName ?? '',
        first: current && current.first < event.startsAt ? current.first : event.startsAt,
        last: current && current.last > event.endsAt ? current.last : event.endsAt,
        count: (current?.count ?? 0) + 1,
      });
    }
  }
  const absent = away.data ?? [];
  const people = [...working.values()]
    .filter((person) => !absent.some((item) => item.staffId === person.id))
    .sort((a, b) => a.first.localeCompare(b.first));

  return (
    <SectionCard
      title={texts.staffToday}
      action={<LinkButton to={paths.staff}>{texts.staffList}</LinkButton>}
    >
      {absent.length === 0 && people.length === 0 ? (
        <EmptyText>{texts.noStaffToday}</EmptyText>
      ) : (
        <>
          {absent.map((item) => (
            <div key={item.id} className={classes.listRow}>
              <Avatar size={30} radius="xl" name={item.staffDisplayName} color="initials" />
              <Box style={{ flex: 1, minWidth: 0 }}>
                <Text fw={600} size="sm" truncate>
                  {item.staffDisplayName}
                </Text>
                <Text size="xs" c="dimmed" truncate>
                  {`${pl.timeOff.kinds[item.kind]} ${texts.until(
                    period(item, lookups.timeZone).split('–').at(-1) ?? '',
                  )}`}
                </Text>
              </Box>
              <Badge color="yellow">{texts.absent}</Badge>
            </div>
          ))}
          {people.map((person) => (
            <div key={person.id} className={classes.listRow}>
              <Avatar size={30} radius="xl" name={person.name} color="initials" />
              <Box style={{ flex: 1, minWidth: 0 }}>
                <Text fw={600} size="sm" truncate>
                  {person.name}
                </Text>
                <Text size="xs" c="dimmed" truncate>
                  {`${formatTimeRange(person.first, person.last, lookups.timeZone)} · ${texts.eventsCount(person.count)}`}
                </Text>
              </Box>
              <Badge color="green">{texts.atWork}</Badge>
            </div>
          ))}
        </>
      )}
    </SectionCard>
  );
}
