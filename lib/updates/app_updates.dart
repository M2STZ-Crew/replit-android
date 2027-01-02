import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../api/report_queue.dart';
import '../app_version.dart';
import '../i18n/i18n.dart';
import '../store_build.dart';
import '../theme.dart';
import '../widgets/app_icons.dart';
import '../widgets/design.dart';
import '../widgets/sheet_grip.dart';
import 'play_updates.dart';

/// A newer RepLiT: Google Play's, or for an iPhone the version that is out.
class AvailableRelease {
  const AvailableRelease({required this.version, this.build = 0})
    : fromPlay = false;

  /// Google Play has it ready for this phone. Play tells its build number, not
  /// its version.
  const AvailableRelease.fromPlay(this.build) : version = '', fromPlay = true;

  final String version;
  final int build;
  final bool fromPlay;
}

/// What a look for a newer version found.
sealed class UpdateCheck {
  const UpdateCheck();
}

class UpToDate extends UpdateCheck {
  const UpToDate();
}

class UpdateAvailable extends UpdateCheck {
  const UpdateAvailable(this.release);
  final AvailableRelease release;
}

/// No answer: offline, or whoever was asked is down.
class UpdateCheckFailed extends UpdateCheck {
  const UpdateCheckFailed();
}

/// Whether [version] ("1.12.31") is later than [than] ("1.12.30"), number by
/// number; false when either is not a version (an iPhone's, read too early).
bool isNewerVersion(String version, {required String than}) {
  List<int>? numbers(String v) {
    final core = v.trim().split('+').first.split('-').first;
    if (core.isEmpty) return null;
    final parts = [for (final p in core.split('.')) int.tryParse(p)];
    return parts.contains(null) ? null : parts.cast<int>();
  }

  final a = numbers(version);
  final b = numbers(than);
  if (a == null || b == null) return false;
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// Where a newer RepLiT comes from, by the copy this is.
///
/// - Google Play's copy: Play has it, and is asked by [PlayUpdates].
/// - An iPhone's is installed by hand (docs/ios-sideload.md) and can only be
///   told that a newer version is out: [check].
/// - Any other Android copy is the file of the old download page, or came from
///   somebody's laptop. Until v2.0.17 it downloaded and installed the next file
///   itself. Since v2.0.18 there is no file any more (2 January 2027: "end it
///   ... because we are in google play now!"), so it says that it is outdated
///   and where the new one is ([StoreBuild.outdated]).
abstract final class AppUpdates {
  /// The releases CI makes, whose `latest.json` names the newest version: a
  /// plain file, not GitHub's rate-limited API.
  static const String releases = String.fromEnvironment(
    'UPDATES_RELEASES',
    defaultValue: 'https://github.com/M2STZ-Crew/replit-android/releases',
  );

  /// Whether this phone has "Check for updates": Android.
  static bool get supported =>
      supportedOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  @visibleForTesting
  static bool? supportedOverride;

  /// Whether this is an iPhone, which [check] looks for.
  static bool get canTell =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @visibleForTesting
  static Future<UpdateCheck> Function()? checkOverride;

  /// For tests: the HTTP client, and the version installed.
  @visibleForTesting
  static http.Client Function()? clientOverride;
  @visibleForTesting
  static String? installedVersionOverride;

  /// Whether a newer version is out, for an iPhone. Never throws.
  static Future<UpdateCheck> check() async {
    final stand = checkOverride;
    if (stand != null) return stand();
    final client = clientOverride?.call() ?? http.Client();
    try {
      final response = await client
          .get(
            Uri.parse('$releases/latest/download/latest.json'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 20));
      // No release yet: what is installed is the newest there is.
      if (response.statusCode == 404) return const UpToDate();
      if (response.statusCode != 200) return const UpdateCheckFailed();
      final manifest = jsonDecode(utf8.decode(response.bodyBytes));
      final version = manifest is Map ? manifest['version'] : null;
      if (version is! String || !isNewerVersion(version, than: '0')) {
        return const UpdateCheckFailed();
      }
      final installed = installedVersionOverride ?? AppVersion.version;
      return installed.isEmpty || isNewerVersion(version, than: installed)
          ? UpdateAvailable(AvailableRelease(version: version))
          : const UpToDate();
    } on Exception catch (_) {
      return const UpdateCheckFailed();
    } finally {
      client.close();
    }
  }
}

/// Open the "Check for updates" sheet.
Future<void> showUpdateSheet(BuildContext context) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.pal.surfaceSolid,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
  ),
  builder: (_) => const SafeArea(child: UpdateSheet()),
);

