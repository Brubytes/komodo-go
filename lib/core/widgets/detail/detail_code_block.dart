import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:material_ui/material_ui.dart';

enum DetailCodeLanguage { plainText, yaml, typescript }

/// A scrollable, selectable code block with lightweight syntax highlighting.
///
/// Note: Light mode uses no gradients (handled by DetailSurface).
class DetailCodeBlock extends StatefulWidget {
  const DetailCodeBlock({
    required this.code,
    super.key,
    this.language = DetailCodeLanguage.plainText,
    this.maxHeight = 360,
    this.tabletMaxHeight,
  });

  final String code;
  final DetailCodeLanguage language;
  final double maxHeight;
  final double? tabletMaxHeight;

  @override
  State<DetailCodeBlock> createState() => _DetailCodeBlockState();
}

class _DetailCodeBlockState extends State<DetailCodeBlock> {
  String? _cachedCode;
  DetailCodeLanguage? _cachedLanguage;
  Brightness? _cachedBrightness;
  TextSpan? _cachedSpan;

  TextSpan _highlightedSpan(Brightness brightness) {
    final cached = _cachedSpan;
    if (cached != null &&
        _cachedCode == widget.code &&
        _cachedLanguage == widget.language &&
        _cachedBrightness == brightness) {
      return cached;
    }

    final languageName = switch (widget.language) {
      DetailCodeLanguage.plainText => null,
      DetailCodeLanguage.yaml => 'yaml',
      DetailCodeLanguage.typescript => 'typescript',
    };

    final span = languageName == null
        ? TextSpan(text: widget.code)
        : AppSyntaxHighlight.highlighterFor(
            languageName,
            brightness: brightness,
          ).highlight(widget.code);

    _cachedCode = widget.code;
    _cachedLanguage = widget.language;
    _cachedBrightness = brightness;
    _cachedSpan = span;
    return span;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final span = _highlightedSpan(theme.brightness);

    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveMaxHeight = constraints.maxWidth >= 720
            ? widget.tabletMaxHeight ?? widget.maxHeight
            : widget.maxHeight;

        return SizedBox(
          width: double.infinity,
          child: AppCardSurface(
            radius: 16,
            padding: const EdgeInsets.all(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: effectiveMaxHeight),
              child: SingleChildScrollView(
                child: SelectableText.rich(
                  TextSpan(
                    style: textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                    children: [span],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
