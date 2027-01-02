import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../models/area_view.dart';
import '../../theme.dart';
import '../../widgets/area_map_preview.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/map_cards.dart';
import '../../widgets/map_marker.dart';
import '../../widgets/no_connection.dart';
import 'coordinator_feed.dart';
import '../../i18n/fire_names.dart';
import '../../i18n/i18n.dart';
import '../../widgets/toast.dart';

/// Two Areas that have grown into each other (06 · C07): merge them into one
/// incident or keep them separate. The server folds the newer Area (B) into
/// the older (A), and gives the decision 120 s — after that they stay
/// separate on their own.
class OverlapScreen extends StatefulWidget {
  const OverlapScreen({super.key, required this.overlap, required this.feed});

  /// An AreaOverlapItem row.
  final Map<String, dynamic> overlap;
  final CoordinatorFeed feed;

  @override
  State<OverlapScreen> createState() => _OverlapScreenState();
}

class _OverlapScreenState extends State<OverlapScreen> {
  ApiClient get _api => widget.feed.api;
  Map<String, dynamic> get _o => widget.overlap;

  AreaView? _a;
  AreaView? _b;

  /// What is being sent: the merge, or that they stay apart. The circle turns
  /// on that button; the other only waits (v2.0.11).
  bool? _merging;
  bool get _busy => _merging != null;
  late final DateTime? _expires = parseTime(_o['expires_at']);
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _a = widget.feed.byId(_o['area_a_id'] as String);
    _b = widget.feed.byId(_o['area_b_id'] as String);
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final both = await Future.wait([
        _api.getIncident(_o['area_a_id'] as String),
        _api.getIncident(_o['area_b_id'] as String),
      ]);
      if (!mounted) return;
      setState(() {
        _a = AreaView(both[0]);
        _b = AreaView(both[1]);
      });
    } catch (_) {
      // The rows show what the queue already had.
    }
  }

  /// The fire's name (v1.12.53; it was "Area 1.2").
  String _name(String key) => fireNameOr(_o[key] as String?, t('Incident'));

  Duration? get _left {
    final e = _expires;
    if (e == null) return null;
    final d = e.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  Future<void> _decide({required bool merge}) async {
    setState(() => _merging = merge);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final id = _o['id'] as String;
    try {
      if (merge) {
        await _api.mergeOverlap(id);
      } else {
        await _api.keepOverlapSeparate(id);
      }
      messenger.toast(
        merge
            ? t('{_name} merged into {_name2}.', {
                '_name': _name('area_b_designation'),
                '_name2': _name('area_a_designation'),
              })
            : t('Kept as two incidents.'),
        ToastTone.success,
      );
      navigator.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _merging = null);
      messenger.toast(e.message, ToastTone.error);
    } catch (_) {
      if (!mounted) return;
      setState(() => _merging = null);
      messenger.toast(
        t('Could not decide. Check your signal.'),
        ToastTone.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _name('area_a_designation');
    final b = _name('area_b_designation');
    final metres = (_o['distance_m'] as num?)?.round();
    final left = _left;
    final over = left != null && left == Duration.zero;
    final centres = [?_a?.centre, ?_b?.centre];
    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: ActionBar(
        children: [
          AppButton(
            t('Merge into {a}', {'a': a}),
            run: true,
            busy: _merging == true,
            onPressed: _busy || over ? null : () => _decide(merge: true),
          ),
          AppButton.secondary(
            t('Keep them separate'),
            busy: _merging == false,
            onPressed: _busy || over ? null : () => _decide(merge: false),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailHeader(
              eyebrow: metres == null
                  ? t('Overlap')
                  : t('Overlap · {metres} m apart', {'metres': metres}),
              title: t('Merge these incidents?'),
              subtitle: metres == null
                  ? t('{b} has grown into {a}.', {'b': b, 'a': a})
                  : t('{b} has grown to within {metres} m of {a}.', {
                      'b': b,
                      'metres': metres,
                      'a': a,
                    }),
            ),
            Expanded(
              child: ScrollFade(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    24,
                    8,
                    24,
                    kScrollFadeEndPadding,
                  ),
                  children: [
                    const CrewOffline(padding: EdgeInsets.only(bottom: 16)),
                    if (centres.isNotEmpty) ...[
                      AreaMapPreview(centres: centres),
                      const SizedBox(height: 16),
                    ],
                    _row(_a, a),
                    const SizedBox(height: 16),
                    _row(_b, b),
                    const SizedBox(height: 16),
                    InlineAlert(
                      body: t(
                        'Merging folds {b} into {a}. It cannot be split again.',
                        {'b': b, 'a': a},
                      ),
                    ),
                    if (left != null) ...[
                      const SizedBox(height: 12),
                      InlineAlert(
                        tone: over ? AlertTone.danger : AlertTone.warning,
                        title: over
                            ? t('The decision window has closed')
                            : t('Decide within {_clock}', {
                                '_clock': _clock(left),
                              }),
                        body: over
                            ? t('They stay as two incidents.')
                            : t(
                                'If nobody decides, they stay as two incidents.',
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _clock(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _row(AreaView? area, String name) {
    Widget row(String line, [Widget? signal]) => MapRow(
      icon: MapMarkerKind.incident.glyph,
      tint: context.pal.accent,
      title: name,
      line: line,
      signal: signal,
    );
    // Its own record is still loading; the queue had only its name.
    if (area == null) return row(t('Loading…'));
    return AreaPlace(
      area: area,
      builder: (context, place) => row(
        [
          if (!area.namesItsPlace) place.street ?? placeLine(area, place),
          area.reports == 1
              ? t('1 report')
              : t('{reports} reports', {'reports': area.reports}),
        ].join(' · '),
        AreaSignal.confidence(
          status: LifecycleChip.word(area.status),
          band: area.band,
        ),
      ),
    );
  }
}
