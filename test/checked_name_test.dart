import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/screens/edit_profile_screen.dart';
import 'package:replit/theme.dart';

/// v2.0.18 (backend v1.12.75): a name whose National ID was checked could be
/// changed to any other, and stayed "verified".
void main() {
  late List<Map<String, dynamic>> sent;
  bool? saved;

  http.Response answer(Object body, int status) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Future<void> edit(WidgetTester tester) async {
    sent = [];
    saved = null;
    final api = ApiClient(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        sent.add(body);
        return body['full_name'] == 'Maria Cruz' && body['check_again'] != true
            ? answer({'error': 'checked_with_id', 'message': 'English'}, 409)
            : answer({'full_name': body['full_name']}, 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  saved = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) =>
                          EditProfileScreen(fullName: 'Maria Santos', api: api),
                    ),
                  ),
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(TextField).first, name);
    await tester.ensureVisible(find.text('SAVE CHANGES'));
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pumpAndSettle();
  }

  testWidgets('anything else is saved without a question', (tester) async {
    await edit(tester);
    await save(tester, 'Maria Santos');
    expect(saved, isTrue);
    expect(sent.single.containsKey('check_again'), isFalse);
  });

  testWidgets('a checked name: asked first, and kept on "Keep them"', (
    tester,
  ) async {
    await edit(tester);
    await save(tester, 'Maria Cruz');
    expect(find.text('Send your ID again?'), findsOneWidget);
    await tester.tap(find.text('Keep them'));
    await tester.pumpAndSettle();
    expect((sent.length, saved), (1, null));
    // Back in the form, and ready.
    expect(find.text('SAVE CHANGES'), findsOneWidget);
  });

  testWidgets('"Change them" changes it, and the ID is asked for again', (
    tester,
  ) async {
    await edit(tester);
    await save(tester, 'Maria Cruz');
    await tester.tap(find.text('Change them'));
    await tester.pumpAndSettle();
    expect(saved, isTrue);
    expect(sent.last, {'full_name': 'Maria Cruz', 'check_again': true});
  });

  for (final lang in AppLanguage.values) {
    testWidgets('the question fits a small phone: ${lang.code}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      LanguageChoice.current.value = lang;
      addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
      await edit(tester);
      await tester.enterText(find.byType(TextField).first, 'Maria Cruz');
      final button = find.text(t('Save changes').toUpperCase());
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text(t('Send your ID again?')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
