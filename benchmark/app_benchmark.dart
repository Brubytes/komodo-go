// Drives the real app against a large synthetic fleet and prints frame times.
//
//   fvm flutter run --profile -d macos -t benchmark/app_benchmark.dart
//
// Works on any device; compare only runs of the same device.
// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart' hide isNull;
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/app.dart';
import 'package:komodo_go/composition/containers/containers_provider.dart';
import 'package:komodo_go/composition/resources/resource_name_resolver_provider.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/onboarding/onboarding_storage.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/auto_refresh_state.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/widgets/detail/detail_code_editor.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/features/containers/presentation/widgets/container_card.dart';
import 'package:komodo_go/shared/logs/server_log_controller.dart';
import 'package:komodo_go/shared/logs/widgets/log_line_row.dart';
import 'package:komodo_go/shared/logs/widgets/server_log_viewer.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fleet_server.dart';

late final LiveWidgetController tester;
late final String _baseUrl;
final results = <String, Map<String, Object>>{};
final _frames = <FrameTiming>[];

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  tester = LiveWidgetController(binding);
  final baseUrl = _baseUrl = await startFleetServer();
  print('BENCH server at $baseUrl');
  final now = DateTime.now();
  SharedPreferences.setMockInitialValues({
    onboardingSeenKey: true,
    'komodo_active_connection_id_v1': 'bench',
    'komodo_connections_v1': encodeConnectionProfiles([
      ConnectionProfile(
        id: 'bench',
        name: 'Fleet',
        baseUrl: baseUrl,
        createdAt: now,
        lastUsedAt: now,
      ),
    ]),
  });
  FlutterSecureStorage.setMockInitialValues({
    'komodo/bench/base_url': baseUrl,
    'komodo/bench/api_key': fleetKey,
    'komodo/bench/api_secret': fleetSecret,
  });
  SchedulerBinding.instance.addTimingsCallback(_frames.addAll);
  try {
    await _run();
  } on Object catch (e, stack) {
    print('BENCH FAILED $e\n$stack');
  }
  print('BENCH ${jsonEncode(results)}');
  exit(0);
}

Future<void> _run() async {
  await measure('cold start to dashboard', () async {
    await AppSyntaxHighlight.ensureInitialized();
    runApp(
      ProviderScope(
        retry: providerRetry,
        overrides: [
          resourceNameResolverProvider.overrideWith(
            (ref) => ref.watch(composedResourceNameResolverProvider),
          ),
        ],
        child: const KomodoApp(),
      ),
    );
    // The counts of the last tile (Builds).
    await until(() => find.text('Building').evaluate().isNotEmpty);
  });
  await pause(1500);
  await measure(
    'scroll dashboard',
    () => fling(find.byType(Scrollable).first),
  );

  await measure('dashboard refresh, same data', () async {
    for (var i = 0; i < 5; i++) {
      await autoRefresh();
    }
  });

  await measure('open stacks list', () async {
    go(AppRoutes.stacks);
    await until(() => find.byType(ResourceCard).evaluate().length > 3);
    await pause(500);
  });
  await measure('scroll stacks', () => fling(find.byType(CustomScrollView)));
  await measure('stacks refresh, same data', () async {
    for (var i = 0; i < 5; i++) {
      await autoRefresh();
      await pause(100);
    }
  });

  await measure('open containers', () async {
    go(AppRoutes.containers);
    await until(() => find.byType(ContainerCard).evaluate().length > 3);
  });
  await pause(1500);
  await measure(
    'scroll containers',
    () => fling(find.byType(CustomScrollView)),
  );
  await measure('containers poll, same data', () async {
    final element = find.byType(ContainerCard).evaluate().first;
    final container = ProviderScope.containerOf(element);
    for (var i = 0; i < 5; i++) {
      await container.read(containersProvider.notifier).pollRefresh();
      await pause(100);
    }
  });

  await measure('open stack detail', () async {
    go('${AppRoutes.stacks}/stack-1?name=stack-1');
    await until(() => find.text('Config').evaluate().isNotEmpty);
    await pause(1000);
  });
  await measure('open config tab', () async {
    await tester.tap(find.text('Config').last);
    await pause(1500);
  });
  final editor = find.byType(DetailCodeEditor, skipOffstage: false);
  if (editor.evaluate().isNotEmpty) {
    // The compose file is the longest text on the tab.
    final controller = tester
        .widgetList<DetailCodeEditor>(editor)
        .map((e) => e.controller)
        .reduce((a, b) => a.text.length >= b.text.length ? a : b);
    await measure('type in compose file', () async {
      for (var i = 0; i < 20; i++) {
        final at = controller.text.length ~/ 2;
        controller.value = TextEditingValue(
          text: controller.text.replaceRange(at, at, 'x'),
          selection: TextSelection.collapsed(offset: at + 1),
        );
        await pause(60);
      }
    });
  } else {
    print('BENCH no editor found');
  }
  go(AppRoutes.stacks);
  await pause(800);
  await measure('open another stack', () async {
    go('${AppRoutes.stacks}/stack-2?name=stack-2');
    await until(() => find.text('Log').evaluate().isNotEmpty);
    await pause(1000);
  });
  await measure('open log tab', () async {
    await tester.tap(find.text('Log').last);
    await until(() => find.byType(LogLineRow).evaluate().isNotEmpty);
    await pause(500);
  });
  final log = tester
      .widget<ServerLogViewer>(find.byType(ServerLogViewer))
      .controller;
  await log.setAutoRefreshOff();
  await measure('load 5000 log lines', () async {
    log.setTail(5000);
    await until(() => !log.loading);
    await pause(300);
  });
  await measure('refresh 5000 log lines, 5 new', () async {
    for (var i = 0; i < 5; i++) {
      await log.load();
      await pause(100);
    }
  });
  await measure(
    'scroll log',
    () => fling(find.byKey(const ValueKey('server_log_lines')), sign: -1),
  );
}

