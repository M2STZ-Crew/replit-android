import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:replit/i18n/i18n.dart';

/// The phone a drawing is made on: Figma's frame (402 × 874), or $SHOTS_SIZE,
/// as in "360x800", the size of most Android phones.
void drawingPhone(WidgetTester tester) {
  final [width, height] = [
    for (final side in (Platform.environment['SHOTS_SIZE'] ?? '402x874').split(
      'x',
    ))
      double.parse(side),
  ];
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(width, height) * 2;
  tester.view.padding = const FakeViewPadding(top: 88, bottom: 40);
  tester.view.viewPadding = const FakeViewPadding(top: 88, bottom: 40);
}

/// Lists what a drawing says beside its picture (the *_shots_test files), a
/// line for each text, with "CUT " before the ones that end in an ellipsis
/// and "SPLIT " before the ones with a word broken over two lines. A cut
/// word, or an English one on a Tagalog screen, is easy to skim past in a
/// picture; in a list, set against the other language's, it is not.
void writeWords(String path) {
  final lines = <String>{};
  for (final element in find.byType(RichText).evaluate()) {
    final text = element.renderObject;
    if (text is! RenderParagraph || !text.hasSize) continue;
    final said = text.text.toPlainText(includePlaceholders: false).trim();
    // An icon is a letter in the private part of its font.
    if (said.isEmpty || said.codeUnitAt(0) >= 0xE000) continue;
    // Ended by an ellipsis, or run out of a box it may not wrap in.
    final cut =
        text.didExceedMaxLines ||
            (!text.softWrap &&
                text.getMaxIntrinsicWidth(double.infinity) >
                    text.size.width + 0.5)
        ? 'CUT '
        : text.getMinIntrinsicWidth(double.infinity) > text.size.width + 0.01
        ? 'SPLIT '
        : '';
    lines.add('$cut${said.replaceAll('\n', ' / ')}');
  }
  File(path).writeAsStringSync(lines.join('\n'));
}

/// The dictionary's [key] as the screen shows it, in the language it is
/// drawn in; [caps] for a button or a title, which the app puts in capitals.
Finder said(String key, {bool caps = false}) =>
    find.text(caps ? t(key).toUpperCase() : t(key));
