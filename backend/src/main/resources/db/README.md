# Database

PostgreSQL 18 holds the data of one studio in a single schema shared by all backend modules. Flyway builds the schema from versioned migrations when the backend starts; JPA only validates it (`ddl-auto: validate`).

| | |
| --- | --- |
| Tables | 75 from the migrations (67 in `V2`, the rest added later), plus `flyway_schema_history` |
| Ownership | Every table belongs to one module, which is the only one that writes it ([table map](https://github.com/studioforyou/zpi-studio/wiki/Backend-modules)) |
| Keys | UUIDs, except dictionaries (roles, permissions, notification types) and `audit_log` |
| Time | `TIMESTAMPTZ` for instants (UTC in the API), `DATE` for pass validity, recurring rules in the studio's time zone |
| Money | `NUMERIC(10,2)` with a `CHAR(3)` currency code |
| History | Append-only logs instead of overwriting: `pass_ledger`, `audit_log`, `account_status_change`, settlement revisions |

## Core domain model

The diagram shows the tables at the heart of booking: who takes part, what is scheduled and what pays for it. Audit columns (`created_by`, `cancelled_by` and similar) are left out.

```mermaid
erDiagram
    account ||--o{ identity_link : "signs in via Firebase UID"
    account ||--o{ account_role : has
    role ||--o{ account_role : ""
    account |o--o| customer_profile : "own profile"
    account ||--o| staff_profile : "staff profile"
    customer_profile ||--o{ guardianship : "guardian of"
    customer_profile ||--o{ guardianship : "child in"
    customer_profile ||--o{ staff_assignment : "works with"
    staff_profile ||--o{ staff_assignment : ""

    service_type ||--o{ training_group : ""
    training_group ||--o{ group_membership : ""
    customer_profile ||--o{ group_membership : ""

    pass_product ||--o{ pass_product_variant : "priced as"
    pass_product_variant ||--o{ customer_pass : "sold as"
    customer_profile ||--o{ customer_pass : owns
    customer_pass ||--o{ pass_ledger : "every change"
    customer_pass ||--o{ makeup_credit : "source of"

    service_type ||--o{ schedule_event : ""
    recurrence_series |o--o{ schedule_event : generates
    training_group |o--o{ schedule_event : ""
    schedule_event ||--o{ event_staff : "led by"
    staff_profile ||--o{ event_staff : ""
    schedule_event ||--o{ event_resource : "takes place in"
    resource ||--o{ event_resource : ""

    schedule_event ||--o{ reservation : ""
    customer_profile ||--o{ reservation : books
    customer_pass |o--o{ reservation : funds
    booking_policy |o--o{ reservation : "terms at booking"
    reservation |o--o{ pass_ledger : ""
    schedule_event ||--o{ waitlist_entry : ""
    customer_profile ||--o{ waitlist_entry : waits

    account {
        uuid id PK
        varchar email
        varchar status
    }
    customer_profile {
        uuid id PK
        uuid account_id FK
        date birth_date
    }
    customer_pass {
        uuid id PK
        uuid customer_id FK
        uuid variant_id FK
        smallint entries_remaining "null = unlimited"
        date valid_until
        varchar status
    }
    schedule_event {
        uuid id PK
        uuid service_type_id FK
        uuid series_id FK
        timestamptz starts_at
        timestamptz ends_at
        varchar status
    }
    reservation {
        uuid id PK
        uuid event_id FK
        uuid customer_id FK
        uuid customer_pass_id FK
        varchar status
        varchar attendance
    }
```

Other areas, each in its own module: documents and consents (`documents`), conversations, announcements and notifications (`communication`), orders and payments (`payments`), trainer settlements (`reporting`), calendar feeds (`integrations`), stored files (`files`) and the audit log (`audit`). All 75 tables with their purpose are in [Database model](https://github.com/studioforyou/zpi-studio/wiki/Database-model).

A guardian is a client account acting for a child's `customer_profile`; the reservation, pass and consent always belong to the participant, while the account is recorded as the one who acted.

## Integrity and concurrency

| Risk | Protection |
| --- | --- |
| Two active reservations of one person for one event | Partial unique index on `(event_id, customer_id) WHERE status = 'ACTIVE'` |
| Two open waiting-list entries of one person | Partial unique index for `WAITING` / `OFFERED`, FIFO by `(created_at, id)` |
| Settling the same pass entry twice | Unique `(pass_id, reservation_id, kind)` in `pass_ledger` and a lock on the pass |
| Double-booking a trainer or a room | PostgreSQL advisory locks taken before the conflict check |
| Overwriting a newer state | `version` column, stale requests get `409 VERSION_CONFLICT` |

## Layout

```
db/
  migration/   V<n>__<description>.sql   versioned schema changes, applied once, in order
  seed/        R__seed_<NN>_<name>.sql   repeatable test data, dev and stage only
```

- **Migrations** are never edited after they reach `main`; a change is a new file with the next free number (V22 is skipped). A failing migration stops the backend from starting.
- **Seeds** run only with the `seed` profile, which `dev` and `stage` turn on. They are insert-only and safe to re-run. Accounts and scenarios: [seed README](seed/README.md).
- Before opening a pull request, check the numbering against `main`: `python3 scripts/check_db_numbering.py --base origin/main` (CI runs it too).

Connections, local data volumes and the full migration workflow: [Database instructions](https://github.com/studioforyou/zpi-studio/wiki/Database-instructions).
