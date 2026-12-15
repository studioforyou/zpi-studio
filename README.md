# studio4U

studio4U is a management system for a training studio. Clients book classes for themselves and their children, buy passes and talk to their trainers in a mobile app. Trainers run their schedule, trainees, attendance and substitutions in the same app. The studio administrator manages the offer, the timetable, accounts, passes, communication and reports in a web panel.

<p align="center">
  <img src="docs/images/mobile/client-classes.png" alt="Client: classes" width="200">
  <img src="docs/images/mobile/trainer-schedule.png" alt="Trainer: schedule" width="200">
</p>
<p align="center">
  <img src="docs/images/web/dashboard.png" alt="Admin panel: dashboard" width="820">
</p>

## How it fits together

```mermaid
flowchart LR
    C["Client / guardian<br/>Trainer"] --> M["Mobile app<br/>Flutter"]
    A["Studio administrator"] --> W["Web panel<br/>React"]
    M -- "sign-in" --> F["Firebase<br/>Authentication"]
    W -- "sign-in" --> F
    M -- "REST + Firebase ID token" --> B["Backend<br/>Spring Boot modular monolith"]
    W -- "REST + Firebase ID token" --> B
    B --> D[("PostgreSQL")]
    B --> S["File storage<br/>local / private GCS"]
    B --> P["Firebase Cloud<br/>Messaging"]
    P -. "push" .-> M
    B --> E["E-mail<br/>Brevo"]
    J["Cloud Scheduler"] -- "OIDC, every 5 min" --> B
```

