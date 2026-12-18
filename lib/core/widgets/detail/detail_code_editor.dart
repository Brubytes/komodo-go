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
          _AutoHeightCodeEditor(
            controller: controller,
            minHeight: minHeight,
            maxHeight: maxHeight,
            readOnly: readOnly,
            textStyle:
                textTheme.bodySmall?.copyWith(fontFamily: 'monospace') ??
                const TextStyle(fontFamily: 'monospace', fontSize: 12),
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

class _AutoHeightCodeEditor extends StatefulWidget {
  const _AutoHeightCodeEditor({
    required this.controller,
    required this.minHeight,
    required this.maxHeight,
    required this.readOnly,
    required this.textStyle,
  });

  final CodeEditorController controller;
  final double minHeight;
  final double maxHeight;
  final bool readOnly;
  final TextStyle textStyle;

  @override
  State<_AutoHeightCodeEditor> createState() => _AutoHeightCodeEditorState();
}

class _AutoHeightCodeEditorState extends State<_AutoHeightCodeEditor> {
  String? _lastText;
  late double _height;

  @override
  void initState() {
    super.initState();
    _height = _computeHeight(widget.controller.text);
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant _AutoHeightCodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _lastText = null;
      _height = _computeHeight(widget.controller.text);
    } else if (oldWidget.minHeight != widget.minHeight ||
        oldWidget.maxHeight != widget.maxHeight) {
      _lastText = null;
      _height = _computeHeight(widget.controller.text);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    final text = widget.controller.text;
    if (text == _lastText) return;
    final nextHeight = _computeHeight(text);
    if (nextHeight != _height) {
      setState(() => _height = nextHeight);
    }
  }

  double _computeHeight(String text) {
    _lastText = text;
    final upper = widget.maxHeight < widget.minHeight
        ? widget.minHeight
        : widget.maxHeight;
    // Stop scanning once we already hit maxHeight.
    final maxLinesNeeded = ((upper - 12) / 18.0).ceil();
    var lines = 1;
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 10) {
        lines++;
        if (lines >= maxLinesNeeded) break;
      }
    }
    return (lines * 18.0 + 12).clamp(widget.minHeight, upper);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      width: double.infinity,
      child: LiteralCodeEditor(
        controller: widget.controller,
        readOnly: widget.readOnly,
        scrollOnlyWhenFocused: true,
        textStyle: widget.textStyle,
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
