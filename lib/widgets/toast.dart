import 'package:flutter/material.dart';

import '../alerts/touch.dart';
import '../i18n/i18n.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'design.dart';

/// What a short message says: its edge and its glyph.
enum ToastTone {
  success(AppIcons.check),
  error(AppIcons.warning),
  info(AppIcons.info);

  const ToastTone(this.glyph);

  final IconData glyph;

  /// The palette's word for it (AppPalette.statusMark, statusTint).
  Color of(AppPalette pal) => switch (this) {
    success => pal.ok,
    error => pal.live,
    info => pal.info,
  };
}

/// The box a short message stands in (Figma Toast 385:450): a glyph, the
/// words, and at most one thing to do about it.
class ToastBody extends StatelessWidget {
  const ToastBody(
    this.text, {
    super.key,
    this.tone = ToastTone.info,
    this.glyph,
    this.detail,
    this.tinted = false,
    this.action,
    this.onAction,
    this.onClose,
  });

  final String text;
  final ToastTone tone;

  /// Instead of the tone's own: a flame on news of a fire.
  final IconData? glyph;

  /// A line under [text]: what an alert goes on to say.
  final String? detail;

  /// On its tone's tint, for news of a fire.
  final bool tinted;

  /// The word on its Text button, which sends the message away and does
  /// [onAction].
  final String? action;
  final VoidCallback? onAction;

  /// With it, a ✕ at the end.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final status = tone.of(pal);
    final box = pal.surfaceSubtle;
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: EdgeInsetsDirectional.fromSTEB(
        16,
        4,
        onClose == null ? 16 : 4,
        4,
      ),
      decoration: BoxDecoration(
        color: tinted ? Color.alphaBlend(pal.statusTint(status), box) : box,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: pal.statusMark(status)),
      ),
      child: Row(
        children: [
          AppIcon(glyph ?? tone.glyph, size: 20, color: pal.onBackground),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(text, style: context.type.rowTitleLg),
                  if (detail case final more?) ...[
                    const SizedBox(height: 2),
                    Text(more, style: context.type.bodySm),
                  ],
                ],
              ),
            ),
          ),
          if (action case final word?)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 0, 4),
              child: TextLink(
                word,
                padding: 12,
                onTap: () {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  onAction?.call();
                },
              ),
            ),
          if (onClose != null)
            IconButton(
              tooltip: t('Close'),
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              padding: EdgeInsets.zero,
              icon: AppIcon(AppIcons.close, size: 20, color: pal.label),
              onPressed: onClose,
            ),
        ],
      ),
    );
  }
}

/// [body] over the app: 24 px from the sides, above the nav bar or the
/// action bar. The snack bar itself is only its place and its time; Flutter
/// announces it to a screen reader as a polite live region. [above] is the
/// height at the foot of the page that it leaves free.
SnackBar toastBar(
  ToastBody body, {
  required Duration duration,
  bool persist = false,
  double above = 0,
}) => SnackBar(
  behavior: SnackBarBehavior.floating,
  backgroundColor: Colors.transparent,
  elevation: 0,
  padding: EdgeInsets.zero,
  margin: EdgeInsets.fromLTRB(24, 0, 24, 16 + above),
  duration: duration,
  persist: persist,
  content: body,
);

/// Short messages, one at a time: a new one takes the place of the one that
/// is up. An [alert] is news rather than an answer. It sends a message away,
/// and no message does that to it: they wait until it has gone.
extension Toasts on ScaffoldMessengerState {
  /// How long a message stays up, and one that says something failed: long
  /// enough to read twice, with a ✕ to be done with it sooner.
  static const Duration stays = Duration(seconds: 4);
  static const Duration errorStays = Duration(seconds: 10);

  /// What each alert up or waiting is about, the one up first: a message
  /// leaves them alone.
  static final Expando<List<String?>> _alerts = Expando();
  List<String?> get _waiting => _alerts[this] ??= [];

  /// A thing done, or one that failed, is felt too ([Touch]).
  void toast(String text, [ToastTone tone = ToastTone.info, double above = 0]) {
    if (_waiting.isEmpty) clearSnackBars();
    final failed = tone == ToastTone.error;
    if (failed) Touch.problem();
    if (tone == ToastTone.success) Touch.sent();
    showSnackBar(
      toastBar(
        ToastBody(
          text,
          tone: tone,
          onClose: failed ? hideCurrentSnackBar : null,
        ),
        duration: failed ? errorStays : stays,
        // With a screen reader on, an error waits to be closed.
        persist: failed && MediaQuery.accessibleNavigationOf(context),
        above: above,
      ),
    );
  }

  /// Something that failed for want of a signal, with the way to try it
  /// [again] (v2.0.18).
  void failed(String text, {required VoidCallback again}) {
    if (_waiting.isEmpty) clearSnackBars();
    Touch.problem();
    showSnackBar(
      toastBar(
        ToastBody(
          text,
          tone: ToastTone.error,
          action: t('Try again'),
          onAction: again,
        ),
        duration: errorStays,
        persist: MediaQuery.accessibleNavigationOf(context),
      ),
    );
  }

  /// News of a fire takes the place of older news of it (v2.0.12): its next
  /// stage is heard, and is not to wait behind the one before.
  void alert(SnackBar banner, {String? about}) {
    final waiting = _waiting;
    if (waiting.isEmpty) clearSnackBars();
    if (about != null) dropAlert(about);
    waiting.add(about);
    showSnackBar(banner).closed.whenComplete(() => waiting.removeAt(0));
  }

  /// Sends the alert that is up away, if it is [about] this.
  void dropAlert(String about) {
    if (_waiting.firstOrNull == about) hideCurrentSnackBar();
  }
}
