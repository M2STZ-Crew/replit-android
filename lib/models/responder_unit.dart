/// A responder unit a citizen can request. The [key] is the backend agency_type
/// value sent to /reports/submit (selected_agencies).
class ResponderUnit {
  const ResponderUnit(this.key, this.title);

  final String key;
  final String title;
}

/// The citizen-selectable responder units, in display order. Shared by the SOS
/// report picker and the live "add more help" list (which excludes the ones
/// already requested).
const List<ResponderUnit> kResponderUnits = [
  ResponderUnit('fire_volunteer', 'Fire Department'),
  ResponderUnit('police', 'Police Department'),
  ResponderUnit('medical', 'Medical Support'),
  ResponderUnit('barangay', 'Barangay Personnel'),
];
