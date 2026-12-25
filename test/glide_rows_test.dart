import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:replit/theme.dart';
import 'package:replit/widgets/glide_rows.dart';

/// "Lists glide" (v2.0.9; 25 Dec 2026): measured in what is painted, because
/// a row is laid out in its new place from the first frame.
void main() {
  const red = Color(0xFFFF0000);
  const green = Color(0xFF00FF00);
  const blue = Color(0xFF0000FF);
  const white = Color(0xFFFFFFFF);
  const colours = {'a': red, 'b': green, 'c': blue, 'd': white};

  final picture = GlobalKey();
  late StateSetter set;
  late List<String> rows;
  late bool loaded;
  late double above;

  Widget row(String id) => GlideRow(
    id: id,
    radius: 0,
    child: SizedBox(
      height: 60,
      child: ColoredBox(color: colours[id] ?? const Color(0xFF888888)),
    ),
  );

  Future<void> pump(
    WidgetTester tester, {
    List<String> first = const ['a', 'b', 'c'],
    bool still = false,
    bool ready = true,
    Arrivals? arrivals,
    double height = 400,
    bool scrolls = true,
  }) async {
    tester.view.physicalSize = const Size(300, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rows = [...first];
    loaded = ready;
    above = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(300, 400),
            disableAnimations: still,
          ),
          child: RepaintBoundary(
            key: picture,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                height: height,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    set = setState;
                    final children = [
                      SizedBox(height: above),
                      if (loaded)
                        for (final id in rows) row(id),
                    ];
                    return GlideRows(
                      ids: loaded ? [...rows] : null,
                      arrivals: arrivals,
                      child: scrolls
                          ? ListView(
                              padding: EdgeInsets.zero,
                              addRepaintBoundaries: false,
                              children: children,
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: children,
                            ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<ByteData> paint(WidgetTester tester) async {
    final boundary =
        picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!;
    }))!;
  }

  Color at(ByteData data, int x, int y) {
    final i = (y * 300 + x) * 4;
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  }

  /// Where [id]'s colour first shows, going down the middle of the list.
  Future<int?> top(WidgetTester tester, String id, {int x = 150}) async {
    final data = await paint(tester);
    for (var y = 0; y < 400; y++) {
      if (at(data, x, y) == colours[id]) return y;
    }
    return null;
  }

  /// Where [id] is laid out: its new place, from the first frame on.
  double laidOut(WidgetTester tester, String id) => tester
      .getTopLeft(find.byWidgetPredicate((w) => w is GlideRow && w.id == id))
      .dy;

  // A row lower in the list is painted over one above it, so it is the one
  // to measure where two pass each other.
  testWidgets('a row that changes place glides there', (tester) async {
    await pump(tester);
    expect(await top(tester, 'a'), 0);
    expect(await top(tester, 'c'), 120);

    set(() => rows = ['c', 'a', 'b']);
    await tester.pump();
    // The first frame still shows it where it was.
    expect(await top(tester, 'c'), 120);
    expect(await top(tester, 'a'), 0);
    expect(laidOut(tester, 'c'), 0);
    expect(laidOut(tester, 'a'), 60);

    await tester.pump(const Duration(milliseconds: 80));
    final going = (await top(tester, 'a'))!;
    expect(going, inExclusiveRange(5, 55));
    await tester.pump(const Duration(milliseconds: 80));
    expect(await top(tester, 'a'), inExclusiveRange(going, 60));
    await tester.pump(GlideRow.glide);
    expect(await top(tester, 'c'), 0);
    expect(await top(tester, 'a'), 60);
    expect(await top(tester, 'b'), 120);
  });

  testWidgets('and turns round if the order changes again on the way', (
    tester,
  ) async {
    await pump(tester);
    set(() => rows = ['c', 'a', 'b']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final going = (await top(tester, 'b'))!;
    expect(going, inExclusiveRange(65, 115));
    set(() => rows = ['a', 'b', 'c']);
    await tester.pump();
    // The last again, so painted over the others; it had twice as far to go.
    expect(
      await top(tester, 'c'),
      closeTo(120 - 2 * (going - 60), 2),
      reason: 'from where it is, not from where it was going',
    );
    await tester.pump(GlideRow.glide);
    await tester.pump();
    expect(await top(tester, 'b'), 60);
    expect(await top(tester, 'c'), 120);
  });

  testWidgets('rows glide down when something comes in above them', (
    tester,
  ) async {
    await pump(tester);
    set(() => above = 100);
    await tester.pump();
    expect(await top(tester, 'a'), 0);
    await tester.pump(GlideRow.glide);
    await tester.pump();
    expect(await top(tester, 'a'), 100);
  });

  testWidgets('a new one slides in from the left and glows once', (
    tester,
  ) async {
    await pump(tester);
    set(() => rows = ['d', 'a', 'b', 'c']);
    await tester.pump();
    // Not there yet, and the others still where they were.
    expect(await top(tester, 'd'), isNull);
    expect(await top(tester, 'a'), 0);

    await tester.pump(const Duration(milliseconds: 60));
    final coming = await paint(tester);
    expect(
      at(coming, 295, 5),
      isNot(at(coming, 150, 5)),
      reason: 'its right end is not there yet',
    );

    // Its ring, inside its edge, at its strongest.
    await tester.pump(const Duration(milliseconds: 440));
    final glowing = await paint(tester);
    final tone = AppPalette.dark.accent;
    expect(at(glowing, 150, 1), tone);
    expect(at(glowing, 1, 30), tone);
    expect(at(glowing, 150, 30), white);

    await tester.pump(GlideRow.glow);
    await tester.pump();
    final after = await paint(tester);
    expect(at(after, 150, 1), white);
    expect(at(after, 1, 30), white);
    expect(await top(tester, 'a'), 60);
    expect(tester.binding.transientCallbackCount, 0, reason: 'and rests');
  });

  testWidgets('the list as it is first read is no news', (tester) async {
    await pump(tester, ready: false);
    set(() => loaded = true);
    await tester.pump();
    expect(await top(tester, 'a'), 0);
    expect(tester.binding.transientCallbackCount, 0);

    // One that goes and comes back is none either.
    set(() => rows = ['a', 'c']);
    await tester.pump();
    await tester.pump(GlideRow.glide);
    await tester.pump();
    set(() => rows = ['a', 'b', 'c']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // Under the one that makes room for it, whole and in its place.
    final coming = await paint(tester);
    expect(at(coming, 150, 61), green);
    expect(at(coming, 299, 61), green, reason: 'it does not slide in');
    await tester.pump(GlideRow.glide);
    await tester.pump(const Duration(milliseconds: 120));
    final data = await paint(tester);
    expect(at(data, 150, 61), green, reason: 'no ring');
    expect(await top(tester, 'c'), 120);
  });

  testWidgets('the list scrolls as ever: nothing glides after a finger', (
    tester,
  ) async {
    await pump(tester, height: 130);
    expect(await top(tester, 'a'), 0);
    final finger = await tester.startGesture(const Offset(150, 100));
    await finger.moveBy(const Offset(0, -30));
    await tester.pump();
    await finger.moveBy(const Offset(0, -20));
    await tester.pump();
    final on = laidOut(tester, 'b');
    expect(on, lessThan(60), reason: 'it did scroll');
    expect(await top(tester, 'b'), closeTo(on, 1));
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a row that moved while it was out of view is just there', (
    tester,
  ) async {
    await pump(
      tester,
      first: ['a', 'x1', 'x2', 'x3', 'x4', 'x5', 'x6', 'c'],
      height: 130,
    );
    final list = tester.state<ScrollableState>(find.byType(Scrollable));
    list.position.jumpTo(350);
    await tester.pump();
    expect(await top(tester, 'c'), 420 - 350);
    list.position.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    set(() => rows = ['a', 'x1', 'x2', 'x3', 'c', 'x4', 'x5', 'x6']);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    list.position.jumpTo(200);
    await tester.pump();
    expect(await top(tester, 'c'), 240 - 200);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('a list that does not scroll glides too', (tester) async {
    await pump(tester, scrolls: false);
    set(() => rows = ['b', 'a', 'c']);
    await tester.pump();
    expect(await top(tester, 'b'), 60);
    await tester.pump(GlideRow.glide);
    await tester.pump();
    expect(await top(tester, 'b'), 0);
  });

  testWidgets('with animations removed a row is where it belongs', (
    tester,
  ) async {
    await pump(tester, still: true);
    set(() => rows = ['d', 'c', 'a', 'b']);
    await tester.pump();
    expect(await top(tester, 'd'), 0);
    expect(await top(tester, 'c'), 60);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('news that came while the list was away glows when it is back', (
    tester,
  ) async {
    final news = Arrivals()..tell(['a', 'b', 'c']);
    news.tell(['d', 'a', 'b', 'c']);
    await pump(tester, first: ['d', 'a', 'b', 'c'], arrivals: news);
    await tester.pump(const Duration(milliseconds: 500));
    final data = await paint(tester);
    expect(at(data, 150, 1), AppPalette.dark.accent);
    await tester.pump(GlideRow.glow);
    await tester.pump();
  });

  test('what is news', () {
    final news = Arrivals();
    news.tell(null);
    news.tell(['a', 'b']);
    expect(news.take('a'), isFalse, reason: 'how things are');
    news.tell(['a', 'b', 'c']);
    news.tell(['a', 'b', 'c']);
    news.tell(null);
    expect(news.take('c'), isTrue);
    expect(news.take('c'), isFalse, reason: 'once');
    news.tell(['a', 'b', 'c', 'd']);
    news.tell(['a', 'b', 'c']);
    expect(news.take('d'), isFalse, reason: 'gone before it was seen');
  });

  group('on a map', () {
    testWidgets('a new fire drops in; one that was there does not move', (
      tester,
    ) async {
      final news = Arrivals()..tell(['old']);
      late StateSetter set;
      var ids = ['old'];
      Widget pin(String id) => SizedBox(
        width: 40,
        height: 40,
        child: DropIn(
          key: ValueKey(id),
          id: id,
          arrivals: news,
          child: SizedBox.expand(key: ValueKey('pin $id')),
        ),
      );
      Future<void> pump({bool still = false}) => tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: StatefulBuilder(
              builder: (context, setState) {
                set = setState;
                news.tell(ids);
                return Padding(
                  padding: const EdgeInsets.only(top: 200),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final id in ids) pin(id)],
                  ),
                );
              },
            ),
          ),
        ),
      );
      double top(String id) =>
          tester.getRect(find.byKey(ValueKey('pin $id'))).top;

      await pump();
      expect(top('old'), 200);
      set(() => ids = ['old', 'new']);
      await tester.pump();
      expect(top('old'), 200);
      expect(top('new'), lessThan(160), reason: 'above its place');
      await tester.pump(const Duration(milliseconds: 380));
      expect(top('new'), closeTo(200, 8), reason: 'and lands');
      await tester.pump(const Duration(milliseconds: 200));
      expect(top('new'), 200);

      set(() => ids = ['old', 'new', 'third']);
      await pump(still: true);
      expect(top('third'), 200, reason: 'at once where nothing may move');
    });
  });
}
