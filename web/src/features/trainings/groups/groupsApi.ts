import { apiFetch } from '@/shared/api/apiClient';

export type GroupSlot = {
  seriesId: string;
  weekday: number;
  localStartTime: string;
  durationMinutes: number;
};

export type TrainingGroup = {
  id: string;
  name: string;
  serviceTypeId: string;
  isActive: boolean;
  autoBookWeeks: number | null;
  effectiveAutoBookWeeks: number;
  memberCount: number;
  slots: GroupSlot[];
  createdAt: string;
};

export type GroupInput = {
  name: string;
  autoBookWeeks: number | null;
};

export type CustomerKind = 'ADULT' | 'CHILD';

export type GroupMember = {
  membershipId: string;
  customerId: string;
  firstName: string;
  lastName: string;
  kind: CustomerKind;
  customerActive: boolean;
  autoBook: boolean;
  joinedOn: string;
  leftOn: string | null;
};

export type GroupSeries = {
  seriesId: string;
  title: string | null;
  weekday: number;
  localStartTime: string;
  durationMinutes: number;
  intervalWeeks: number;
  startsOn: string;
  endsOn: string | null;
  status: 'ACTIVE' | 'ENDED';
  capacity: number | null;
  roomName: string | null;
  staffName: string | null;
  trainingGroupId: string | null;
  trainingGroupName: string | null;
};

export type CellState =
  'BOOKED' | 'MISSING' | 'CANCELLED' | 'NOT_BOOKED' | 'NOT_MEMBER' | 'CLASS_CANCELLED';

export type MissingReason =
  | 'CLASS_FULL'
  | 'NO_ELIGIBLE_PASS'
  | 'REQUIRED_DOCUMENTS_MISSING'
  | 'AGE_RESTRICTION'
  | 'SERVICE_TYPE_UNAVAILABLE'
  | 'CUSTOMER_NOT_ACTIVE'
  | 'PENDING';

export type AutoBookingCell = {
  eventId: string;
  state: CellState;
  source: string | null;
  reason: MissingReason | null;
};

export type AutoBookingClass = {
  eventId: string;
  title: string | null;
  startsAt: string;
  status: 'SCHEDULED' | 'COMPLETED' | 'CANCELLED';
  capacity: number | null;
  booked: number;
};

export type AutoBookingMember = {
  membershipId: string;
  customerId: string;
  firstName: string;
  lastName: string;
  autoBook: boolean;
  joinedOn: string;
  cells: AutoBookingCell[];
};

export type GroupAutoBooking = {
  trainingGroupId: string;
  isActive: boolean;
  autoBookWeeks: number;
  bookUntil: string;
  classes: AutoBookingClass[];
  members: AutoBookingMember[];
};

export type AutoBookingSummary = {
  trainingGroupId: string;
  membersMissing: number;
  missingPlaces: number;
};

const base = '/api/v1/training-groups';

export const groupKeys = {
  all: ['training-groups'] as const,
  list: (active: boolean | null) => ['training-groups', 'list', active] as const,
  summaries: ['training-groups', 'auto-booking'] as const,
  settings: ['training-groups', 'settings'] as const,
  detail: (id: string) => ['training-groups', 'detail', id] as const,
  members: (id: string, includeFormer: boolean) =>
    ['training-groups', 'detail', id, 'members', includeFormer] as const,
  series: (id: string) => ['training-groups', 'detail', id, 'series'] as const,
  candidates: (id: string) => ['training-groups', 'detail', id, 'candidates'] as const,
  autoBooking: (id: string) => ['training-groups', 'detail', id, 'auto-booking'] as const,
};

export async function listGroups(active: boolean | null): Promise<TrainingGroup[]> {
  const query = active === null ? '' : `?isActive=${active}`;
  return (await apiFetch<{ items: TrainingGroup[] }>(`${base}${query}`)).items;
}

export async function listAutoBookingSummaries(): Promise<AutoBookingSummary[]> {
  return (await apiFetch<{ items: AutoBookingSummary[] }>(`${base}/auto-booking`)).items;
}

export function getGroup(id: string): Promise<TrainingGroup> {
  return apiFetch<TrainingGroup>(`${base}/${id}`);
}

export function createGroup(input: GroupInput & { serviceTypeId: string }): Promise<TrainingGroup> {
  return apiFetch<TrainingGroup>(base, { method: 'POST', body: input });
}

export function updateGroup(id: string, input: GroupInput): Promise<TrainingGroup> {
  return apiFetch<TrainingGroup>(`${base}/${id}`, { method: 'PUT', body: input });
}

export function changeGroupStatus(id: string, isActive: boolean): Promise<TrainingGroup> {
  return apiFetch<TrainingGroup>(`${base}/${id}/status`, { method: 'PUT', body: { isActive } });
}

export async function listMembers(id: string, includeFormer: boolean): Promise<GroupMember[]> {
  return (
    await apiFetch<{ items: GroupMember[] }>(`${base}/${id}/members?includeFormer=${includeFormer}`)
  ).items;
}

export function addMember(
  id: string,
  input: { customerId: string; joinedOn: string | null; autoBook: boolean },
): Promise<GroupMember> {
  return apiFetch<GroupMember>(`${base}/${id}/members`, { method: 'POST', body: input });
}

export function changeMember(
  id: string,
  membershipId: string,
  autoBook: boolean,
): Promise<GroupMember> {
  return apiFetch<GroupMember>(`${base}/${id}/members/${membershipId}`, {
    method: 'PUT',
    body: { autoBook },
  });
}

export function removeMember(id: string, membershipId: string): Promise<GroupMember> {
  return apiFetch<GroupMember>(`${base}/${id}/members/${membershipId}`, { method: 'DELETE' });
}

export async function listSeries(id: string): Promise<GroupSeries[]> {
  return (await apiFetch<{ items: GroupSeries[] }>(`${base}/${id}/series`)).items;
}

export async function listSeriesCandidates(id: string): Promise<GroupSeries[]> {
  return (await apiFetch<{ items: GroupSeries[] }>(`${base}/${id}/series/candidates`)).items;
}

export function linkSeries(id: string, seriesId: string): Promise<GroupSeries> {
  return apiFetch<GroupSeries>(`${base}/${id}/series/${seriesId}`, { method: 'PUT' });
}

export function unlinkSeries(id: string, seriesId: string): Promise<void> {
  return apiFetch<void>(`${base}/${id}/series/${seriesId}`, { method: 'DELETE' });
}

export function getAutoBooking(id: string): Promise<GroupAutoBooking> {
  return apiFetch<GroupAutoBooking>(`${base}/${id}/auto-booking`);
}

export async function getGroupSettings(): Promise<number> {
  return (await apiFetch<{ autoBookWeeks: number }>(`${base}/settings`)).autoBookWeeks;
}

export async function changeGroupSettings(autoBookWeeks: number): Promise<number> {
  return (
    await apiFetch<{ autoBookWeeks: number }>(`${base}/settings`, {
      method: 'PUT',
      body: { autoBookWeeks },
    })
  ).autoBookWeeks;
}
