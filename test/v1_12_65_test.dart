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

/// "Confirm your email" as a full screen (27 Nov 2026: "it is not centered").
void _emailGateCentred() {
  testWidgets('Confirm your email sits in the middle, centred', (tester) async {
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
    final badge = tester.getRect(find.text('+10%'));
    final startOver = tester.getRect(
      find.byKey(const ValueKey('email-start-over')),
    );
    final button = tester.getRect(find.text('SEND THE LINK'));
    // Across: the title with its +10%, the button's label and "Wrong
    // email? Start over" all down the middle, like Log out below them.
    expect(((title.left + badge.right) / 2 - mid).abs(), lessThan(1.5));
    expect((button.center.dx - mid).abs(), lessThan(1.5));
    expect((startOver.center.dx - mid).abs(), lessThan(1.5));

    // Down: as much room above the block as below it, in the space above
    // the hotline (the page's own padding is 10 above and 20 below).
    final area = tester.getRect(find.byType(EmailLinkSheet));
    final above = title.top - (area.top + 10);
    final below = (area.bottom - 20) - startOver.bottom;
    expect(above, greaterThan(100));
    expect((above - below).abs(), lessThan(3));
  });
}
