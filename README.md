# Duma Restaurant Hub (Windows desktop)

The desktop app restaurant owners and staff use to run their restaurant on
Duma. Flutter for Windows, talking to the Duma API (`swivt-api`, Laravel).

## Setup

You need:

- Windows with the [Flutter SDK](https://docs.flutter.dev/get-started/install/windows/desktop)
- Visual Studio (not VS Code) with the **Desktop development with C++**
  workload

No API keys, secrets or certificates are needed to build. The only setting
is the API address, passed at build time from `env/`:

| File | API | In git |
|---|---|---|
| `env/prod.json` | production | yes |
| `env/local.example.json` | `http://127.0.0.1:8000/api/v1` | yes, copy it to `env/local.json` |
| `env/local.json` | your local backend | no (ignored) |

```sh
flutter pub get
flutter run -d windows --dart-define-from-file=env/local.json   # local API
flutter run -d windows --dart-define-from-file=env/prod.json    # production
flutter analyze
flutter test
flutter build windows --release --dart-define-from-file=env/prod.json
```

To use the app you sign in with a Duma account that belongs to a restaurant.
Use your own account; never put credentials in the code, the tests or `env/`.

The release `.exe` is not code-signed, so Windows SmartScreen may warn when
it is opened. Signing is only needed when distributing to real users.

## Layout

```
lib/
  core/        auth (secure token storage), network (ApiClient, errors),
               config, local storage of the chosen restaurant and branch
  data/        models and repositories, one per API area
  providers/   Riverpod providers: session, restaurants, branches, menu…
  features/    one folder per hub section (overview, menu, branches, team…)
  shared/      widgets used across features (tables, dialogs, badges, forms)
  theme/       colours and type
test/          mirrors lib/; test/support has the fake API and fixtures
```

## Rules the code follows

- **The backend is the authority.** The app only talks to the API, never to
  the database, and holds no backend secrets. Role abilities only decide
  what the app *offers*; the API authorizes every request and a refusal is
  shown to the user, not hidden.
- **Sessions.** Tokens live in Windows secure storage (DPAPI). Login
  requests never carry an old token. There is no refresh token: a 401 ends
  the session. A response for an older session can never change a newer
  one. Never log passwords or tokens.
- **Retries.** Only GET/HEAD requests are retried (respecting
  `Retry-After`), and never under a different session. Writes are never
  retried automatically.
- **Optimistic concurrency.** Every PATCH/PUT/DELETE and state change sends
  the record's `version`. On `409 stale_resource` nothing is overwritten:
  the form says so and offers "Reload the latest version" so the user can
  review and save again.
- **Validation** mirrors the backend's rules, and `422` field errors are shown
  on the matching field.
- **Money** is handled in minor units (`price_minor`); `parseMinor` and
  `formatMinor` convert for display and input.
- **Images** of menu items are protected: they are fetched with the bearer
  token, not loaded from a plain URL. Uploads are multipart (`image`,
  `version`), JPEG/PNG/WebP, at most 5 MB.
- **No fake data.** No placeholder orders, simulated checkout or test data in
  production. Features the API does not have yet show a "coming soon"
  panel.
- **Tests** run against `test/support` fakes (`FakeApi`, `FakeMenuBackend`),
  never against production.

## Status

Done:

- Sign-in, session restore, sign-out
- Workspace: choose restaurant and branch (remembered per user), role-aware
  navigation
- Overview, Branches, Team and Settings read real data
- Menu management: categories (create, edit, hide, reorder, delete), items
  (create, edit, portions and prices, publish, archive, move, delete
  drafts), photos, modifier groups and attaching them to items

Next:

- Per-branch menu availability (the menu is restaurant-wide today)
- Branch and team management (create/edit branches, invite and manage staff)
- Restaurant settings editing
- Orders, analytics, payouts, promotions, reviews and reports, once the API
  offers them (do not invent endpoints)

## Pending backend change

`RestaurantResource.my_membership` should include the member's abilities,
for example `'abilities' => RestaurantRole::ABILITIES[$membership->role] ?? []`,
so the app no longer has to infer them from the role name. The app already
reads `my_membership.abilities` when present
(`lib/data/models/restaurant_access.dart`) and falls back to role hints
otherwise.
