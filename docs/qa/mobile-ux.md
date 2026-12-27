# Mobile UX verification

2026-12-27 · `feat/mobile-ux-review` · iPhone 17 simulator, iOS 27.2 · [Original review](ux-0.10.1.md)

The local app used the saved Local test connection to Komodo Core 2.4.0 at localhost:9120. First launch and incident scenarios used a separate simulator app ID. No live deploy, cancellation, build, database reset or other infrastructure change was submitted. Android, VoiceOver and production traffic were outside this pass.

All 1,014 unit, widget, smoke and architecture tests passed. The five read-only backend tests covered the resource snapshot, Core version, authentication, inventory and monitoring APIs. Static analysis and formatting passed. The simulator build still reports Flutter’s existing Swift Package Manager migration warning for two plugins.

```sh
fvm flutter analyze --no-pub
./scripts/format.sh --check
fvm flutter test --no-pub test/unit test/widget test/widget_test.dart test/architecture --concurrency=4
./scripts/run_test.sh test/integration/backend/home_ops_pulse_contract_test.dart test/integration/backend/api_compatibility_contract_test.dart --no-pub
```

## Dashboard and refresh · Local Core

The dashboard names the connection and counts reporting servers. The server page separates the last sample from the manual check.

<img src="mobile-ux/dashboard.webp" width="46%" alt="dashboard"> <img src="mobile-ux/refresh.webp" width="46%" alt="refresh">

## Resource status and drilldown · Local Core

The local instance had one stopped stack. The demo below shows how taps and long presses behave with multiple stacks. Search and filters now have separate controls.

<img src="mobile-ux/resources.webp" width="46%" alt="resources"> <img src="mobile-ux/stopped.webp" width="46%" alt="stopped">

## Search and container inspection · Local Core

Searching for “seed” found resources across six types. Expanding the exited web container exposed its image and network.

<img src="mobile-ux/search.webp" width="46%" alt="search"> <img src="mobile-ux/inventory.webp" width="46%" alt="inventory">

## Stack log search · Local Core

The initial view contained 100 lines. Submitting “signal” returned 31 lines with matching text highlighted.

<img src="mobile-ux/local-logs.webp" width="46%" alt="local logs"> <img src="mobile-ux/filtered.webp" width="46%" alt="filtered">

## Fullscreen and open alerts · Local Core

Fullscreen retained the query and source. Notifications separated zero open alerts from four failed updates.

<img src="mobile-ux/fullscreen.webp" width="46%" alt="fullscreen"> <img src="mobile-ux/open-local.webp" width="46%" alt="open local">

## Connection setup · First launch

A clean installation offers a local demo or a server connection. The setup page puts the URL and both credential fields above the fold.

<img src="mobile-ux/start.webp" width="46%" alt="start"> <img src="mobile-ux/connect.webp" width="46%" alt="connect">

## Offline server · Demo

Six of seven servers contributed to the averages. Staging Node has no current sample, and the dashboard lists Billing Image once.

<img src="mobile-ux/demo-home.webp" width="46%" alt="demo home"> <img src="mobile-ux/offline.webp" width="46%" alt="offline">

## Deployment in progress · Demo

View progress opened the queued DeployStack update. The waiting state has no fabricated failure.

<img src="mobile-ux/deploying.webp" width="46%" alt="deploying"> <img src="mobile-ux/progress.webp" width="46%" alt="progress">

## Confirmation and failed build · Demo

The confirmation shows the target and environment. I chose Keep deploying. Opening Billing Image from Home showed the failure, duration and retry action.

<img src="mobile-ux/confirmation.webp" width="46%" alt="confirmation"> <img src="mobile-ux/failed.webp" width="46%" alt="failed">

## Open alerts and history · Demo

The two open warnings are separate from the resolved critical Edge Config incident. Severity counts refer to the current scope and loaded pages.

<img src="mobile-ux/demo-open.webp" width="46%" alt="demo open"> <img src="mobile-ux/demo-critical.webp" width="46%" alt="demo critical">

## Compact containers · Demo

Five complete running rows fit on screen. Problems returned no matches and Clear filters restored the inventory.

<img src="mobile-ux/demo-container.webp" width="46%" alt="demo container"> <img src="mobile-ux/demo-empty.webp" width="46%" alt="demo empty">

## Service logs · Demo

Staging Stack reports two services. Searching for “error” reduced 42 lines to the single matching API error.

<img src="mobile-ux/demo-logs.webp" width="46%" alt="demo logs"> <img src="mobile-ux/demo-filter.webp" width="46%" alt="demo filter">

## Container display options · Demo

The first toolbar button beside Sort switches between Compact and Detailed. Compact starts with expandable rows. Detailed restores the larger cards, including server, image, networks, ports and available I/O metrics. The choice is saved on the device. Changing it keeps the current filters and sort order.

Verified both layouts against the local Core inventory and the running demo containers. Detailed survived a simulator app relaunch. All 42 focused tests passed.

<img src="mobile-ux/compact.webp" width="46%" alt="Compact container rows"> <img src="mobile-ux/detailed.webp" width="46%" alt="Detailed container cards">

## Resources after TestFlight build 18 · Demo

The equal-height cards use bold 17 pt titles. The grid adapts to text size and gives the title priority over the icon. Up to three status rows are visible. For four or more states, the first two remain visible and a menu gives access to every state.

<img src="mobile-ux/resources-light.webp" width="46%" alt="Resources in light mode"> <img src="mobile-ux/resources-grid.webp" width="46%" alt="Resources in dark mode">

Tapping Stopped opened all five stacks. Long-pressing the same row opened only the stopped stack. The toolbar [search](mobile-ux/resources-search.webp) opens and focuses the field even when scrolled down. Closing search clears the query and restores the grid.

<img src="mobile-ux/resources-all.webp" width="46%" alt="All stacks after a tap"> <img src="mobile-ux/resources-status.webp" width="46%" alt="Stopped stack after a long press">
