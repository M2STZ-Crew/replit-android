import 'package:flutter/material.dart';

import '../../location/place_names.dart';
import '../../models/area_view.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/photo_viewer.dart';
import '../../i18n/i18n.dart';

/// One report in an Area, as staff see it: the photo (staff-only), who sent
/// it and how verified they are, when, what they asked for, what they wrote,
/// and where the phone was.
class ReportDetailScreen extends StatelessWidget {
  const ReportDetailScreen({
    super.key,
    required this.report,
    required this.number,
  });

  /// An IncidentReportDetail row.
  final Map<String, dynamic> report;

  /// Its place in the Area's list, from 1.
  final int number;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final pal = context.pal;
    final at = parseTime(r['created_at']);
    final pct = (r['user_verified_percent'] as num?)?.toInt() ?? 0;
    final name = (r['reporter_name'] as String?)?.trim();
    final notes = (r['notes'] as String?)?.trim();
    final photo = r['photo_url'] as String?;
    final lat = (r['device_lat'] as num?)?.toDouble();
    final lng = (r['device_lng'] as num?)?.toDouble();
    final asked = askedFor(
      ((r['selected_agencies'] as List?) ?? const []).whereType<String>(),
    );
    final byHand = r['place_by_hand'] == true;
    final mocked = r['place_mocked'] == true;
    final rough = placeCautionOf(
      exactTo: (r['device_gps_accuracy_m'] as num?)?.toDouble(),
      mocked: mocked,
    );
    final late = timeCautionOf(parseTime(r['written_at']));
    return Scaffold(
      backgroundColor: pal.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailHeader(
              eyebrow: t('Report {number}', {'number': number}),
              title: name == null || name.isEmpty ? t('Citizen') : name,
              subtitle: t('{pct}% verified{value}', {
                'pct': pct,
                'value': at == null ? '' : ' · ${whenText(at)}',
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
                    if (photo != null) ...[
                      GestureDetector(
                        onTap: () =>
                            openPhoto(context, photo, label: t('Report photo')),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          child: AspectRatio(
                            aspectRatio: 4 / 3,
                            child: Image.network(
                              photo,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                color: pal.surface,
                                alignment: Alignment.center,
                                child: Icon(
                                  AppIcons.brokenImage,
                                  color: pal.label,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    SectionHeader(t('What they sent')),
                    const SizedBox(height: 12),
                    ListRow(
                      leading: const IconPlate(AppIcons.description),
                      title: notes == null || notes.isEmpty
                          ? t('No description')
                          : notes,
                      subtitle: asked.isEmpty
                          ? null
                          : t('Asked for {asked}', {'asked': asked}),
                    ),
                    const SizedBox(height: 8),
                    if (lat != null && lng != null)
                      // The street first, from the phone's geocoder; the
                      // degrees stay, since they are what was sent.
                      FutureBuilder<PlaceName>(
                        future: PlaceNames.of(lat, lng),
                        builder: (context, snap) => ListRow(
                          leading: const IconPlate(AppIcons.locationOn),
                          title: byHand
                              ? t('Where they set it on the map')
                              : mocked
                              ? t('Where the phone said it was')
                              : t('Where the phone was'),
                          subtitle: [
                            // A street is not known of a place this rough,
                            // and a made-up one has none.
                            if (rough == null) ?snap.data?.line,
                            degrees(lat, lng),
                          ].join(' · '),
                        ),
                      ),
                    const SizedBox(height: 16),
                    if (rough != null) ...[
                      InlineAlert(
                        tone: AlertTone.warning,
                        title: rough,
                        body: mocked
                            ? t(
                                'An app on the phone made it up. The photo or '
                                'what they wrote may show the place.',
                              )
                            : t(
                                'The phone gave only an approximate location. '
                                'The photo or what they wrote may show the '
                                'place.',
                              ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (late != null) ...[
                      InlineAlert(
                        tone: AlertTone.warning,
                        title: late,
                        body: t('The phone had no signal when it was written.'),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (r['gps_discrepancy_flag'] == true)
                      InlineAlert(
                        tone: AlertTone.warning,
                        title: t('The photo and the phone disagree'),
                        body: t(
                          "The photo's location is far from the phone's. "
                          "Weigh this report with care.",
                        ),
                      )
                    else if (r['has_exif'] != true && photo != null)
                      InlineAlert(
                        body: t(
                          "The photo has no location of its own. This one is "
                          "the phone's.",
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
