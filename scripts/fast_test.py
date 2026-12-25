#!/usr/bin/env python3
"""Run the unit and widget tests in a few shared processes instead of one per file.

    scripts/fast_test.py                      # everything under test/ (see DEFAULT_PATHS)
    scripts/fast_test.py test/unit test/widget/foo_test.dart
    scripts/fast_test.py --bundles 4

`flutter test` compiles and starts every test file separately, and for this repo that costs more
than the tests themselves. This script imports the files into a few generated bundles under
.dart_tool/fast_test/ and runs those.

Files in one bundle share an isolate, so state can leak between them:
  * A file that fails in a bundle is run again on its own, and only that result counts.
  * Files that are known not to share are listed in scripts/fast_test_isolated.txt and always run on
    their own, like files with a library annotation, goldens, an async main or their own test config.
  * If the bundled run crashes, stalls or does not finish, everything runs again the normal way.
A leak could also hide a failure. This is for quick feedback while working: CI keeps running plain
`flutter test`, which stays the reference.
"""

from __future__ import annotations

import argparse
import collections
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_PATHS = ["test"]
EXCLUDED = ()  # path prefixes that need more than a checkout
ISOLATED_LIST = Path(__file__).resolve().parent / "fast_test_isolated.txt"
STALL_SECONDS = 60
MIN_FILES_TO_BUNDLE = 6
# Constructs that need the file to be the entry point of its own process.
NEEDS_OWN_PROCESS = re.compile(
    r"^@(TestOn|Tags|Timeout|Skip|Retry|OnPlatform)\b|matchesGoldenFile|LiveTestWidgetsFlutterBinding", re.M
)
PLAIN_MAIN = re.compile(r"^(void\s+)?main\(\)\s*(\{|=>)", re.M)
MARK = re.compile(r"<<(.+?)>>\s*")


class Run:
    """Result of one `flutter test` process, read from its JSON reporter."""

    def __init__(self) -> None:
        self.finished = False
        self.success = False
        self.counts: dict[str, collections.Counter[str]] = collections.defaultdict(collections.Counter)  # by file
        self.failed: dict[str, list[str]] = collections.defaultdict(list)  # file -> messages
        self.broken_suites: set[str] = set()  # suites that did not load
        self.other_output: list[str] = []


def flutter() -> list[str]:
    if not os.environ.get("CI") and shutil.which("fvm") and (ROOT / ".fvmrc").exists():
        return ["fvm", "flutter"]
    return ["flutter"]


def run_flutter(paths: list[str], jobs: int | None) -> Run:
    command = [*flutter(), "test", "--no-pub", "--reporter", "json"]
    if jobs:
        command += ["-j", str(jobs)]
    process = subprocess.Popen(
        [*command, *paths], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace"
    )
    last_event = [time.monotonic()]

    def watch() -> None:
        while process.poll() is None:
            if time.monotonic() - last_event[0] > STALL_SECONDS:
                process.terminate()  # flutter stops its test processes on SIGTERM
                return
            time.sleep(1)

    threading.Thread(target=watch, daemon=True).start()
    run = Run()
    suites: dict[int, str] = {}
    tests: dict[int, tuple[str, str]] = {}
    errors: dict[int, list[str]] = collections.defaultdict(list)
    assert process.stdout is not None
    for line in process.stdout:
        last_event[0] = time.monotonic()
        try:
            event = json.loads(line)
        except ValueError:
            run.other_output.append(line.rstrip())
            continue
        if not isinstance(event, dict):
            continue
        kind = event.get("type")
        if kind == "suite":
            path = Path(event["suite"]["path"])
            suites[event["suite"]["id"]] = str(path.relative_to(ROOT)) if path.is_relative_to(ROOT) else str(path)
        elif kind == "testStart":
            tests[event["test"]["id"]] = (event["test"]["name"], suites[event["test"]["suiteID"]])
        elif kind == "error":
            errors[event["testID"]].append(f"{event['error']}\n{event.get('stackTrace', '')}".rstrip())
        elif kind == "testDone":
            name, suite = tests[event["testID"]]
            mark = MARK.search(name)
            file = mark[1] if mark else suite
            if event["result"] != "success":
                if mark is None and name.startswith("loading "):
                    run.broken_suites.add(suite)
                title = MARK.sub("", name)
                details = "\n".join(errors[event["testID"]])
                run.failed[file].append(f"{title}\n{details}")
                run.counts[file]["failed"] += 1
            elif not event.get("hidden"):
                run.counts[file]["skipped" if event.get("skipped") else "passed"] += 1
        elif kind == "done":
            run.finished = event.get("success") is not None
            run.success = event.get("success") is True
    if process.wait() != 0:
        run.success = False
    return run


