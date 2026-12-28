import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/widgets/home_server_stats.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/models/system_stats.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/views/server_detail/server_stats_sections.dart';
import 'package:material_ui/material_ui.dart';

/// The default test font is one em wide per glyph, which says little about
/// what fits on a phone. Its own family name keeps it out of other tests.
const _font = 'LargeTextRoboto';

Future<void> _loadFont() async {
  final root = Platform.environment['FLUTTER_ROOT']!;
  final loader = FontLoader(_font);
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final file = File(
      '$root/bin/cache/artifacts/material_fonts/Roboto-$weight.ttf',
    );
    loader.addFont(
      Future.syncValue(ByteData.sublistView(file.readAsBytesSync())),
    );
  }
  await loader.load();
}

class _FakeServers extends Servers {
  @override
  Future<List<Server>> build() async => const [
    Server(
      id: 's1',
      name: 'production-eu-1',
      info: ServerInfo(state: ServerState.ok),
    ),
  ];
}

class _FakeStats extends ServerStats {
  @override
  Future<SystemStats?> build(String serverId) async => _stats;
}

final _stats = SystemStats(
  cpuPercent: 100,
  memUsedGb: 27.2,
  memTotalGb: 32,
  loadAverage: const SystemLoadAverage(one: 12.34),
  refreshTs: DateTime.now()
      .subtract(const Duration(minutes: 5, seconds: 10))
      .millisecondsSinceEpoch,
  disks: const [
    SingleDiskUsage(
      mount: '/mnt/storage/media',
      fileSystem: 'ext4',
      usedGb: 1104,
      totalGb: 1200,
    ),
  ],
);

/// Every visible text gets the height it needs and is not cut off.
/// [mayShorten] lists texts that may end in an ellipsis.
void _expectNothingClipped(
  WidgetTester tester,
  Finder scope, {
  Set<String> mayShorten = const {},
}) {
  expect(tester.takeException(), isNull);
  for (final element
      in find
          .descendant(of: scope, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    expect(
      paragraph.textSize.height,
      lessThanOrEqualTo(paragraph.size.height + 0.5),
      reason: '"$text" is clipped vertically',
    );
    expect(
      paragraph.textSize.width,
      lessThanOrEqualTo(paragraph.size.width + 0.5),
      reason: '"$text" is clipped horizontally',
    );
    if (mayShorten.contains(text)) continue;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '"$text" is ellipsized',
    );
  }
}

void main() {
  setUpAll(_loadFont);

  Future<void> pump(WidgetTester tester, double scale, Widget child) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final theme = AppTheme.lightTheme;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serversProvider.overrideWith(_FakeServers.new),
          serverStatsProvider('s1').overrideWith(_FakeStats.new),
          serverDetailProvider('s1').overrideWith(
            (_) async => const Server(
              id: 's1',
              name: 'production-eu-1',
              config: ServerConfig(diskWarning: 95, diskCritical: 98),
            ),
          ),
        ],
        child: MaterialApp(
          theme: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: _font),
          ),
          home: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget page(Widget child) => Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: child,
    ),
  );

  for (final scale in [1.0, 1.3, 2.0, 3.0]) {
    group('320pt at text scale $scale', () {
      testWidgets('server usage card fits', (tester) async {
        await pump(
          tester,
          scale,
          page(
            ServerUsageCard(
              stats: _stats,
              config: null,
              ingressBytesPerSecond: 524595,
              egressBytesPerSecond: 131481,
            ),
          ),
        );
        _expectNothingClipped(tester, find.byType(ServerUsageCard));
        expect(find.text('Network'), findsOneWidget);
        expect(find.textContaining('KB/s'), findsOneWidget);
        expect(find.text('Updated 5m ago'), findsOneWidget);
      });

      testWidgets('value row fits', (tester) async {
        await pump(
          tester,
          scale,
          page(
            const DetailValueRow(
              label: 'Restart policy',
              value: 'unless-stopped',
            ),
          ),
        );
        _expectNothingClipped(tester, find.byType(DetailValueRow));
      });

      testWidgets('history charts fit', (tester) async {
        final start = DateTime(2026, 11, 28, 22, 30);
        await pump(
          tester,
          scale,
          page(
            StatsHistoryContent(
              history: [
                for (var i = 0; i < 3; i++)
                  HistoricalSystemStats(
                    timestamp: start.add(Duration(hours: 20 * i)),
                    cpuPercent: 20.0 * i,
                    memUsedGb: 8,
                    memTotalGb: 32,
                    diskUsedGb: 100,
                    diskTotalGb: 200,
                    disks: const [],
                    networkIngressBytes: 38654705664.0 * i,
                    networkEgressBytes: 9663676416.0 * i,
                  ),
              ],
              latestStats: null,
              granularity: ServerStatsGranularity.fiveMinutes,
              useFixedPercentScale: true,
              onGranularityChanged: (_) {},
              onScaleChanged: (_) {},
            ),
          ),
        );
        // The section heading shares its line with the interval menu.
        _expectNothingClipped(
          tester,
          find.byType(StatsHistoryContent),
          mayShorten: {'Historical'},
        );
        expect(find.textContaining('Nov 28'), findsNWidgets(4));
      });

      testWidgets('dashboard server table fits', (tester) async {
        await pump(tester, scale, page(const HomeServerStats()));
        expect(tester.takeException(), isNull);
        expect(find.text('production-eu-1'), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
        // Up to 1.2 the table keeps its columns and long names are shortened;
        // above that everything is readable in full.
        _expectNothingClipped(
          tester,
          find.byType(HomeServerStats),
          mayShorten: scale == 1 ? {'production-eu-1'} : {},
        );
      });

      testWidgets('detail tab labels are not clipped', (tester) async {
        await pump(
          tester,
          scale,
          DefaultTabController(
            length: 3,
            child: Builder(
              builder: (context) => Scaffold(
                body: CustomScrollView(
                  slivers: [
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: PinnedTabBarHeaderDelegate(
                        backgroundColor: Colors.white,
                        tabBar: buildDetailTabBar(
                          context: context,
                          controller: DefaultTabController.of(context),
                          tabs: const [
                            Tab(icon: Icon(AppIcons.services), text: 'Images'),
                            Tab(icon: Icon(AppIcons.log), text: 'Log'),
                            Tab(icon: Icon(AppIcons.config), text: 'Config'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        _expectNothingClipped(tester, find.byType(TabBar));

        // Tabs that don't fit are reached by scrolling.
        await tester.ensureVisible(find.text('Config'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Config'));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text('Config')).right, lessThan(320));
      });
    });
  }

  testWidgets('dashboard colors usage by the thresholds of the server', (
    tester,
  ) async {
    await pump(tester, 1, page(const HomeServerStats()));
    // 92% is past the default of 90, but this server warns at 95.
    final text = tester.widget<Text>(find.text('92%'));
    expect(text.style?.color, AppTheme.lightTheme.colorScheme.onSurface);
  });
}
