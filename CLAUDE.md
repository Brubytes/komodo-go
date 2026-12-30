# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Komodo Go is a Flutter app for controlling the Komodo infrastructure management platform. It uses a modern Flutter stack with Riverpod state management, functional programming patterns, and clean architecture principles.

## Project Structure

- `lib/`: application code.
  - `lib/core/`: shared infrastructure (API client/interceptors, routing, storage, theming, utilities).
  - `lib/features/<feature>/`: feature modules split into:
    - `data/` (datasources, repositories, models)
    - `presentation/` (views, widgets, providers)
  - `lib/shared/`: shared models/providers used across features. Must never import `lib/features/`.
  - `lib/composition/`: the explicit composition layer — the only place (besides `app_router.dart`) allowed to import multiple features. Hub screens and cross-resource wiring (name lookup, resource catalog, cross-feature detail views) live here. Enforced by `test/architecture/dependency_rules_test.dart`; new composition files must be added to its allow-list.
- `test/`: Flutter tests (`test/unit/**` for unit tests, `test/widget_test.dart` for smoke/widget tests).
- `android/`, `ios/`, `macos/`, `windows/`, `linux/`, `web/`: Flutter platform projects (tool-managed).
- Generated output (do not edit by hand): `build/`, `.dart_tool/`, `**/*.g.dart`, `**/*.freezed.dart`.

## Development Commands

Flutter is pinned via FVM (`.fvmrc`) to `3.50.3`. All Flutter commands must be prefixed with `fvm`:

```bash
# Install dependencies
fvm flutter pub get

# Run the app
fvm flutter run

# Code generation (required after model/provider changes)
fvm dart run build_runner build --delete-conflicting-outputs

# Watch mode for continuous code generation during development
fvm dart run build_runner watch --delete-conflicting-outputs

# Run tests
fvm flutter test

# Run specific test file
fvm flutter test test/unit/features/auth/data/repositories/auth_repository_test.dart

# Run backend contract tests (loads .env if present)
./scripts/run_test.sh test/integration/backend/stack_contract_test.dart

# Lint and analyze
fvm flutter analyze

# Format all hand-written Dart (FVM SDK; skips generated files)
./scripts/format.sh

# Check formatting without changing files (also run in CI)
./scripts/format.sh --check

# Clean build artifacts
fvm flutter clean
```

## Coding Style

- Use standard Dart formatting (2-space indentation, trailing commas where appropriate).
- Formatting: the only way to format is `./scripts/format.sh` (`--check` to verify). It always runs through the FVM-pinned SDK from `.fvmrc` and skips generated files (`*.g.dart`, `*.freezed.dart`, `integration_test/test_bundle.dart`). Do not run a one-off `dart format` on a directory, use a different SDK, or format with an IDE formatter on another version; each produces diffs that fight the pinned formatter.
- Names:
  - Files: `lower_snake_case.dart`
  - Types: `UpperCamelCase`
  - Locals: `lowerCamelCase`
- Riverpod:
  - Keep UI/state providers in `lib/features/**/presentation/providers/` or `lib/core/providers/`.
  - Repository providers are declared next to their repository in `lib/features/**/data/repositories/*.dart`.
  - Don’t modify generated `*.g.dart` files.

## Architecture

### State Management: Riverpod with Code Generation

- All state, repositories, and services are Riverpod providers using `@riverpod` annotation
- Code generation creates provider implementations (`*.g.dart` files)
- Some providers use `keepAlive: true` to persist across invalidations (e.g., auth state, base URL)
- Long-running writes (e.g. the bulk redeploy) are bound to the connection they started on: check it after every await and never continue or retry on another one
- Root `ProviderScope` implements exponential backoff retry for network errors (up to 3 retries)

### Error Handling: Either<Failure, T>

- Uses `fpdart` package for functional error handling
- All repository methods return `Either<Failure, T>` instead of throwing exceptions
- Sealed union `Failure` type with variants: `NetworkFailure`, `ServerFailure`, `AuthFailure`, `UnknownFailure`
- Providers unwrap `Either` using `fold()` and throw exceptions for UI error handling
- User-friendly error messages via `FailureX.displayMessage` extension

### Data Models: Freezed + JSON Serialization

- All models use `@freezed` annotation for immutability
- Sealed union types for state enums (e.g., `DeploymentState`)
- Custom `@JsonKey(readValue: ...)` for complex JSON parsing (e.g., MongoDB ObjectId format)
- Models have private constructors to allow custom methods/getters
- Run code generation after modifying any `@freezed` or `@riverpod` annotated classes
- To get the official API documentation use the komodo-docs MCP server.

### API Client: RPC-Style Pattern

The Komodo API uses a custom RPC-like format where all requests are POST to module endpoints:

