# Backend

REST API and business logic of studio4U: a **modular monolith** in Java 21 with Spring Boot 4.1 and Spring Modulith 2.1, backed by PostgreSQL 18 and Flyway. The mobile app and the web panel use the same API.

| Concern | Choice |
| --- | --- |
| Runtime | Java 21, Spring Boot 4.1 (Web MVC), one deployable on Cloud Run |
| Modules | Spring Modulith 2.1: 18 application modules, boundaries verified by a test |
| Persistence | PostgreSQL 18, JPA (`ddl-auto: validate`) and `JdbcClient`, Flyway migrations |
| Security | Spring Security OAuth2 resource server, Firebase ID tokens, roles and fine-grained permissions from the database |
| API | JSON under `/api/v1`, errors as Problem Details with stable codes, OpenAPI with Swagger UI |
| Integrations | Firebase Admin SDK (users, FCM push), Brevo (e-mail), Cloud Storage (attachments), iCalendar feeds |
| Tests | JUnit, Spring Boot Test, Testcontainers PostgreSQL, Spring Modulith architecture test |

## Architecture

### Modules

Every direct subpackage of `studioforyou.pl.backend` is a module with an `@ApplicationModule` declaration. A module owns its tables and exposes public types (ports, records, events) in its base package; everything in `internal` is private. Other modules use those contracts or listen to events, never another module's repositories.

```mermaid
flowchart TB
    subgraph people["People and access"]
        identity
        customer
        staff
    end
    subgraph offer["Offer"]
        offering
        trainings
        configuration
    end
    subgraph operations["Daily operations"]
        scheduling
        booking
        membership
        documents
    end
    subgraph engagement["Communication and reporting"]
        communication
        reporting
        integrations
        payments
    end
    subgraph technical["Technical"]
        files
        audit
        shared
        system
    end

    booking --> scheduling
    booking --> membership
    booking --> documents
    booking --> offering
    booking --> customer
    scheduling --> staff
    scheduling --> offering
    membership --> offering
    membership --> customer
    trainings --> scheduling
    payments --> membership
    communication --> booking
    communication --> files
    reporting --> booking
    reporting --> scheduling
    reporting --> membership
    integrations --> booking
    integrations --> scheduling
    identity --> customer
    identity --> staff
    offering --> configuration
```

