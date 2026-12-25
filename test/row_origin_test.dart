import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/map_cards.dart';
import 'package:replit/widgets/row_origin.dart';

/// "Pages flow" (v2.0.9; 25 Dec 2026): on Android a page grows out of the row
/// that was tapped, and goes back into it.
void main() {
  const size = Size(402, 874);
  var pagesMade = 0;
  setUp(() => pagesMade = 0);

  late StateSetter set;
  late List<String> rows;
  late double above;

  Future<void> pump(
    WidgetTester tester, {
    bool still = false,
    Future<void> Function(BuildContext context, String row)? onTap,
    Widget Function(String id, VoidCallback onTap)? row,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rows = ['One', 'Two', 'Three'];
    above = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return ListView(
                padding: const EdgeInsets.fromLTRB(24, 100, 24, 24),
                children: [
                  SizedBox(height: above),
                  for (final id in rows)
                    Padding(
                      key: ValueKey(id),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: () {
                        void open() => onTap != null
                            ? onTap(context, id)
                            : Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => _Page(
                                    '$id page',
                                    onMade: () => pagesMade++,
                                  ),
                                ),
                              );
                        return row != null
                            ? row(id, open)
                            : ListRow(title: id, onTap: open);
                      }(),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  final growing = find.byType(GrowingPage);

  /// What is shown of the page: its box on the way, null once it is all there.
  Rect? box(WidgetTester tester) {
    final clip = tester.renderObject<RenderClipPath>(
      find.descendant(of: growing, matching: find.byType(ClipPath)).first,
    );
    return clip.clipBehavior == Clip.none
        ? null
        : clip.clipper!.getClip(size).getBounds();
  }

  Rect rowRect(WidgetTester tester, String id) =>
      tester.getRect(find.widgetWithText(ListRow, id));

  void same(Rect? a, Rect b, {double within = 1}) {
    expect(a, isNotNull);
    expect(a!.left, closeTo(b.left, within));
    expect(a.top, closeTo(b.top, within));
    expect(a.right, closeTo(b.right, within));
    expect(a.bottom, closeTo(b.bottom, within));
  }

  testWidgets('a page grows out of the row that was tapped, and goes back '
      'into it', (tester) async {
    await pump(tester);
    final row = rowRect(tester, 'Two');
    final stays = tester.getTopLeft(find.text('One'));

    await tester.tap(find.text('Two'));
    await tester.pump();
    await tester.pump();
    expect(growing, findsOneWidget);
    same(box(tester), row);
    await tester.pump(const Duration(milliseconds: 60));
    final going = box(tester)!;
    expect(going.width, greaterThan(row.width));
    expect(going.height, greaterThan(row.height + 40));
    expect(going.height, lessThan(size.height));
    expect(
      tester.getTopLeft(find.text('One')),
      stays,
      reason: 'the list under it holds still',
    );

    await tester.pumpAndSettle();
    expect(box(tester), isNull, reason: 'all of it is there');
    expect(find.text('Two page'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(_Page)), Offset.zero);
    expect(tester.getSize(find.byType(_Page)), size);
    expect(pagesMade, 1);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final back = box(tester)!;
    expect(back.height, lessThan(size.height));
    expect(tester.getTopLeft(find.text('One')), stays);
    Rect? last = back;
    for (var i = 0; i < 40 && growing.evaluate().isNotEmpty; i++) {
      last = box(tester);
      await tester.pump(const Duration(milliseconds: 16));
    }
    same(last, row, within: 12);
    await tester.pumpAndSettle();
    expect(growing, findsNothing);
    expect(find.text('Two'), findsOneWidget);
    expect(pagesMade, 1, reason: 'the page is one and the same all along');
  });

  testWidgets('back into where the row is by then', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    set(() => above = 200);
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    Rect? last;
    for (var i = 0; i < 40 && growing.evaluate().isNotEmpty; i++) {
      last = box(tester);
      await tester.pump(const Duration(milliseconds: 16));
    }
    same(last, rowRect(tester, 'Two'), within: 12);
  });

  testWidgets('back into where the row was, when it is gone', (tester) async {
    await pump(tester);
    final row = rowRect(tester, 'Two');
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    set(() => rows = ['One', 'Three']);
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    Rect? last;
    for (var i = 0; i < 40 && growing.evaluate().isNotEmpty; i++) {
      last = box(tester);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
    same(last, row, within: 12);
  });

  testWidgets('every kind of row: a map row, an incident card, a panel', (
    tester,
  ) async {
    final kinds = <Widget Function(String, VoidCallback)>[
      (id, open) => MapRow(
        tint: Colors.orange,
        icon: AppIcons.localFireDepartment,
        title: id,
        line: 'near',
        onTap: open,
      ),
      (id, open) => AreaCard(
        status: 'reported',
        title: id,
        place: 'Pasay',
        facts: const [],
        action: 'Review',
        onTap: open,
      ),
      (id, open) => Panel(onTap: open, child: Text(id)),
    ];
    for (final kind in kinds) {
      await pump(tester, row: kind);
      await tester.tap(find.text('Two'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(growing, findsOneWidget);
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a page not opened from a row moves as pages do', (tester) async {
    await pump(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push<void>(
      MaterialPageRoute(builder: (_) => _Page('Plain', onMade: () {})),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(growing, findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Plain'), findsOneWidget);
  });

  testWidgets('a tap that opens a sheet, or a page only after a while, '
      'leaves nothing behind for the next page', (tester) async {
    await pump(
      tester,
      onTap: (context, id) async {
        if (id == 'One') {
          await showModalBottomSheet<void>(
            context: context,
            builder: (_) => const SizedBox(height: 100, child: Text('Sheet')),
          );
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!context.mounted) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => _Page('Later', onMade: () {})),
        );
      },
    );
    await tester.tap(find.text('One'));
    await tester.pumpAndSettle();
    expect(find.text('Sheet'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Three'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 60));
    expect(growing, findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Later'), findsOneWidget);
  });

  testWidgets('a page opened from a row of a page that grew itself', (
    tester,
  ) async {
    await pump(
      tester,
      onTap: (context, id) => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            body: Padding(
              padding: const EdgeInsets.only(top: 300),
              child: Builder(
                builder: (context) => ListRow(
                  title: 'Inner',
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => _Page('Deep', onMade: () {}),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    final inner = tester.getRect(find.widgetWithText(ListRow, 'Inner'));
    await tester.tap(find.text('Inner'));
    await tester.pump();
    await tester.pump();
    expect(growing, findsNWidgets(2));
    final clips = tester
        .renderObjectList<RenderClipPath>(
          find.descendant(of: growing.last, matching: find.byType(ClipPath)),
        )
        .first;
    same(clips.clipper!.getClip(size).getBounds(), inner);
    await tester.pumpAndSettle();
    expect(find.text('Deep'), findsOneWidget);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('Inner'), findsOneWidget);
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('Two'), findsOneWidget);
    expect(growing, findsNothing);
  });

  Future<void> backGesture(
    WidgetTester tester,
    String method, [
    double? progress,
  ]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/backgesture',
    const StandardMethodCodec().encodeMethodCall(
      MethodCall(
        method,
        progress == null
            ? null
            : {
                'touchOffset': [5.0, 300.0],
                'progress': progress,
                'swipeEdge': 0,
              },
      ),
    ),
    (_) {},
  );

  testWidgets('a back swipe moves the page the phone\'s own way', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();

    await backGesture(tester, 'startBackGesture', 0);
    await tester.pump();
    await backGesture(tester, 'updateBackGestureProgress', 0.4);
    await tester.pump();
    expect(box(tester), isNull, reason: 'the finger has it, not the row');
    expect(find.text('Two page'), findsOneWidget);
    expect(pagesMade, 1);

    // Let go early: it is back as it was.
    await backGesture(tester, 'cancelBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('Two page'), findsOneWidget);
    expect(tester.getSize(find.byType(_Page)), size);
    expect(pagesMade, 1);

    await backGesture(tester, 'startBackGesture', 0);
    await tester.pump();
    await backGesture(tester, 'updateBackGestureProgress', 0.6);
    await tester.pump();
    await backGesture(tester, 'commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('Two page'), findsNothing);
    expect(find.text('Two'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with animations removed pages do not grow', (tester) async {
    await pump(tester, still: true);
    await tester.tap(find.text('Two'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(growing, findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Two page'), findsOneWidget);
  });

  testWidgets('an iPhone keeps its own', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await pump(tester);
      await tester.tap(find.text('Two'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(growing, findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Two page'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

class _Page extends StatefulWidget {
  const _Page(this.title, {required this.onMade});

  final String title;
  final VoidCallback onMade;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    widget.onMade();
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(widget.title)));
}