- `KomodoApiClient` provides `read()`, `write()`, and `execute()` methods
- Type-safe wrapper: `RpcRequest<T>` with `type` and `params`
- Responses can be `Map<String, dynamic>` (detail endpoints) or `List<dynamic>` (list endpoints)
- Auth headers (`X-Api-Key`, `X-Api-Secret`) added via interceptor

### Feature Structure

Each feature follows clean architecture with three layers:

```
lib/features/{feature_name}/
├── data/
│   ├── models/           # Freezed models with JSON serialization
│   └── repositories/     # Business logic, API calls, Either<Failure, T>
└── presentation/
    ├── providers/        # Riverpod state management
    ├── views/           # Full-screen pages
    └── widgets/         # Reusable UI components
```

## Key Patterns

### Repository Pattern

Repositories catch exceptions and map to domain-level failures:

```dart
Future<Either<Failure, List<Server>>> listServers() async {
  try {
    final response = await _client.read(...);
    return Right(servers);
  } on ApiException catch (e) {
    if (e.isUnauthorized) return const Left(Failure.auth());
    return Left(Failure.server(message: e.message));
  }
}
```

### Conditional Provider Initialization

Providers return `null` when prerequisites aren't met:

```dart
@riverpod
Dio? dio(DioRef ref) {
  final baseUrl = ref.watch(baseUrlProvider);
  if (baseUrl == null) return null;  // No API calls without base URL
  // ... setup Dio
}
```

### Null-Safe Model Getters

Models use custom getters with fallback chains to handle API inconsistencies:

```dart
@freezed
class Server with _$Server {
  const Server._();  // Private constructor for custom methods

  const factory Server({
    ServerInfo? info,
    ServerConfig? config,
  }) = _Server;

  String get address => info?.address ?? config?.address ?? '';
}
```

## Design System

Material 3 theme unified across iOS and Android:

- Primary color: `#014226`
- Secondary color: `#4EB333`
- Theme entry points:
  - Tokens: `lib/core/theme/app_tokens.dart`
  - Theme: `lib/core/theme/app_theme.dart`

**Guidelines:**
- Always use `Theme.of(context).colorScheme` for colors
- Never hard-code hex colors in widgets
- Light mode: no gradients (use solid/tinted surfaces)
- Dark mode: subtle gradients are OK, sparingly
- Avoid platform-adaptive widgets/styles when the goal is consistent UI across platforms.
- Avoid too heavy android styles, should not feel and look like an android app on ios but rather a consistent compromise of ios and android design patterns.

The app follows the Komodo web UI (names, icons, state colors, tab order) and only diverges where a phone needs it. Check the web UI before inventing a new pattern.

### Lists

- Rows are `ResourceCard`s inside a `RowGroup` / `SliverRowGroup` (one bordered card, hairlines between rows), with `GroupHeader` above a group.
- Donuts are only for resource states (Dashboard, Resources). Settings stays a list; its rows say how much is set up as text (`SettingsSummaries`).
- Icon colors: state color for things with a state, brand color (`colorScheme.primary`) for places, tiles and settings rows without one, `scheme.error` for destructive rows.
- Settings screens use the same rows: row actions in the "⋮" menu, adding with "+" in the app bar (no floating buttons).
- Containers and services show image, CPU and memory with `ResourceUsageLine`.
- List screens extend `AutoRefreshState`: a silent refresh every minute while visible. Never show a loading state for it. Their providers use `QuietRefresh`, which changes the state only when the data did.
- One request per list, never one per row: read whole lists with `readFullList` (`limit: 0`), and take per-server numbers from `ListServers`. Only Komodo 2.2 needs requests per server.
- Actions that interrupt a running workload (restart, stop, destroy) ask first through the shared confirm helpers (`stack_confirm.dart`, `deployment_confirm.dart`).

### Detail Pages (Reusable UI Kit)

Detail screens should follow the same layout and components so we can apply a consistent, branded style across the app.

- Import: `package:komodo_go/core/widgets/detail/detail_widgets.dart`
- Components live in: `lib/core/widgets/detail/`

**Layout pattern**
- Header: `MainAppBar(status: MainAppBarStatus(...))` for state + recency ("RUNNING Up 3 days"). Its `tone` tints the bar and must also be passed to `DetailTabScaffold(tone: ...)`, which colors the tab indicator. Then `DetailResourceHeader` in the body:
  - `facts`: `DetailFact` entries for identity/relationships (server, repo, branch, path), shown as icon + value in a wrapping line; linked resources get `onTap` via `resourceDetailRoute` and a `tone` for their state
  - `banner`: at most one `DetailAttentionBanner`, only when the state in the app bar doesn't already say it
  - Never repeat config toggles or healthy states ("Up to date") in the header
  - Reference: `lib/features/stacks/presentation/views/stack_detail/stack_header.dart`
