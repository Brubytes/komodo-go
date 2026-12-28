import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The default test font is one em wide per glyph, which says little about
/// what fits on a phone. Its own family name keeps it out of other tests.
const robotoFamily = 'LargeTextRoboto';

Future<void> loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT']!;
  final loader = FontLoader(robotoFamily);
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final file = File(
      '$root/bin/cache/artifacts/material_fonts/Roboto-$weight.ttf',
    );
    loader.addFont(
      Future.syncValue(ByteData.sublistView(file.readAsBytesSync())),
    );
  }
  await loader.load();
}

/// Every visible text gets the height it needs and is not cut off.
/// [mayShorten] lists texts that may end in an ellipsis.
void expectNothingClipped(
  WidgetTester tester,
  Finder scope, {
  Set<String> mayShorten = const {},
}) {
  expect(tester.takeException(), isNull);
  for (final element
      in find
          .descendant(of: scope, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    expect(
      paragraph.textSize.height,
      lessThanOrEqualTo(paragraph.size.height + 0.5),
      reason: '"$text" is clipped vertically',
    );
    expect(
      paragraph.textSize.width,
      lessThanOrEqualTo(paragraph.size.width + 0.5),
      reason: '"$text" is clipped horizontally',
    );
    if (mayShorten.contains(text)) continue;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '"$text" is ellipsized',
    );
  }
}
