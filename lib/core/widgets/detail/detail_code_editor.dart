import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/literal_code_editor.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syntax_highlight/syntax_highlight.dart';

/// A code editor surface with line numbers and syntax highlighting.
class DetailCodeEditor extends StatelessWidget {
  const DetailCodeEditor({
    required this.controller,
    super.key,
    this.minHeight = 96,
    this.maxHeight = 360,
    this.readOnly = false,
    this.enableFullscreen = true,
    this.fullscreenTitle,
  });

  final CodeEditorController controller;

  /// Lower bound (about four lines) used while the content is short or empty.
  final double minHeight;

  /// Upper bound; longer content scrolls and can be opened full screen.
  final double maxHeight;
  final bool readOnly;
  final bool enableFullscreen;
  final String? fullscreenTitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return AppCardSurface(
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final lines = '\n'.allMatches(controller.text).length + 1;
              final height = (lines * 18.0 + 12).clamp(
                minHeight,
                maxHeight < minHeight ? minHeight : maxHeight,
              );
              return SizedBox(
                height: height,
                width: double.infinity,
                child: LiteralCodeEditor(
                  controller: controller,
                  readOnly: readOnly,
                  scrollOnlyWhenFocused: true,
                  textStyle:
                      textTheme.bodySmall?.copyWith(fontFamily: 'monospace') ??
                      const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              );
            },
          ),
          if (enableFullscreen)
            Positioned(
              top: 2,
              right: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.9),
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: IconButton(
                    tooltip: 'Open in full screen',
                    icon: const Icon(AppIcons.expand),
                    iconSize: 14,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 24,
                      height: 24,
                    ),
                    onPressed: () =>
                        Navigator.of(
                          context,
                          rootNavigator: true,
                        ).push(
                          MaterialPageRoute<void>(
                            fullscreenDialog: true,
                            builder: (context) => _DetailCodeEditorFullscreen(
                              controller: controller,
                              readOnly: readOnly,
                              title: fullscreenTitle,
                            ),
                          ),
                        ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DetailCodeEditorFullscreen extends StatelessWidget {
  const _DetailCodeEditorFullscreen({
    required this.controller,
    required this.readOnly,
    this.title,
  });

  final CodeEditorController controller;
  final bool readOnly;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(title ?? 'File editor'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(AppIcons.close),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AppCardSurface(
            radius: 16,
            padding: const EdgeInsets.all(12),
            child: SizedBox.expand(
              child: LiteralCodeEditor(
                controller: controller,
                readOnly: readOnly,
                textStyle:
                    textTheme.bodyMedium?.copyWith(fontFamily: 'monospace') ??
                    const TextStyle(fontFamily: 'monospace', fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