- Tabs: open on what people come for (Services, Log, Stats, Updates), not on Config.
- Actions: `DetailActionBar(primary, secondary, moreGroups)` as the scaffold's `bottomNavigationBar`. Detail screens hide the bottom navigation (`hidesBottomNavigation` in `app_router.dart`).
- Usage numbers: `DetailUsageRow` / `DetailValueRow` inside a `RowGroup`.
- Timestamps: use `formatTimeAgo`/`formatTimeUntil` from `lib/core/utils/relative_time.dart` (handles ms vs s)
- Sections: `DetailSection` for primary blocks (e.g. Stats / Config / System)
- Inner grouping: `DetailSubCard` to break up long info into digestible chunks

**Surface & color rules**
- Use `DetailSurface` (via `DetailSection`/`DetailSubCard`) for consistent rounding, borders, and theming.
- Prefer a single tint color per screen (defaults to `colorScheme.primary`) instead of introducing many different card colors.
- Keep light mode clean (no gradients); allow subtle depth in dark mode only.

**Pills / badges**
- State colors follow the web UI: `PillTone.success` (good), `warning` (in progress, update available), `alert` (critical, including stopped), `info` (neutral, e.g. not deployed), `unknown`. `PillTone.neutral` is for things without a state. Each resource card file has the mapping (`stackStateTone`, `serverStateTone`, …); reuse it, never map states again.
- State of a resource: `StatePill` (uppercase badge) plus the resource icon in the same color.
- Prefer `StatusPill` for boolean/on-off state, `ValuePill` for small key/value facts, `TextPill` for tags/labels.

**Charts**
- Use `DetailHistoryRow` + `SparklineChart` / `DualSparklineChart` for lightweight history graphs.
- Keep chart sizing stable and full-width (avoid layout that constrains the paint area).

## Testing

- Framework: `flutter_test` + `mocktail` for mocking
- Focus: Unit tests for models and repositories
- Mock only external dependencies (storage, API clients)
- Test structure: `setUpAll()` for registrations, `setUp()` for initialization
- Run `fvm flutter test` after changes to verify no regressions
- Lints are driven by `very_good_analysis` via `analysis_options.yaml`.

## Navigation

- `go_router` with single `appRouterProvider`
- Shell route with bottom navigation wrapper
- Auth guard: Unauthenticated users redirect to `/login`
- Router watches `authProvider` for automatic redirects
- Splash, login and the shell replace each other without a transition (`_rootPage`). The shell's navigators use global keys, so two shells must never overlap.

## Home Screen Widgets

Five native widgets (Attention, Quick run, Updates, Servers, Schedules), written in SwiftUI (`ios/KomodoWidgets/`, iOS 17+) and Kotlin with Glance (`android/app/src/main/kotlin/com/brubytes/komodo_go/widgets/`). They call the Komodo API themselves, without Flutter.

- Dart side: `lib/composition/widgets/home_widgets_coordinator.dart` copies connections and credentials to the native store (shared Keychain on iOS, Keystore-encrypted on Android) and handles taps. `HomeWidgetLink.tryParse` allows only known routes. The Android settings page is Flutter (`widgetConfigMain` in `lib/main.dart`).
- What counts as "needs attention" exists three times: Dart dashboard, Swift and Kotlin `Attention`. An open alert's level decides the severity; without one, failed runs are warnings. Change all three together; `test/fixtures/widgets/attention.json` is tested from each.
- Quick run never sends an action twice: first tap asks, second runs, and nothing is retried once sent.
- Android release builds keep the widgets package in `proguard-rules.pro`; R8 otherwise breaks Glance actions and only release builds show it.
- Kotlin tests: `cd android && ./gradlew :app:testDebugUnitTest`. Swift tests: target `RunnerTests`, which compiles `KomodoWidgets/Core` itself. The `Runner` scheme also builds the Patrol UI tests, so run them from a copy of the scheme without `RunnerUITests`, and check that the run lists test cases ("TEST SUCCEEDED" also appears for zero tests).

## Important Notes

### Code Generation is Required

After modifying:
- `@freezed` classes → regenerate with `build_runner`
- `@riverpod` providers → regenerate with `build_runner`
- `@JsonSerializable` models → regenerate with `build_runner`

Generated files (`*.g.dart`, `*.freezed.dart`) are excluded from version control per `.gitignore`.

### API Response Handling

The Komodo API has inconsistencies between endpoints:
- **ListServers**: Returns `info` object with server details
- **GetServer**: Returns `config` object instead, `info` is null
- Models use null-safe getters to handle both formats

### Authentication Flow

1. Credentials stored in `SecureStorageService` (flutter_secure_storage)
2. Base URL stored separately (required for API calls)
3. `authProvider.build()` validates credentials on startup
4. `AuthInterceptor` adds auth headers to all requests
5. Logout clears both credentials and base URL

## Contributing

## Security

- Never commit real API credentials.
- Secrets are stored via `flutter_secure_storage`; keep secrets out of logs and sample configs.