/// The sheet. Google Play's copy asks Google Play at once; any other says how
/// to get to Google Play's.
class UpdateSheet extends StatefulWidget {
  const UpdateSheet({super.key});

  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> {
  /// Null while Google Play is being asked.
  UpdateCheck? _found;

  @override
  void initState() {
    super.initState();
    if (StoreBuild.play) unawaited(_check());
  }

  Future<void> _check() async {
    setState(() => _found = null);
    final found = await PlayUpdates.check();
    if (mounted) setState(() => _found = found);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final installed = AppVersion.label;
    return FrozenHandleSheet(
      children: [
        Text(t('CHECK FOR UPDATES'), style: context.type.title),
        if (installed.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            t('Installed: version {v}', {'v': installed}),
            style: context.type.caption.copyWith(color: pal.label),
          ),
        ],
        const SizedBox(height: 18),
        if (!StoreBuild.play)
          const SwitchToPlay()
        else
          ...switch (_found) {
            null => [
              const LinearProgressIndicator(minHeight: 3),
              const SizedBox(height: 12),
              Text(t('Looking for a newer version…'), style: context.type.body),
            ],
            UpToDate() => [
              _Status(
                icon: AppIcons.checkCircle,
                tint: pal.ok,
                text: t('You have the latest version.'),
              ),
            ],
            UpdateAvailable() => [
              _Status(
                icon: AppIcons.download,
                tint: pal.accent,
                text: t('A newer version of RepLiT is ready on Google Play.'),
              ),
              const SizedBox(height: 20),
              AppButton(
                t('Update'),
                icon: AppIcons.download,
                onPressed: PlayUpdates.update,
              ),
            ],
            UpdateCheckFailed() => [
              _Status(
                icon: AppIcons.error,
                tint: pal.live,
                text: t(
                  "Couldn't reach Google Play. Try again in a little while.",
                ),
              ),
              const SizedBox(height: 20),
              AppButton.secondary(
                t('Try again'),
                icon: AppIcons.refresh,
                onPressed: _check,
              ),
              const SizedBox(height: 8),
              AppButton.secondary(
                t('Open Google Play'),
                icon: AppIcons.openInNew,
                onPressed: StoreBuild.openPlayListing,
              ),
            ],
          },
      ],
    );
  }
}

/// How a copy that is not Google Play's moves there (v1.12.67). The two are
/// signed with different keys, so Android will not put one over the other:
/// this copy comes off first, and the account carries over by signing in.
///
/// A report this copy saved and could not send yet goes with it, so that is
/// said first (v2.0.18).
class SwitchToPlay extends StatelessWidget {
  const SwitchToPlay({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final steps = [
      t('Tap Open Google Play.'),
      t("On RepLiT's page, tap Uninstall, then Install."),
      t('Open RepLiT and sign in with the same email and password.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder(
          valueListenable: ReportQueue.instance.pending,
          builder: (context, waiting, _) => waiting.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: StandingNote(
                    t(
                      'A report saved on this phone is not sent yet. '
                      'Uninstalling RepLiT now would delete it.',
                    ),
                    icon: AppIcons.cloudOff,
                  ),
                ),
        ),
        Container(
          key: const ValueKey('switch-to-play'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: pal.accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: pal.accent.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('This RepLiT is outdated'),
                style: context.type.body.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                t(
                  'The new one is on Google Play. Your account and reports '
                  'stay.',
                ),
                style: context.type.bodySm.copyWith(color: pal.textSoft),
              ),
              const SizedBox(height: 10),
              for (final (i, step) in steps.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text(
                          '${i + 1}.',
                          style: context.type.bodySm.copyWith(
                            fontWeight: FontWeight.w800,
                            color: pal.accent,
                          ),
                        ),
                      ),
                      Expanded(child: Text(step, style: context.type.bodySm)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          t('Open Google Play'),
          icon: AppIcons.openInNew,
          onPressed: StoreBuild.openPlayListing,
        ),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.icon, required this.tint, required this.text});

  final IconData icon;
  final Color tint;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(icon, size: 20, color: tint),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: context.type.body)),
      ],
    );
  }
}
