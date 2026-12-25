import 'dart:async';

import 'package:flutter/material.dart';

import '../alerts/fire_on_screen.dart' show FireNews;
import '../alerts/touch.dart';
import 'app_icons.dart';
import 'field_ops.dart' show SentBanner;
import 'toast.dart';

/// What a page says at its top for a few seconds: a request that has gone
/// (Figma COO-20e, RES-18), and news of the fire it shows (v2.0.6). One at a
/// time; a tap sends it away sooner.
class TopBanner extends StatefulWidget {
  const TopBanner({super.key});

  static const Duration sentFor = Duration(seconds: 4);
  static const Duration newsFor = Duration(seconds: 6);

  @override
  State<TopBanner> createState() => TopBannerState();
}

class TopBannerState extends State<TopBanner> {
  Widget? _up;
  int _count = 0;
  Timer? _timer;

  void sent(String text) {
    Touch.sent();
    _say(SentBanner(text), TopBanner.sentFor);
  }

  void news(FireNews news) => _say(
    Semantics(
      liveRegion: true,
      container: true,
      child: ToastBody(
        news.title,
        detail: news.body,
        tone: news.urgent ? ToastTone.error : ToastTone.info,
        glyph: news.urgent
            ? AppIcons.localFireDepartment
            : AppIcons.notifications,
        tinted: news.urgent,
      ),
    ),
    TopBanner.newsFor,
  );

  void _say(Widget what, Duration stays) {
    _timer?.cancel();
    setState(() {
      _up = what;
      _count++;
    });
    _timer = Timer(stays, _clear);
  }

  void _clear() {
    _timer?.cancel();
    if (mounted) setState(() => _up = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 200),
    child: switch (_up) {
      final up? => GestureDetector(
        key: ValueKey(_count),
        excludeFromSemantics: true,
        onTap: _clear,
        child: up,
      ),
      null => const SizedBox.shrink(),
    },
  );
}
