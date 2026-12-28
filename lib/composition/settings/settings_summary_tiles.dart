import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/surfaces/summary_tile.dart';
import 'package:komodo_go/features/admin/presentation/providers/admin_provider.dart';
import 'package:komodo_go/features/admin/presentation/widgets/admin_access.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/git_providers_provider.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/features/variables/presentation/providers/variables_provider.dart';
import 'package:material_ui/material_ui.dart';

/// Reloads everything [SettingsSummaryGrid] shows.
Future<void> refreshSettingsSummary(WidgetRef ref) => refreshProviders(ref, [
  variablesProvider.future,
  tagsProvider.future,
  gitProvidersProvider.future,
  dockerRegistryAccountsProvider.future,
  buildersProvider.future,
  alertersProvider.future,
  adminUsersProvider.future,
]);

/// One line of a settings tile, without a count when the label says it all.
typedef _Part = ({String label, int? count, Color color, PillTone? tone});

/// What is set up in Komodo, as the same tiles the dashboard uses.
class SettingsSummaryGrid extends ConsumerWidget {
  const SettingsSummaryGrid({this.activeRoute, super.key});

  /// Settings page shown in the detail pane.
  final String? activeRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    // Kinds have no state, so they are told apart by shades of the brand
    // color instead of the state colors.
    final shades = [
      scheme.primary,
      scheme.primary.withValues(alpha: 0.5),
      scheme.primary.withValues(alpha: 0.22),
    ];

    List<_Part> kinds(Map<String, int> counts) => [
      for (final (index, MapEntry(:key, :value))
          in counts.entries.where((entry) => entry.value > 0).indexed)
        (
          label: key,
          count: value,
          color: shades[index.clamp(0, shades.length - 1)],
          tone: null,
        ),
    ];

    Widget tile(
      String name,
      String route,
      IconData icon,
      String title,
      AsyncValue<List<_Part>> parts,
    ) => SummaryTile(
      key: ValueKey('settings_komodo_$name'),
      icon: icon,
      title: title,
      selected: activeRoute == route,
      onTap: () => context.openDetail(route),
      child: parts.whenStale(
        data: (parts) => parts.isEmpty
            ? const SummaryTileNote('None yet')
            : _Breakdown(parts: parts),
        loading: () => const Center(child: AppInlineSkeleton(size: 20)),
        error: (error, _) => isAdminPermissionError(error)
            ? const SummaryTileNote('Admins only')
            : const SummaryTileNote('Could not load'),
      ),
    );

    final git = ref.watch(gitProvidersProvider);
    final registries = ref.watch(dockerRegistryAccountsProvider);

    return SummaryTileGrid(
      children: [
        tile(
          'komodoVariables',
          AppRoutes.komodoVariables,
          AppIcons.key,
          'Variables',
          _map(ref.watch(variablesProvider), (variables) {
            final secrets = variables.where((v) => v.isSecret).length;
            return kinds({
              'Plain': variables.length - secrets,
              'Secret': secrets,
            });
          }),
        ),
        tile(
          'komodoTags',
          AppRoutes.komodoTags,
          AppIcons.tag,
          'Tags',
          _map(
            ref.watch(tagsProvider),
            (tags) => [
              for (final tag in tags)
                (
                  label: tag.name,
                  count: null,
                  color: tag.color.swatch,
                  tone: null,
                ),
            ],
          ),
        ),
        tile(
          'komodoProviders',
          AppRoutes.komodoProviders,
          AppIcons.repos,
          'Providers',
          // Both lists are needed for a count that is not misleading.
          git.hasValue
              ? _map(
                  registries,
                  (registries) => kinds({
                    'Git': git.requireValue.length,
                    'Registry': registries.length,
                  }),
                )
              : _map(git, (_) => const []),
        ),
        tile(
          'komodoBuilders',
          AppRoutes.komodoBuilders,
          AppIcons.factory,
          'Builders',
          _map(ref.watch(buildersProvider), (builders) {
            final counts = <String, int>{};
            for (final builder in builders) {
              if (builder.template) continue;
              final type = switch (builder.info.builderType) {
                '' => 'Other',
                final type => type,
              };
              counts[type] = (counts[type] ?? 0) + 1;
            }
            return kinds(counts);
          }),
        ),
        tile(
          'komodoAlerters',
          AppRoutes.komodoAlerters,
          AppIcons.notifications,
          'Alerters',
          _map(ref.watch(alertersProvider), (alerters) {
            final real = alerters.where((a) => !a.template);
            final enabled = real.where((a) => a.info.enabled).length;
            final disabled = real.length - enabled;
            return [
              if (enabled > 0)
                (
                  label: 'Enabled',
                  count: enabled,
                  color: pillToneAccent(scheme, PillTone.success),
                  tone: PillTone.success,
                ),
              if (disabled > 0)
                (
                  label: 'Disabled',
                  count: disabled,
                  color: pillToneAccent(scheme, PillTone.info),
                  tone: PillTone.info,
                ),
            ];
          }),
        ),
        tile(
          'komodoUsers',
          AppRoutes.komodoUsers,
          AppIcons.users,
          'Users',
          _map(ref.watch(adminUsersProvider), (users) {
            final service = users.where((u) => u.isServiceUser).length;
            final admins = users
                .where((u) => !u.isServiceUser && (u.admin || u.superAdmin))
                .length;
            return kinds({
              admins == 1 ? 'Admin' : 'Admins': admins,
              'Regular': users.length - admins - service,
              'Service': service,
            });
          }),
        ),
      ],
    );
  }

  static AsyncValue<List<_Part>> _map<T>(
    AsyncValue<T> value,
    List<_Part> Function(T value) parts,
  ) {
    if (value.hasValue) return AsyncData(parts(value.requireValue));
    if (value.hasError) {
      return AsyncError(value.error!, value.stackTrace ?? StackTrace.empty);
    }
    return const AsyncLoading();
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.parts});

  final List<_Part> parts;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = SummaryTile.lineStyle(context);
    final tooMany = parts.length > 3;

    Widget line(_Part part) => Row(
      children: [
        if (part.count case final count?)
          Text(
            '$count',
            style: style?.copyWith(
              fontWeight: FontWeight.w600,
              color: switch (part.tone) {
                null => scheme.onSurface,
                final tone => pillToneForeground(scheme, tone),
              },
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          )
        else
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: part.color,
              shape: BoxShape.circle,
            ),
          ),
        const Gap(6),
        Flexible(
          child: Text(
            part.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );

    return SummaryTileBreakdown(
      lines: [
        for (final part in parts.take(tooMany ? 2 : 3)) line(part),
        if (tooMany)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '+${parts.length - 2} more',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style?.copyWith(color: scheme.primary),
            ),
          ),
      ],
      slices: [for (final part in parts) (part.color, part.count ?? 1)],
    );
  }
}
