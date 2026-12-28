import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a bottom sheet allowing the user to pick a Docker prune action.
///
/// Returns the selected [ServerPruneKind], or `null` if dismissed.
Future<ServerPruneKind?> showServerPruneSheet(
  BuildContext context, {
  required String serverName,
}) {
  return showModalBottomSheet<ServerPruneKind>(
    context: context,
    useRootNavigator: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      final textTheme = Theme.of(sheetContext).textTheme;
      final normalKinds = ServerPruneKind.values
          .where((k) => !k.destructive)
          .toList(growable: false);
      final destructiveKinds = ServerPruneKind.values
          .where((k) => k.destructive)
          .toList(growable: false);

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(AppIcons.maintenance, color: scheme.primary),
                  const Gap(AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Prune Docker resources',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const Gap(AppSpacing.xs),
              Text(
                'Reclaim unused disk space and Docker objects on $serverName.',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Gap(AppSpacing.md),
              for (final kind in normalKinds)
                _PruneOptionTile(
                  kind: kind,
                  onTap: () => Navigator.of(sheetContext).pop(kind),
                ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Divider(height: 1),
              ),
              Padding(
                padding: const EdgeInsets.only(
                  top: AppSpacing.xs,
                  bottom: AppSpacing.xs,
                ),
                child: Text(
                  'DESTRUCTIVE',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.error,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              for (final kind in destructiveKinds)
                _PruneOptionTile(
                  kind: kind,
                  onTap: () => Navigator.of(sheetContext).pop(kind),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _PruneOptionTile extends StatelessWidget {
  const _PruneOptionTile({required this.kind, required this.onTap});

  final ServerPruneKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final accent = kind.destructive ? scheme.error : scheme.primary;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: 2,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      ),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(_iconForPrune(kind), size: 18, color: accent),
      ),
      title: Text(
        kind.label,
        style: textTheme.titleSmall?.copyWith(
          color: kind.destructive ? scheme.error : null,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        kind.description,
        style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      ),
      trailing: Icon(
        AppIcons.chevron,
        size: 18,
        color: scheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

IconData _iconForPrune(ServerPruneKind kind) => switch (kind) {
  ServerPruneKind.images => AppIcons.package,
  ServerPruneKind.containers => AppIcons.containers,
  ServerPruneKind.volumes => AppIcons.hardDrive,
  ServerPruneKind.networks => AppIcons.network,
  ServerPruneKind.buildx => AppIcons.builds,
  ServerPruneKind.builders => AppIcons.factory,
  ServerPruneKind.system => AppIcons.delete,
};

/// Shows a dialog prompting for a new Docker network name.
///
/// Returns the trimmed network name or `null` when canceled.
Future<String?> showCreateNetworkDialog(
  BuildContext context, {
  required String serverName,
}) {
  return showDialog<String>(
    context: context,
    animationStyle: AppMotion.dialogStyle(context),
    builder: (_) => _CreateNetworkDialog(serverName: serverName),
  );
}

class _CreateNetworkDialog extends StatefulWidget {
  const _CreateNetworkDialog({required this.serverName});

  final String serverName;

  @override
  State<_CreateNetworkDialog> createState() => _CreateNetworkDialogState();
}

class _CreateNetworkDialogState extends State<_CreateNetworkDialog> {
  final _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Enter a network name');
      return;
    }
    if (name.contains(RegExp(r'\s'))) {
      setState(() => _errorText = 'Network names cannot contain spaces');
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create Docker network'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Create a new bridge network on ${widget.serverName}.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const Gap(AppSpacing.md),
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Network name',
              hintText: 'e.g. app-internal',
              errorText: _errorText,
            ),
            onChanged: (_) {
              if (_errorText != null) setState(() => _errorText = null);
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Create')),
      ],
    );
  }
}