The diagram shows the main dependencies only. Most modules also use `shared` (API types, authentication port) and `configuration` (studio time zone, booking policies), and several write to `audit`. The full list is in [Backend modules](https://github.com/studioforyou/zpi-studio/wiki/Backend-modules).

| Module | Responsibility |
| --- | --- |
| `identity` | Accounts, Firebase UID mapping, invitations, statuses, roles and permissions |
| `customer` | Participants, children and guardians, trainer assignments |
| `staff` | Staff profiles, qualifications, availability, time off |
| `offering` | Service types, pass products and price variants |
| `trainings` | Fixed groups, trainee cards and health notes |
| `scheduling` | Rooms, one-off and recurring events, staff assignment, substitutions |
| `booking` | Reservations, waiting list, attendance, cancellations, disputes |
| `membership` | Customer passes, pass ledger, suspensions, make-up credits |
| `documents` | Versioned documents, required consents, acceptances |
| `communication` | Conversations and attachments, announcements, notifications and push |
| `payments` | Pass orders and the simulated payment |
| `reporting` | Reports and monthly trainer settlements |
| `integrations` | Private iCalendar feeds for external calendars |
| `configuration` | Studio settings, time zone, inherited booking policies |
| `files` | File metadata and storage (local or GCS) |
| `audit` | Audit log of selected operations |
| `shared`, `system` | Common API types and error handling; health ping |

The four central questions are split on purpose: **what** the studio offers (`offering`, `trainings`), **when and where** it happens (`scheduling`), **who** takes part (`booking`) and **what pays for it** (`membership`).

### Request flow

```mermaid
sequenceDiagram
    autonumber
    participant App as Mobile app / web panel
    participant FB as Firebase Auth
    participant Sec as Spring Security
    participant Id as identity
    participant Mod as Module service
    participant DB as PostgreSQL
    participant Ev as Event listeners

    App->>FB: sign in (e-mail, password)
    FB-->>App: ID token (JWT)
    App->>Sec: REST call, Authorization: Bearer token
    Sec->>Sec: verify signature, issuer, audience, expiry
    Sec->>Id: map Firebase UID to account (identity_link)
    Id-->>Sec: status, roles, permissions
    Sec->>Mod: authenticated request
    Mod->>DB: business rules and writes in one transaction
    Mod-->>App: DTO or Problem Details error
    DB-->>Ev: after commit: domain events
    Ev->>Ev: notifications (push, inbox), retried on failure
```

- Controllers return DTOs, never JPA entities. Errors use `application/problem+json` with a stable `code` ([error codes](https://github.com/studioforyou/zpi-studio/wiki/API-Error-codes)).
- Concurrent changes are guarded by row locks, partial unique indexes and an entity `version` (`409 VERSION_CONFLICT`). Booking locks in a fixed order: event, reservations, waiting list, passes.
- Time is stored as UTC instants; days, reports and recurring rules use the studio's time zone.

### Events and background work

Modules publish domain events in their own transaction. Spring Modulith stores each publication in `event_publication`, so a listener that fails after the commit is delivered again later. Push notifications therefore never fail the user's request, and a deduplication key keeps them single.

Cloud Run scales to zero, so timed work is triggered from outside: Cloud Scheduler calls `POST /internal/jobs/notifications/run` every 5 minutes with a Google OIDC token. The `/internal/**` path has its own security chain that accepts only that service account. One run sends due class and pass reminders, retries failed pushes and re-delivers unfinished events. Locally, `JOBS_LOCAL_SCHEDULER_ENABLED=true` runs the same job inside the application.

### Integrations

| Integration | Switch | Local default |
| --- | --- | --- |
| Push (FCM) | `PUSH_PROVIDER=LOG \| FCM` | `LOG` writes pushes to the log |
| E-mail (Brevo) | `MAIL_PROVIDER=LOG \| BREVO` | `LOG` writes e-mails to the log |
| File storage | `FILE_STORAGE_PROVIDER=LOCAL \| GCS` | `LOCAL` in the `backend_files` volume |
| Calendar feeds | `CALENDAR_FEED_BASE_URL` | iCalendar feed per account for Google and Apple Calendar |

## Database

PostgreSQL 18 with one shared schema (75 tables). Each table belongs to one module. Flyway applies `db/migration` at start-up and loads test data from `db/seed` on the `dev` and `stage` profiles. See the [database README](src/main/resources/db/README.md) for the entity diagram and migration rules.

## Source layout

```
src/main/java/studioforyou/pl/backend/
  BackendApplication.java
  <module>/            public contracts: ports, records, events
  <module>/internal/   controllers, services, entities, repositories
src/main/resources/
  application.yml      configuration, read from environment variables
  db/migration/        Flyway versioned migrations (V1..V32)
  db/seed/             repeatable dev/stage test data
src/test/java/         integration tests and the module architecture test
```

## Environments

| | dev (Docker Compose) | staging (Cloud Run) |
| --- | --- | --- |
| Profile | `dev` + seed data | `stage` + seed data |
| Database | local PostgreSQL 18 container | Cloud SQL, private IP |
| Firebase project | `studioforyou-dev` | `studioforyou-stage` |
| E-mail / push | `LOG` / `LOG` (written to the log) | `BREVO` / `FCM` (really sent) |
| Attachments | `LOCAL` volume | `GCS` bucket |
| Timed jobs | in-process every 5 min | Cloud Scheduler every 5 min |
| Configuration | `.env`, `docker-compose.yml` | Terraform sets the variables, secrets from Secret Manager |
| Deployment | `docker compose up -d --build` | GitHub Actions after a merge to `main` |

All settings come from environment variables read in `application.yml`. Full comparison with diagrams: [main README](../README.md#environments); stage resources: [infrastructure](../infrastructure/README.md).

## Local development

Requirements: Docker with Compose v2. JDK 21 is needed only to run the backend from an IDE or run tests (the Maven Wrapper downloads Maven).

From the repository root:

```sh
cp .env.example .env              # database user, FIREBASE_PROJECT_ID, providers
docker compose up -d --build      # PostgreSQL + backend, dev profile with seed data
```

| Address | Purpose |
| --- | --- |
| `http://localhost:8080/api/ping` | Connection check |
| `http://localhost:8080/actuator/health` | Health check |
| `http://localhost:8080/swagger-ui/index.html` | Swagger UI |
| `http://localhost:8080/v3/api-docs` | OpenAPI document |

Accepting invitations and real push need a Firebase Admin key in `secrets/firebase-admin.json`. Running from an IDE, user accounts and all environment variables: [Local development](https://github.com/studioforyou/zpi-studio/wiki/Local-development).

## Tests

From `backend/` (on Windows use `.\mvnw.cmd`):

```sh
./mvnw -B -Dtest=ModuleArchitectureTest test   # module boundaries only, no Docker needed
./mvnw -B clean verify                          # all tests, needs a running Docker engine
```

Integration tests start disposable PostgreSQL databases with Testcontainers. `ModuleArchitectureTest` checks that all 18 modules are detected and that there are no forbidden dependencies or cycles. CI runs `./mvnw -B verify`, builds the Docker image and checks migration numbering (`scripts/check_db_numbering.py`).

## Further reading

- [Architecture](https://github.com/studioforyou/zpi-studio/wiki/Architecture) and [architecture decisions](https://github.com/studioforyou/zpi-studio/wiki/ADR-Decisions)
- [Backend modules](https://github.com/studioforyou/zpi-studio/wiki/Backend-modules), [module contracts](https://github.com/studioforyou/zpi-studio/wiki/Module-contracts) and [workflows](https://github.com/studioforyou/zpi-studio/wiki/Module-workflows)
- [API conventions](https://github.com/studioforyou/zpi-studio/wiki/API-Convention) and [API catalogue](https://github.com/studioforyou/zpi-studio/wiki/API-catalogue)
- [Notifications](https://github.com/studioforyou/zpi-studio/wiki/Notifications), [security](https://github.com/studioforyou/zpi-studio/wiki/Security), [operations](https://github.com/studioforyou/zpi-studio/wiki/Operations)
