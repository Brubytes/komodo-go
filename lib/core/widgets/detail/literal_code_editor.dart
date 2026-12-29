// Adapted from syntax_highlight 0.5.0 to preserve literal iOS code input.
// Upstream license (also bundled with syntax_highlight):
// Copyright 2023 The Serverpod authors
//
// Redistribution and use in source and binary forms, with or without modification, are permitted provided that the
// following conditions are met:
//
// 1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following
// disclaimer.
//
// 2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following
// disclaimer in the documentation and/or other materials provided with the distribution.
//
// 3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products
// derived from this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES,
// INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
// SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
// WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF
// THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syntax_highlight/syntax_highlight.dart';

/// Width of the line number gutter in logical pixels
const _gutterWidth = 40.0;

/// Margin between the gutter and main text area in logical pixels
const _gutterMargin = 8.0;

/// A code editor widget with syntax highlighting and line numbers.
class LiteralCodeEditor extends StatefulWidget {
  /// Creates a code editor widget.
  ///
  /// The [textStyle] parameter defines the base text style for the editor content.
  /// The [controller] parameter manages the text content and syntax highlighting.
  /// Set [readOnly] to true to prevent editing of the content.
  const LiteralCodeEditor({
    required this.textStyle,
    required this.controller,
    this.readOnly = false,
    this.scrollOnlyWhenFocused = false,
    super.key,
  });

  /// The base text style for the editor content.
  final TextStyle textStyle;

  /// Controller that manages the text content and syntax highlighting.
  final CodeEditorController controller;

  /// Whether the editor content can be modified.
  ///
  /// When true, the editor becomes read-only and user input is ignored.
  final bool readOnly;

  /// When true (inline editors inside a scrollable page), vertical scrolling
  /// inside the editor is disabled while unfocused so dragging over the code
  /// card scrolls the enclosing page instead of trapping the gesture. Even
  /// when focused (or read-only), overscrolling past the top/bottom boundary
  /// hands off to the nearest ancestor [Scrollable].
  final bool scrollOnlyWhenFocused;

  @override
  State<LiteralCodeEditor> createState() => _LiteralCodeEditorState();
}

class _LiteralCodeEditorState extends State<LiteralCodeEditor> {
  final _lineNumberController = TextEditingController();
  double? _codeFieldWidth;
  String? _lastLineNumberSource;
  double? _lastLineNumberWidth;
  TextStyle? _lastLineNumberStyle;

