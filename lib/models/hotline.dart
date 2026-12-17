import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/app_icons.dart';

/// What kind of help a hotline reaches. Drives the filter chips the design
/// puts above the list; [HotlineCategory.all] entries appear under every filter
/// so the number that always works is never filtered off the screen.
enum HotlineCategory {
  all('All'),
  fire('Fire'),
  medical('Medical'),
  police('Police'),

  /// The person's own city: its rescue, fire and police lines
  /// ([kCityHotlines]), under 911.
  city('My city');

  const HotlineCategory(this.label);

  final String label;
}

/// What colour a hotline row is drawn in — a role, not a swatch, so the
/// light and dark palettes can each give it their own value.
enum HotlineTone {
  emergency,
  fire,
  police,
  medical,
  barangay,
  coastguard,
  neutral,
}

/// One emergency hotline shown on the HOTLINES tab.
class Hotline {
  const Hotline({
    required this.name,
    required this.summary,
    required this.description,
    required this.displayNumber,
    required this.dialNumber,
    required this.icon,
    required this.tone,
    this.category = HotlineCategory.all,
    this.featured = false,
  });

  final String name;

  /// One line for the list row ("Crimes in progress, public safety").
  final String summary;

  /// The longer explanation of when to call.
  final String description;

  /// Human-readable number, e.g. "(02) 8426-0219".
  final String displayNumber;

  /// Digits only (plus optional leading +) used to build the `tel:` URI.
  final String dialNumber;

  /// The row's glyph: a filled Material Symbols Rounded icon from the app's
  /// one icon family (03 · pass 3), never a logo bitmap, so every row's well
  /// draws the same way.
  final IconData icon;

  /// The row's colour as a role, resolved against the palette in force —
  /// the REPLIT-OVERHAUL hotline frame's colour in either theme.
  final HotlineTone tone;

  Color tint(AppPalette pal) => switch (tone) {
    HotlineTone.emergency => pal.accentInk,
    // DAWI "11 HOTLINES" puts the fire bureau in the fire incident's coral
    // family (its orange-900 well), not the risk-zone red.
    HotlineTone.fire => pal.accentInk,
    HotlineTone.police => pal.police,
    HotlineTone.medical => pal.medical,
    HotlineTone.barangay => pal.barangay,
    HotlineTone.coastguard => pal.coastguard,
    HotlineTone.neutral => pal.textSoft,
  };

  /// True where the row is drawn in the quiet grey rather than an agency
  /// colour — the traffic and national desks.
  bool get isNeutral => tone == HotlineTone.neutral;

  final HotlineCategory category;

  /// Given the coral treatment and pinned to every filter. 911 only.
  final bool featured;
}

