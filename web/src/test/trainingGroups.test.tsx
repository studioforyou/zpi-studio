import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, expect, test, vi } from 'vitest';
import type {
  GroupAutoBooking,
  GroupMember,
  GroupSeries,
  TrainingGroup,
} from '@/features/trainings/groups/groupsApi';
import { LegacyTrainingGroupRedirect, LegacyTrainingsRedirect } from '@/app/legacyRedirects';
import { TrainingGroupPage, TrainingGroupsPage } from '@/features/trainings/TrainingsPage';
import { renderWithProviders } from './renderWithProviders';

const poleDance: TrainingGroup = {
  id: 'group-1',
  name: 'Pole dance początkujący wt/czw 18:00',
  serviceTypeId: 'service-pole',
  isActive: true,
  autoBookWeeks: null,
  effectiveAutoBookWeeks: 4,
  memberCount: 2,
  slots: [
    { seriesId: 'series-tue', weekday: 2, localStartTime: '18:00:00', durationMinutes: 60 },
    { seriesId: 'series-thu', weekday: 4, localStartTime: '18:00:00', durationMinutes: 60 },
  ],
  createdAt: '2026-10-01T10:00:00Z',
};

const stretching: TrainingGroup = {
  ...poleDance,
  id: 'group-2',
  name: 'Stretching seniorzy',
  serviceTypeId: 'service-stretch',
  autoBookWeeks: 2,
  effectiveAutoBookWeeks: 2,
  memberCount: 0,
  slots: [],
};

const services = [
  {
    id: 'service-pole',
    name: 'Pole dance – początkujący',
    category: 'GROUP_CLASS',
    isActive: true,
  },
  { id: 'service-stretch', name: 'Stretching', category: 'GROUP_CLASS', isActive: true },
  { id: 'service-pt', name: 'Trening personalny', category: 'PERSONAL_TRAINING', isActive: true },
];

const katarzyna: GroupMember = {
  membershipId: 'membership-1',
  customerId: 'customer-1',
  firstName: 'Katarzyna',
  lastName: 'Wójcik',
  kind: 'ADULT',
  customerActive: true,
  autoBook: true,
  joinedOn: '2026-10-01',
  leftOn: null,
};

const marta: GroupMember = {
  ...katarzyna,
  membershipId: 'membership-2',
  customerId: 'customer-2',
  firstName: 'Marta',
  lastName: 'Zielińska',
  joinedOn: '2026-10-15',
};

const tuesday: GroupSeries = {
  seriesId: 'series-tue',
  title: null,
  weekday: 2,
  localStartTime: '18:00:00',
  durationMinutes: 60,
  intervalWeeks: 1,
  startsOn: '2026-09-01',
  endsOn: null,
  status: 'ACTIVE',
  capacity: 10,
  roomName: 'Sala 1',
  staffName: 'Anna Nowak',
  trainingGroupId: 'group-1',
  trainingGroupName: 'Pole dance początkujący wt/czw 18:00',
};

const friday: GroupSeries = {
  ...tuesday,
  seriesId: 'series-fri',
  weekday: 5,
  trainingGroupId: null,
  trainingGroupName: null,
};

const saturday: GroupSeries = {
  ...tuesday,
  seriesId: 'series-sat',
  weekday: 6,
  trainingGroupId: 'group-9',
  trainingGroupName: 'Pole dance dzieci',
};