- **One backend for both clients.** Both apps call the same REST API. Firebase only proves who the user is; the backend maps the Firebase UID to a local account and decides what it may do (status, roles, permissions, guardianship of a child's profile).
- **Modular monolith.** The backend is a single Spring Boot application split into 18 Spring Modulith modules with their own tables and public contracts. One process and one database keep booking, pass accounting and the timetable consistent in single transactions.
- **Events instead of direct calls for side effects.** Modules publish domain events; notifications are sent after the commit, and unfinished deliveries are retried from the event publication registry.
- **Serverless deployment.** The backend runs on Cloud Run with Cloud SQL (PostgreSQL 18) on a private network. Timed work (reminders, retries) is triggered by Cloud Scheduler, because Cloud Run has no CPU between requests.

## Tech stack

| Part | Stack |
| --- | --- |
| [backend/](backend/README.md) | Java 21, Spring Boot 4.1, Spring Modulith 2.1, Spring Security (OAuth2 resource server), JPA and JdbcClient, Flyway, springdoc OpenAPI, Testcontainers |
| [mobile/](mobile/README.md) | Flutter 3.47 (Dart 3.13), Riverpod, GoRouter, Dio, Firebase Auth and Messaging |
| [web/](web/README.md) | React 19, TypeScript, Vite, Mantine, TanStack Query, React Router, Firebase Auth, Vitest |
| [infrastructure/](infrastructure/README.md) | Terraform on Google Cloud: Cloud Run, Cloud SQL, Cloud Storage, Secret Manager, Artifact Registry, Cloud Scheduler |
| CI/CD | GitHub Actions: backend, web and mobile checks on every pull request, backend deployment to stage |

## Repository

| Directory | Contents |
| --- | --- |
| [backend/](backend/README.md) | REST API, business rules, database migrations and seeds, tests |
| [backend/.../db/](backend/src/main/resources/db/README.md) | Database model, migrations and test data |
| [mobile/](mobile/README.md) | Mobile app for clients, guardians and trainers |
| [web/](web/README.md) | Administration panel |
| [infrastructure/](infrastructure/README.md) | Cloud environment as code |
| [scripts/](scripts/README.md) | Development and database helpers |
| [docs/](docs/README.md) | Workflow, naming conventions, Definition of Done, images |

## Environments

The same code runs in two environments. **dev** runs on a developer's computer with Docker Compose; **staging** runs in Google Cloud and is deployed automatically after every merge of backend changes to `main`. There is no production environment yet; it can be created from the same Terraform module.

| | dev (local) | staging (cloud) |
| --- | --- | --- |
| Backend | Docker Compose container (or IDE), `http://localhost:8080` | Cloud Run `zpi-backend-stage`, 0 to 2 instances, region `europe-central2` (Warsaw) |
| Database | PostgreSQL 18 container, volume `postgres_data` | Cloud SQL PostgreSQL 18, private IP only |
| Spring profile and data | `dev` with seed test data | `stage` with the same seed test data |
| Sign-in | Firebase project `studioforyou-dev` | Firebase project `studioforyou-stage` |
| E-mail | `LOG`: written to the backend log | `BREVO`: real e-mails |
| Push | `LOG` by default (`FCM` optional) | `FCM`: real push notifications |
| Attachments | `LOCAL`: volume `backend_files` | `GCS`: private Cloud Storage bucket |
| Scheduled jobs | Inside the backend every 5 min (`JOBS_LOCAL_SCHEDULER_ENABLED`) | Cloud Scheduler calls `/internal/jobs/notifications/run` every 5 min |
| Secrets | `.env` and `secrets/firebase-admin.json` (git-ignored) | Secret Manager, service accounts without keys |
| Deployment | `docker compose up -d --build` | GitHub Actions builds the image and deploys it to Cloud Run (Workload Identity Federation) |
| Web panel | `npm run dev`, Vite proxies `/api` to localhost | `npm run dev:staging` or a build with `/api` routed to the stage backend |
| Mobile app | `env/dev.json`, emulator reaches the host at `10.0.2.2` | `env/staging.json` with the stage HTTPS address |

In dev nothing leaves the computer except sign-in, so any scenario can be tried without sending e-mails or pushes to real people.

```mermaid
flowchart LR
    subgraph PC["Developer's computer: clients"]
        MA["Mobile app<br/>Android emulator"]
        WP["Web panel<br/>Vite dev server"]
    end
    subgraph DC["Developer's computer: Docker Compose"]
        BE["Backend<br/>profile dev, seed data"]
        PG[("PostgreSQL 18")]
    end
    FD["Firebase<br/>studioforyou-dev"]
    MA -- "REST" --> BE
    WP -- "REST via proxy" --> BE
    BE -- "SQL" --> PG
    MA -. "sign-in" .-> FD
    WP -. "sign-in" .-> FD
```

```mermaid
flowchart LR
    Users["Mobile app, web panel"] -- "HTTPS, REST" --> CR
    Users -. "sign-in" .-> FS["Firebase<br/>studioforyou-stage<br/>Auth, FCM"]
    GH["GitHub Actions<br/>tests and deploy"] -- "image after merge" --> AR["Artifact Registry"]
    TF["Terraform"] -. "creates" .-> GCP
    subgraph GCP["Google Cloud, europe-central2"]
        AR --> CR["Cloud Run<br/>backend, 0-2 instances"]
        CS["Cloud Scheduler<br/>every 5 min"] --> CR
        CR --> SQL[("Cloud SQL<br/>PostgreSQL, private")]
        CR --> SM["Secret Manager"]
        CR --> GCS["Cloud Storage<br/>attachments"]
    end
    CR --> FS
    CR --> BR["Brevo<br/>e-mail"]
```

## Quick start (dev)

Full instructions: [Local development](https://github.com/studioforyou/zpi-studio/wiki/Local-development) in the Wiki.

```sh
cp .env.example .env            # set LOCAL_DB_USER, LOCAL_DB_PASSWORD; FIREBASE_PROJECT_ID=studioforyou-dev
docker compose up -d --build    # PostgreSQL + backend on http://localhost:8080 with seed data
```

Then start the [web panel](web/README.md#getting-started) and the [mobile app](mobile/README.md#getting-started). Seed accounts are listed in the [seed README](backend/src/main/resources/db/seed/README.md). The staging environment is described in [infrastructure/](infrastructure/README.md).

## Documentation

The [project Wiki](https://github.com/studioforyou/zpi-studio/wiki) is the main documentation: [architecture](https://github.com/studioforyou/zpi-studio/wiki/Architecture), [backend modules](https://github.com/studioforyou/zpi-studio/wiki/Backend-modules), [database model](https://github.com/studioforyou/zpi-studio/wiki/Database-model), [API conventions](https://github.com/studioforyou/zpi-studio/wiki/API-Convention) and [catalogue](https://github.com/studioforyou/zpi-studio/wiki/API-catalogue), [security](https://github.com/studioforyou/zpi-studio/wiki/Security), [CI/CD](https://github.com/studioforyou/zpi-studio/wiki/CI-CD-process) and [testing](https://github.com/studioforyou/zpi-studio/wiki/Testing-and-quality). READMEs give a short technical overview of each part and how to run it.

Before changing module responsibilities, table ownership or collaboration between modules, read [Backend modules](https://github.com/studioforyou/zpi-studio/wiki/Backend-modules) and update the Wiki in the same piece of work. Contribution rules are in [docs/](docs/README.md).
