import { useEffect, useRef, type MouseEvent } from 'react';
import { Box, ScrollArea, Text, Tooltip, UnstyledButton } from '@mantine/core';
import { IconAlertTriangle, IconRepeat } from '@tabler/icons-react';
import { pl } from '@/shared/i18n/pl';
import { useNow } from '@/shared/ui/useNow';
import { layoutDay, type TimedItem } from './eventLayout';
import type { ScheduleEvent } from './scheduleApi';
import { staffingGapsOf } from './scheduleFilters';
import { eventColor, eventTitle, formatTimeRange, type ColorBy } from './scheduleFormat';
import { formatDayShort, formatTime, minutesToTime, toZoned } from './studioTime';
import classes from './TimeGridView.module.css';
import type { ScheduleLookups } from './useScheduleLookups';

const HOUR_HEIGHT = 48;
const DAY_MINUTES = 24 * 60;
/** The hour the grid scrolls to when nothing starts earlier. */
const MORNING_HOUR = 7;

type TimeGridViewProps = {
  days: string[];
  events: ScheduleEvent[];
  lookups: ScheduleLookups;
  colorBy: ColorBy;
  today: string;
  onSelect: (event: ScheduleEvent) => void;
  onShowDay: (day: string) => void;
  onCreateAt: (day: string, time: string) => void;
};

/** Pieces of each event per shown day; an event past midnight continues on the next day. */
function itemsByDay(events: ScheduleEvent[], days: string[], timeZone: string) {
  const byDay = new Map<string, TimedItem<ScheduleEvent>[]>(days.map((day) => [day, []]));
  for (const event of events) {
    const start = toZoned(event.startsAt, timeZone);
    const end = toZoned(event.endsAt, timeZone);
    if (byDay.has(start.date)) {
      const endMinutes = end.date === start.date ? end.minutes : DAY_MINUTES;
      byDay
        .get(start.date)!
        .push({ item: event, start: start.minutes, end: Math.max(endMinutes, start.minutes + 15) });
    }
    if (end.date !== start.date && end.minutes > 0 && byDay.has(end.date)) {
      byDay.get(end.date)!.push({ item: event, start: 0, end: end.minutes });
    }
  }
  return byDay;
}

/** Monday 0 … Sunday 6 of a `YYYY-MM-DD` date. */
function weekdayIndex(day: string): number {
  return (new Date(`${day}T12:00:00Z`).getUTCDay() + 6) % 7;
}

/** Days side by side with an hour scale; overlapping events share the width of their day. */
export function TimeGridView({
  days,
  events,
  lookups,
  colorBy,
  today,
  onSelect,
  onShowDay,
  onCreateAt,
}: TimeGridViewProps) {
  const viewport = useRef<HTMLDivElement>(null);
  const now = toZoned(new Date(useNow()), lookups.timeZone);
  const byDay = itemsByDay(events, days, lookups.timeZone);
  const allItems = [...byDay.values()].flat();
  const earliest = Math.min(...allItems.map((item) => Math.floor(item.start / 60)));
  const firstHour = Math.min(6, earliest);
  const lastHour = Math.max(22, ...allItems.map((item) => Math.ceil(item.end / 60)));
  const hours = Array.from({ length: lastHour - firstHour }, (_, index) => firstHour + index);
  const height = hours.length * HOUR_HEIGHT;
  const columns = `56px repeat(${days.length}, minmax(${days.length > 1 ? 120 : 240}px, 1fr))`;
  const scrollHour = Math.max(firstHour, Math.min(MORNING_HOUR, earliest) - 1);
  const daysKey = days.join();

  // Opens on the morning, or on the first event when one starts earlier.
  useEffect(() => {
    if (viewport.current) {
      viewport.current.scrollTop = (scrollHour - firstHour) * HOUR_HEIGHT;
    }
  }, [daysKey, scrollHour, firstHour]);

  function handleColumnClick(day: string, event: MouseEvent<HTMLDivElement>) {
    if (event.target !== event.currentTarget) {
      return;
    }
    const halfHours = Math.floor((event.nativeEvent.offsetY / HOUR_HEIGHT) * 2);
    onCreateAt(day, minutesToTime(firstHour * 60 + halfHours * 30));
  }

  return (
    <ScrollArea.Autosize
      type="auto"
      mah="max(480px, calc(100vh - 330px))"
      viewportRef={viewport}
      scrollbarSize={8}
    >
      <Box className={classes.grid} style={{ gridTemplateColumns: columns }}>
        <Box className={`${classes.head} ${classes.corner}`} />
        {days.map((day) => (
          <UnstyledButton
            key={day}
            onClick={() => onShowDay(day)}
            aria-label={formatDayShort(day)}
            className={classes.head}
            data-today={day === today || undefined}
          >
            <span className={classes.weekday}>{pl.schedule.weekdaysShort[weekdayIndex(day)]}</span>
            <span className={classes.dayNumber}>{Number(day.slice(8, 10))}</span>
          </UnstyledButton>
        ))}
        <Box className={classes.hours} style={{ height }}>
          {hours.map((hour, index) =>
            index === 0 ? null : (
              <span key={hour} className={classes.hour} style={{ top: index * HOUR_HEIGHT }}>
                {`${String(hour).padStart(2, '0')}:00`}
              </span>
            ),
          )}
        </Box>
        {days.map((day) => (
          <Box
            key={day}
            onClick={(event) => handleColumnClick(day, event)}
            title={pl.schedule.newHere}
            className={classes.column}
            data-today={day === today || undefined}
            data-weekend={weekdayIndex(day) >= 5 || undefined}
            style={{ height, backgroundSize: `100% ${HOUR_HEIGHT}px` }}
          >
            {layoutDay(byDay.get(day) ?? []).map((placed) => (
              <EventBlock
                key={`${placed.item.id}-${placed.start}`}
                event={placed.item}
                lookups={lookups}
                colorBy={colorBy}
                onSelect={onSelect}
                narrow={placed.columns >= 3}
                past={
                  day < now.date || (day === now.date && placed.end <= now.minutes) || undefined
                }
                style={{
                  top: ((placed.start - firstHour * 60) / 60) * HOUR_HEIGHT + 1,
                  height: Math.max(20, ((placed.end - placed.start) / 60) * HOUR_HEIGHT - 2),
                  left: `calc(${(placed.column / placed.columns) * 100}% + 2px)`,
                  width: `calc(${100 / placed.columns}% - 4px)`,
                }}
              />
            ))}
            {day === now.date && now.minutes >= firstHour * 60 && now.minutes <= lastHour * 60 && (
              <span
                className={classes.now}
                style={{ top: ((now.minutes - firstHour * 60) / 60) * HOUR_HEIGHT }}
                aria-hidden
              />
            )}
          </Box>
        ))}
      </Box>
    </ScrollArea.Autosize>
  );
}

