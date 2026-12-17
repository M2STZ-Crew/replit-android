import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../theme.dart';
import '../theme_choice.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';

/// Settings' Theme row: what is picked, and the picker under it (Figma 14T,
/// "SETTINGS · THEME PICKER (overlay)"), with System added on 12 November
/// 2026 ("add 'System' to dark/light mode, detecting the phone's mode"). The
/// same row on every role's Profile.
class ThemeRow extends StatelessWidget {
  const ThemeRow({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemePick>(
      valueListenable: ThemeChoice.pick,
      builder: (context, pick, _) => ListRow(
        leading: const IconPlate(AppIcons.visibility),
        title: t('Theme'),
        subtitle: pick == ThemePick.system
            ? t('Follows your phone, light or dark')
            : t('Light or dark screens'),
        // Figma CIT-14: the value on the right, no chevron.
        trailing: RowValue(t(pick.label)),
        onTap: () => showThemePicker(context),
      ),
    );
  }
}

/// Opens the picker; the choice applies as it is tapped.
Future<void> showThemePicker(BuildContext context) =>
    showFrameSheet<void>(context, builder: (_) => const ThemeSheet());

class ThemeSheet extends StatelessWidget {
  const ThemeSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemePick>(
      valueListenable: ThemeChoice.pick,
      builder: (context, picked, _) => SheetFrame(
        // Figma CIT-14T: the title, the line under it, then each option, 12
        // apart.
        children: [
          Semantics(
            header: true,
            child: Text(t('THEME'), style: context.type.title),
          ),
          const SizedBox(height: 12),
          Text(
            t('Light or dark screens. The map keeps its own style.'),
            style: context.type.bodySm.copyWith(color: context.pal.textSoft),
          ),
          for (final pick in ThemePick.values) ...[
            const SizedBox(height: 12),
            SettingOption(
              title: t(pick.label),
              meta: pick == ThemePick.system
                  ? t('Follows your phone, light or dark')
                  : null,
              selected: pick == picked,
              onTap: () async {
                await ThemeChoice.choose(pick);
                if (context.mounted) Navigator.of(context).maybePop();
              },
            ),
          ],
        ],
      ),
    );
  }
}