/// Static directory of Philippine emergency hotlines for all of Metro Manila.
/// These are publicly published numbers; tapping a card opens the system
/// dialer pre-filled so the user confirms the call. Each city's own lines are
/// [kCityHotlines], under "My city".
///
/// The numbers are the team's verified list, unchanged. The REPLIT-OVERHAUL
/// frame lists ten, with some numbers not here (a BFP short code, a hospital,
/// a DRRMO mobile, Meralco); they are not added on the design's word, because
/// a hotline nobody on the team has verified is worse than one fewer entry.
List<Hotline> kHotlines = [
  Hotline(
    name: 'National emergency',
    summary: 'Fire, medical or police — anywhere',
    description:
        'The centralized, all-purpose emergency number in the '
        'Philippines. Call this for immediate police, fire, or medical response.',
    displayNumber: '911',
    dialNumber: '911',
    icon: AppIcons.call,
    tone: HotlineTone.emergency,
    category: HotlineCategory.all,
    featured: true,
  ),
  Hotline(
    name: 'Bureau of Fire · NCR',
    summary: 'Direct line to the fire bureau',
    description:
        'Direct line for the National Capital Region fire bureau. '
        'While 911 works for fires, the BFP direct line can speed up response.',
    displayNumber: '(02) 8426-0219',
    dialNumber: '0284260219',
    icon: AppIcons.localFireDepartment,
    tone: HotlineTone.fire,
    category: HotlineCategory.fire,
  ),
  Hotline(
    name: 'Philippine National Police',
    summary: 'Crimes in progress, public safety',
    description:
        'For crimes in progress, public-safety threats, and police '
        'assistance. The PNP Patrol hotline connects you to the nearest unit.',
    displayNumber: '117',
    dialNumber: '117',
    icon: AppIcons.localPolice,
    tone: HotlineTone.police,
    category: HotlineCategory.police,
  ),
  Hotline(
    name: 'Philippine Red Cross',
    summary: 'Ambulance, blood, disaster response',
    description:
        'Ambulance, blood services, and disaster response. Call 143 '
        'for emergency assistance from the Red Cross.',
    displayNumber: '143',
    dialNumber: '143',
    icon: AppIcons.medicalServices,
    tone: HotlineTone.medical,
    category: HotlineCategory.medical,
  ),
  Hotline(
    name: 'MMDA',
    summary: 'Road crashes, flooding, clearing',
    description:
        'Call this for major traffic accidents, road emergencies, '
        'clearing operations, and flood-control assistance across Metro Manila.',
    displayNumber: '136',
    dialNumber: '136',
    icon: AppIcons.traffic,
    tone: HotlineTone.neutral,
    category: HotlineCategory.all,
  ),
  Hotline(
    name: 'Philippine Coast Guard',
    summary: 'Sea rescue, Manila Bay incidents',
    description:
        'For maritime emergencies, ferry accidents, or coastal search '
        'and rescue operations.',
    displayNumber: '(02) 8527-8481',
    dialNumber: '0285278481',
    icon: AppIcons.directionsBoat,
    tone: HotlineTone.coastguard,
    category: HotlineCategory.all,
  ),
  Hotline(
    name: 'NDRRMC',
    summary: 'National disaster operations center',
    description:
        'National disaster operations center for typhoons, floods, '
        'earthquakes, and large-scale emergencies.',
    displayNumber: '(02) 8911-1406',
    dialNumber: '0289111406',
    icon: AppIcons.flood,
    tone: HotlineTone.barangay,
    category: HotlineCategory.all,
  ),
];

/// The sixteen cities and one municipality of Metro Manila, for "My city".
enum MetroCity {
  caloocan('Caloocan'),
  lasPinas('Las Piñas'),
  makati('Makati'),
  malabon('Malabon'),
  mandaluyong('Mandaluyong'),
  manila('Manila'),
  marikina('Marikina'),
  muntinlupa('Muntinlupa'),
  navotas('Navotas'),
  paranaque('Parañaque'),
  pasay('Pasay'),
  pasig('Pasig'),
  pateros('Pateros'),
  quezonCity('Quezon City'),
  sanJuan('San Juan'),
  taguig('Taguig'),
  valenzuela('Valenzuela');

  const MetroCity(this.label);

  /// The name people use: "Quezon City", "Las Piñas".
  final String label;

  /// The city a geocoder's locality names ("Pasay City", "City of Manila",
  /// "Las Pinas"), or null for anywhere outside Metro Manila.
  static MetroCity? fromLocality(String? locality) {
    if (locality == null) return null;
    final key = _key(locality);
    for (final city in values) {
      if (_key(city.label) == key) return city;
    }
    return null;
  }

  static String _key(String name) => name
      .toLowerCase()
      .replaceAll('ñ', 'n')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceFirst(RegExp(r'^(city|municipality) of '), '')
      .replaceFirst(RegExp(r' city$'), '');
}

/// What a city's own line reaches.
enum _CityLine { rescue, fire, police }

/// One of a city's own lines. The dialled digits come from the number as
/// shown, so the two cannot disagree: "(02) 8568-6909" dials 0285686909 and
/// "0917-867-2263" dials 09178672263, from any phone.
Hotline _city(
  _CityLine kind,
  String name,
  String number, {
  required String source,
  String? summary,
}) => Hotline(
  name: name,
  summary:
      summary ??
      switch (kind) {
        _CityLine.rescue => 'City rescue and disaster response',
        _CityLine.fire => 'City fire station',
        _CityLine.police => 'City police station',
      },
  description: source,
  displayNumber: number,
  dialNumber: number.replaceAll(RegExp(r'\D'), ''),
  icon: switch (kind) {
    _CityLine.rescue => AppIcons.accountBalance,
    _CityLine.fire => AppIcons.localFireDepartment,
    _CityLine.police => AppIcons.localPolice,
  },
  tone: switch (kind) {
    _CityLine.rescue => HotlineTone.barangay,
    _CityLine.fire => HotlineTone.fire,
    _CityLine.police => HotlineTone.police,
  },
  category: HotlineCategory.city,
);

