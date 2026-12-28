import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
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
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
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
        child: ListView(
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
                _SettingsRow(
                  icon: AppIcons.server,
                  title: 'Connections',
                  lines: [
                    if (connection != null) ...[
                      if (connection.name.trim().isNotEmpty) connection.name,
                      connection.baseUrl,
                    ],
                  ],
                  showChevron: true,
                  selected: activeRoute == AppRoutes.connections,
                  onTap: () => context.openDetail(AppRoutes.connections),
                ),
                if (coreVersion != null)
                  _SettingsRow(
                    icon: AppIcons.info,
                    title: 'Komodo Core',
                    lines: [
                      coreVersion.display,
                      if (capabilities.isLegacyV22)
                        'Komodo 2.2 compatibility mode',
                    ],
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
                        color: scheme.onSurfaceVariant,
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
                  lines: const [
                    'Check images and review updates before deployment',
                  ],
                  showChevron: true,
                  selected: activeRoute == AppRoutes.autoUpdateReview,
                  onTap: () => context.openDetail(AppRoutes.autoUpdateReview),
                ),
                _SettingsRow(
                  key: const ValueKey('settings_komodo_komodoVariables'),
                  icon: AppIcons.key,
                  title: 'Variables',
                  lines: const ['View and edit global variables'],
                  showChevron: true,
                  selected: activeRoute == AppRoutes.komodoVariables,
                  onTap: () => context.openDetail(AppRoutes.komodoVariables),
                ),
                _SettingsRow(
                  key: const ValueKey('settings_komodo_komodoTags'),
                  icon: AppIcons.tag,
                  title: 'Tags',
                  lines: const ['View and edit tags'],
                  showChevron: true,
                  selected: activeRoute == AppRoutes.komodoTags,
                  onTap: () => context.openDetail(AppRoutes.komodoTags),
                ),
                _SettingsRow(
                  key: const ValueKey('settings_komodo_komodoProviders'),
                  icon: AppIcons.repos,
                  title: 'Providers',
                  lines: const ['Manage git and registry accounts'],
                  showChevron: true,
                  selected: activeRoute == AppRoutes.komodoProviders,
                  onTap: () => context.openDetail(AppRoutes.komodoProviders),
                ),
                _SettingsRow(
                  key: const ValueKey('settings_komodo_komodoBuilders'),
                  icon: AppIcons.factory,
                  title: 'Builders',
                  lines: const ['View and manage builders'],
                  showChevron: true,
                  selected: activeRoute == AppRoutes.komodoBuilders,
                  onTap: () => context.openDetail(AppRoutes.komodoBuilders),
                ),
                _SettingsRow(
                  key: const ValueKey('settings_komodo_komodoAlerters'),
                  icon: AppIcons.notifications,
                  title: 'Alerters',
                  lines: const ['View and manage alerters'],
                  showChevron: true,
                  selected: activeRoute == AppRoutes.komodoAlerters,
                  onTap: () => context.openDetail(AppRoutes.komodoAlerters),
                ),
                _SettingsRow(
                  key: const ValueKey('settings_komodo_komodoUsers'),
                  icon: AppIcons.users,
                  title: 'Users & Groups',
                  lines: const [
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
                  onTap: () => context.openDetail(AppRoutes.komodoMaintenance),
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
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.lines = const [],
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
  final Color? iconColor;
  final bool showChevron;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: 13,
      color: scheme.onSurfaceVariant,
    );

    return SelectionHighlight(
      selected: selected,
      child: ResourceCard(
        icon: icon,
        iconColor: iconColor,
        title: title,
        titleMaxLines: 3,
        details: lines.isEmpty
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in lines) Text(line, style: style),
                ],
              ),
        trailing: showChevron ? const RowChevron() : null,
        onTap: onTap,
      ),
    );
  }
}
