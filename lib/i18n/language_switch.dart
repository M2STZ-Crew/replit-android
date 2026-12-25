import 'dart:async';

import 'package:flutter/material.dart';

import '../alerts/touch.dart';
import '../api/api_client.dart';
import '../api/session.dart';
import '../theme.dart';
import '../widgets/app_icons.dart';
import '../widgets/coordinator_kit.dart';
import '../widgets/design.dart';
import 'i18n.dart';

/// "English | Tagalog": the resident's language, in onboarding and on
/// Profile. Each option is written in its own language, so someone who reads
/// only one of them can always find it.
///
/// Changing it repaints every screen at once (LanguageScope) and tells the
/// server, so alerts from then on come in the same language.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({super.key, this.api});

  final ApiClient? api;

  /// Choose [language] here and on the server. The server half is
  /// best-effort: signed out, or offline, the phone's choice still stands and
  /// is sent again with the next sign-in (PushService.syncForUser).
  static Future<void> choose(AppLanguage language, {ApiClient? api}) async {
    await LanguageChoice.set(language);
    // Saved to the account below; until then this phone's choice stands.
    await LanguageChoice.markUnsaved(true);
    if (!Session.instance.isAuthenticated) return;
    try {
      await (api ?? ApiClient()).setLanguage(language.code);
      await LanguageChoice.markUnsaved(false);
    } catch (_) {
      // Sent again later.
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: LanguageChoice.current,
      builder: (context, chosen, _) => Semantics(
        label: t('Language'),
        container: true,
        child: Container(
          height: 44,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: context.pal.glass,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: context.pal.line),
          ),
          child: Row(
            children: [
              for (final language in AppLanguage.values)
                Expanded(
                  child: _Segment(
                    label: language.label,
                    selected: language == chosen,
                    onTap: () => unawaited(choose(language, api: api)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final onTap = selected ? this.onTap : Touch.ticks(this.onTap);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: Motion.of(context).state,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? pal.selectedFill : null,
            borderRadius: BorderRadius.circular(AppRadius.control - 3),
            border: selected
                ? Border.all(color: pal.selectedEdge, width: 1.5)
                : null,
          ),
          child: Text(
            label,
            style: context.type.label.copyWith(
              color: selected ? pal.onBackground : pal.textSoft,
            ),
          ),
        ),
      ),
    );
  }
}

/// Settings' Language row (Figma CIT-14): the language in use on the right,
/// and a tap opens the picker (CIT-14L). The same row as Theme's.
///
/// The plate draws Figma's open book (Material Symbols "menu_book", in the
/// icon font since v1.12.70).
class LanguageRow extends StatelessWidget {
  const LanguageRow({super.key, this.api});

  final ApiClient? api;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: LanguageChoice.current,
      builder: (context, chosen, _) => ListRow(
        key: const ValueKey('language-row'),
        leading: const IconPlate(AppIcons.menuBook),
        title: t('Language'),
        subtitle: t('Your alerts come in the same language'),
        trailing: RowValue(chosen.label),
        onTap: () => showLanguagePicker(context, api: api),
      ),
    );
  }
}

Future<void> showLanguagePicker(BuildContext context, {ApiClient? api}) =>
    showFrameSheet<void>(context, builder: (_) => LanguageSheet(api: api));

/// The language picker (Figma CIT-14L): English or Tagalog, the chosen one
/// ticked. Picking one closes it.
class LanguageSheet extends StatelessWidget {
  const LanguageSheet({super.key, this.api});

  final ApiClient? api;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: LanguageChoice.current,
      builder: (context, chosen, _) => SheetFrame(
        children: [
          Semantics(
            header: true,
            child: Text(t('LANGUAGE'), style: context.type.title),
          ),
          const SizedBox(height: 12),
          Text(
            t('Changes the words on every screen.'),
            style: context.type.bodySm.copyWith(color: context.pal.textSoft),
          ),
          for (final language in AppLanguage.values) ...[
            const SizedBox(height: 12),
            SettingOption(
              title: language.label,
              selected: language == chosen,
              // The choice holds on this phone at once. The account learns of
              // it behind the closed sheet, however slow the signal (v2.0.5).
              onTap: () {
                unawaited(LanguageSwitch.choose(language, api: api));
                Navigator.of(context).maybePop();
              },
            ),
          ],
        ],
      ),
    );
  }
}
