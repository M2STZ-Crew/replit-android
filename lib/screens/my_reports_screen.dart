import 'dart:math';

import 'package:flutter/material.dart';

import '../api/api_cache.dart';
import '../api/api_client.dart';
import '../models/resident_status.dart';
import '../theme.dart';
import '../widgets/coordinator_kit.dart';
import '../widgets/design.dart';
import 'live_update_screen.dart';
import 'report_status_screen.dart';
import '../widgets/app_icons.dart';
import '../widgets/loading.dart';
import '../widgets/skeleton.dart';
import '../widgets/whole_words.dart';
import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import '../models/alarm_status.dart';
import '../widgets/alarm_status_banner.dart';

/// What each agency a report asked for is called on its card, and its glyph.
const Map<String, ({String word, IconData glyph})> _agencies = {
  'fire_volunteer': (word: 'Fire', glyph: AppIcons.localFireDepartment),
  'bfp': (word: 'Fire', glyph: AppIcons.localFireDepartment),
  'medical': (word: 'Medical', glyph: AppIcons.medicalServices),
  'police': (word: 'Police', glyph: AppIcons.localPolice),
  'barangay': (word: 'Barangay', glyph: AppIcons.accountBalance),
};

const List<String> _months = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

DateTime? _createdAt(Map<String, dynamic> r) =>
    DateTime.tryParse('${r['created_at']}')?.toLocal();

String _statusOf(Map<String, dynamic> r) => residentStatus(
  r['area_status'] as String?,
  declinedAt: r['area_declined_at'],
);

