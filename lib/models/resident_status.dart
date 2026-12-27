import 'package:flutter/material.dart';

import '../theme.dart';
import '../i18n/i18n.dart';

/// An incident's lifecycle as a resident sees it — the rail on the Area detail
/// and Live tracking screens (REPLIT-OVERHAUL frames 06 and 10).
///
/// Five steps in v11, not six: Accept takes an incident from Reported through
/// Verified to On route in one act (Master Context v11 §2.5.1), so there is no
/// "dispatched" step between them for a resident to watch.
///
/// After fire out the crew still files its Post-Incident Report (§2.5.3); that
/// is internal, so to a resident both `post_incident_report` and `closed` are
/// simply "fire out".
const List<String> kResidentRail = [
  'reported',
  'verified',
  'en_route',
  'arrived',
  'fire_out',
];

///
/// A report a unit closed at the scene, having found no fire, is 'declined'
/// here. Live tracking says so; an Area and Your reports say 'rejected', an
/// ending every version of the app knows, with [declinedAt] beside it (server
/// v1.12.59). Until v2.0.3 the app took 'declined' for a report still waiting,
/// so SOS led back to it and no new report could be sent.
String residentStatus(String? status, {Object? declinedAt}) => switch (status) {
  'post_incident_report' || 'closed' => 'fire_out',
  'rejected' when declinedAt != null => 'declined',
  _ => status ?? 'reported',
};

/// The status in a word or two, sentence case.
///
/// Plain words for residents: "On the way", not the dispatcher's "On route".
/// Staff screens keep their own terms.
String residentWord(String status) => switch (status) {
  'en_route' => t('On the way'),
  'arrived' => t('On scene'),
  'fire_out' => t('Fire out'),
  'rejected' => t('Not confirmed'),
  'verified' => t('Verified'),
  'declined' => t('No fire found'),
  'merged' => t('Merged'),
  'reported' || '' => t('Reported'),
  _ => '${status[0].toUpperCase()}${status.substring(1)}',
};

/// The status in a sentence.
String residentMeaning(String status) => switch (status) {
  'reported' => t('Waiting for a responding agency to accept it.'),
  'verified' => t('A responding organization is checking it.'),
  'declined' => t('Responders checked it and found no emergency.'),
  'en_route' => t('Responders are on the way.'),
  'arrived' => t('Responders are on scene.'),
  'fire_out' => t('Responders have finished here.'),
  'rejected' => t('Closed — it could not be confirmed as an incident.'),
  'merged' => t('Joined to a neighbouring incident.'),
  _ => '',
};

Color residentTone(String status, AppPalette pal) => switch (status) {
  'reported' => pal.warn,
  'fire_out' => pal.ok,
  'rejected' || 'declined' || 'merged' => pal.muted,
  _ => pal.live,
};

/// Finished, one way or another: nothing is coming and nothing can be added.
bool residentOver(String status) =>
    const {'fire_out', 'rejected', 'declined', 'merged'}.contains(status);

/// Closed with no fire: not confirmed, or none found on scene (Figma CIT-09B,
/// "Report closed · no emergency found").
bool residentNoFire(String status) =>
    const {'rejected', 'declined'}.contains(status);
