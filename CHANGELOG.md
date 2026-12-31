# Changelog

What changed in each Komodo Go release, in a few lines. The full notes for each version, as shown in the App Store and on GitHub, are in [`release-notes/`](release-notes/).

## 1.0.0 (Unreleased)

A new Dashboard and design that match the Komodo web UI, and home screen widgets for iOS and Android.

- Restarts ask first, bulk redeploys stay with the connection they were started on, and lists refresh on their own.
- Faster and lighter: far fewer requests, so the Dashboard and Containers open sooner, and refreshes redraw nothing when nothing changed.
- Terminal sessions reconnect after the background, and editors ask before discarding changes.
- Android: servers with a certificate from your own CA work once the CA is installed on the device.
- Requires iOS 17 or later.

[Full notes](release-notes/1.0.0.md)

## 0.10.1 (2026-12-25)

Hide the bulk stack redeploy sheet while stacks keep deploying in the background, fix the Alerts list flickering when scrolling up, and update dependencies. [Full notes](release-notes/0.10.1.md)

## 0.10.0 (2026-12-18)

Redeploy multiple stacks and retry just the failures. With Komodo Core 2.4, you can cancel deploys, check container health and set up alerts for unhealthy workloads. Large container lists scroll more smoothly. [Full notes](release-notes/0.10.0.md)

## 0.9.0 (2026-12-11)

Terminals, Docker and Swarm management, and creating and editing every kind of resource.

- Shell into servers and containers. Browse and prune Docker images, volumes and networks. Manage Swarm services and nodes.
- Create builds, repos, syncs, alerters and builders. Edit procedure stages, link deployments to builds, and change stack sources and hooks.
- New Schedules overview and Komodo admin tools (users, API keys, backups, TOML export).

[Full notes](release-notes/0.9.0.md)

## 0.8.1 (2026-11-07)

Fixes for Komodo 2.x (stacks with extra env files, builder settings) and calmer refreshing that keeps content on screen. [Full notes](release-notes/0.8.1.md)

## 0.8.0 (2026-11-01)

iPad and iPhone Duo layouts with lists and details side by side, plus an alert details screen. [Full notes](release-notes/0.8.0.md)

## 0.7.0 (2026-10-21)

A dashboard that shows what needs attention, redesigned detail screens, a live log viewer, and lower data and battery use. [Full notes](release-notes/0.7.0.md)

## 0.6.0 (2026-09-12)

Create resources from templates or copies, batch operations, sync plan previews, searchable logs, and deeper server monitoring. [Full notes](release-notes/0.6.0.md)

Earlier versions are listed on [GitHub Releases](https://github.com/Brubytes/komodo-go/releases).
