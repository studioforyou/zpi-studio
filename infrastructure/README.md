# Infrastructure

Terraform configuration for the ZPI Studio cloud environment on Google Cloud Platform. Currently only the `stage` environment exists.

```mermaid
flowchart LR
    GH["GitHub Actions<br/>Backend CD"] -- "image" --> AR["Artifact Registry"]
    GH -- "deploy" --> CR
    AR --> CR["Cloud Run<br/>zpi-backend-env"]
    CS["Cloud Scheduler<br/>every 5 min, OIDC"] --> CR
    Clients["Mobile app, web panel,<br/>calendar apps"] -- "HTTPS" --> CR
    subgraph VPC["VPC, private service access"]
        SQL[("Cloud SQL<br/>PostgreSQL 18, private IP")]
    end
    CR -- "Direct VPC egress" --> SQL
    CR --> SM["Secret Manager<br/>DB password, Brevo key"]
    CR --> GCS["Cloud Storage<br/>private attachments bucket"]
    CR --> FB["Firebase Auth<br/>and Cloud Messaging"]
```

The backend is the only component with access to the database and the bucket. Clients reach data only through its API.

## Structure

```
infrastructure/
├── modules/
│   └── app/     # Reusable stack for one environment
│       ├── main.tf          # Enabled GCP APIs
│       ├── network.tf       # VPC, subnet, private service access
│       ├── database.tf      # Cloud SQL for PostgreSQL (private IP only)
│       ├── secrets.tf       # DB password in Secret Manager
│       ├── iam.tf           # Backend service account
│       ├── registry.tf      # Artifact Registry (Docker images)
│       ├── cloud_run.tf     # Backend service on Cloud Run
│       ├── scheduler.tf     # Cloud Scheduler job for notifications
│       ├── storage.tf       # Private bucket for message attachments
│       ├── variables.tf
│       ├── outputs.tf
│       └── versions.tf
└── envs/
    └── stage/               # Stage environment, calls the module
        ├── backend.tf       # Remote state (GCS) and provider
        ├── main.tf          # Module call with stage-specific values
        ├── variables.tf
        ├── outputs.tf
        └── terraform.tfvars.example
```

Each environment lives in its own directory under `envs/` and has its own state. To add `prod`, create `envs/prod/` with the same files, a different state bucket/prefix, and different values passed to the module.

## What gets created

- VPC with a subnet for Cloud Run (Direct VPC egress) and private service access
- Cloud SQL for PostgreSQL 18 with a private IP only, daily backups and PITR
- Secret Manager secrets: the generated database password, and the Brevo API key (the secret only, its value is added by hand)
- Service account for the backend (read access to those secrets, Firebase Authentication Admin for accepting invitations)
- Artifact Registry repository `zpi-studio`
- Cloud Run service `zpi-backend-<env>` connected to the database through the VPC
- Firebase Cloud Messaging access for the backend (`roles/firebasecloudmessaging.admin`)
- Service account `zpi-scheduler-<env>` and the Cloud Scheduler job `zpi-notifications-<env>`, which calls `POST /internal/jobs/notifications/run` every 5 minutes with that account's OIDC token
- Private Cloud Storage bucket `<project_id>-files` for message attachments, writable only by the backend service account (`roles/storage.objectUser` on that bucket)

The backend receives `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME` and `SPRING_DATASOURCE_PASSWORD` (the last one from Secret Manager), and `FIREBASE_PROJECT_ID` set to the GCP project ID, because Firebase Authentication runs in the same project. Flyway migrations run when the application starts.

For e-mail invitations it also gets `MAIL_PROVIDER=BREVO`, `MAIL_FROM` (the `mail_from` variable, a sender verified in Brevo), `BREVO_API_KEY` (from Secret Manager) and `INVITATION_LINK_BASE_URL`.

### Message attachments

Photos and documents attached to messages are kept in the bucket `<project_id>-files` (`terraform output files_bucket`). The backend gets `FILE_STORAGE_PROVIDER=GCS` and `FILE_STORAGE_BUCKET`, and uses its service account's credentials. The bucket has uniform bucket-level access and enforced public access prevention: nothing in it is public and there are no signed URLs; the apps download files through the backend, which checks access. Soft delete is off, so deleting a message removes its files for good.

Cloud Run accepts requests up to 32 MiB, so a message takes at most 30 MB of files (`spring.servlet.multipart.max-request-size`), at most 10 MB each.

Private calendar feed links contain the backend's public address, so the backend gets `CALENDAR_FEED_BASE_URL` set to the service URL (the same value as `JOBS_OIDC_AUDIENCE`). Google Calendar and Apple Calendar download the feed from there, so the service needs public ingress.

### Notifications

The backend sends push notifications through FCM (`PUSH_PROVIDER=FCM`, with the backend service account's credentials). Cloud Run scales to zero and has no CPU between requests, so timed work (class reminders, retries of failed pushes, re-delivery of unfinished domain events) is triggered from outside: Cloud Scheduler calls the job endpoint every 5 minutes (`notification_job_schedule`). The request carries a Google-signed OIDC token of `zpi-scheduler-<env>`. The backend accepts it only with audience `JOBS_OIDC_AUDIENCE` (the service URL) and e-mail `JOBS_OIDC_SERVICE_ACCOUNT`, and Terraform sets both. The service URL is built from the project number (`https://zpi-backend-<env>-<number>.<region>.run.app`), because the service cannot refer to its own `uri`.

To run the job by hand: `gcloud scheduler jobs run zpi-notifications-<env> --location=<region> --project=<project_id>`.

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) `>= 1.16`
- [Google Cloud CLI](https://cloud.google.com/sdk/docs/install)
- Access to the GCP project with permission to create the resources above, and billing enabled on it

## Usage

```bash
gcloud auth login
gcloud auth application-default login

cd infrastructure/envs/stage
cp terraform.tfvars.example terraform.tfvars   # set project_id

terraform init
terraform plan
terraform apply
```

### Brevo API key

Terraform creates the secret `zpi-<env>-brevo-api-key` but not its value, so the key never lands in the Terraform state. Cloud Run cannot start a revision while the secret has no value, so on the first apply after adding it:

```bash
terraform apply -target=module.app.google_secret_manager_secret.brevo_api_key
printf '%s' 'xkeysib-...' | gcloud secrets versions add zpi-stage-brevo-api-key --data-file=- --project=<project_id>
terraform apply
```

To change the key later, add a new version the same way and deploy a new revision (or run `terraform apply`).

After `apply`, `terraform output` prints the backend URL, the Artifact Registry repository and the database private IP.

The first `apply` deploys a placeholder image. The real backend image is deployed separately (CI/CD), and Terraform ignores later image changes.

