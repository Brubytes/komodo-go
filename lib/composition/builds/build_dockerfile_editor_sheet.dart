import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/widgets/sheets/editor_sheet_scaffold.dart';
import 'package:material_ui/material_ui.dart';

class BuildDockerfileEditorSheet extends StatefulWidget {
  const BuildDockerfileEditorSheet({
    required this.initialContents,
    required this.isRemoteFile,
    this.remotePath,
    super.key,
  });

  final String initialContents;
  final bool isRemoteFile;
  final String? remotePath;

  static Future<String?> show(
    BuildContext context, {
    required String initialContents,
    required bool isRemoteFile,
    String? remotePath,
  }) {
    return showEditorSheet<String>(
      context,
      (context) => BuildDockerfileEditorSheet(
        initialContents: initialContents,
        isRemoteFile: isRemoteFile,
        remotePath: remotePath,
      ),
    );
  }

  @override
  State<BuildDockerfileEditorSheet> createState() =>
      _BuildDockerfileEditorSheetState();
}

class _BuildDockerfileEditorSheetState
    extends State<BuildDockerfileEditorSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialContents);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = widget.isRemoteFile
        ? 'Writes directly to ${widget.remotePath?.isNotEmpty == true ? widget.remotePath : 'remote Dockerfile'} via WriteBuildFileContents.'
        : 'Updates the UI-defined Dockerfile stored on this build.';

    return EditorSheetScaffold(
      title: 'Edit Dockerfile',
      dirty: _controller.text != widget.initialContents,
      onSave: () => Navigator.of(context).pop(_controller.text),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            subtitle,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const Gap(AppSpacing.md),
          TextField(
            key: const ValueKey('build_dockerfile_editor_field'),
            controller: _controller,
            autocorrect: false,
            enableSuggestions: false,
            smartQuotesType: SmartQuotesType.disabled,
            smartDashesType: SmartDashesType.disabled,
            minLines: 12,
            maxLines: 24,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Dockerfile',
              hintText: 'FROM alpine:latest\n...',
              alignLabelWithHint: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}
