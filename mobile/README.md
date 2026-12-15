# Mobile app

Flutter app for **clients** (including guardians acting for their children) and **trainers**. Administrators use the [web panel](../web/README.md). One account can hold both roles and switch between them.

## Screenshots

**Client:** classes calendar, class details with booking, passes.

<p>
  <img src="../docs/images/mobile/client-classes.png" alt="Client: classes calendar" width="240">
  <img src="../docs/images/mobile/client-class-details.png" alt="Client: class details and booking" width="240">
  <img src="../docs/images/mobile/client-passes.png" alt="Client: passes" width="240">
</p>

**Trainer:** schedule with a class sheet, new cooperation, a trainee's package.

<p>
  <img src="../docs/images/mobile/trainer-schedule.png" alt="Trainer: schedule" width="240">
  <img src="../docs/images/mobile/trainer-new-cooperation.png" alt="Trainer: new cooperation" width="240">
  <img src="../docs/images/mobile/trainer-trainee-package.png" alt="Trainer: trainee package" width="240">
</p>

## What it does

| Role | Tabs | Main tasks |
| --- | --- | --- |
| Client | Passes, Classes, Messages, Profile | Buy and renew passes, book group classes or join the waiting list, cancel with the consequence shown first, training history, documents and consents, chat with trainers, sync classes to the phone calendar |
| Trainer | Schedule, Trainees, Messages, Profile | Day, week and month schedule, plan classes, personal sessions and consultations, mark attendance, trainee cards and health notes, substitutions, availability and time off |

A guardian is a client whose account manages child profiles. The app keeps the selected participant per screen, and the backend checks guardianship on every call. Push notifications (FCM) and an in-app inbox are available for both roles. Screen-by-screen description: [Mobile application](https://github.com/studioforyou/zpi-studio/wiki/Mobile-application).

## Architecture

```mermaid
flowchart LR
    UI["presentation/<br/>screens, sheets, widgets"] --> P["Riverpod providers"]
    P --> R["data/<br/>repositories, API clients, models"]
    R --> D["Dio client<br/>+ auth interceptor"]
    D -- "Bearer Firebase ID token" --> API["Backend REST API"]
    A["core/auth<br/>session controller"] --> FB["Firebase Auth"]
    A --> D
    G["GoRouter"] -- "redirects on auth and role" --> UI
    PU["core/push<br/>FCM"] -- "open screen, refresh inbox" --> G
```

- **State and dependencies:** Riverpod. Providers are scoped by account, role and selected participant, so data of one child is never shown for another.
- **Navigation:** GoRouter with a separate shell per role. The router reacts to sign-in, sign-out and role changes.
- **Networking:** Dio with a 10 s timeout. An interceptor adds the Firebase ID token; `401` ends the session. Backend Problem Details are mapped to messages per flow.
- **Session:** Firebase signs the user in, then `GET /api/v1/me` returns the account's status, roles and profiles. Only `ACTIVE` accounts with `CLIENT` or `TRAINER` get in.
- **Texts:** Polish only, in `lib/l10n/app_pl.arb`; Dart code is generated into `lib/l10n/generated/` (git-ignored).

```
lib/
  app/          bootstrap, config, router, role shells, theme, push routing
  core/         auth session, secure token storage, Dio client, FCM
  features/     accounts, communication, documents, passes, schedule, statistics, trainings
                each with data/ (API, repositories, models) and presentation/ (screens, widgets)
  shared/       reusable widgets
  l10n/         translations
```

## Getting started

Requirements: Flutter 3.47.7 stable (Dart 3.13.5), Android SDK with an emulator or a phone, Xcode for iOS.

```sh
flutter pub get                       # also generates localizations
cp env/example.dev.json env/dev.json
cp env/example.staging.json env/staging.json
flutter run --dart-define-from-file=env/dev.json
```

| Environment | `env/*.json` (git-ignored) | Backend |
| --- | --- | --- |
| dev | `APP_FLAVOR=dev`, `API_BASE_URL` empty for the default | `http://10.0.2.2:8080` on the Android emulator, `http://localhost:8080` elsewhere; your computer's IP on a phone |
| staging | `APP_FLAVOR=staging`, `API_BASE_URL` required | Stage backend on Cloud Run |

Each environment uses its own Firebase project (`firebase_options_dev.dart`, `firebase_options_stage.dart`). The ping icon on the login screen checks the connection (`GET /api/ping`). Test accounts: [seed README](../backend/src/main/resources/db/seed/README.md).

## Checks

```sh
dart format lib test
flutter analyze
flutter test
```

CI checks formatting, runs the analyzer and the tests on every pull request that changes `mobile/`. Widget tests replace repositories and providers with fakes; Firebase, push and system permissions are checked on a device or emulator.

## iOS push notifications

iOS pushes need a paid Apple Developer account, which the project does not have yet. Until then the app gets no APNs token on iOS and skips device registration; notifications still reach the in-app inbox. 
