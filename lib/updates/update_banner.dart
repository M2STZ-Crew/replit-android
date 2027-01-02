import 'dart:async';

import 'package:flutter/material.dart';

import '../api/last_answer.dart';
import '../api/report_queue.dart';
import '../i18n/i18n.dart';
import '../store_build.dart';
import '../theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_icons.dart';
import '../widgets/no_connection.dart';
import 'app_updates.dart';
import 'play_updates.dart';
import 'update_nudge.dart';

/// What can change [_card].
final Listenable _heard = Listenable.merge([
  UpdateNudge.waiting,
  UpdateNudge.outdated,
  ReportQueue.instance.pending,
]);

/// What a home screen says about this copy of RepLiT, or null.
Widget? _card() {
  // Getting Google Play's copy means uninstalling this one, and a report that
  // is saved here and not sent yet would go with it: that one goes first.
  if (UpdateNudge.outdated.value &&
      ReportQueue.instance.pending.value.isEmpty) {
    return const _OutdatedCard();
  }
  final release = UpdateNudge.waiting.value;
  return release == null ? null : _UpdateCard(release: release);
}

/// "There's a new update!" on a home screen, while a newer release is waiting
/// ([UpdateNudge.waiting]), or "This RepLiT is outdated" on a copy that did not
/// come from Google Play ([UpdateNudge.outdated]); nothing at all otherwise.
///
/// A new update stays until it is acted on: UPDATE, or a tap anywhere on it,
/// opens Play's own update screen (PlayUpdates); × keeps it away until a newer
/// release. An iPhone cannot install from the app, so it is told to use
/// Sideloadly, as before, and has only ×.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, this.padding = EdgeInsets.zero});

  /// Around the banner when it shows, so a screen's spacing goes with it.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _heard,
      builder: (context, _) {
        final card = _card();
        return card == null
            ? const SizedBox.shrink()
            : Padding(padding: padding, child: card);
      },
    );
  }
}

/// A home screen with its own layout under the status bar (the coordinator's
/// Queue, the responder's Duty), with the banner above it while one is
/// waiting and [visible]. The screen moves down rather than being covered, and
/// stays the same screen: its state survives the banner coming and going.
///
/// v2.0.17: without a connection that is said there instead, over every tab.
class UpdateBannerSlot extends StatelessWidget {
  const UpdateBannerSlot({super.key, required this.child, this.visible = true});

  final Widget child;

  /// False on the shell's other tabs: the banner belongs on the home one.
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_heard, CrewLine.lostSince]),
      child: child,
      builder: (context, child) {
        final Widget? above = CrewLine.lostSince.value != null
            ? CrewOffline(says: t('New incidents cannot reach you.'))
            : visible
            ? _card()
            : null;
        final show = above != null;
        return Column(
          children: [
            if (show)
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                  child: above,
                ),
              ),
            Expanded(
              key: const ValueKey('update-banner-slot'),
              // The banner took the status bar's room; the screen below
              // starts under the banner, not under the status bar again.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: show,
                child: child!,
              ),
            ),
          ],
        );
      },
    );
  }
}

const _ink = AppColors.accentText;
const _titleStyle = TextStyle(
  color: _ink,
  fontSize: 15,
  fontWeight: FontWeight.w800,
);
const _textStyle = TextStyle(color: _ink, fontSize: 13);

/// The card both lie on. A tap anywhere on it is [onTap].
class _Ground extends StatelessWidget {
  const _Ground({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          gradient: AppColors.accentGradient,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: child,
        ),
      ),
    ),
  );
}

/// The icon, the two texts and × both have.
class _Line extends StatelessWidget {
  const _Line({
    required this.title,
    required this.text,
    required this.onClose,
    this.action,
    this.across = CrossAxisAlignment.center,
  });

  final String title;
  final String text;
  final VoidCallback onClose;
  final Widget? action;
  final CrossAxisAlignment across;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: across,
    children: [
      Padding(
        padding: EdgeInsets.only(
          top: across == CrossAxisAlignment.start ? 6 : 0,
        ),
        child: const Icon(AppIcons.download, color: _ink, size: 22),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Padding(
          padding: EdgeInsets.only(
            top: across == CrossAxisAlignment.start ? 6 : 0,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _titleStyle),
              const SizedBox(height: 2),
              Text(text, style: _textStyle),
            ],
          ),
        ),
      ),
      ?action,
      IconButton(
        tooltip: t('Close'),
        onPressed: onClose,
        icon: const AppIcon(AppIcons.close, color: _ink, size: 20),
      ),
    ],
  );
}

class _UpdateCard extends StatelessWidget {
  const _UpdateCard({required this.release});

  final AvailableRelease release;

  @override
  Widget build(BuildContext context) {
    final play = release.fromPlay;
    void update() => unawaited(PlayUpdates.update());
    return _Ground(
      onTap: play ? update : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 2, 8),
        child: _Line(
          title: t("There's a new update!"),
          text: play
              ? t('A newer version is ready on Google Play.')
              : t(
                  'RepLiT {version} is out. Install it with Sideloadly, as '
                  'before.',
                  {'version': release.version},
                ),
          onClose: () => unawaited(UpdateNudge.close()),
          action: !play
              ? null
              : TextButton(
                  onPressed: update,
                  style: TextButton.styleFrom(
                    foregroundColor: _ink,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(48, 40),
                  ),
                  child: Text(
                    t('UPDATE'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// On an Android copy that did not come from Google Play (v2.0.18; 2 January
/// 2027: "have a short message that RepLiT app is outdated and there's a button
/// that will lead them to google play"). Google Play cannot put its copy over
/// this one, which is signed with another key, so it says to uninstall first.
class _OutdatedCard extends StatelessWidget {
  const _OutdatedCard();

  @override
  Widget build(BuildContext context) => _Ground(
    child: Padding(
      key: const ValueKey('outdated-copy'),
      padding: const EdgeInsets.fromLTRB(14, 6, 2, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Line(
            across: CrossAxisAlignment.start,
            title: t('This RepLiT is outdated'),
            text: t(
              'On Google Play, tap Uninstall, then Install. Your account and '
              'reports stay.',
            ),
            onClose: () => UpdateNudge.outdated.value = false,
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: () => unawaited(StoreBuild.openPlayListing()),
              style: FilledButton.styleFrom(
                backgroundColor: _ink,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                ),
              ),
              icon: const AppIcon(
                AppIcons.openInNew,
                color: Colors.white,
                size: 18,
              ),
              label: Text(
                t('Open Google Play').toUpperCase(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