def find_tests(paths: list[str]) -> list[str]:
    found: set[str] = set()
    for given in paths:
        path = (ROOT / given).resolve()
        if path.is_dir():
            files = [str(p.relative_to(ROOT)) for p in path.rglob("*_test.dart")]
            found.update(f for f in files if not f.startswith(EXCLUDED))
        elif path.is_file():
            found.add(str(path.relative_to(ROOT)))
        else:
            sys.exit(f"No such test file or directory: {given}")
    return sorted(found)


def can_share(file: str, isolated: set[str]) -> bool:
    if file in isolated:
        return False
    # A flutter_test_config.dart below test/ only applies to files run from its folder.
    folder = (ROOT / file).parent
    while folder not in (ROOT / "test", ROOT):
        if (folder / "flutter_test_config.dart").exists():
            return False
        folder = folder.parent
    source = (ROOT / file).read_text(encoding="utf-8")
    return PLAIN_MAIN.search(source) is not None and NEEDS_OWN_PROCESS.search(source) is None


def write_bundles(files: list[str], count: int, folder: Path) -> list[str]:
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    up = os.path.relpath(ROOT, folder)
    if (ROOT / "test" / "flutter_test_config.dart").exists():
        (folder / "flutter_test_config.dart").write_text(f"export '{up}/test/flutter_test_config.dart';\n")
    groups: dict[int, list[str]] = collections.defaultdict(list)
    for file in files:  # by name, so adding a file does not reshuffle the others
        groups[zlib.crc32(file.encode()) % count].append(file)
    bundles = []
    for number, members in sorted(groups.items()):
        bundle = folder / f"bundle_{number}_test.dart"
        lines = ["import 'package:flutter_test/flutter_test.dart';"]
        lines += [f"import '{up}/{file}' as t{i};" for i, file in enumerate(members)]
        lines += ["void main() {"]
        lines += [f"  group('<<{file}>>', t{i}.main);" for i, file in enumerate(members)]
        bundle.write_text("\n".join([*lines, "}", ""]))
        bundles.append(str(bundle.relative_to(ROOT)))
    return bundles


def report(run: Run, started: float, note: str = "") -> int:
    for file, messages in sorted(run.failed.items()):
        for message in messages:
            print(f"\nFAILED {file}\n{message}")
    if not run.success and not run.failed:
        print("\n".join(run.other_output[-40:]))
    total: collections.Counter[str] = sum(run.counts.values(), collections.Counter())
    counts = ", ".join(f"{total[k]} {k}" for k in ("passed", "failed", "skipped") if total[k])
    print(f"\n{'OK' if run.success else 'FAILED'}: {counts or 'no tests ran'} in {time.monotonic() - started:.0f} s{note}")
    return 0 if run.success else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("paths", nargs="*", help="test files or folders")
    parser.add_argument("--bundles", type=int, default=max(2, min(8, (os.cpu_count() or 4) - 2)))
    args = parser.parse_args()
    started = time.monotonic()
    files = find_tests(args.paths or DEFAULT_PATHS)
    isolated = set()
    if ISOLATED_LIST.exists():
        lines = ISOLATED_LIST.read_text(encoding="utf-8").splitlines()
        isolated = {line.strip() for line in lines if line.strip() and not line.startswith("#")}
    shared = [file for file in files if can_share(file, isolated)]
    if len(shared) < MIN_FILES_TO_BUNDLE:
        return report(run_flutter(files, None), started)

    folder = ROOT / ".dart_tool" / "fast_test" / str(os.getpid())
    try:
        bundles = write_bundles(shared, args.bundles, folder)
        alone = [file for file in files if file not in set(shared)]
        run = run_flutter([*bundles, *alone], args.bundles)
    finally:
        shutil.rmtree(folder, ignore_errors=True)
    if run.success:
        return report(run, started, f" ({len(shared)} files in {len(bundles)} bundles, {len(alone)} alone)")

    retry = sorted(file for file in run.failed if file in set(shared))
    if not run.finished or run.broken_suites or len(retry) != len(set(run.failed) - set(alone)):
        print("The bundled run did not complete; running every file on its own.", flush=True)
        return report(run_flutter(files, None), started)
    if not retry:
        return report(run, started)

    print(f"Running {len(retry)} file(s) that failed in a bundle on their own.", flush=True)
    second = run_flutter(retry, None)
    leaky = [file for file in retry if file not in second.failed] if second.finished else []
    if leaky:
        print(f"These only fail when they share a process; add them to {ISOLATED_LIST.relative_to(ROOT)}:")
        print("\n".join(f"  {file}" for file in leaky))
    # Keep the bundled result for every file that did not have to run again.
    for file, counts in run.counts.items():
        if file not in retry:
            second.counts[file] = counts
    for file, messages in run.failed.items():
        if file not in retry:
            second.failed[file] = messages
    second.success = second.success and not second.failed
    return report(second, started, " (failures confirmed outside the bundles)" if second.failed else "")


if __name__ == "__main__":
    sys.exit(main())
