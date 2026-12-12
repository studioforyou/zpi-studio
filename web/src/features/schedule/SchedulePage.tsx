import { useState } from 'react';
import {
  ActionIcon,
  Alert,
  Box,
  Button,
  Card,
  Group,
  Loader,
  SegmentedControl,
  Select,
  Text,
} from '@mantine/core';
import { IconChevronLeft, IconChevronRight, IconPlus } from '@tabler/icons-react';
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import { AgendaView } from './AgendaView';
import { AssignmentsModal } from './AssignmentsModal';
import { EventDetailsDrawer } from './EventDetailsDrawer';
import { OccurrenceChangeModal } from './OccurrenceChangeModal';
import { EventFormModal } from './EventFormModal';
import { MonthView } from './MonthView';
import { listScheduleEvents, scheduleKeys, type ScheduleEvent } from './scheduleApi';
import { emptyFilters, filterEvents, type ScheduleFilters } from './scheduleFilters';
import { ScheduleFiltersPanel } from './ScheduleFiltersPanel';
import { blockColor, type ColorBy } from './scheduleFormat';
import { scheduleViews, shiftAnchor, viewRange, type ScheduleView } from './scheduleView';
import { dateRange, DEFAULT_TIME_ZONE, toInstant, todayIn } from './studioTime';
import { TimeGridView } from './TimeGridView';
import { useScheduleLookups } from './useScheduleLookups';

type SchedulePageProps = {
  /** The day the schedule opens on; today in the studio when missing. */
  initialDate?: string;
};

type NewEvent = { date: string; time?: string };

/**
 * The whole studio schedule for administrators: every kind of event in a day, week, month or
 * list view, narrowed by filters. Here administrators plan one-off and recurring events and
 * assign staff and rooms to them.
 */
