// "Same feel everywhere" (v2.0.9; 25 Dec 2026): a tick for a tab, a switch or
// a choice, a firm tap for a main button, two beats for what went out, a buzz
// for what did not.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:replit/alerts/touch.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/i18n/language_switch.dart';
import 'package:replit/privacy/contact_mask.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/felt.dart';
import 'package:replit/widgets/field_ops.dart';
import 'package:replit/widgets/map_layers.dart';
import 'package:replit/widgets/toast.dart';
import 'package:replit/widgets/top_banner.dart';

void main() {
  final felt = <String>[];
  var pressed = 0;
  void press() => pressed++;

  setUp(() {
    felt.clear();
    pressed = 0;
    Touch.onFelt = felt.add;
    LanguageChoice.current.value = AppLanguage.en;
  });
  tearDown(() {
    Touch.onFelt = null;
    LanguageChoice.current.value = AppLanguage.en;
  });

  Future<void> show(WidgetTester tester, Widget body) => tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(AppPalette.dark),
      home: Scaffold(
        body: Align(alignment: Alignment.topLeft, child: body),
      ),
    ),
  );

  /// Pressed by a finger, and by a screen reader: [felt] each time.
  Future<void> pressBoth(
    WidgetTester tester,
    Widget control,
    List<String> feels, {
    required String because,
  }) async {
    final reader = tester.ensureSemantics();
    await show(tester, control);
    felt.clear();
    pressed = 0;
    await tester.tapAt(tester.getCenter(find.byWidget(control)));
    await tester.pump();
    expect(felt, feels, reason: '$because, by a finger');
    final before = pressed;
    felt.clear();
    final taps = find.semantics.byPredicate(
      (node) => node.getSemanticsData().hasAction(SemanticsAction.tap),
    );
    if (taps.evaluate().isNotEmpty) {
      tester.semantics.tap(taps.first);
      await tester.pump();
      expect(felt, feels, reason: '$because, by a screen reader');
      expect(pressed, before * 2, reason: because);
    } else {
      expect(feels, isEmpty, reason: because);
    }
    reader.dispose();
  }

  testWidgets('a choice ticks when it changes', (tester) async {
    for (final on in [false, true]) {
      final feels = [if (!on) 'tick'];
      final controls = <String, Widget>{
        'SettingOption': SettingOption(
          title: 'Dark',
          selected: on,
          onTap: press,
        ),
        'CountSegment': CountSegment(
          count: 2,
          label: 'Active',
          tone: SegmentTone.values.first,
          selected: on,
          onTap: press,
        ),
        'RadioRow': RadioRow(label: 'Fire', selected: on, onTap: press),
        'ChoiceRow': ChoiceRow(title: 'Safe', selected: on, onTap: press),
        'PickChip': PickChip(label: 'Urgent', selected: on, onTap: press),
      };
      for (final MapEntry(key: name, value: control) in controls.entries) {
        await pressBoth(tester, control, feels, because: '$name, on: $on');
        expect(pressed, greaterThan(0), reason: name);
      }
    }
  });

  testWidgets('a switch ticks either way', (tester) async {
    for (final on in [false, true]) {
      final controls = <String, Widget>{
        'AppSwitch': AppSwitch(value: on, onChanged: (_) => press()),
        'AppCheckbox': AppCheckbox(
          value: on,
          onChanged: (_) => press(),
          label: 'I agree',
        ),
        'CheckRow': CheckRow(label: 'Hose', checked: on, onTap: press),
        // The row that flips its switch feels as the switch does.
        'ListRow': ListRow(
          title: 'Fire alert sound',
          trailing: AppSwitch(value: on, onChanged: (_) => press()),
          onTap: press,
        ),
        'MapLayerChip': MapLayerChip(
          label: 'Fires',
          tone: const Color(0xFFFF544E),
          on: on,
          onTap: press,
        ),
        'ChoiceRow, several': ChoiceRow(
          title: 'Police',
          selected: on,
          multiple: true,
          onTap: press,
        ),
      };
      for (final MapEntry(key: name, value: control) in controls.entries) {
        await pressBoth(tester, control, ['tick'], because: '$name, on: $on');
        expect(pressed, greaterThan(0), reason: name);
      }
    }
  });

  testWidgets('one that is disabled gives none', (tester) async {
    final controls = <String, Widget>{
      'AppSwitch': const AppSwitch(value: true, onChanged: null),
      'SettingOption': const SettingOption(
        title: 'Dark',
        selected: false,
        onTap: null,
      ),
      'ChoiceRow': const ChoiceRow(title: 'Safe', selected: false, onTap: null),
      'PickChip': const PickChip(label: 'Urgent', selected: false, onTap: null),
      'AppButton': const AppButton('Send'),
    };
    for (final MapEntry(key: name, value: control) in controls.entries) {
      await pressBoth(tester, control, const [], because: name);
      expect(pressed, 0, reason: name);
    }
  });

  testWidgets('the filters, the language, a hidden number', (tester) async {
    var picked = 'All';
    await show(
      tester,
      StatefulBuilder(
        builder: (context, set) => SizedBox(
          height: 48,
          child: FilterChips(
            options: const ['All', 'Unread'],
            selected: picked,
            onSelect: (to) => set(() => picked = to),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Unread'));
    await tester.pump();
    expect(picked, 'Unread');
    expect(felt, ['tick']);
    await tester.tap(find.text('Unread'));
    await tester.pump();
    expect(felt, ['tick'], reason: 'nothing changed');

    felt.clear();
    await show(tester, const LanguageSwitch());
    await tester.tap(find.text(AppLanguage.tl.label));
    await tester.pump(const Duration(milliseconds: 300));
    expect(LanguageChoice.current.value, AppLanguage.tl);
    expect(felt, ['tick']);

    felt.clear();
    await show(tester, const ContactMaskToggle(ContactField.mobile));
    await tester.tap(find.byType(ContactMaskToggle));
    await tester.pump(const Duration(milliseconds: 300));
    expect(felt, ['tick']);
  });

  testWidgets('a list pulled down ticks as it is let go of', (tester) async {
    var read = 0;
    await show(
      tester,
      PullToRefresh(
        onRefresh: () async => read++,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [SizedBox(height: 200, child: Text('A fire'))],
        ),
      ),
    );
    await tester.drag(find.text('A fire'), const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(read, 0, reason: 'not far enough');
    expect(felt, isEmpty);
    await tester.fling(find.text('A fire'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(read, 1);
    expect(felt, ['tick']);
  });

  testWidgets('what went out is two beats, what did not is a buzz', (
    tester,
  ) async {
    final banner = GlobalKey<TopBannerState>();
    late ScaffoldMessengerState messenger;
    await show(
      tester,
      Builder(
        builder: (context) {
          messenger = ScaffoldMessenger.of(context);
          return TopBanner(key: banner);
        },
      ),
    );
    banner.currentState!.sent('Request sent to your Admin');
    expect(felt, ['sent']);
    messenger.toast('Profile updated.', ToastTone.success);
    expect(felt, ['sent', 'sent']);
    messenger.toast('Could not save.', ToastTone.error);
    expect(felt, ['sent', 'sent', 'problem']);
    messenger.toast('Nothing new.');
    expect(felt, hasLength(3), reason: 'only told');
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
  });

  testWidgets('a failure said on the page buzzes once, and again for another', (
    tester,
  ) async {
    Widget page(String? why) => Column(
      children: [
        if (why != null)
          FeltProblem(
            why,
            child: InlineAlert(tone: AlertTone.danger, body: why),
          ),
      ],
    );
    await show(tester, page(null));
    expect(felt, isEmpty);
    await show(tester, page('Check your connection.'));
    expect(felt, ['problem']);
    await show(tester, page('Check your connection.'));
    expect(felt, ['problem'], reason: 'the page was only drawn again');
    await show(tester, page('This number is taken.'));
    expect(felt, ['problem', 'problem']);
    await show(tester, page(null));
    await show(tester, page('This number is taken.'));
    expect(felt, hasLength(3), reason: 'tried again, and it failed again');
  });
}
