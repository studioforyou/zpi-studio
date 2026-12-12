import { useState, type ReactNode } from 'react';
import { Alert, Badge, Box, Button, Drawer, Group, Modal, Paper, Stack, Text } from '@mantine/core';
import {
  IconArrowBackUp,
  IconCalendarOff,
  IconCalendarTime,
  IconRepeat,
  IconUserCog,
} from '@tabler/icons-react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { pl } from '@/shared/i18n/pl';
import { EventAttendanceSection } from './EventAttendanceSection';
import { EventHistorySection } from './EventHistorySection';
import { CancelStudioEventModal } from './CancelStudioEventModal';
import { EventAutoCancellationSection } from './EventAutoCancellationSection';
import { EventReservationsSection } from './EventReservationsSection';
import {
  getRecurrenceSeries,
  plannableKinds,
  restoreEventSeries,
  scheduleKeys,
  type ScheduleEvent,
} from './scheduleApi';
import {
  eventTitle,
  formatDateTime,
  formatTimeRange,
  scheduleErrorMessage,
} from './scheduleFormat';
import { formatDate, formatDayLong, toZoned } from './studioTime';
import classes from './EventDetailsDrawer.module.css';
import type { ScheduleLookups } from './useScheduleLookups';

type EventDetailsDrawerProps = {
  /** The shown event; `null` keeps the drawer closed. */
  event: ScheduleEvent | null;
  lookups: ScheduleLookups;
  onClose: () => void;
  onEditAssignments: (event: ScheduleEvent) => void;
  /** Opens the change of this one event, e.g. a single occurrence of a series. */
  onEditOccurrence: (event: ScheduleEvent) => void;
};

function hasStarted(event: ScheduleEvent): boolean {
  return new Date(event.startsAt).getTime() <= Date.now();
}

/** Whether the time, name and capacity of the event can be changed in the panel. */
function isChangeable(event: ScheduleEvent): boolean {
  return (
    event.status === 'SCHEDULED' &&
    (plannableKinds as readonly string[]).includes(event.kind) &&
    !hasStarted(event)
  );
}

const statusColors = { SCHEDULED: 'brand', COMPLETED: 'green', CANCELLED: 'gray' } as const;

/**
 * Places of a scheduled group class are booked and cancelled until it starts; from then on its
 * participants' attendance is shown instead.
 */
function managesBookings(event: ScheduleEvent): boolean {
  return (
    event.kind === 'CLASS' &&
    event.serviceTypeId !== null &&
    event.status === 'SCHEDULED' &&
    new Date(event.startsAt).getTime() > Date.now()
  );
}

