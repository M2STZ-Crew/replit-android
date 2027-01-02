import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/screens/subadmin/add_responder_screen.dart';
import 'package:replit/screens/subadmin/team_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/skeleton.dart';
import 'package:replit/widgets/toast.dart';

/// A coordinator's responder accounts (v1.12.4, drawn as COO-22 since
/// v2.0.2): where responders get their accounts, with the address shown as
/// the name is typed, and what is left to hand over.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const me = {
    'id': 'c1',
    'full_name': 'Ramon Dizon',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Pasay Fire Volunteers',
  };

  late List<Map<String, dynamic>> sent;
  late List<String> calls;
  late List<Map<String, dynamic>> roster;

  /// What GET /team/responders answers instead of the [roster].
  late Future<http.Response> Function()? list;

  /// Added to what POST /team/responders answers.
  late Map<String, dynamic> made;

  http.Response json(Object? body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      calls.add('${req.method} $path');
      if (path.endsWith('/email-preview')) {
        final first = req.url.queryParameters['first_name']!;
        final last = req.url.queryParameters['last_name']!;
        final base = '${first[0]}$last'.toLowerCase().replaceAll(' ', '');
        return json({'email': '$base.firres@replit.com'});
      }
      if (req.method == 'POST' && path == '/team/responders') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if ('${body['personal_email']}'.endsWith('@mailinator.com')) {
          return json({
            'error': 'disposable_email',
            'message': 'mailinator.com gives out temporary email addresses.',
            'details': {'field': 'personal_email', 'domain': 'mailinator.com'},
          }, 400);
        }
        final account = {
          'id': 'r9',
          'full_name': '${body['first_name']} ${body['last_name']}',
          'email': 'jdelacruz.firres@replit.com',
          'personal_email': body['personal_email'],
          'agency_type': 'fire_volunteer',
          'title': body['title'],
          'is_active': true,
          'responding': false,
          'signed_in': false,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        };
        roster.add(account);
        sent.add(body);
        return json({
          'responder': account,
          'email': 'jdelacruz.firres@replit.com',
          'temporary_password': null,
          'personal_email': body['personal_email'],
          'invite_email_sent': true,
          ...made,
        }, 201);
      }
      if (path.endsWith('/reset-password')) {
        return json({
          'responder': roster.first,
          'email': roster.first['email'],
          'temporary_password': 'Tanker-4821-Sampaguita',
        });
      }
      if (path.endsWith('/deactivate') || path.endsWith('/reactivate')) {
        final id = path.split('/')[3];
        final row = roster.firstWhere((r) => r['id'] == id);
        row['is_active'] = path.endsWith('/reactivate');
        row['responding'] = false;
        return json(row);
      }
      if (path == '/team/responders') {
        return list == null ? json(roster) : list!();
      }
      return http.Response('[]', 200);
    }),
  );

  setUp(() {
    sent = [];
    calls = [];
    list = null;
    made = const {};
    roster = [
      {
        'id': 'r1',
        'full_name': 'Miguel Bautista',
        'email': 'mbautista.firres@replit.com',
        'agency_type': 'fire_volunteer',
        'title': 'Driver',
        'last_vehicle': 'Tanker 1',
        'is_active': true,
        'responding': true,
        'signed_in': true,
      },
      // As an older server sends a row: no title, vehicle or sign-in.
      {
        'id': 'r2',
        'full_name': 'Ana Cruz',
        'email': 'acruz.firres@replit.com',
        'agency_type': 'fire_volunteer',
        'is_active': true,
        'responding': false,
      },
      {
        'id': 'r3',
        'full_name': 'Karlo Ramos',
        'email': 'kramos.firres@replit.com',
        'personal_email': 'karlo@gmail.com',
        'agency_type': 'fire_volunteer',
        'title': 'Nozzle',
        'is_active': true,
        'responding': false,
        'signed_in': false,
        'created_at': '2026-11-02T01:12:00Z',
      },
      {
        'id': 'r4',
        'full_name': 'Lito Santos',
        'email': 'lsantos.firres@replit.com',
        'agency_type': 'fire_volunteer',
        'is_active': false,
        'responding': false,
        'signed_in': true,
      },
    ];
  });

  Future<void> pump(WidgetTester tester, {Map<String, dynamic> as = me}) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: TeamScreen(me: as, api: api()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> openForm(WidgetTester tester) async {
    await tester.tap(find.text('ADD A RESPONDER'));
    await tester.pumpAndSettle();
    expect(find.byType(AddResponderScreen), findsOneWidget);
  }

  Future<void> fill(
    WidgetTester tester, {
    String first = 'Juan',
    String last = 'Dela Cruz',
    String email = 'juan.delacruz@gmail.com',
    String title = '',
  }) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), first);
    await tester.enterText(fields.at(1), last);
    await tester.enterText(fields.at(2), email);
    if (title.isNotEmpty) await tester.enterText(fields.at(3), title);
    await tester.pump(const Duration(milliseconds: 450)); // the debounce
    await tester.pump();
  }

  /// The heading each row stands under, top to bottom.
  List<String> order(WidgetTester tester, List<String> texts) {
    final at = {
      for (final text in texts) text: tester.getTopLeft(find.text(text)).dy,
    };
    return texts.toList()..sort((a, b) => at[a]!.compareTo(at[b]!));
  }

  testWidgets('the roster: on a run, not signed in yet, deactivated', (
    tester,
  ) async {
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('PASAY FIRE VOLUNTEERS'), findsOneWidget);
    expect(find.text('RESPONDERS'), findsOneWidget);
    expect(
      find.text(
        'You create Responder accounts. Your Admin creates Coordinators.',
      ),
      findsOneWidget,
    );
    // Figma COO-22: what they do and the vehicle they last had.
    expect(find.text('Driver · Tanker 1'), findsOneWidget);
    expect(find.text('On a run'), findsOneWidget);
    // Without either, the address they sign in with; and an older server
    // that does not say who signed in leaves nobody "waiting".
    expect(find.text('acruz.firres@replit.com'), findsOneWidget);
    expect(find.text('Waiting'), findsOneWidget);
    expect(find.textContaining('Created 2 Nov'), findsOneWidget);
    expect(find.text('2 ACCOUNTS'), findsOneWidget);
    expect(find.text('1 ACCOUNT'), findsNWidgets(2));
    const lines = [
      'ACTIVE',
      'Miguel Bautista',
      'Ana Cruz',
      'NOT SIGNED IN YET',
      'Karlo Ramos',
      'DEACTIVATED',
      'Lito Santos',
    ];
    expect(order(tester, lines), lines);
  });

  testWidgets('without an organisation the agency stands over the title', (
    tester,
  ) async {
    await pump(tester, as: {...me}..remove('organization_name'));
    expect(find.text('FIRE VOLUNTEER'), findsOneWidget);
  });

  testWidgets('the newest account waits at the top', (tester) async {
    roster.add({
      ...roster[2],
      'id': 'r5',
      'full_name': 'Dan Soriano',
      'created_at': '2026-11-20T01:12:00Z',
    });
    await pump(tester);
    expect(order(tester, ['Karlo Ramos', 'Dan Soriano']), [
      'Dan Soriano',
      'Karlo Ramos',
    ]);
  });

  test('when an account was made, in a line', () {
    final now = DateTime(2026, 12, 24, 14, 30);
    expect(createdText(now, now: now), 'Created just now');
    expect(
      createdText(DateTime(2026, 12, 24, 9, 12), now: now),
      'Created 9:12 AM',
    );
    expect(
      createdText(DateTime(2026, 12, 23, 17, 40), now: now),
      'Created yesterday 5:40 PM',
    );
    expect(createdText(null, now: now), 'Not signed in yet');
  });

  // Figma COO-22 Loading, Empty and Error.
  testWidgets('loading: four rows on their way, said once', (tester) async {
    list = () => Completer<http.Response>().future;
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(find.byType(SkeletonList), findsOneWidget);
    expect(find.bySemanticsLabel('Loading your responders…'), findsOneWidget);
    expect(find.text('NO ACCOUNTS YET'), findsNothing);
    // What can be used already is real: the title and the button.
    expect(find.text('ADD A RESPONDER'), findsOneWidget);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(ApiClient.answerLimit);
  });

  testWidgets('nobody yet', (tester) async {
    roster = [];
    await pump(tester);
    expect(find.text('NO ACCOUNTS YET'), findsOneWidget);
    expect(find.text('Accounts you create appear here.'), findsOneWidget);
    expect(find.text('0 ACCOUNTS'), findsOneWidget);
    expect(find.text('NOT SIGNED IN YET'), findsNothing);
  });

  testWidgets('a list that did not load says so, and Try again asks again', (
    tester,
  ) async {
    list = () async => throw http.ClientException('offline');
    await pump(tester);
    expect(find.text("Couldn't load this list"), findsOneWidget);
    expect(find.text('Check your connection, then try again.'), findsOneWidget);
    list = null;
    await tester.tap(find.text('TRY AGAIN'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load this list"), findsNothing);
    expect(find.text('Miguel Bautista'), findsOneWidget);
  });

  testWidgets('and still says so when the server answers with a problem', (
    tester,
  ) async {
    list = () async => json({'error': 'internal', 'message': 'down'}, 500);
    await pump(tester);
    expect(find.text("Couldn't load this list"), findsOneWidget);
    await tester.tap(find.text('TRY AGAIN'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load this list"), findsOneWidget);
    expect(find.text('TRY AGAIN'), findsOneWidget, reason: 'ready again');
  });

  testWidgets('a refresh that fails keeps the list', (tester) async {
    await pump(tester);
    list = () async => throw http.ClientException('offline');
    await tester.fling(
      find.text('Miguel Bautista'),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Miguel Bautista'), findsOneWidget);
    expect(find.text("Couldn't load this list"), findsOneWidget);
    expect(find.byType(ToastBody), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
  });

  // The 6 November list: their own email instead of a mobile number, and
  // a link there to set the password, so nothing to hand over.
  testWidgets('a new responder: the address as the name is typed, and the '
      'link to set a password goes to their own email', (tester) async {
    await pump(tester);
    await openForm(tester);
    expect(find.text('ADD A RESPONDER'), findsOneWidget, reason: 'the title');
    expect(find.text('They join your organisation only'), findsOneWidget);
    expect(
      find.text('Their sign-in address is made from their name.'),
      findsOneWidget,
    );

    await fill(tester, title: 'Driver');
    expect(
      find.text('They sign in as jdelacruz.firres@replit.com.'),
      findsOneWidget,
    );
    expect(find.text('Mobile (optional)'), findsNothing);

    await tester.tap(find.text('CREATE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /team/responders'));
    expect(sent.single, {
      'first_name': 'Juan',
      'last_name': 'Dela Cruz',
      'personal_email': 'juan.delacruz@gmail.com',
      'title': 'Driver',
    });
    // Figma COO-22c: back on the list, with the new one at the top of those
    // who have not signed in.
    expect(find.byType(AddResponderScreen), findsNothing);
    expect(find.text('Account created for Juan Dela Cruz'), findsOneWidget);
    expect(find.text('Account ready'), findsNothing, reason: 'nothing to hand');
    expect(find.text('Created just now'), findsOneWidget);
    expect(order(tester, ['Karlo Ramos', 'Juan Dela Cruz']), [
      'Juan Dela Cruz',
      'Karlo Ramos',
    ]);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('an empty position is not sent', (tester) async {
    await pump(tester);
    await openForm(tester);
    await fill(tester);
    await tester.tap(find.text('CREATE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(sent.single.containsKey('title'), isFalse);
    expect(sent.single.containsKey('mobile'), isFalse);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('when the email did not go, the address is theirs to pass on', (
    tester,
  ) async {
    made = {
      'invite_email_sent': false,
      'detail':
          'The account is ready, but the email to juan.delacruz@gmail.com '
          'could not be sent. They can use “Forgot password?” on the app.',
    };
    await pump(tester);
    await openForm(tester);
    await fill(tester);
    await tester.tap(find.text('CREATE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(find.text('Account ready'), findsOneWidget);
    expect(find.text('jdelacruz.firres@replit.com'), findsOneWidget);
    expect(find.text('The email did not go'), findsOneWidget);
    expect(find.textContaining('could not be sent'), findsOneWidget);
    expect(find.text('Password'), findsNothing);
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    expect(find.text('Account ready'), findsNothing);
    expect(find.text('Juan Dela Cruz'), findsOneWidget, reason: 'now listed');
  });

  testWidgets('what is missing is said under each field, the first focused', (
    tester,
  ) async {
    await pump(tester);
    await openForm(tester);
    await tester.tap(find.text('CREATE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(find.text('Enter their first name.'), findsOneWidget);
    expect(find.text('Enter their surname.'), findsOneWidget);
    expect(find.text('Enter an email like name@gmail.com.'), findsOneWidget);
    expect(sent, isEmpty);
    final first = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(first.focusNode!.hasFocus, isTrue);
    // Typing takes the message away.
    await tester.enterText(find.byType(TextField).at(0), 'Juan');
    await tester.pump();
    expect(find.text('Enter their first name.'), findsNothing);
    expect(find.text('Enter their surname.'), findsOneWidget);
  });

  testWidgets('a @replit.com address is not their own email', (tester) async {
    await pump(tester);
    await openForm(tester);
    await fill(tester, email: 'jdelacruz.firres@replit.com');
    await tester.tap(find.text('CREATE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(find.textContaining('have no mailbox'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('a temporary email address is refused, in the app\'s words', (
    tester,
  ) async {
    await pump(tester);
    await openForm(tester);
    await fill(tester, email: 'juan@mailinator.com');
    await tester.tap(find.text('CREATE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "Temporary email addresses can't be used. Use your own, like Gmail.",
      ),
      findsOneWidget,
    );
    expect(find.byType(AddResponderScreen), findsOneWidget);
  });

  testWidgets('deactivating asks first, then turns the account off', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Miguel Bautista'));
    await tester.pumpAndSettle();
    expect(find.text('On a run now.'), findsOneWidget);
    await tester.tap(find.text('DEACTIVATE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('on a response now'),
      findsOneWidget,
      reason: 'they are told their run is released',
    );
    expect(calls.where((c) => c.startsWith('POST')), isEmpty);
    await tester.tap(find.text('DEACTIVATE'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /team/responders/r1/deactivate'));
    expect(find.text('Miguel Bautista can no longer sign in.'), findsOneWidget);
    const lines = ['DEACTIVATED', 'Miguel Bautista', 'Lito Santos'];
    expect(order(tester, lines), lines);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('and back on, without asking', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Lito Santos'));
    await tester.pumpAndSettle();
    expect(find.text('RESET PASSWORD'), findsNothing);
    await tester.tap(find.text('REACTIVATE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /team/responders/r4/reactivate'));
    expect(find.text('DEACTIVATED'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a new password is shown once, to hand over', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pump(tester);
    await tester.tap(find.text('Miguel Bautista'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RESET PASSWORD'));
    await tester.pumpAndSettle();
    expect(find.text('Give Miguel Bautista a new password?'), findsOneWidget);
    await tester.tap(find.text('NEW PASSWORD'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /team/responders/r1/reset-password'));
    expect(find.text('SHOWN ONLY ONCE'), findsOneWidget);
    await tester.tap(find.text('Tanker-4821-Sampaguita'));
    await tester.pumpAndSettle();
    expect(copied, 'Tanker-4821-Sampaguita');
    expect(find.text('Password copied.'), findsOneWidget);
    // A stray tap over the sheet must not lose it.
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    expect(find.text('Tanker-4821-Sampaguita'), findsOneWidget);
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    expect(find.text('Tanker-4821-Sampaguita'), findsNothing);
  });

  testWidgets('one who has not signed in: what to do about a lost link', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Karlo Ramos'));
    await tester.pumpAndSettle();
    expect(find.byType(SheetTitles), findsOneWidget);
    expect(find.textContaining('and not signed in yet.'), findsOneWidget);
    expect(find.textContaining('“Forgot password?” sends'), findsOneWidget);
    expect(find.text('kramos.firres@replit.com'), findsOneWidget);
    expect(find.text('RESET PASSWORD'), findsOneWidget);
  });
}
