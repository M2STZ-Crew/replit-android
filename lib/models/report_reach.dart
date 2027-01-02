/// Whether a station has heard of a report that nobody has acknowledged yet
/// (v2.0.17).
///
/// The app said "Responders notified" under a green tick whether the alarm had
/// reached anyone or not, and its reporter waited for a truck that nobody had
/// sent.
enum ReportReach {
  /// The server is ringing the stations now.
  ringing,

  /// A station was reached. Somebody has to answer.
  reached,

  /// Nobody has answered for [kNoAnswerAfter]: call 911 as well.
  noAnswer,

  /// No phone and no open console of the fire service in all of Metro Manila
  /// could be reached: call 911 now.
  nobody;

  /// Waiting for RepLiT alone would be wrong.
  bool get call911 => this == noAnswer || this == nobody;
}

/// By then the fire's own stations have had three minutes and their neighbours
/// three more, and the server says so too (backend v1.12.74, unanswered.py).
const Duration kNoAnswerAfter = Duration(minutes: 6);

/// How far the alarm got for the fire [area], as it was last read, and a
/// report of it that was sent at [sentAt].
ReportReach reportReach(
  Map<String, dynamic>? area, {
  required DateTime sentAt,
  DateTime? now,
}) {
  final reached = area?['stations_reached'];
  if (reached == 0) return ReportReach.nobody;
  if ((now ?? DateTime.now()).difference(sentAt) >= kNoAnswerAfter) {
    return ReportReach.noAnswer;
  }
  // A server before v1.12.74 doesn't say.
  final told = area == null || area.containsKey('stations_reached');
  return reached == null && told ? ReportReach.ringing : ReportReach.reached;
}
