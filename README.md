<p align="center">
  <img src="assets/komodo-go-logo_circle_small.png" width="96" alt="">
</p>
<h1 align="center">Komodo Go</h1>
<p align="center">
  Manage your <a href="https://komo.do">Komodo</a> servers, stacks and containers from iOS or Android.
</p>
<p align="center">
  <strong><a href="https://apps.apple.com/app/id6758161017">App Store</a></strong> ·
  <strong><a href="https://play.google.com/store/apps/details?id=com.brubytes.komodo_go">Google Play</a></strong> ·
  <a href="https://komodogo.eu">Website</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <a href="docs/images/home_dashboard.webp"><img src="docs/images/home_dashboard.webp" width="30%" alt="Dashboard showing an unreachable server, a failed build and fleet-wide usage"></a>
  &nbsp;
  <a href="docs/images/server_detail.webp"><img src="docs/images/server_detail.webp" width="30%" alt="Primary Node with CPU, memory and disk usage over time"></a>
  &nbsp;
  <a href="docs/images/stack_logs.webp"><img src="docs/images/stack_logs.webp" width="30%" alt="Searchable Demo Stack logs with output from multiple services"></a>
</p>

## Try it out

Select **Komodo Demo** on the login screen to explore the dashboard, inspect a server and search stack logs. The demo runs on your device with sample data. You can try it without a server or credentials.

To connect your own instance, enter your **Server URL**, **API Key** and **API Secret**. Use an HTTPS URL reachable from your device and a key with only the permissions you need.

## What you can do

- **Investigate an alert.** Check which server is unreachable, review resource usage and trace a failed build through its logs.
- **Deploy a change.** Edit a stack’s Compose file, deploy it and follow the logs across services.
- **Troubleshoot Docker.** Inspect images, networks and volumes, check Swarm services or open a shell on a server or in a container.
- **Manage automation.** Review schedules, edit procedure stages and run actions.

Komodo Go is an independent Flutter client. Some administration and configuration tasks still require the Komodo web UI.

## Run from source

Install [FVM](https://fvm.app/) and set up an [iOS or Android development environment](https://docs.flutter.dev/get-started/install). Start a simulator or emulator, or connect a device.

```bash
git clone https://github.com/Brubytes/komodo-go.git
cd komodo-go
fvm install
fvm flutter pub get
fvm dart run build_runner build
fvm flutter run --dart-define=KOMODO_DEMO_MODE=true
```

Complete onboarding on first launch. If prompted, choose **Komodo Demo**. On later launches, the flag selects the demo when no connection is active.

## Contributing

Start with the [contributor guide](CONTRIBUTING.md) for the code layout and development workflow. Before opening a pull request, run the same checks as [CI](https://github.com/Brubytes/komodo-go/actions/workflows/flutter-analyze.yml).

```bash
./scripts/format.sh --check
fvm flutter analyze
fvm flutter test
```

[Testing](TESTING.md) · [Screenshots](docs/screenshots.md) · [Releases](docs/releases.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [Report a vulnerability](SECURITY.md)

Licensed under the [GNU General Public License v3.0](LICENSE).