extension on ServerLogController {
  Future<void> setAutoRefreshOff() async => setAutoRefresh(value: false);
}

/// Runs [body] and records its frames and the longest time the main isolate
/// was too busy to answer a timer.
Future<void> measure(String name, Future<void> Function() body) async {
  await pause(200);
  final requestsBefore = await fleetRequests(_baseUrl);
  _frames.clear();
  final clock = Stopwatch()..start();
  var last = 0;
  var stall = 0;
  var busy = 0;
  final probe = Timer.periodic(const Duration(milliseconds: 1), (_) {
    final now = clock.elapsedMicroseconds;
    final late = now - last - 1000;
    if (late > stall) stall = late;
    if (late > 1500) busy += late;
    last = now;
  });
  await body();
  final elapsed = clock.elapsedMilliseconds;
  probe.cancel();
  final requests = {
    for (final MapEntry(:key, :value) in (await fleetRequests(
      _baseUrl,
    )).entries)
      if (value > (requestsBefore[key] ?? 0))
        key: value - (requestsBefore[key] ?? 0),
  };
  // Frame timings arrive in batches, up to a second late.
  await pause(1200);
  final build = [for (final f in _frames) f.buildDuration.inMicroseconds]
    ..sort();
  final raster = [for (final f in _frames) f.rasterDuration.inMicroseconds]
    ..sort();
  double ms(num us) => (us / 10).round() / 100;
  double at(List<int> sorted, double q) => sorted.isEmpty
      ? 0
      : ms(sorted[math.min(sorted.length - 1, (sorted.length * q).floor())]);
  final row = <String, Object>{
    'ms': elapsed,
    'requests': requests.values.fold<int>(0, (a, b) => a + b),
    'frames': build.length,
    'build p50': at(build, .5),
    'p90': at(build, .9),
    'p99': at(build, .99),
    'max': at(build, 1),
    'build total': ms(build.fold(0, (a, b) => a + b)),
    'raster p90': at(raster, .9),
    'raster max': at(raster, 1),
    'over 8.3ms': build.where((us) => us > 8300).length,
    'longest stall': ms(stall),
    'busy': ms(busy),
  };
  results[name] = row;
  print('BENCH-ROW $name $row');
  print('BENCH-REQ $name $requests');
}

Future<void> pause(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

Future<void> until(bool Function() done) async {
  final clock = Stopwatch()..start();
  while (WidgetsBinding.instance.rootElement == null || !done()) {
    if (clock.elapsed > const Duration(seconds: 8)) {
      final shown = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data);
      throw TimeoutException('Not found. On screen: ${shown.join(' | ')}');
    }
    await pause(4);
  }
}

BuildContext get _context => find.byType(Scaffold).evaluate().first;

void go(String route) => GoRouter.of(_context).go(route);

/// What happens every minute while a page is open.
Future<void> autoRefresh() async {
  final states = find
      .byWidgetPredicate((w) => w is ConsumerStatefulWidget)
      .evaluate()
      .map((e) => (e as StatefulElement).state)
      .whereType<AutoRefreshState>();
  await states.last.autoRefresh();
}

/// Three flings down and one back up, driven by real pointer events.
Future<void> fling(Finder list, {double sign = 1}) async {
  final target = list.hitTestable().last;
  for (final dy in [-600.0, -600.0, -600.0, 600.0]) {
    await tester.fling(target, Offset(0, dy * sign), 5000);
    await pause(700);
  }
}