const overview: GroupAutoBooking = {
  trainingGroupId: 'group-1',
  isActive: true,
  autoBookWeeks: 4,
  bookUntil: '2026-12-27T12:00:00Z',
  classes: [
    {
      eventId: 'event-1',
      title: null,
      startsAt: '2026-12-01T17:00:00Z',
      status: 'SCHEDULED',
      capacity: 10,
      booked: 8,
    },
    {
      eventId: 'event-2',
      title: null,
      startsAt: '2026-12-03T17:00:00Z',
      status: 'SCHEDULED',
      capacity: 10,
      booked: 10,
    },
  ],
  members: [
    {
      membershipId: 'membership-1',
      customerId: 'customer-1',
      firstName: 'Katarzyna',
      lastName: 'Wójcik',
      autoBook: true,
      joinedOn: '2026-10-01',
      cells: [
        { eventId: 'event-1', state: 'BOOKED', source: 'GROUP_AUTO', reason: null },
        { eventId: 'event-2', state: 'BOOKED', source: 'GROUP_AUTO', reason: null },
      ],
    },
    {
      membershipId: 'membership-2',
      customerId: 'customer-2',
      firstName: 'Marta',
      lastName: 'Zielińska',
      autoBook: true,
      joinedOn: '2026-10-15',
      cells: [
        { eventId: 'event-1', state: 'BOOKED', source: 'SELF', reason: null },
        { eventId: 'event-2', state: 'MISSING', source: null, reason: 'NO_ELIGIBLE_PASS' },
      ],
    },
  ],
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

function problem(status: number, code: string): Response {
  return new Response(JSON.stringify({ status, code, title: code }), {
    status,
    headers: { 'Content-Type': 'application/problem+json' },
  });
}

type Call = { method: string; url: string; body: unknown };
type Write = (call: Call) => Response | undefined;

function mockApi(onWrite: Write = () => undefined) {
  const calls: Call[] = [];
  const fetchMock = vi.fn((url: string, init?: RequestInit) => {
    const method = init?.method ?? 'GET';
    if (method !== 'GET') {
      const call = { method, url, body: init?.body ? JSON.parse(String(init.body)) : null };
      calls.push(call);
      return Promise.resolve(onWrite(call) ?? json({}));
    }
    const path = url.split('?')[0];
    const responses: Record<string, unknown> = {
      '/api/v1/training-groups': {
        items: url.endsWith('isActive=false') ? [] : [poleDance, stretching],
      },
      '/api/v1/training-groups/auto-booking': {
        items: [{ trainingGroupId: 'group-1', membersMissing: 2, missingPlaces: 3 }],
      },
      '/api/v1/training-groups/settings': { autoBookWeeks: 4 },
      '/api/v1/training-groups/group-1': poleDance,
      '/api/v1/training-groups/group-1/members': { items: [katarzyna, marta] },
      '/api/v1/training-groups/group-1/series': { items: [tuesday] },
      '/api/v1/training-groups/group-1/series/candidates': { items: [tuesday, friday, saturday] },
      '/api/v1/training-groups/group-1/auto-booking': overview,
      '/api/v1/service-types': { items: services },
      '/api/v1/studio': { name: 'Studio', timeZone: 'Europe/Warsaw', currency: 'PLN' },
      '/api/v1/customers': {
        items: [
          {
            id: 'customer-3',
            kind: 'ADULT',
            displayName: 'Ewa Dąbrowska',
            email: 'ewa@example.com',
            emailOfGuardian: false,
          },
        ],
      },
    };
    return Promise.resolve(path in responses ? json(responses[path]) : json({}, 404));
  });
  vi.stubGlobal('fetch', fetchMock);
  return calls;
}

function renderAt(entry: string) {
  renderWithProviders(null, {
    routes: [
      { path: '/groups', element: <TrainingGroupsPage /> },
      { path: '/groups/:groupId', element: <TrainingGroupPage /> },
      { path: '/trainings', element: <LegacyTrainingsRedirect /> },
      { path: '/trainings/groups/:groupId', element: <LegacyTrainingGroupRedirect /> },
    ],
    initialEntry: entry,
  });
}

afterEach(() => {
  vi.unstubAllGlobals();
});

test('lists the groups with their classes, horizon and missing bookings', async () => {
  mockApi();
  renderAt('/groups');

  const row = (await screen.findByText('Pole dance początkujący wt/czw 18:00')).closest('tr')!;
  expect(within(row).getByText('wt 18:00, czw 18:00')).toBeInTheDocument();
  expect(within(row).getByText('Pole dance – początkujący')).toBeInTheDocument();
  expect(await within(row).findByText('2 osoby bez zapisu')).toBeInTheDocument();
  expect(within(row).getByText('(domyślnie)')).toBeInTheDocument();

  const other = screen.getByText('Stretching seniorzy').closest('tr')!;
  expect(within(other).getByText('brak podłączonych zajęć')).toBeInTheDocument();
  expect(within(other).getByText('2 tyg.')).toBeInTheDocument();
  expect(within(other).getByText('Brak zajęć')).toBeInTheDocument();
  expect(
    await screen.findByText('Domyślnie system zapisuje członków na 4 tyg. do przodu', {
      exact: false,
    }),
  ).toBeInTheDocument();

  await userEvent.click(screen.getByRole('radio', { name: 'Nieaktywne' }));
  expect(await screen.findByText('Brak grup w tym widoku.')).toBeInTheDocument();
});

test('opens the groups from the addresses of the old trainings page', async () => {
  mockApi();
  renderAt('/trainings?tab=groups');
  expect(await screen.findByRole('heading', { name: 'Stałe grupy', level: 1 })).toBeInTheDocument();
  expect(await screen.findByText('Pole dance początkujący wt/czw 18:00')).toBeInTheDocument();
});

test('opens a group from its old address', async () => {
  mockApi();
  renderAt('/trainings/groups/group-1');
  expect(
    await screen.findByRole('heading', { name: 'Pole dance początkujący wt/czw 18:00', level: 1 }),
  ).toBeInTheDocument();
  expect(screen.getByRole('tab', { name: 'Członkowie (2)' })).toBeInTheDocument();
});

test('creates a group of a group kind of classes with its own horizon', async () => {
  const calls = mockApi(({ method }) =>
    method === 'POST' ? json({ ...stretching, id: 'group-1' }, 201) : undefined,
  );
  renderAt('/groups');

  await userEvent.click(await screen.findByRole('button', { name: 'Nowa grupa' }));
  const dialog = await screen.findByRole('dialog');
  await userEvent.click(within(dialog).getByRole('button', { name: 'Utwórz grupę' }));
  expect(within(dialog).getAllByText('To pole jest wymagane.')).toHaveLength(2);

  await userEvent.type(within(dialog).getByRole('textbox', { name: /^Nazwa/ }), 'Joga poranna');
  await userEvent.click(within(dialog).getByRole('combobox', { name: /^Rodzaj zajęć/ }));
  expect(screen.queryByRole('option', { name: 'Trening personalny', hidden: true })).toBeNull();
  await userEvent.click(await screen.findByRole('option', { name: 'Stretching', hidden: true }));
  const weeks = within(dialog).getByRole('textbox', { name: 'Zapisy automatyczne do przodu' });
  // A value over the limit is not cut down to 12: it blocks creating the group until corrected.
  await userEvent.type(weeks, '13');
  await userEvent.tab();
  expect(weeks).toHaveValue('13');
  await userEvent.click(within(dialog).getByRole('button', { name: 'Utwórz grupę' }));
  expect(within(dialog).getByText('Podaj od 1 do 12 tygodni.')).toBeInTheDocument();
  expect(calls).toEqual([]);

  await userEvent.clear(weeks);
  await userEvent.type(weeks, '6');
  await userEvent.click(within(dialog).getByRole('button', { name: 'Utwórz grupę' }));

  expect(await screen.findByRole('tab', { name: 'Członkowie (2)' })).toBeInTheDocument();
  expect(calls).toEqual([
    {
      method: 'POST',
      url: '/api/v1/training-groups',
      body: { name: 'Joga poranna', autoBookWeeks: 6, serviceTypeId: 'service-stretch' },
    },
  ]);
});

test('shows a taken name next to the field', async () => {
  mockApi(() => problem(409, 'TRAINING_GROUP_NAME_ALREADY_USED'));
  renderAt('/groups/group-1');

  await userEvent.click(await screen.findByRole('button', { name: 'Edytuj' }));
  const dialog = await screen.findByRole('dialog');
  await userEvent.click(within(dialog).getByRole('button', { name: 'Zapisz' }));
  expect(
    await within(dialog).findByText('Inna aktywna grupa ma już taką nazwę.'),
  ).toBeInTheDocument();
});

test('shows members with their upcoming bookings and changes automatic booking', async () => {
  const calls = mockApi();
  renderAt('/groups/group-1');

  expect(await screen.findByText('4 tyg. (domyślnie), do 27.12')).toBeInTheDocument();
  const katarzynaRow = (await screen.findByText('Katarzyna Wójcik')).closest('tr')!;
  expect(await within(katarzynaRow).findByText('2 z 2 zapisane')).toBeInTheDocument();
  const martaRow = screen.getByText('Marta Zielińska').closest('tr')!;
  expect(within(martaRow).getByText('1 z 2 · brak karnetu')).toBeInTheDocument();

  await userEvent.click(
    within(martaRow).getByRole('switch', { name: 'Zapisuj automatycznie: Marta Zielińska' }),
  );
  expect(calls).toContainEqual({
    method: 'PUT',
    url: '/api/v1/training-groups/group-1/members/membership-2',
    body: { autoBook: false },
  });
});

test('removes a member after confirming that automatic places are cancelled', async () => {
  const calls = mockApi();
  renderAt('/groups/group-1');

  const row = (await screen.findByText('Katarzyna Wójcik')).closest('tr')!;
  await within(row).findByText('2 z 2 zapisane');
  await userEvent.click(within(row).getByRole('button', { name: 'Usuń z grupy' }));
  const dialog = await screen.findByRole('dialog', { name: 'Usunąć z grupy: Katarzyna Wójcik?' });
  expect(within(dialog).getByText(/w horyzoncie: 2/)).toBeInTheDocument();
  await userEvent.click(within(dialog).getByRole('button', { name: 'Usuń z grupy' }));

  await vi.waitFor(() =>
    expect(calls).toContainEqual({
      method: 'DELETE',
      url: '/api/v1/training-groups/group-1/members/membership-1',
      body: null,
    }),
  );
});

test('adds a participant to the group', async () => {
  const calls = mockApi(({ method }) => (method === 'POST' ? json(katarzyna, 201) : undefined));
  renderAt('/groups/group-1');

  await userEvent.click(await screen.findByRole('button', { name: 'Dodaj osobę' }));
  const dialog = await screen.findByRole('dialog');
  await userEvent.click(within(dialog).getByRole('button', { name: 'Dodaj do grupy' }));
  expect(within(dialog).getByText('Wybierz osobę.')).toBeInTheDocument();

  await userEvent.click(within(dialog).getByRole('combobox', { name: /^Osoba/ }));
  await userEvent.click(await screen.findByRole('option', { name: /Ewa Dąbrowska/, hidden: true }));
  await userEvent.click(within(dialog).getByRole('checkbox', { name: /Zapisuj automatycznie/ }));
  await userEvent.click(within(dialog).getByRole('button', { name: 'Dodaj do grupy' }));

  await vi.waitFor(() => expect(calls).toHaveLength(1));
  expect(calls[0]).toMatchObject({
    method: 'POST',
    url: '/api/v1/training-groups/group-1/members',
    body: { customerId: 'customer-3', autoBook: false },
  });
  expect((calls[0].body as { joinedOn: string }).joinedOn).toMatch(/^\d{4}-\d{2}-\d{2}$/);
});

test("links and unlinks the group's series", async () => {
  const calls = mockApi(({ method }) =>
    method === 'DELETE' ? new Response(null, { status: 204 }) : json(friday),
  );
  renderAt('/groups/group-1');

  await userEvent.click(await screen.findByRole('tab', { name: 'Zajęcia grupy (1)' }));
  expect(await screen.findByText('Wtorek')).toBeInTheDocument();
  expect(screen.getByText('Sala 1 · Anna Nowak · 10 miejsc')).toBeInTheDocument();
  expect(screen.getByText('co tydzień, bez końca')).toBeInTheDocument();

  await userEvent.click(screen.getByRole('button', { name: 'Podłącz cykl' }));
  const dialog = await screen.findByRole('dialog');
  await userEvent.click(await within(dialog).findByRole('combobox', { name: /^Cykl/ }));
  const taken = await screen.findByRole('option', {
    name: /w grupie: Pole dance dzieci/,
    hidden: true,
  });
  expect(taken).toHaveAttribute('data-combobox-disabled', 'true');
  await userEvent.click(screen.getByRole('option', { name: /^Piątek 18:00–19:00/, hidden: true }));
  await userEvent.click(within(dialog).getByRole('button', { name: 'Podłącz' }));
  await vi.waitFor(() =>
    expect(calls).toContainEqual({
      method: 'PUT',
      url: '/api/v1/training-groups/group-1/series/series-fri',
      body: null,
    }),
  );

  await userEvent.click(screen.getByRole('button', { name: 'Odłącz' }));
  await vi.waitFor(() =>
    expect(calls).toContainEqual({
      method: 'DELETE',
      url: '/api/v1/training-groups/group-1/series/series-tue',
      body: null,
    }),
  );
});

test('shows who is booked on the upcoming classes and why someone is missing', async () => {
  mockApi();
  renderAt('/groups/group-1');

  await userEvent.click(await screen.findByRole('tab', { name: 'Najbliższe terminy' }));
  expect(await screen.findByText('wt 01.12')).toBeInTheDocument();
  expect(screen.getByText('8/10')).toBeInTheDocument();
  expect(screen.getByLabelText('Katarzyna Wójcik, czw 03.12: Zapis z grupy')).toBeInTheDocument();
  expect(
    screen.getByLabelText('Marta Zielińska, wt 01.12: Zapis własny lub przez studio'),
  ).toBeInTheDocument();
  expect(screen.getByLabelText('Marta Zielińska, czw 03.12: brak karnetu')).toBeInTheDocument();
  expect(screen.getByText('Marta Zielińska: 1 bez zapisu (brak karnetu)')).toBeInTheDocument();
});