export function SchedulePage({ initialDate }: SchedulePageProps) {
  const texts = pl.schedule;
  const lookups = useScheduleLookups();
  const timeZone = lookups.timeZone;
  const [view, setView] = useState<ScheduleView>('week');
  const [anchor, setAnchor] = useState(() => initialDate ?? todayIn(DEFAULT_TIME_ZONE));
  const [filters, setFilters] = useState<ScheduleFilters>(emptyFilters);
  const [colorBy, setColorBy] = useState<ColorBy>('service');
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [editing, setEditing] = useState<ScheduleEvent | null>(null);
  const [changing, setChanging] = useState<ScheduleEvent | null>(null);
  const [newEvent, setNewEvent] = useState<NewEvent | null>(null);

  const range = viewRange(view, anchor);
  const from = toInstant(range.start, '00:00', timeZone).toISOString();
  const to = toInstant(range.end, '00:00', timeZone).toISOString();
  const events = useQuery({
    queryKey: scheduleKeys.events(from, to),
    queryFn: () => listScheduleEvents(from, to),
    placeholderData: keepPreviousData,
  });

  const allEvents = events.data ?? [];
  const shown = filterEvents(allEvents, filters, {
    timeZone,
    serviceTypes: lookups.serviceTypeById,
  }).sort((a, b) => a.startsAt.localeCompare(b.startsAt) || a.endsAt.localeCompare(b.endsAt));
  const selected = allEvents.find((event) => event.id === selectedId) ?? null;
  const today = todayIn(timeZone);

  function showDay(day: string) {
    setAnchor(day);
    setView('day');
  }

  function select(event: ScheduleEvent) {
    setSelectedId(event.id);
  }

  let content;
  if (events.isPending) {
    content = (
      <Group p="lg">
        <Loader size="sm" />
        <Text>{texts.loading}</Text>
      </Group>
    );
  } else if (events.isError) {
    content = (
      <Alert color="red" m="md">
        {texts.loadError}
      </Alert>
    );
  } else if (view === 'month') {
    content = (
      <MonthView
        start={range.start}
        end={range.end}
        month={anchor}
        events={shown}
        lookups={lookups}
        colorBy={colorBy}
        today={today}
        onSelect={select}
        onShowDay={showDay}
      />
    );
  } else if (view === 'list') {
    content =
      shown.length === 0 ? (
        <Text c="dimmed" p="lg">
          {allEvents.length === 0 ? texts.empty : texts.emptyFiltered}
        </Text>
      ) : (
        <AgendaView events={shown} lookups={lookups} colorBy={colorBy} onSelect={select} />
      );
  } else {
    content = (
      <TimeGridView
        days={dateRange(range.start, range.end)}
        events={shown}
        lookups={lookups}
        colorBy={colorBy}
        today={today}
        onSelect={select}
        onShowDay={showDay}
        onCreateAt={(date, time) => setNewEvent({ date, time })}
      />
    );
  }

  const border = '1px solid var(--app-line)';

  return (
    <>
      <PageHeader
        title={texts.title}
        actions={
          <Button
            leftSection={<IconPlus size={17} />}
            onClick={() => setNewEvent({ date: anchor < today ? today : anchor })}
          >
            {texts.add}
          </Button>
        }
      />
      <Card padding={0}>
        <Group
          justify="space-between"
          wrap="wrap"
          gap="sm"
          px="md"
          py="sm"
          style={{ borderBottom: border }}
        >
          <Group gap="sm" wrap="nowrap">
            <Button variant="default" size="sm" onClick={() => setAnchor(today)}>
              {texts.today}
            </Button>
            <ActionIcon.Group>
              <ActionIcon
                variant="default"
                size={36}
                aria-label={texts.previous}
                onClick={() => setAnchor(shiftAnchor(view, anchor, -1))}
              >
                <IconChevronLeft size={18} />
              </ActionIcon>
              <ActionIcon
                variant="default"
                size={36}
                aria-label={texts.next}
                onClick={() => setAnchor(shiftAnchor(view, anchor, 1))}
              >
                <IconChevronRight size={18} />
              </ActionIcon>
            </ActionIcon.Group>
            <Text fw={700} size="lg">
              {range.label}
            </Text>
            {events.isFetching && !events.isPending && <Loader size="xs" />}
          </Group>
          <Group gap="sm">
            <Select
              aria-label={texts.colorBy}
              allowDeselect={false}
              data={(['service', 'staff'] as const).map((value) => ({
                value,
                label: `${texts.colorBy} ${texts.colorByOptions[value]}`,
              }))}
              value={colorBy}
              onChange={(value) => value && setColorBy(value as ColorBy)}
              w={230}
            />
            <SegmentedControl
              value={view}
              onChange={(value) => setView(value as ScheduleView)}
              data={scheduleViews.map((value) => ({ value, label: texts.views[value] }))}
            />
          </Group>
        </Group>
        <ScheduleFiltersPanel filters={filters} onChange={setFilters} lookups={lookups} />
        {lookups.isError && (
          <Alert color="yellow" m="md">
            {texts.lookupsError}
          </Alert>
        )}
        <Box>{content}</Box>
        <Group justify="space-between" gap="sm" px="md" py="xs" style={{ borderTop: border }}>
          <ScheduleLegend lookups={lookups} colorBy={colorBy} />
          {events.isSuccess && (
            <Text size="xs" c="dimmed">
              {texts.shown(shown.length, allEvents.length)}
            </Text>
          )}
        </Group>
      </Card>
      <EventDetailsDrawer
        event={editing || changing ? null : selected}
        lookups={lookups}
        onClose={() => setSelectedId(null)}
        onEditAssignments={setEditing}
        onEditOccurrence={setChanging}
      />
      {changing && (
        <OccurrenceChangeModal
          key={changing.id}
          event={changing}
          lookups={lookups}
          onClose={() => setChanging(null)}
        />
      )}
      {editing && (
        <AssignmentsModal
          key={editing.id}
          event={editing}
          lookups={lookups}
          onClose={() => setEditing(null)}
        />
      )}
      {newEvent && (
        <EventFormModal
          key={`${newEvent.date}-${newEvent.time ?? ''}`}
          lookups={lookups}
          initialDate={newEvent.date}
          initialTime={newEvent.time}
          onClose={() => setNewEvent(null)}
          onSaved={(date) => {
            setNewEvent(null);
            setAnchor(date);
          }}
        />
      )}
    </>
  );
}

/** What the colours of the schedule mean: the services or the leads that have a colour. */
function ScheduleLegend({
  lookups,
  colorBy,
}: {
  lookups: ReturnType<typeof useScheduleLookups>;
  colorBy: ColorBy;
}) {
  const entries = (
    colorBy === 'service'
      ? lookups.serviceTypes.map((type) => ({
          id: type.id,
          name: type.name,
          color: type.calendarColor,
          active: type.isActive,
        }))
      : lookups.staff.map((member) => ({
          id: member.id,
          name: member.displayName,
          color: member.calendarColor,
          active: member.isActive,
        }))
  ).filter((entry) => entry.active && entry.color?.trim());

  return (
    <Group gap="md" wrap="wrap">
      {entries.map((entry) => (
        <Group key={entry.id} gap={6} wrap="nowrap">
          <Box w={10} h={10} style={{ borderRadius: 3, background: entry.color!.trim() }} />
          <Text size="xs" c="var(--app-text-soft)">
            {entry.name}
          </Text>
        </Group>
      ))}
      <Group gap={6} wrap="nowrap">
        <Box w={10} h={10} style={{ borderRadius: 3, background: blockColor }} />
        <Text size="xs" c="var(--app-text-soft)">
          {pl.schedule.kinds.BLOCK}
        </Text>
      </Group>
    </Group>
  );
}
