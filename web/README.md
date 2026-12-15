# Web panel

Administration panel of studio4U for the studio's administrators: timetable, people, passes and settlements, communication, reports and studio settings. Built with React 19, TypeScript, Vite and Mantine. Clients and trainers use the [mobile app](../mobile/README.md).

## Screenshots

**Dashboard:** what waits for a decision, today's schedule and the coming week.

<img src="../docs/images/web/dashboard.png" alt="Dashboard" width="900">

**Schedule:** every event of the studio in a day, week, month or list view, with filters.

<img src="../docs/images/web/schedule.png" alt="Schedule" width="900">

**Reports:** attendance, occupancy, no-shows, cancellations and sales.

<img src="../docs/images/web/reports.png" alt="Reports overview" width="900">

## What it does

The panel is in Polish; the Polish menu labels are given in parentheses.

| Sidebar group                                    | Pages                                                                                            |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| Dashboard (_Pulpit_)                             | Decisions waiting (substitutions, time off, disputes), today's schedule, gaps in the coming week |
| Planning (_Planowanie_)                          | Schedule, substitutions, trainers' time off                                                      |
| People (_Ludzie_)                                | Clients, staff, fixed groups                                                                     |
| Passes and settlements (_Karnety i rozliczenia_) | Client passes, personal-training disputes, trainer settlements                                   |
| Communication (_Komunikacja_)                    | Announcements, automatic notifications, sending history                                          |
| Reports (_Raporty_)                              | Overview, classes and attendance, client activity, trainer hours, sales                          |
| Offer (_Oferta_)                                 | Class types, pass price list, make-up rules                                                      |
| Studio settings (_Ustawienia studia_)            | Rooms, roles and permissions, account change history                                             |

The navigation lives in `src/app/layout/navigation.ts`. Page-by-page description: [Admin application](https://github.com/studioforyou/zpi-studio/wiki/Admin-application).

## Architecture

```mermaid
flowchart LR
    subgraph Browser
        R["React Router<br/>routes, breadcrumbs"] --> F["features/*<br/>pages per module"]
        F --> Q["TanStack Query<br/>server state, cache"]
        Q --> C["shared/api<br/>apiFetch + ApiError"]
        AU["Firebase Auth"] --> C
    end
    C -- "/api/... + Bearer ID token" --> V["Vite dev server<br/>or reverse proxy"]
    V --> B["Backend :8080"]
```

- **Server state:** TanStack Query. Mutations update or invalidate query keys; automatic retries and refetch on focus are off.
- **API access:** only through `src/shared/api`. Requests use relative paths (`/api/...`), so a deployment must route `/api` to the backend on the same domain. `application/problem+json` errors become `ApiError` with the backend's code.
- **Authentication:** Firebase e-mail and password sign-in, then `GET /api/v1/me`. Only an `ACTIVE` account with the `ADMIN` role may use the panel; any other is signed out. A `401` logs the user out.
- **Look:** Mantine theme in `src/app/theme.ts` with the studio teal, Inter font, Tabler icons, light and dark schemes driven by `--app-*` CSS variables shared with the mobile palette.
- **Texts:** Polish only, all in `src/shared/i18n/pl.ts`.

```
src/
  app/        providers, router, layout and navigation, dashboard, people profiles, theme
  features/   accounts, auth, communication, disputes, invitations, passes,
              schedule, staff, statistics, system, trainings
  shared/     api client, config, i18n, UI components
  test/       Vitest and Testing Library tests
```

Modules in `features/` never import from each other; only `app/` composes them, and shared code goes to `shared/`.

## Getting started

Requirements: Node.js 24 (`.nvmrc`) and npm, and a running [backend](../backend/README.md#local-development).

```sh
npm install
cp .env.example.dev .env.dev.local
cp .env.example.staging .env.staging.local
npm run dev            # http://localhost:5173, backend on your machine
npm run dev:staging    # backend on stage
```

| Variable           | File                                                  | Meaning                                                                                                        |
| ------------------ | ----------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| `API_PROXY_TARGET` | `.env.<mode>.local` (git-ignored)                     | Where the Vite dev server forwards `/api` and `/actuator`                                                      |
| `VITE_FIREBASE_*`  | `.env.dev`, `.env.staging` (committed, public values) | Firebase web app of `studioforyou-dev` or `studioforyou-stage`; must match the backend's `FIREBASE_PROJECT_ID` |

Test administrator: `beata.lis@seed.studioforyou.pl` (needs a Firebase user with UID `seed-uid-beata-lis`). To sign in as yourself, create a Firebase user and an `ADMIN` account with `scripts/db/create_dev_account.sql`. The sidebar footer and the system status page show the environment and check the backend connection.

## Scripts

```sh
npm run lint          # oxlint
npm run typecheck     # tsc
npm test              # Vitest
npm run format        # Prettier (CI runs format:check)
npm run build         # production bundle for staging
```

CI runs lint, format check, type check, tests and build on every pull request that changes `web/`. API contract: [API conventions](https://github.com/studioforyou/zpi-studio/wiki/API-Convention) and [error codes](https://github.com/studioforyou/zpi-studio/wiki/API-Error-codes).
