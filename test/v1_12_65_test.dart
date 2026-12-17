import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/screens/email_gate_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/email_link_sheet.dart';

import 'real_font.dart';

/// v1.12.65: Google Play's copy was for residents (answered "go with the
/// safest", 27 Nov 2026), until v1.12.67 opened it to coordinators and
/// responders again (test/v1_12_67_test.dart). What stays from v1.12.65 is
/// here: "Confirm your email" centred.
void main() {
  _emailGateCentred();
}

/// "Confirm your email" as a full screen. 27 Nov 2026 asked for it centred
/// ("it is not centered"); Figma CIT-24 (v1.12.70) now sets it near the top,
/// read from the left, with "Wrong email? Start over" down the middle.
void _emailGateCentred() {
  testWidgets('Confirm your email reads from the left, near the top', (
    tester,
  ) async {
    await loadAppFont();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = ApiClient(
      client: MockClient((req) async => http.Response('{}', 200)),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: EmailGateScreen(email: 'play@x.ph', api: api),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    const mid = 402 / 2;
    final title = tester.getRect(find.text('CONFIRM YOUR EMAIL'));
    final startOver = tester.getRect(
      find.byKey(const ValueKey('email-start-over')),
    );
    final button = tester.getRect(find.text('SEND THE LINK'));
    expect(title.left, 24);
    expect(find.text('+10%'), findsNothing);
    expect((button.center.dx - mid).abs(), lessThan(1.5));
    expect((startOver.center.dx - mid).abs(), lessThan(1.5));

    // The mail plate 66 under the top of the page, then 20 to the title.
    final area = tester.getRect(find.byType(EmailLinkSheet));
    expect(title.top - area.top, 66 + 56 + 20);
  });
}