export function EventDetailsDrawer({
  event,
  lookups,
  onClose,
  onEditAssignments,
  onEditOccurrence,
}: EventDetailsDrawerProps) {
  const texts = pl.schedule;
  const queryClient = useQueryClient();
  const [confirmRestore, setConfirmRestore] = useState(false);
  const [cancelEvent, setCancelEvent] = useState(false);
  const restore = useMutation({
    mutationFn: (target: ScheduleEvent) => restoreEventSeries(target.id, target.version),
    onSuccess: async () => {
      setConfirmRestore(false);
      await queryClient.invalidateQueries({ queryKey: scheduleKeys.all });
    },
  });
  const moved = event?.seriesChange?.usualStartsAt ?? null;
  const seriesId = event?.seriesId ?? null;
  const series = useQuery({
    queryKey: scheduleKeys.series(seriesId ?? ''),
    queryFn: () => getRecurrenceSeries(seriesId!),
    enabled: seriesId !== null,
  });

  return (
    <Drawer
      opened={event !== null}
      onClose={onClose}
      position="right"
      size={600}
      padding="lg"
      title={
        event ? (
          <Text component="span" fw={700} size="xl">
            {eventTitle(event)}
          </Text>
        ) : (
          ''
        )
      }
    >
      {event && (
        <Stack gap="lg">
          <CancelStudioEventModal
            target={
              cancelEvent
                ? {
                    id: event.id,
                    version: event.version,
                    title: eventTitle(event),
                    kind: event.kind,
                  }
                : null
            }
            onClose={() => setCancelEvent(false)}
            onCancelled={onClose}
          />
          <Group gap="xs">
            <Badge>{texts.kinds[event.kind]}</Badge>
            <Badge color={statusColors[event.status]}>{texts.statuses[event.status]}</Badge>
            <Badge color="gray" variant="outline">
              {texts.visibilities[event.visibility]}
            </Badge>
            {event.seriesId && (
              <Badge color="grape" leftSection={<IconRepeat size={12} />}>
                {event.isSeriesException ? texts.exception : texts.recurring}
              </Badge>
            )}
          </Group>
          <Box className={classes.details}>
            <Detail label={texts.details.when}>
              <Text size="sm">{formatDayLong(toZoned(event.startsAt, lookups.timeZone).date)}</Text>
              <Text size="sm" fw={600}>
                {formatTimeRange(event.startsAt, event.endsAt, lookups.timeZone)}
              </Text>
            </Detail>
            {moved && (
              <Detail label={texts.details.originalTime}>
                <Text size="sm" c="grape.7" td="line-through">
                  {formatDateTime(moved, lookups.timeZone)}
                </Text>
              </Detail>
            )}
            {event.serviceTypeName && (
              <Detail label={texts.details.service}>
                <Text size="sm">{event.serviceTypeName}</Text>
              </Detail>
            )}
            {event.kind !== 'BLOCK' && event.kind !== 'CONSULTATION' && (
              <Detail label={texts.details.capacity}>
                <Text size="sm">{texts.capacity(event.capacity)}</Text>
              </Detail>
            )}
            {event.kind !== 'BLOCK' && (
              <Detail
                label={
                  event.kind === 'CONSULTATION'
                    ? texts.consultation.assignedTrainer
                    : texts.details.staff
                }
              >
                {event.staff.length === 0 ? (
                  <Text size="sm" c={event.kind === 'CONSULTATION' ? 'dimmed' : 'red.7'} fw={600}>
                    {event.kind === 'CONSULTATION'
                      ? texts.consultation.noTrainer
                      : texts.details.none}
                  </Text>
                ) : (
                  event.staff.map((member) => (
                    <Text size="sm" key={member.staffId}>
                      {member.displayName ?? texts.unknownStaff}
                      {event.kind !== 'CONSULTATION' && ` — ${texts.roles[member.role]}`}
                    </Text>
                  ))
                )}
              </Detail>
            )}
            {event.seriesChange?.usualInstructors && (
              <Detail label={texts.details.usualStaff}>
                <Text size="sm" c="grape.7" td="line-through">
                  {event.seriesChange.usualInstructors.join(', ')}
                </Text>
              </Detail>
            )}
            <Detail
              label={
                event.kind === 'CONSULTATION' ? texts.consultation.room : texts.details.resources
              }
            >
              {event.resources.length === 0 ? (
                <Text size="sm" c={event.kind === 'BLOCK' ? 'dimmed' : 'red.7'} fw={600}>
                  {texts.details.none}
                </Text>
              ) : (
                event.resources.map((resource) => (
                  <Text size="sm" key={resource.resourceId}>
                    {resource.name}{' '}
                    <Text span size="sm" c="dimmed">
                      ({resource.blocksWholeRoom ? texts.wholeRoom : texts.sharedRoom})
                    </Text>
                  </Text>
                ))
              )}
            </Detail>
            {event.seriesChange?.usualRooms && (
              <Detail label={texts.details.usualResources}>
                <Text size="sm" c="grape.7" td="line-through">
                  {event.seriesChange.usualRooms.join(', ')}
                </Text>
              </Detail>
            )}
            {event.seriesId && series.data && (
              <Detail label={texts.details.series}>
                <Text size="sm">
                  {texts.details.seriesRule(
                    texts.weekdaysLong[series.data.weekday - 1],
                    series.data.localStartTime.slice(0, 5),
                    series.data.intervalWeeks,
                  )}
                </Text>
                <Text size="sm" c="dimmed">
                  {texts.details.seriesRange(
                    formatDate(series.data.startsOn),
                    series.data.endsOn ? formatDate(series.data.endsOn) : null,
                  )}
                  , {texts.details.seriesCount(series.data.occurrenceCount)}
                </Text>
                {event.isSeriesException && (
                  <Text size="sm" c="grape.7">
                    {texts.details.exceptionNote}
                  </Text>
                )}
              </Detail>
            )}
            {event.guestName && (
              <Detail label={texts.details.guest}>
                <Text size="sm">{event.guestName}</Text>
              </Detail>
            )}
            {event.cancelReason && (
              <Detail label={texts.details.cancelReason}>
                <Text size="sm">{event.cancelReason}</Text>
              </Detail>
            )}
            {event.blockReason && (
              <Detail label={texts.details.blockReason}>
                <Text size="sm">{event.blockReason}</Text>
              </Detail>
            )}
          </Box>
          {event.status === 'SCHEDULED' ? (
            <Stack gap="xs">
              <Group gap="xs">
                {isChangeable(event) && (
                  <Button
                    leftSection={<IconCalendarTime size={16} />}
                    onClick={() => onEditOccurrence(event)}
                  >
                    {event.seriesId ? texts.details.editOccurrence : texts.details.editEvent}
                  </Button>
                )}
                {event.kind !== 'CONSULTATION' && (
                  <Button
                    variant={isChangeable(event) ? 'default' : 'filled'}
                    leftSection={<IconUserCog size={16} />}
                    onClick={() => onEditAssignments(event)}
                  >
                    {texts.details.editAssignments}
                  </Button>
                )}
                {isChangeable(event) && event.isSeriesException && (
                  <Button
                    variant="subtle"
                    color="grape"
                    leftSection={<IconArrowBackUp size={16} />}
                    onClick={() => setConfirmRestore(true)}
                  >
                    {texts.details.restoreSeries}
                  </Button>
                )}
                {isChangeable(event) && (
                  <Button
                    variant="subtle"
                    color="red"
                    leftSection={<IconCalendarOff size={16} />}
                    onClick={() => setCancelEvent(true)}
                  >
                    {event.kind === 'CONSULTATION'
                      ? texts.consultation.cancel
                      : pl.substitutions.cancelEvent}
                  </Button>
                )}
              </Group>
              {hasStarted(event) && (
                <Text size="xs" c="dimmed">
                  {texts.details.started}
                </Text>
              )}
              {restore.isError && !confirmRestore && (
                <Alert color="red">{scheduleErrorMessage(restore.error)}</Alert>
              )}
            </Stack>
          ) : event.kind !== 'CONSULTATION' ? (
            <Alert color="gray">{texts.details.notEditable}</Alert>
          ) : null}
          {event.kind !== 'BLOCK' && event.kind !== 'CONSULTATION' && (
            <>
              {managesBookings(event) ? (
                <>
                  <Paper withBorder p="md" radius="md">
                    <EventReservationsSection event={event} />
                  </Paper>
                  <Paper withBorder p="md" radius="md">
                    <EventAutoCancellationSection event={event} lookups={lookups} />
                  </Paper>
                </>
              ) : (
                <Paper withBorder p="md" radius="md">
                  <EventAttendanceSection event={event} timeZone={lookups.timeZone} />
                </Paper>
              )}
            </>
          )}
          <EventHistorySection key={event.id} eventId={event.id} timeZone={lookups.timeZone} />
        </Stack>
      )}
      {event && confirmRestore && (
        <Modal
          opened
          onClose={() => setConfirmRestore(false)}
          title={texts.restore.title}
          size="sm"
          zIndex={400}
        >
          <Stack>
            <Text size="sm">
              {texts.restore.body(formatDateTime(moved ?? event.startsAt, lookups.timeZone))}
            </Text>
            {restore.isError && <Alert color="red">{scheduleErrorMessage(restore.error)}</Alert>}
            <Group justify="flex-end">
              <Button variant="default" onClick={() => setConfirmRestore(false)}>
                {texts.restore.cancel}
              </Button>
              <Button
                color="grape"
                loading={restore.isPending}
                onClick={() => restore.mutate(event)}
              >
                {texts.restore.confirm}
              </Button>
            </Group>
          </Stack>
        </Modal>
      )}
    </Drawer>
  );
}

function Detail({ label, children }: { label: string; children: ReactNode }) {
  return (
    <>
      <Text size="sm" c="dimmed">
        {label}
      </Text>
      <div>{children}</div>
    </>
  );
}