  /// How many visual lines each line of text wraps into, for the last width
  /// and style. Typing then only lays out the line that changed.
  Map<String, int> _wrappedLines = {};
  final _codeScrollController = ScrollController();
  final _lineNumberScrollController = ScrollController();
  final _focusNode = FocusNode();
  bool _hasFocus = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_updateLineNumbers);
    _focusNode.addListener(_handleFocusChange);

    _codeScrollController.addListener(() {
      if (_lineNumberScrollController.hasClients) {
        _lineNumberScrollController.jumpTo(
          _codeScrollController.offset.clamp(
            0.0,
            _lineNumberScrollController.position.maxScrollExtent,
          ),
        );
      }
    });
  }

  void _handleFocusChange() {
    if (_hasFocus == _focusNode.hasFocus) return;
    setState(() => _hasFocus = _focusNode.hasFocus);
  }

  bool _handleOverscroll(OverscrollNotification notification) {
    if (!widget.scrollOnlyWhenFocused) return false;
    if (notification.metrics.axis != Axis.vertical) return false;
    final parent = Scrollable.maybeOf(context);
    if (parent == null) return false;
    final pos = parent.position;
    final target = (pos.pixels + notification.overscroll).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    if ((target - pos.pixels).abs() > 0.01) {
      pos.jumpTo(target);
      return true;
    }
    return false;
  }

  void _updateLineNumbers() {
    final width = _codeFieldWidth;
    if (width == null) return;
    final text = widget.controller.text;
    // Selection/cursor moves notify the controller without changing the text;
    // skip the full-document TextPainter layout when nothing affecting wrapping
    // has changed.
    if (text == _lastLineNumberSource &&
        width == _lastLineNumberWidth &&
        widget.textStyle == _lastLineNumberStyle) {
      return;
    }
    if (width != _lastLineNumberWidth ||
        widget.textStyle != _lastLineNumberStyle) {
      _wrappedLines = {};
    }
    _lastLineNumberSource = text;
    _lastLineNumberWidth = width;
    _lastLineNumberStyle = widget.textStyle;

    final next = _computeLineNumbers(text, width);
    if (_lineNumberController.text != next) {
      _lineNumberController.text = next;
    }
  }

  @override
  void didUpdateWidget(covariant LiteralCodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_updateLineNumbers);
      widget.controller.addListener(_updateLineNumbers);
      _updateLineNumbers();
    } else if (oldWidget.textStyle != widget.textStyle) {
      _updateLineNumbers();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_updateLineNumbers);
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    _lineNumberController.dispose();
    _codeScrollController.dispose();
    _lineNumberScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: _gutterWidth - _gutterMargin,
          padding: const EdgeInsets.only(right: 4),
          margin: const EdgeInsets.only(right: _gutterMargin),
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: Theme.of(context).dividerColor,
              ),
            ),
          ),
          child: IgnorePointer(
            child: ScrollConfiguration(
              behavior: const _HiddenHandleScrollBehavior(),
              child: TextField(
                scrollController: _lineNumberScrollController,
                readOnly: true,
                scrollPadding: EdgeInsets.zero,
                style: widget.textStyle.copyWith(
                  color: Theme.of(context).disabledColor,
                ),
                controller: _lineNumberController,
                textAlign: TextAlign.right,
                maxLines: null,
                expands: true,
                decoration: null,
              ),
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final codeFieldWidth = constraints.maxWidth;
              if (codeFieldWidth != _codeFieldWidth) {
                _codeFieldWidth = codeFieldWidth;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _updateLineNumbers();
                });
              }

              return Shortcuts(
                shortcuts: {
                  LogicalKeySet(LogicalKeyboardKey.tab): const _TabIntent(),
                  LogicalKeySet(
                    LogicalKeyboardKey.shift,
                    LogicalKeyboardKey.tab,
                  ): const _ShiftTabIntent(),
                },
                child: Actions(
                  actions: {
                    _TabIntent: _TabAction(widget.controller),
                    _ShiftTabIntent: _ShiftTabAction(widget.controller),
                  },
                  child: NotificationListener<OverscrollNotification>(
                    onNotification: _handleOverscroll,
                    child: TextField(
                      focusNode: _focusNode,
                      readOnly: widget.readOnly,
                      autocorrect: false,
                      enableSuggestions: false,
                      smartQuotesType: SmartQuotesType.disabled,
                      smartDashesType: SmartDashesType.disabled,
                      scrollPadding: EdgeInsets.zero,
                      scrollController: _codeScrollController,
                      scrollPhysics: widget.scrollOnlyWhenFocused
                          ? (!widget.readOnly && !_hasFocus
                                ? const NeverScrollableScrollPhysics()
                                : const ClampingScrollPhysics())
                          : null,
                      style: widget.textStyle,
                      controller: widget.controller,
                      maxLines: null,
                      expands: true,
                      decoration: null,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// The number of each line, followed by blank lines where it wraps.
  String _computeLineNumbers(String text, double width) {
    final lines = text.split('\n');
    var unknown = 0;
    for (final line in lines) {
      if (!_wrappedLines.containsKey(line)) unknown++;
    }
    if (unknown > 0) {
      // One layout for the whole document is cheaper than one for each line.
      final wrapped = unknown > 8 ? _layout(text, width) : null;
      final complete = wrapped != null && wrapped.length == lines.length;
      final known = <String, int>{};
      for (final (index, line) in lines.indexed) {
        known[line] ??= complete
            ? wrapped[index]
            : _wrappedLines[line] ?? _layout(line, width).first;
      }
      _wrappedLines = known;
    }

    final buffer = StringBuffer();
    for (final (index, line) in lines.indexed) {
      buffer.write(index + 1);
      for (var i = 0; i < _wrappedLines[line]!; i++) {
        buffer.write('\n');
      }
    }
    return buffer.toString();
  }

  /// How many visual lines each line of [text] takes.
  List<int> _layout(String text, double width) {
    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(text: text, style: widget.textStyle),
    )..layout(maxWidth: width);
    final counts = <int>[];
    var count = 0;
    for (final metric in textPainter.computeLineMetrics()) {
      count++;
      if (metric.hardBreak) {
        counts.add(count);
        count = 0;
      }
    }
    if (count > 0) counts.add(count);
    textPainter.dispose();
    return counts.isEmpty ? const [1] : counts;
  }
}

/// A custom scroll behavior that hides the scrollbar.
///
/// This is used for the line number gutter to ensure it matches
/// the main text area's scrolling without showing its own scrollbar.
class _HiddenHandleScrollBehavior extends ScrollBehavior {
  const _HiddenHandleScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class _TabAction extends Action<_TabIntent> {
  _TabAction(
    this._textEditingController,
  );

  final TextEditingController _textEditingController;

  @override
  Object? invoke(_TabIntent intent) {
    final selection = _textEditingController.selection;
    final text = _textEditingController.text;

    if (selection.isCollapsed) {
      // Single cursor - insert 2 spaces
      final newText =
          '${text.substring(0, selection.start)}  ${text.substring(selection.end)}';
      _textEditingController.text = newText;
      _textEditingController.selection = TextSelection.collapsed(
        offset: selection.start + 2,
      );
    } else {
      // Multi-line selection - indent each line from the beginning
      final start = selection.start;
      final end = selection.end;

      // Find the start of the first line that contains selection
      var lineStart = start;
      while (lineStart > 0 && text[lineStart - 1] != '\n') {
        lineStart--;
      }

      // Find the end of the last line that contains selection
      var lineEnd = end;
      while (lineEnd < text.length && text[lineEnd] != '\n') {
        lineEnd++;
      }

      // Get the text from the start of first line to end of last line
      final fullLineText = text.substring(lineStart, lineEnd);
      final lines = fullLineText.split('\n');
      final indentedLines = lines.map((line) => '  $line').join('\n');

      final newText =
          text.substring(0, lineStart) +
          indentedLines +
          text.substring(lineEnd);
      _textEditingController.text = newText;

      // Maintain selection but adjust for added spaces and line boundaries
      final addedSpaces = lines.length * 2;
      final startOffset = start - lineStart;
      final endOffset = end - lineStart;

      _textEditingController.selection = TextSelection(
        baseOffset: lineStart + startOffset + (start == lineStart ? 2 : 0),
        extentOffset: lineStart + endOffset + addedSpaces,
      );
    }
    return null;
  }
}

class _TabIntent extends Intent {
  const _TabIntent();
}

class _ShiftTabAction extends Action<_ShiftTabIntent> {
  _ShiftTabAction(
    this._textEditingController,
  );

  final TextEditingController _textEditingController;

  @override
  Object? invoke(_ShiftTabIntent intent) {
    final selection = _textEditingController.selection;
    final text = _textEditingController.text;

    if (selection.isCollapsed) {
      // Single cursor - insert 2 spaces
      final newText =
          '${text.substring(0, selection.start)}  ${text.substring(selection.end)}';
      _textEditingController.text = newText;
      _textEditingController.selection = TextSelection.collapsed(
        offset: selection.start + 2,
      );
    } else {
      // Multi-line selection - unindent each line by 2 spaces
      final start = selection.start;
      final end = selection.end;

      // Find the start of the first line that contains selection
      var lineStart = start;
      while (lineStart > 0 && text[lineStart - 1] != '\n') {
        lineStart--;
      }

      // Find the end of the last line that contains selection
      var lineEnd = end;
      while (lineEnd < text.length && text[lineEnd] != '\n') {
        lineEnd++;
      }

      // Get the text from the start of first line to end of last line
      final fullLineText = text.substring(lineStart, lineEnd);
      final lines = fullLineText.split('\n');
      final unindentedLines = lines
          .map((line) {
            if (line.startsWith('  ')) {
              return line.substring(2);
            }
            return line;
          })
          .join('\n');

      final newText =
          text.substring(0, lineStart) +
          unindentedLines +
          text.substring(lineEnd);
      _textEditingController.text = newText;

      // Calculate how many spaces were removed
      var removedSpaces = 0;
      for (final line in lines) {
        if (line.startsWith('  ')) {
          removedSpaces += 2;
        }
      }

      // Maintain selection but adjust for removed spaces and line boundaries
      final startOffset = start - lineStart;
      final endOffset = end - lineStart;

      _textEditingController.selection = TextSelection(
        baseOffset: lineStart + startOffset,
        extentOffset: lineStart + endOffset - removedSpaces,
      );
    }
    return null;
  }
}

class _ShiftTabIntent extends Intent {
  const _ShiftTabIntent();
}
