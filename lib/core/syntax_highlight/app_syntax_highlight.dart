import 'package:material_ui/material_ui.dart';
import 'package:syntax_highlight/syntax_highlight.dart';

/// App-level initialization wrapper for `syntax_highlight`.
class AppSyntaxHighlight {
  static bool _isInitialized = false;

  static late final HighlighterTheme lightTheme;
  static late final HighlighterTheme darkTheme;

  static final Map<(String, Brightness), Highlighter> _highlighters = {};

  static Future<void> ensureInitialized() async {
    if (_isInitialized) return;

    final results = await Future.wait<Object?>([
      Highlighter.initialize(['yaml', 'typescript']),
      HighlighterTheme.loadLightTheme(),
      HighlighterTheme.loadDarkTheme(),
    ]);
    lightTheme = results[1]! as HighlighterTheme;
    darkTheme = results[2]! as HighlighterTheme;

    _isInitialized = true;
  }

  /// Returns a cached [Highlighter] for [language] and [brightness].
  static Highlighter highlighterFor(
    String language, {
    required Brightness brightness,
  }) {
    return _highlighters.putIfAbsent(
      (language, brightness),
      () => Highlighter(
        language: language,
        theme: brightness == Brightness.dark ? darkTheme : lightTheme,
      ),
    );
  }

  /// Creates a [CachedCodeEditorController] backed by shared [Highlighter]s
  /// that memoizes the highlighted [TextSpan] across cursor/selection moves.
  static CodeEditorController createController({
    required String language,
    String? text,
  }) {
    return CachedCodeEditorController(
      text: text,
      lightHighlighter: highlighterFor(language, brightness: Brightness.light),
      darkHighlighter: highlighterFor(language, brightness: Brightness.dark),
    );
  }
}

/// Drop-in [CodeEditorController] that caches the syntax-highlighted
/// [TextSpan] for `(text, brightness)` so cursor/selection changes and parent
/// rebuilds do not re-tokenize the entire document on every frame.
class CachedCodeEditorController extends CodeEditorController {
  CachedCodeEditorController({
    required super.lightHighlighter,
    required super.darkHighlighter,
    super.text,
  });

  String? _cachedText;
  Brightness? _cachedBrightness;
  TextSpan? _cachedHighlighted;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    required bool withComposing,
    TextStyle? style,
  }) {
    final brightness = Theme.of(context).brightness;
    var highlighted = _cachedHighlighted;
    if (highlighted == null ||
        _cachedText != text ||
        _cachedBrightness != brightness) {
      highlighted = brightness == Brightness.light
          ? lightHighlighter.highlight(text)
          : darkHighlighter.highlight(text);
      _cachedText = text;
      _cachedBrightness = brightness;
      _cachedHighlighted = highlighted;
    }

    return TextSpan(style: style, children: [highlighted]);
  }
}