/// "17 My reports" from the REPLIT-OVERHAUL Figma — "Your reports".
///
/// Three tiles — sent, active, resolved — then everything sent, by month,
/// each with where it got to. Two things in the frame are not claimed: a
/// report carries no incident type, so its title is what was asked for
/// ("Fire report"); and the footnote that reports "stay on your phone for a
/// year" is not true of this app — they live on the server and are fetched
/// each time — so the footnote says who can see them instead.
class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key, this.api});

  final ApiClient? api;

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();

  List<Map<String, dynamic>>? _reports;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    // As this session last saw them (ApiCache, v1.12.42).
    _reports = ApiCache.instance
        .peek<List<dynamic>>(ApiCache.myReports)
        ?.cast<Map<String, dynamic>>();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      // A refresh keeps the list on screen; only the first load spins.
      _loading = _reports == null;
      _error = null;
    });
    try {
      final raw = await _api.getMyReports();
      if (mounted) setState(() => _reports = raw.cast<Map<String, dynamic>>());
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = t('Could not load your reports. Check your connection.'),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Open a submitted report's incident: resolve its area (nearest centroid)
  /// and show the live tracker; fall back to the status view if no area
  /// matches — e.g. the incident was resolved long ago.
  Future<void> _openReport(Map<String, dynamic> r) async {
    final lat = (r['device_lat'] as num?)?.toDouble();
    final lng = (r['device_lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final agencies =
        (r['selected_agencies'] as List?)?.map((e) => e.toString()).toList() ??
        <String>[];
    final when = _createdAt(r) ?? DateTime.now();

    showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 40),
          child: LoadingInline(),
        ),
      ),
    );
    final areaId = r['area_id'] as String? ?? await _findAreaId(lat, lng);
    if (!mounted) return;
    Navigator.of(context).pop(); // dismiss the spinner

    if (areaId != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LiveUpdateScreen(
            areaId: areaId,
            lat: lat,
            lng: lng,
            alreadySelected: agencies,
          ),
        ),
      );
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReportStatusScreen(
            designation: (r['area_designation'] as String?) ?? '—',
            lat: lat,
            lng: lng,
            submittedAt: when,
            selectedAgencies: agencies,
          ),
        ),
      );
    }
    // Agencies may have changed via "add more help"; refresh on return.
    if (mounted) _load();
  }

  Future<String?> _findAreaId(double lat, double lng) async {
    try {
      final areas = await _api.getAreas(activeOnly: false);
      double? bestM;
      String? bestId;
      for (final a in areas) {
        final m = a as Map<String, dynamic>;
        final clat = (m['centroid_lat'] as num?)?.toDouble();
        final clng = (m['centroid_lng'] as num?)?.toDouble();
        if (clat == null || clng == null) continue;
        final d = _meters(lat, lng, clat, clng);
        if (bestM == null || d < bestM) {
          bestM = d;
          bestId = m['id'] as String?;
        }
      }
      if (bestM != null && bestM <= 800) return bestId;
    } catch (_) {
      // fall through to the status view
    }
    return null;
  }

  double _meters(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    final dLat = (lat2 - lat1) * pi / 180;
    final dLng = (lng2 - lng1) * pi / 180;
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * pi / 180) *
            cos(lat2 * pi / 180) *
            sin(dLng / 2) *
            sin(dLng / 2);
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  /// "This month", else the month's name — with the year once it is not
  /// this one.
  static String _section(DateTime? d) {
    if (d == null) return t('Earlier');
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month) return t('This month');
    final month = t(_months[d.month - 1]);
    return d.year == now.year ? month : '$month ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 12),
              child: PageHeader(title: t('Your reports')),
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const LoadingView();
    }
    if (_error != null && _reports == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        children: [ListLoadError(onRetry: _load)],
      );
    }

    // The server sends newest first; sorting again keeps the month groups
    // honest if it ever does not.
    final reports = [...?_reports]
      ..sort(
        (a, b) => (_createdAt(b) ?? DateTime(0)).compareTo(
          _createdAt(a) ?? DateTime(0),
        ),
      );
    final statuses = [for (final r in reports) _statusOf(r)];
    final active = statuses.where((s) => !residentOver(s)).length;
    final resolved = statuses.where((s) => s == 'fire_out').length;

    final sections = <String, List<Map<String, dynamic>>>{};
    for (final r in reports) {
      sections.putIfAbsent(_section(_createdAt(r)), () => []).add(r);
    }

    return RefreshIndicator(
      color: context.pal.accent,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        children: [
          // As tall as each other, however long a label.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: StatTile(value: '${reports.length}', label: t('Sent')),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(
                    value: '$active',
                    label: t('Active'),
                    color: active > 0 ? context.pal.live : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(
                    value: '$resolved',
                    label: t('Resolved'),
                    color: context.pal.ok,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (reports.isEmpty) ...[
            EmptyState(
              card: true,
              title: t('Nothing sent yet'),
              body: t('Reports you send appear here.'),
            ),
            const SizedBox(height: 16),
          ] else
            for (final MapEntry(key: label, value: group)
                in sections.entries) ...[
              Semantics(
                header: true,
                child: Eyebrow(label, color: context.pal.muted),
              ),
              const SizedBox(height: 10),
              for (final r in group) ...[
                _ReportCard(report: r, onTap: () => _openReport(r)),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 16),
            ],
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(AppIcons.lock, size: 15, color: context.pal.muted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t(
                    'Only the responders and barangay staff on the incident '
                    'see your name and photos.',
                  ),
                  style: context.type.caption.copyWith(
                    color: context.pal.muted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One sent report: what was asked for, where and when, where it got to.
class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, required this.onTap});

  final Map<String, dynamic> report;
  final VoidCallback onTap;

  /// "Today at 9:41 AM", else "14 August".
  static String _when(DateTime? d) {
    if (d == null) return t('Date unknown');
    final now = DateTime.now();
    if (d.year != now.year || d.month != now.month || d.day != now.day) {
      return '${d.day} ${t(_months[d.month - 1])}';
    }
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final mm = d.minute.toString().padLeft(2, '0');
    return t('Today at {time}', {
      'time': '$h:$mm ${d.hour < 12 ? 'AM' : 'PM'}',
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = _statusOf(report);
    final over = residentOver(status);
    final tone = residentTone(status, context.pal);
    final asked = [
      for (final a in (report['selected_agencies'] as List? ?? const []))
        ?_agencies['$a'],
    ];
    final words = {for (final a in asked) t(a.word)};
    final title = words.isEmpty
        ? t('Report')
        : t('{kind} report', {'kind': words.join(' + ')});
    // The fire's name (v1.12.53), in the app's language.
    final named = report['area_designation'] as String?;
    final designation = named == null ? null : fireName(named);
    final band = report['area_confidence_band'] as String?;
    final flagged = report['gps_discrepancy_flag'] == true;

    final footer = switch (status) {
      'fire_out' => [?designation, t('fire out')].join(' · '),
      'rejected' => t('Closed — it could not be confirmed'),
      'declined' => t('Closed — responders checked and found no fire'),
      'merged' => t('Joined to a neighbouring incident'),
      _ when designation == null => t('Waiting to be grouped with others'),
      _ => [
        designation,
        if (band != null) t('{bandWord} confidence', {'bandWord': t(band)}),
      ].join(' · '),
    };

    return Semantics(
      button: true,
      label: '$title, ${residentWord(status)}',
      child: Panel(
        onTap: onTap,
        radius: AppRadius.card,
        border: over
            ? null
            : context.pal.statusMark(tone).withValues(alpha: 0.45),
        // An AreaCard's 16, inside the 1 px edge.
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  // Grey for one that ended without a fire, like its word.
                  IconPlate(
                    asked.isEmpty
                        ? AppIcons.localFireDepartment
                        : asked.first.glyph,
                    tint: over && status != 'fire_out' ? null : tone,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WholeWords(
                          child: Text(
                            title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.listTitle,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _when(_createdAt(report)),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.bodySm,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // At the card's edge, on one line and as big as on every
                  // other card. The title keeps 90 px, enough for a date; only
                  // past that (narrow phone, large text) does a status shrink.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: box.maxWidth - 40 - 12 - 8 - 90,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Tag(residentWord(status), color: tone, dot: !over),
                    ),
                  ),
                ],
              ),
            ),
            // How big the fire is. Once it is out, the tag above has said so.
            if (AlarmStatus.of(report) case final alarm
                when report['area_status'] != null &&
                    alarm.known &&
                    status != 'fire_out') ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft, child: AlarmBadge(alarm)),
            ],
            // QA H-16 (v1.12.44): the photo the report was sent with.
            if (_photoUrl(report) case final url?) ...[
              const SizedBox(height: 13),
              _ReportPhoto(url: url),
            ],
            const SizedBox(height: 13),
            Divider(
              height: 1,
              thickness: 1,
              color: over
                  ? context.pal.line
                  : context.pal.statusMark(tone).withValues(alpha: 0.16),
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: Text(
                    footer,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.caption.copyWith(
                      color: over ? context.pal.muted : context.pal.label,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  over ? t('DETAILS') : t('TRACK'),
                  style: context.type.eyebrow.copyWith(
                    color: over ? context.pal.label : context.pal.accent,
                  ),
                ),
              ],
            ),
            if (flagged) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(AppIcons.info, size: 15, color: context.pal.warn),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t(
                        'Being checked: the photo and your phone show '
                        'different places.',
                      ),
                      style: context.type.caption,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The report's photo link from the server (GET /reports/mine signs one that
/// works for a while), when it sent one.
String? _photoUrl(Map<String, dynamic> report) {
  final url = report['photo_url'];
  return url is String && url.startsWith('http') ? url : null;
}

/// The report's photo on its card (QA H-16, v1.12.44); tap to see it whole. A
/// link that has run out shows a placeholder until the list is opened again.
class _ReportPhoto extends StatelessWidget {
  const _ReportPhoto({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget placeholder() => ColoredBox(
      color: pal.line,
      child: Center(child: Icon(AppIcons.image, color: pal.muted)),
    );
    return Semantics(
      button: true,
      label: t('Report photo. Tap to see it whole.'),
      child: GestureDetector(
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => _PhotoViewer(url: url))),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Image.network(
              url,
              key: const ValueKey('report-photo'),
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : ColoredBox(color: pal.line),
              errorBuilder: (context, error, stack) => placeholder(),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(t('Report photo')),
      ),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stack) => Text(
              t('The photo could not be loaded.'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
