import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/settings/settings_summaries.dart';
import 'package:komodo_go/core/platform/app_version.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/providers/theme_provider.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsView extends ConsumerWidget {
  const SettingsView({this.activeRoute, super.key});

  /// Settings page shown in the detail pane, highlighted in the index.
  final String? activeRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final authAsync = ref.watch(authProvider);
    final connection = authAsync.value?.connection;
    final coreVersion = ref.watch(komodoCoreVersionProvider);
    final capabilities = ref.watch(komodoApiCapabilitiesProvider);
    final appVersion = ref.watch(appVersionProvider).value;
    final canRateInStore = ref
        .watch(appReviewServiceProvider)
        .isSupportedPlatform;
    final updates = _pendingUpdates(ref);
    final summaries = SettingsSummaries.watch(ref);
    final connectionName = connection?.name.trim() ?? '';
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: const MainAppBar(
        title: 'Settings',
        icon: AppIcons.settings,
        tabRoot: true,
      ),
      body: ShellTabScrollToTop(
        branchIndex: 4,
        child: RefreshIndicator(
          onRefresh: () => SettingsSummaries.refresh(ref),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              28 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              const GroupHeader(title: 'Connection'),
              RowGroup(
                children: [
                  SelectionHighlight(
                    selected: activeRoute == AppRoutes.connections,
                    child: ResourceCard(
                      key: const ValueKey('settings_connections'),
                      icon: AppIcons.server,
                      title: connectionName.isEmpty
                          ? 'Connections'
                          : connectionName,
                      titleMaxLines: 2,
                      status: connection == null
                          ? null
                          : const ResourceStatusSpec(
                              label: 'Active',
                              icon: AppIcons.ok,
                              tone: PillTone.success,
                            ),
                      details: connection == null
                          ? null
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 3,
                              children: [
                                Text(
                                  connection.baseUrl,
                                  style: _mutedStyle(context),
                                ),
                                if (coreVersion != null)
                                  Text(
                                    capabilities.isLegacyV22
                                        ? 'Komodo Core ${coreVersion.display}, '
                                              '2.2 compatibility mode'
                                        : 'Komodo Core ${coreVersion.display}',
                                    style: _mutedStyle(context),
                                  ),
                              ],
                            ),
                      trailing: const RowChevron(),
                      onTap: () => context.openDetail(AppRoutes.connections),
                    ),
                  ),
                ],
              ),
              const Gap(AppSpacing.xl),
              const GroupHeader(title: 'Appearance'),
              RowGroup(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          AppIcons.theme,
                          size: 22,
                          color: scheme.primary,
                        ),
                        const Gap(14),
                        Expanded(
                          child: AppSegmentedControl<ThemeMode>(
                            key: const ValueKey('settings_theme_selector'),
                            segments: const [
                              AppSegmentOption(
                                value: ThemeMode.system,
                                label: 'System',
                              ),
                              AppSegmentOption(
                                value: ThemeMode.light,
                                label: 'Light',
                              ),
                              AppSegmentOption(
                                value: ThemeMode.dark,
                                label: 'Dark',
                              ),
                            ],
                            value: themeMode,
                            onChanged: (mode) => unawaited(
                              ref
                                  .read(themeModeProvider.notifier)
                                  .setThemeMode(mode),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Gap(AppSpacing.xl),
              const GroupHeader(title: 'Komodo'),
              RowGroup(
                children: [
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_autoUpdateReview'),
                    icon: AppIcons.updateAvailable,
                    title: 'Auto-update review',
                    lines: [
                      if (updates == 0)
                        'Check images and review updates before deployment',
                    ],
                    note: switch (updates) {
                      0 => null,
                      1 => '1 update available',
                      _ => '$updates updates available',
                    },
                    showChevron: true,
                    selected: activeRoute == AppRoutes.autoUpdateReview,
                    onTap: () => context.openDetail(AppRoutes.autoUpdateReview),
                  ),
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_komodoVariables'),
                    icon: AppIcons.key,
                    title: 'Variables',
                    lines: [
                      summaries.variables ?? 'View and edit global variables',
                    ],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.komodoVariables,
                    onTap: () => context.openDetail(AppRoutes.komodoVariables),
                  ),
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_komodoTags'),
                    icon: AppIcons.tag,
                    title: 'Tags',
                    lines: [summaries.tags ?? 'View and edit tags'],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.komodoTags,
                    onTap: () => context.openDetail(AppRoutes.komodoTags),
                  ),
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_komodoProviders'),
                    icon: AppIcons.repos,
                    title: 'Providers',
                    lines: [
                      summaries.providers ?? 'Manage git and registry accounts',
                    ],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.komodoProviders,
                    onTap: () => context.openDetail(AppRoutes.komodoProviders),
                  ),
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_komodoBuilders'),
                    icon: AppIcons.factory,
                    title: 'Builders',
                    lines: [summaries.builders ?? 'View and manage builders'],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.komodoBuilders,
                    onTap: () => context.openDetail(AppRoutes.komodoBuilders),
                  ),
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_komodoAlerters'),
                    icon: AppIcons.notifications,
                    title: 'Alerters',
                    lines: [summaries.alerters ?? 'View and manage alerters'],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.komodoAlerters,
                    onTap: () => context.openDetail(AppRoutes.komodoAlerters),
                  ),
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_komodoUsers'),
                    icon: AppIcons.users,
                    title: 'Users & Groups',
                    lines: [
                      summaries.users ??
                          'Manage accounts, permissions, and service API keys',
                    ],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.komodoUsers,
                    onTap: () => context.openDetail(AppRoutes.komodoUsers),
                  ),
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_komodoOnboardingKeys'),
                    icon: AppIcons.key,
                    title: 'Onboarding & Keys',
                    lines: const [
                      'Periphery onboarding keys and server key rotation',
                    ],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.komodoOnboardingKeys,
                    onTap: () =>
                        context.openDetail(AppRoutes.komodoOnboardingKeys),
                  ),
                  _SettingsRow(
                    key: const ValueKey('settings_komodo_komodoMaintenance'),
                    icon: AppIcons.maintenance,
                    title: 'Core Maintenance',
                    lines: const [
                      'Core info, database backup, repo cache, and TOML export',
                    ],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.komodoMaintenance,
                    onTap: () =>
                        context.openDetail(AppRoutes.komodoMaintenance),
                  ),
                ],
              ),
              const Gap(AppSpacing.xl),
              const GroupHeader(title: 'About'),
              RowGroup(
                children: [
                  _SettingsRow(
                    icon: AppIcons.heart,
                    title: 'About Komodo Go',
                    lines: [
                      if (appVersion != null &&
                          appVersion.shortDisplay.isNotEmpty)
                        appVersion.shortDisplay,
                    ],
                    showChevron: true,
                    selected: activeRoute == AppRoutes.credits,
                    onTap: () => context.openDetail(AppRoutes.credits),
                  ),
                  if (canRateInStore)
                    _SettingsRow(
                      key: const ValueKey('settings_about_rate'),
                      icon: AppIcons.star,
                      title: 'Rate Komodo Go',
                      lines: const ['Leave a rating or review in the store'],
                      onTap: () async {
                        final opened = await ref
                            .read(appReviewServiceProvider)
                            .openStoreListing();
                        if (!opened && context.mounted) {
                          AppSnackBar.show(
                            context,
                            'Could not open the store listing.',
                            tone: AppSnackBarTone.error,
                          );
                        }
                      },
                    ),
                  _SettingsRow(
                    icon: AppIcons.mail,
                    title: 'Contact & feedback',
                    lines: const ['Questions, suggestions, or bug reports'],
                    onTap: () async {
                      final uri = Uri(
                        scheme: 'mailto',
                        path: 'info@komodogo.eu',
                        // Some email clients keep '+' instead of decoding it to spaces.
                        query:
                            'subject=${Uri.encodeComponent('Komodo Go Feedback')}',
                      );
                      final launched = await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                      if (!launched && context.mounted) {
                        AppSnackBar.show(
                          context,
                          'No email app available to handle this.',
                          tone: AppSnackBarTone.error,
                        );
                      }
                    },
                  ),
                ],
              ),
              const Gap(AppSpacing.xl),
              const GroupHeader(title: 'Account'),
              RowGroup(
                children: [
                  _SettingsRow(
                    icon: AppIcons.logout,
                    iconColor: scheme.error,
                    title: 'Logout',
                    onTap: authAsync.isLoading
                        ? null
                        : () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              animationStyle: AppMotion.dialogStyle(context),
                              builder: (context) => AlertDialog(
                                title: Text(
                                  'Logout',
                                  style: textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                content: const Text(
                                  'Are you sure you want to disconnect?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(true),
                                    child: const Text('Logout'),
                                  ),
                                ],
                              ),
                            );

                            if ((confirmed ?? false) && context.mounted) {
                              await ref.read(authProvider.notifier).logout();
                            }
                          },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Running stacks and deployments with a newer image, as on the dashboard.
  static int _pendingUpdates(WidgetRef ref) {
    final stacks = ref.watch(stacksProvider).value ?? const [];
    final deployments = ref.watch(deploymentsProvider).value ?? const [];
    return stacks
            .where(
              (s) =>
                  !s.template &&
                  s.info.state == StackState.running &&
                  s.hasPendingUpdate,
            )
            .length +
        deployments
            .where(
              (d) =>
                  !d.template &&
                  d.info?.state == DeploymentState.running &&
                  (d.info?.updateAvailable ?? false),
            )
            .length;
  }
}

TextStyle? _mutedStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyMedium?.copyWith(
    fontSize: 13,
    color: theme.colorScheme.onSurfaceVariant,
  );
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.lines = const [],
    this.note,
    this.iconColor,
    this.showChevron = false,
    this.selected = false,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;

  /// Muted text under the title.
  final List<String> lines;

  /// Something to act on, replaces the description.
  final String? note;

  /// Defaults to the brand color.
  final Color? iconColor;
  final bool showChevron;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = _mutedStyle(context);
    final note = this.note;

    return SelectionHighlight(
      selected: selected,
      child: ResourceCard(
        icon: icon,
        iconColor: iconColor ?? scheme.primary,
        title: title,
        titleMaxLines: 3,
        details: lines.isEmpty && note == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in lines) Text(line, style: style),
                  if (note != null)
                    Text(
                      note,
                      style: style?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: pillToneForeground(scheme, PillTone.warning),
                      ),
                    ),
                ],
              ),
        trailing: showChevron ? const RowChevron() : null,
        onTap: onTap,
      ),
    );
  }
}
