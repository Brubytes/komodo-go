# Demo and store screenshots

The project includes a Maestro flow for capturing iOS screenshots and a storepix configuration for producing App Store-ready assets.

## Prerequisites

- [Maestro](https://docs.maestro.dev/getting-started/installing-maestro) installed globally
- [storepix](https://www.npmjs.com/package/storepix) installed globally
- Xcode + iOS Simulator for iOS screenshots
- FVM Flutter (`fvm`)

## Generate raw screenshots (Maestro)

The flows (`.maestro/screenshots*.yaml`) run against a demo build (`--dart-define=KOMODO_DEMO_MODE=true`, mock backend, no real server needed). The default `mixed` mode captures shots 01-05 in dark mode and 06-08 in light mode:

| # | Screen | Mode |
|---|--------|------|
| 01 | Home dashboard ("Needs attention") | dark |
| 02 | Servers list | dark |
| 03 | Server detail | dark |
| 04 | Stack config (compose) | dark |
| 05 | Stack logs | dark |
| 06 | Containers | light |
| 07 | Resources overview | light |
| 08 | Notifications | light |

```bash
# Modes: mixed (default) | light | dark | all
.maestro/run_screenshots.sh --build mixed
```

Options: `--build` (always rebuild the simulator app), `--device "<simulator name>"` (or env `DEVICE_NAME`, default `iPhone 14 Plus`), `--output <dir>` (or env `OUTPUT_DIR`, default `.maestro/screenshots`). Simulators booted by the script are shut down again afterwards. Pick one of `xcrun simctl list devices available`; the capture size is the simulator's native resolution.

Capture the App Store sizes (iPhone 6.9" = 1320x2868, iPad 13" = 2064x2752):

```bash
.maestro/run_screenshots.sh --build --device "iPhone 18 Pro Max" --output .maestro/screenshots/iPhone
.maestro/run_screenshots.sh --device "iPad Pro 13-inch (M5)" --output .maestro/screenshots/iPad
```

Notes:

- Use an iPad Pro 13" simulator for 2064x2752. The iPad Air 13" is 2048x2732 and fails storepix validation.
- If Maestro hangs at startup, something on your machine is listening on a local port that Maestro's Android (adb) discovery probes. Check with `lsof -iTCP -sTCP:LISTEN -P`, or wrap Maestro with a sandbox profile that denies that port via `MAESTRO_CMD_PREFIX="sandbox-exec -f deny.sb"`.
- The raw PNGs are git-ignored. Review every PNG before framing (no spinners, errors or debug banner).

## Prepare Storepix inputs

Copy the raw captures into the per-device Storepix input folders (same file names in both):

```bash
cp .maestro/screenshots/iPhone/*.png storepix/screenshots/iPhone/
cp .maestro/screenshots/iPad/*.png   storepix/screenshots/iPad/
```

Storepix picks `storepix/screenshots/iPhone/` for `iphone-*` devices and `storepix/screenshots/iPad/` for `ipad-*` devices (the config references `./screenshots/<file>.png`).

## Generate App Store assets (storepix)

Run from the project root. The config generates `iphone-6.9` (1320x2868), `iphone-6.5` (1284x2778) and `ipad-13` (2064x2752). The 6.5" size is scaled from the 6.9" captures, which storepix rejects by default, so skip its exact-size validation:

```bash
storepix generate --skip-validation
```

Outputs are saved to `storepix/output/<device>/` (git-ignored):

- `storepix/output/iphone-6.9/`
- `storepix/output/iphone-6.5/`
- `storepix/output/ipad-13/`

Apple requires 6.9" (or 6.5") iPhone and 13" iPad screenshots; PNGs must have no alpha channel (`sips -g hasAlpha <file>` should print `no`). Captions are defined in `storepix/storepix.config.js`.

## Generate Google Play feature graphic (storepix)

This repo includes a dedicated Storepix config for the Google Play feature graphic (1024×500):

- `storepix/storepix.feature-graphic.config.js`

Run from the project root:

```bash
storepix generate \
  --device android-feature-graphic \
  --template feature-graphic \
  --config ./storepix/storepix.feature-graphic.config.js
```

Output:

- `storepix/output/feature-graphic/android-feature-graphic/feature-graphic.png`

## Refresh the README gallery

Use the dark dashboard, server detail and stack log captures from the iPhone demo.
Check that all three screens have finished loading and show only demo data.
Keep the full screen at its original aspect ratio. With [cwebp](https://developers.google.com/speed/webp/docs/cwebp) installed, run from the repository root:

```bash
for screen in 01_home_dashboard 03_server_detail 05_stack_logs; do
  cwebp -q 92 -resize 660 0 ".maestro/screenshots/iPhone/$screen.png" \
    -o "docs/images/${screen#*_}.webp"
done
```

Check the [README](../README.md) at desktop and mobile widths before committing the WebP files.
