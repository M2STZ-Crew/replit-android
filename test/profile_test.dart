import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/session.dart';
import 'package:replit/app_version.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/i18n/language_switch.dart';
import 'package:replit/models/verification_state.dart';
import 'package:replit/models/phone_numbers.dart';
import 'package:replit/screens/profile_screen.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/screens/verification_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart' show BackWell;

/// "15 Profile" and "16 Verification": every channel says where it really
/// stands, and no setting is shown that does nothing.
void main() {
  ApiClient api({String idStatus = '', String emailStatus = 'verified'}) =>
      ApiClient(
        client: MockClient((req) async {
          if (req.url.path.endsWith('/verification/status')) {
            return http.Response(
              jsonEncode({
                'verified_percent': emailStatus == 'verified' ? 60 : 50,
                'badge': 'light_green',
                'channels': [
                  if (idStatus.isNotEmpty)
                    {'type': 'national_id', 'status': idStatus},
                  {'type': 'email', 'status': emailStatus},
                ],
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'id': 'u1',
              'email': 'm.reyes@gmail.com',
              'full_name': 'Maria Antonette Reyes',
              'role': 'general_user',
              'verified_percent': 60,
              'badge': 'light_green',
              'mobile': null,
            }),
            200,
          );
        }),
      );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child,
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('profile', () {
    for (final scale in <double>[1.0, 1.5]) {
      testWidgets('reads the account, at ${scale}x', (tester) async {
        await pump(tester, ProfileScreen(api: api()), scale: scale);
        expect(tester.takeException(), isNull);
        expect(find.text('YOUR PROFILE'), findsOneWidget);
        expect(find.text('MARIA ANTONETTE REYES'), findsOneWidget);
        // Figma CIT-14: the badge says how verified the account is; the
        // rows say what is on file, and a missing number reads so.
        expect(find.text('60% VERIFIED'), findsOneWidget);
        expect(find.text('Add your National ID for +50%'), findsOneWidget);
        expect(find.text('Not added yet'), findsOneWidget);
        // Further down at 1.5x.
        await tester.scrollUntilVisible(
          find.text('Barangay alerts'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Barangay alerts'), findsOneWidget);
        // Switches with nothing behind them are not drawn (§2.7.1).
        expect(find.text('Share location always'), findsNothing);
      });
    }

    // 8 November: "the components in coordinator have a logo (like change
    // password has a key), while citizen hasn't". The same rows now, icon
    // plate first, with the same icon where staff have the row too.
    testWidgets('every row has its icon, as on a coordinator\'s Profile', (
      tester,
    ) async {
      await pump(tester, ProfileScreen(api: api()));
      for (final (title, icon) in [
        ('Barangay alerts', AppIcons.notifications),
        ('Theme', AppIcons.visibility),
        ('Language', AppIcons.menuBook),
        ('Change password', AppIcons.key),
        ('Send a test alert', AppIcons.send),
        ('Your reports', AppIcons.assignment),
        ('Notifications', AppIcons.notifications),
        ('Help center', AppIcons.help),
        ('About RepLiT', AppIcons.info),
        ('Check for updates', AppIcons.download),
      ]) {
        final row = find.widgetWithText(ListRow, title);
        await tester.scrollUntilVisible(
          row,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(row, findsOneWidget, reason: title);
        // 25 December, "look at that bell icon, it is too big": each icon is
        // 20 px on the 40 px plate, with no exception.
        final plate = find.descendant(
          of: row,
          matching: find.byType(IconPlate),
        );
        expect(plate, findsOneWidget, reason: title);
        expect(tester.getSize(plate), const Size(40, 40), reason: title);
        final glyph = find.descendant(of: plate, matching: find.byIcon(icon));
        expect(glyph, findsOneWidget, reason: title);
        expect(tester.widget<Icon>(glyph).size, 20, reason: title);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Email and Mobile look like the rows under them', (
      tester,
    ) async {
      await pump(tester, ProfileScreen(api: api()));
      final pal = AppPalette.dark;
      BoxDecoration card(Finder title) =>
          tester
                  .widget<Ink>(
                    find.ancestor(of: title, matching: find.byType(Ink)).first,
                  )
                  .decoration!
              as BoxDecoration;
      Finder row(String title) =>
          find.ancestor(of: find.text(title), matching: find.byType(Ink)).first;

      for (final title in ['Email', 'Mobile']) {
        expect(card(find.text(title)).color, pal.surface, reason: title);
        expect(
          card(find.text(title)).border,
          Border.all(color: pal.line),
          reason: title,
        );
        expect(tester.getSize(row(title)).height, 66, reason: title);
      }

      // The account has no number yet: its arrow is the other rows' arrow.
      final arrow = find.descendant(
        of: row('Mobile'),
        matching: find.byIcon(AppIcons.chevronRight),
      );
      expect(tester.widget<Icon>(arrow).size, 20);
      expect(tester.widget<Icon>(arrow).color, pal.onBackground);
      final fromEdge =
          tester.getRect(row('Mobile')).right - tester.getCenter(arrow).dx;
      final plate = tester
          .getRect(
            find.descendant(
              of: row('Mobile'),
              matching: find.byType(IconPlate),
            ),
          )
          .left;

      final reports = find.widgetWithText(ListRow, 'Your reports');
      await tester.scrollUntilVisible(
        reports,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final other = find.descendant(
        of: reports,
        matching: find.byIcon(AppIcons.chevronRight),
      );
      expect(
        tester.getRect(reports).right - tester.getCenter(other).dx,
        fromEdge,
        reason: 'the arrows stand in one line',
      );
      expect(
        tester
            .getRect(
              find.descendant(of: reports, matching: find.byType(IconPlate)),
            )
            .left,
        plate,
        reason: 'and so do the plates',
      );
    });

    testWidgets('Language switches the whole screen to Tagalog and back', (
      tester,
    ) async {
      addTearDown(LanguageChoice.reset);
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Under LanguageScope, as main.dart mounts the app.
      await tester.pumpWidget(
        LanguageScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: ProfileScreen(api: api()),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      // The row says the language in use; a tap opens the picker (Figma
      // CIT-14L).
      final row = find.byKey(const ValueKey('language-row'));
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // All of it, not only its top edge: the taps below need its middle.
      await tester.ensureVisible(row);
      await tester.pump();
      expect(find.text('Language'), findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('English')),
        findsOneWidget,
      );

      await tester.tap(row);
      await settle();
      expect(find.text('LANGUAGE'), findsOneWidget);
      await tester.tap(find.text('Tagalog'));
      await settle();
      expect(LanguageChoice.current.value, AppLanguage.tl);
      // The picker closes; the same screen, repainted where it stands.
      expect(find.text('LANGUAGE'), findsNothing);
      expect(find.text('Wika'), findsOneWidget);
      expect(find.text('Language'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(row);
      await settle();
      await tester.tap(find.text('English'));
      await settle();
      expect(find.text('Language'), findsOneWidget);
    });

    testWidgets('changing the language puts no Back button on the tab', (
      tester,
    ) async {
      addTearDown(LanguageChoice.reset);
      // Tall enough for the title and the language row at once.
      tester.view.physicalSize = const Size(402, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        LanguageScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: ProfileScreen(api: api()),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await settle();
      expect(find.byType(BackWell), findsNothing);
      await tester.tap(find.byKey(const ValueKey('language-row')));
      await settle();
      // The page repaints under the open sheet, which is one Back could close.
      await LanguageChoice.set(AppLanguage.tl);
      await settle();
      expect(find.text('ANG PROFILE MO'), findsOneWidget);
      expect(find.byType(BackWell), findsNothing);
    });

    testWidgets('the language sheet closes without waiting for the server', (
      tester,
    ) async {
      addTearDown(LanguageChoice.reset);
      addTearDown(() => Session.instance.accessToken = null);
      Session.instance.accessToken = 'signed-in';
      final slow = Completer<http.Response>();
      await pump(
        tester,
        Scaffold(
          body: LanguageRow(
            api: ApiClient(client: MockClient((_) => slow.future)),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('language-row')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tagalog'));
      await tester.pumpAndSettle();
      expect(LanguageChoice.tagalog, isTrue);
      expect(find.byType(LanguageSheet), findsNothing);
      slow.complete(http.Response('{}', 200));
      await tester.pumpAndSettle();
    });

    // 12 Nov 2026: "remove the build number. it is just the version of app
    // will be remain seen in any platforms, no build number".
    testWidgets('shows the version alone, with no build number', (
      tester,
    ) async {
      // What CI stamps on a release: pubspec's name, the run number as build.
      PackageInfo.setMockInitialValues(
        appName: 'RepLiT',
        packageName: 'com.example.replit',
        version: '1.11.0',
        buildNumber: '57',
        buildSignature: '',
      );
      await AppVersion.load();
      addTearDown(() => AppVersion.label = '');
      expect(AppVersion.label, '1.11.0');

      // Android: Check for updates says it (Figma CIT-14).
      await pump(tester, ProfileScreen(api: api()));
      final row = find.text('Version 1.11.0 installed');
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(row, findsOneWidget);
      expect(find.textContaining('57'), findsNothing);

      // Elsewhere, with no Check for updates, the line under the buttons.
      AppUpdates.supportedOverride = false;
      addTearDown(() => AppUpdates.supportedOverride = null);
      await pump(tester, ProfileScreen(api: api()));
      final footer = find.text('REPLIT · METRO MANILA · V1.11.0');
      await tester.scrollUntilVisible(
        footer,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(footer, findsOneWidget);
      expect(find.text('Check for updates'), findsNothing);
    });

    testWidgets('an ID in review is not asked for again', (tester) async {
      await pump(tester, ProfileScreen(api: api(idStatus: 'manual_review')));
      expect(find.text('Add your National ID for +50%'), findsNothing);
      expect(find.text('Your National ID is being checked'), findsOneWidget);
    });
  });

  group('verification', () {
    for (final scale in <double>[1.0, 1.5]) {
      testWidgets('each channel says where it stands, at ${scale}x', (
        tester,
      ) async {
        await pump(
          tester,
          VerificationScreen(api: api(idStatus: 'manual_review')),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('VERIFY YOUR ACCOUNT'), findsOneWidget);
        expect(find.text('60%'), findsOneWidget);
        expect(find.text('LIGHT GREEN'), findsOneWidget);
        expect(
          find.text('+40% · Coming soon'),
          findsOneWidget,
          reason: 'phone verification is paused (§10.3)',
        );
        expect(
          find.text('+50% · Submitted — an administrator is checking it'),
          findsOneWidget,
        );
        // Below the fold at a large font scale.
        await tester.scrollUntilVisible(
          find.text('UNDER 50'),
          200,
          scrollable: find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          ),
        );
        // 15 · Verification: a verified address, masked.
        expect(find.text('+10% · m•••@gmail.com'), findsOneWidget);
        expect(find.text('UNDER 50'), findsOneWidget);
      });
    }

    testWidgets('a refused ID can be taken again', (tester) async {
      await pump(tester, VerificationScreen(api: api(idStatus: 'rejected')));
      expect(
        find.text('+50% · Not accepted — take the photos again'),
        findsOneWidget,
      );
    });

    test('the paused phone channel is never the next step', () {
      final s = VerificationState.fromJson({
        'verified_percent': 60,
        'badge': 'light_green',
        'channels': [
          {'type': 'national_id', 'status': 'verified'},
          {'type': 'email', 'status': 'verified'},
        ],
      });
      expect(PhoneNumbers.open, isFalse);
      expect(s.nextStep, isNull);
    });
  });
}
