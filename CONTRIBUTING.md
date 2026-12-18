# Contributing

Thanks for taking the time to contribute to Komodo Go!

## Setup

Follow the [development quick start](README.md#run-from-source) to install the pinned SDK, generate code and run the app. See [Testing](TESTING.md) for unit, widget, backend and Patrol tests.

## Where code belongs

- Keep feature-specific models and repositories in `lib/features/<feature>/data/` and views, widgets and providers in `presentation/`.
- Use [core](lib/core/) for infrastructure and [shared](lib/shared/) for reusable types and providers that are independent of features.
- Wire features together in [composition](lib/composition/). The [dependency tests](test/architecture/dependency_rules_test.dart) enforce these boundaries.
- For demo support, add the RPC case in [handlers](lib/core/demo/handlers/) and its sample data in [fixtures](lib/core/demo/fixtures/). Both are private parts of [DemoBackend](lib/core/demo/demo_backend.dart).

## Demo mode

The default **Komodo Demo** connection runs a local backend on the device.

- Auto-connect after onboarding: `--dart-define=KOMODO_DEMO_MODE=true`
- Optional overrides:
  - `KOMODO_DEMO_NAME` (default: `Komodo Demo`)
  - `KOMODO_DEMO_API_KEY` (default: `demo-key`)
  - `KOMODO_DEMO_API_SECRET` (default: `demo-secret`)
  - `KOMODO_DEMO_AVAILABLE` (default: `true`)

## Design system / theming

The app uses a single unified Material 3 theme on both iOS and Android (no platform-specific split, except for the main navigation bar).

- Brand colors:
  - Primary: `#014226`
  - Secondary: `#4EB333`
- Theme entry points:
  - Tokens: [`lib/core/theme/app_tokens.dart`](lib/core/theme/app_tokens.dart)
  - Theme: [`lib/core/theme/app_theme.dart`](lib/core/theme/app_theme.dart)

Guidelines:

- Prefer `Theme.of(context).colorScheme` for UI colors.
- Don’t hard-code hex colors in widgets unless there is a strong reason.

## Development workflow

- Run the app: `fvm flutter run`
- Format with `./scripts/format.sh` and verify with `./scripts/format.sh --check`.
- Lint: `fvm flutter analyze`
- Tests: `fvm flutter test`
- Codegen (after any `@freezed` or `@riverpod` changes):
  - `fvm dart run build_runner build --delete-conflicting-outputs`

## Pull requests

- Keep changes focused and small when possible.
- Include tests when adding or changing behavior.
- Avoid editing generated files (`*.g.dart`, `*.freezed.dart`).
- Note any migration steps in the PR description.

## Security and secrets

- Never commit API keys, secrets, or real credentials.
- Use `.env.example` to document required environment variables.
- Follow [SECURITY.md](SECURITY.md) for vulnerability reporting.

## Community standards

- Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Reporting issues

If you find a bug, open an issue with steps to reproduce, expected behavior,
and actual behavior.
