# Releases

- `rc-*` tags trigger Codemagic signed build verification (`release-verify-android`, `release-verify-ios`) without publishing.
- RC verification includes static analysis and the unit/widget suite. CI enforces `pubspec.lock` so verification and publishing use the same resolved packages.
- `v*` tags trigger actual release workflows (`release-android`, `release-ios`).
- Release version name is taken from the tag (for example `v1.2.3` -> `1.2.3`), while release build number is auto-incremented from Google Play/TestFlight.

Use the interactive helper from the repository root:

```bash
./scripts/release_tag.sh
```

The helper can also optionally create a GitHub Release for `v*` tags when `gh` is installed and authenticated. If `release-notes/<version>.md` exists, the helper uses those curated notes; otherwise it generates notes from merged changes.
On non-`main` branches, it can also open a PR to `main` for version-bump commits.

[`CHANGELOG.md`](../CHANGELOG.md) has a short summary of every release; add an entry for each new version.

Release notes for each version come from one place and reach GitHub, the App Store, and Google Play:

- `release-notes/<version>.md`: GitHub release body. Codemagic converts it to plain text for TestFlight "What to Test" and App Store "What's New" (max 4,000 characters).
- `release-notes/<version>.store.txt`: Google Play release notes (max 500 characters).
- `metadata/version/<version>/en-US.json` (optional): App Store description, keywords, promotional text, and URLs submitted with the release.

`scripts/store_release_notes.py` builds Codemagic's `release_notes.json` from these files during `v*` builds, and `rc-*` builds fail early if they're missing or too long. Check locally with `python3 scripts/store_release_notes.py check <version>`. `v*` iOS builds are submitted for App Store review with a manual release.