type EventBlockProps = {
  event: ScheduleEvent;
  lookups: ScheduleLookups;
  colorBy: ColorBy;
  onSelect: (event: ScheduleEvent) => void;
  /** Shares its day with two or more overlapping events, so only the start time fits. */
  narrow: boolean;
  /** Already over: shown fainter than what is still ahead. */
  past?: true;
  style: { top: number; height: number; left: string; width: string };
};

function EventBlock({ event, lookups, colorBy, onSelect, narrow, past, style }: EventBlockProps) {
  const color = eventColor(event, colorBy, lookups.serviceTypeById, lookups.staffById);
  const title = eventTitle(event);
  const time = formatTimeRange(event.startsAt, event.endsAt, lookups.timeZone);
  const cancelled = event.status === 'CANCELLED';
  // A short event has room for one line only: its start time and title.
  const compact = style.height < 40;
  const gaps = staffingGapsOf(event);
  const staffNames = event.staff.map((member) => member.displayName).join(', ');
  const resourceNames = event.resources.map((resource) => resource.name).join(', ');
  const details = [narrow ? formatTime(event.startsAt, lookups.timeZone) : time, staffNames]
    .filter(Boolean)
    .join(' · ');
  const gapText = gaps.map((gap) => pl.schedule.filters.gapOptions[gap]).join(', ');

  return (
    <Tooltip
      label={[title, time, staffNames, resourceNames, gapText].filter(Boolean).join(' · ')}
      openDelay={400}
      withinPortal
    >
      <UnstyledButton
        onClick={() => onSelect(event)}
        aria-label={`${title}, ${time}`}
        className={classes.event}
        data-block={event.kind === 'BLOCK' || undefined}
        data-cancelled={cancelled || undefined}
        data-gap={(gaps.length > 0 && !cancelled) || undefined}
        data-past={past}
        style={{
          ...style,
          borderLeftColor: color,
          background:
            event.kind === 'BLOCK'
              ? undefined
              : `color-mix(in srgb, ${color} var(--app-tile-tint), var(--mantine-color-body))`,
        }}
      >
        {compact ? (
          <Text className={classes.line} fw={600}>
            {formatTime(event.startsAt, lookups.timeZone)} {title}
          </Text>
        ) : (
          <>
            <div className={classes.titleRow}>
              <Text className={classes.line} fw={600}>
                {title}
              </Text>
              {event.seriesId && (
                <IconRepeat size={12} className={classes.icon} aria-label={pl.schedule.recurring} />
              )}
              {gaps.length > 0 && (
                <IconAlertTriangle size={13} className={classes.gapIcon} aria-label={gapText} />
              )}
            </div>
            <Text className={classes.line} c="dimmed">
              {details}
            </Text>
            {resourceNames && (
              <Text className={classes.line} c="dimmed">
                {resourceNames}
              </Text>
            )}
          </>
        )}
      </UnstyledButton>
    </Tooltip>
  );
}