/// Each city's own lines, as its government's website lists them, read one
/// by one on 17 December 2026 (v1.12.71). "replit is now in metro manila"
/// (17 Dec 2026), and "My city" had only Pasay's line, for everyone.
///
/// Only numbers read on the city's own site, the first it lists for the
/// office; the [Hotline.description] says where. A news list or a design is
/// not a source. A city whose site lists no emergency line (Makati: its trunk
/// line only; Navotas; San Juan) or that could not be read (Muntinlupa and
/// Pateros behind a bot check, Parañaque's site down) has none, and "My
/// city" says so and leaves 911. Manila's police and Marikina's fire are
/// left out: their sites list them station by station, mostly with
/// seven-digit numbers from before 2019. Pasay's line is the city's current
/// "DRRMO C3", not the (02) 8833-8534 this list had, which pasay.gov.ph no
/// longer gives.
final Map<MetroCity, List<Hotline>> kCityHotlines = {
  MetroCity.caloocan: [
    _city(
      _CityLine.rescue,
      'Caloocan CDRRMO',
      '(02) 5310-2700',
      source:
          'caloocancity.gov.ph/about-us/directory (also 5310-6972; '
          'Rescue 5310-7536), 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'Caloocan City Fire Department',
      '(02) 5310-6527',
      source: 'caloocancity.gov.ph/about-us/directory, 17 Dec 2026',
    ),
    _city(
      _CityLine.police,
      'Caloocan City Police Department',
      '(02) 5310-6528',
      source: 'caloocancity.gov.ph/about-us/directory, 17 Dec 2026',
    ),
  ],
  MetroCity.lasPinas: [
    _city(
      _CityLine.rescue,
      'Las Piñas DRRMO',
      '(02) 8290-6500',
      source:
          'laspinascity.gov.ph/directory, "Local Disaster Risk '
          'Reduction Management" (also 8242-6703, 8242-5836), 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'BFP Las Piñas',
      '(02) 8874-6177',
      source: 'laspinascity.gov.ph/directory, 17 Dec 2026',
    ),
  ],
  MetroCity.malabon: [
    _city(
      _CityLine.rescue,
      'Malabon City Hall · Disaster',
      '(02) 8281-4999',
      summary: 'City disaster office · ask for local 1017',
      source:
          'malabon.gov.ph/emergency-hotlines, "Disaster: (02) 8281-4999 '
          'Loc. 1017 & 1018", 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'Malabon Fire Station',
      '(02) 8361-9712',
      source:
          'malabon.gov.ph/emergency-hotlines (also 8281-1141, '
          '8281-4607), 17 Dec 2026',
    ),
    _city(
      _CityLine.police,
      'Malabon Police',
      '(02) 8281-1133',
      source:
          'malabon.gov.ph/emergency-hotlines (also 8281-1135, '
          '8281-1137), 17 Dec 2026',
    ),
  ],
  MetroCity.mandaluyong: [
    _city(
      _CityLine.rescue,
      'Mandaluyong Disaster/Rescue',
      '(02) 8533-2225',
      source: 'mandaluyong.gov.ph, Hotlines, 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'Mandaluyong Fire',
      '(02) 8532-2189',
      source: 'mandaluyong.gov.ph, Hotlines (also 8532-2402), 17 Dec 2026',
    ),
    _city(
      _CityLine.police,
      'Mandaluyong Police',
      '(02) 8532-2145',
      source: 'mandaluyong.gov.ph, Hotlines, 17 Dec 2026',
    ),
  ],
  MetroCity.manila: [
    _city(
      _CityLine.rescue,
      'Manila DRRMO',
      '(02) 8568-6909',
      source:
          'manila.gov.ph/emergency-police-fire-station-hotlines, MDRRMO '
          'card of Aug 2024 (also 0932-662-2322, 0950-700-3710), 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'Manila Fire District',
      '(02) 5336-5138',
      summary: 'City fire district',
      source:
          'manila.gov.ph/emergency-police-fire-station-hotlines, BFP card '
          'of Aug 2024, "COMMEL Manila" (also 5336-5139), 17 Dec 2026',
    ),
  ],
  MetroCity.marikina: [
    _city(
      _CityLine.rescue,
      'Marikina Rescue 161',
      '(02) 8646-2436',
      source:
          'marikina.gov.ph/contact-us, "Emergency hotline Marikina City '
          'Rescue 161" (also 0917-584-2168), 17 Dec 2026',
    ),
    _city(
      _CityLine.police,
      'PNP Marikina',
      '(02) 8405-0091',
      source: 'marikina.gov.ph/contact-us, 17 Dec 2026',
    ),
  ],
  MetroCity.pasay: [
    _city(
      _CityLine.rescue,
      'Pasay DRRMO Command Center',
      '0917-867-2263',
      source:
          'pasay.gov.ph, Emergency Numbers, "DRRMO C3" (also '
          '7758-5746), 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'Pasay City Fire Station',
      '(02) 8844-2120',
      source: 'pasay.gov.ph, Emergency Numbers, 17 Dec 2026',
    ),
    _city(
      _CityLine.police,
      'Pasay City Police Station',
      '0956-800-5277',
      source:
          'pasay.gov.ph, Emergency Numbers (also 0998-598-7922), '
          '17 Dec 2026',
    ),
  ],
  MetroCity.pasig: [
    _city(
      _CityLine.rescue,
      'Pasig Hotline',
      '(02) 8643-0000',
      summary: 'City emergency hotline',
      source: 'pasigcity.gov.ph, Emergency Hotlines, 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'BFP Pasig',
      '(02) 8641-2815',
      source: 'pasigcity.gov.ph, Emergency Hotlines, 17 Dec 2026',
    ),
    _city(
      _CityLine.police,
      'Pasig PNP',
      '(02) 8477-7953',
      source: 'pasigcity.gov.ph, Emergency Hotlines, 17 Dec 2026',
    ),
  ],
  MetroCity.quezonCity: [
    _city(
      _CityLine.rescue,
      'QC DRRMO',
      '(02) 8927-5914',
      source:
          'quezoncity.gov.ph/contact-us, Emergency Hotlines (also '
          '8928-4396; QC Helpline 122), 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'Quezon City Fire District',
      '(02) 8928-8363',
      summary: 'City fire district',
      source:
          'quezoncity.gov.ph/departments/quezon-city-fire-station (also '
          '8330-2344), 17 Dec 2026',
    ),
  ],
  MetroCity.taguig: [
    _city(
      _CityLine.rescue,
      'Taguig Rescue',
      '0919-070-3112',
      source:
          'taguig.gov.ph, Emergency Hotlines (Command Center '
          '(02) 8789-3200), 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'Taguig BFP',
      '(02) 8837-0740',
      source: 'taguig.gov.ph, Emergency Hotlines, 17 Dec 2026',
    ),
    _city(
      _CityLine.police,
      'Taguig PNP',
      '(02) 8642-3582',
      source:
          'taguig.gov.ph, Emergency Hotlines (also 0998-598-7932), '
          '17 Dec 2026',
    ),
  ],
  MetroCity.valenzuela: [
    _city(
      _CityLine.rescue,
      'Valenzuela DRRMO',
      '(02) 8292-1405',
      source:
          'valenzuela.gov.ph, Emergency Hotlines (also 8352-5000, the '
          'ALERT Center), 17 Dec 2026',
    ),
    _city(
      _CityLine.fire,
      'BFP Valenzuela',
      '(02) 8292-3519',
      source: 'valenzuela.gov.ph, Emergency Hotlines, 17 Dec 2026',
    ),
    _city(
      _CityLine.police,
      'Valenzuela City Police',
      '(02) 8352-4000',
      source: 'valenzuela.gov.ph, Emergency Hotlines, 17 Dec 2026',
    ),
  ],
};

/// [city]'s own lines; none for a city without verified ones, or no city.
List<Hotline> cityHotlines(MetroCity? city) => kCityHotlines[city] ?? const [];
