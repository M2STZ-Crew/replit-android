import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/water_near.dart';
import '../../i18n/fire_names.dart';
import '../../i18n/i18n.dart';
import '../../models/area_view.dart';
import '../../models/ciar.dart' show momentText;
import '../../models/fleet_unit.dart';
import '../../models/post_incident_report.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/field_ops.dart' show kFireTypeGlyphs;
import '../../widgets/fire_type_row.dart';
import '../../widgets/loading.dart';
import '../../widgets/no_emoji.dart';
import '../../widgets/report_sheets.dart';
import '../../widgets/staff_shell.dart' show StaffAccount;
import 'report_sent_screen.dart';
import '../../widgets/toast.dart';

export '../../models/post_incident_report.dart' show kCommonEquipment;

/// Equipment-register categories that are units rather than things carried.
const Set<String> _unitCategories = {'fire_truck', 'vehicle', 'truck'};

/// Right after fire out: offer the Post-Incident Report now, while the crew is
/// fresh in mind, or leave it in the queue's To file. Never blocking — the
/// response is over either way. Returns true if the report was sent.
///
/// Every place a coordinator can declare fire out calls this, so the offer is
/// the same from LIVE and from the Area.
Future<bool> offerPostIncidentReport(
  BuildContext context, {
  required String areaId,
  String? designation,
  ApiClient? api,
}) async {
  // Taken now: fire out takes the incident off LIVE, so by the time the sheet
  // is answered the page it was asked from can be gone. "File the report" did
  // nothing there until v2.0.3.
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final fileNow = await showFrameSheet<bool>(
    context,
    builder: (sheet) => SheetFrame(
      children: [
        SheetTitles(
          eyebrow: t('Fire out recorded'),
          title: t('File the report now?'),
          body: t(
            'What you saw, the water, the backup, the truck and the crew — '
            'while it is fresh in mind. The incident closes once the CIAR is '
            'written from it. The report also waits in the queue, under To '
            'file.',
          ),
        ),
        const SizedBox(height: 16),
        AppButton(
          t('File the report'),
          run: true,
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          t('Later'),
          onPressed: () => Navigator.of(sheet).pop(false),
        ),
      ],
    ),
  );
  if (fileNow == true) {
    if (!navigator.mounted) return false;
    final filed = await navigator.push<bool>(
      MaterialPageRoute(
        builder: (_) => PostIncidentReportScreen(
          areaId: areaId,
          designation: designation,
          api: api,
        ),
      ),
    );
    return filed == true;
  }
  if (messenger.mounted) {
    messenger.toast(
      t('Fire out. The report waits in the queue, under To file.'),
      ToastTone.success,
    );
  }
  return false;
}

/// The Post-Incident Report (Figma COO-13 to COO-13c; backend v1.12.57).
///
/// Sent once by each responding team's captain, for everyone on their team who
/// went. What the system already has is filled in — the fire type, the water
/// levels recorded at the fire, the organisations that came, the truck and the
/// crew — and the captain checks it, ticks what the team saw and says the rest
/// in their own words. Only the narrative is typed.
///
/// There is no draft: the button arms once everything is picked. The last
/// team's report starts the CIAR, and the incident closes when that is
/// attached. A team that has sent its report sees where the CIAR stands
/// instead. Pops `true` when sent.
class PostIncidentReportScreen extends StatefulWidget {
  const PostIncidentReportScreen({
    super.key,
    required this.areaId,
    this.designation,
    this.api,
  });

  final String areaId;
  final String? designation;
  final ApiClient? api;

  @override
  State<PostIncidentReportScreen> createState() =>
      _PostIncidentReportScreenState();
}

class _PostIncidentReportScreenState extends State<PostIncidentReportScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  final TextEditingController _notes = TextEditingController();

  AreaView? _area;

  /// This team's report, when it is already sent.
  Map<String, dynamic>? _sent;

  /// Why there is no report to send: the team did not join this incident.
  String? _refusal;

  final Set<SmokeColour> _smoke = {};
  final Set<SceneSign> _signs = {};
  List<WaterUsed> _water = const [];
  List<BackupTeam> _backup = const [];
  final Set<BackupTeam> _came = {};

  List<ReportUnit> _unitChoices = const [];
  final Set<String> _units = {};

  List<OrgMember> _members = const [];
  Map<String, String> _roles = const {};
  String? _driverId;
  final Set<String> _rosterIds = {};

  /// How many of the team the crew list shows before "Show the rest". Those
  /// on record as having gone come first, so they are never behind it.
  int _crewShown = _crewAtFirst;
  static const int _crewAtFirst = 6;

  List<String> _equipmentChoices = kCommonEquipment;
  final Map<String, int> _equipment = {};

  /// v11 §2.5.3: the team reached the scene and found nothing. It must say
  /// what they found, so "false alarm" is never an unexplained tick.
  bool _falseAlarm = false;
  String? _falseAlarmReason;

  /// When it happened and when the fire was out. They start as the system
  /// recorded them — the first report, and the Fire out press.
  DateTime? _incidentAt;
  DateTime? _fireOutAt;

  bool _loading = true;
  bool _submitting = false;
  bool _findingWater = false;

  /// The captain changed something, so leaving would lose it.
  bool _touched = false;

  /// The team could not be fetched — as opposed to fetched and empty, which
  /// means the captain's account is in no organisation.
  bool _teamFailed = false;

  @override
  void initState() {
    super.initState();
    _notes.addListener(_typed);
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _typed() {
    // The listener also hears the cursor move.
    setState(() => _touched = _touched || _notes.text.isNotEmpty);
  }

  /// A pick by the captain.
  void _change(VoidCallback change) => setState(() {
    _touched = true;
    change();
  });

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _refusal = null;
    });
    final id = widget.areaId;
    String? refusal;
    // Each part stands alone: the form still opens where one cannot be read.
    Future<T?> soft<T>(Future<T> call) =>
        call.then<T?>((value) => value).catchError((Object _) => null);
    final (incident, dispatches, register, team, record, sent) = await (
      soft(_api.getIncident(id)),
      soft(_api.getDispatches(id)),
      soft(_api.getEquipment()),
      soft(_api.getMyOrgMembers()),
      _api
          .getPostIncidentPrefill(id)
          .then<SceneRecord?>(SceneRecord.fromJson)
          .catchError((Object e) {
            if (e is ApiException && e.code == 'not_joined') {
              refusal = e.message;
            }
            return null;
          }),
      soft(_api.getPostIncidentReport(id)),
    ).wait;
    if (!mounted) return;

    final prefill = PostIncidentPrefill.fromDispatches([
      ...?dispatches?.whereType<Map<String, dynamic>>(),
    ]);
    final items = [...?register?.whereType<Map<String, dynamic>>()];
    // A unit registered twice under one name is one choice.
    final units = <String, ReportUnit>{
      for (final e in items)
        if (_unitCategories.contains(e['category']))
          ((e['name'] as String?) ?? '').toLowerCase(): ReportUnit.fromFleet(
            FleetUnit.fromEquipment(e),
          ),
    }.values.toList();
    final equipment = <String>[];
    for (final item in [
      for (final e in items)
        if (!_unitCategories.contains(e['category']))
          ((e['name'] as String?) ?? '').trim(),
      ...kCommonEquipment,
    ]) {
      if (item.isNotEmpty &&
          !equipment.any((e) => e.toLowerCase() == item.toLowerCase())) {
        equipment.add(item);
      }
    }
    // The captain's own organisation, and nobody else: a captain files for
    // their team, and another team's people belong on that team's report.
    final members = [
      for (final m in (team ?? const []).whereType<Map<String, dynamic>>())
        OrgMember.fromJson(m),
    ];
    // Of those who responded, the ones on this captain's team.
    final went = [
      for (final r in prefill.roster)
        ?members.where((m) => m.id == r.userId).firstOrNull,
    ];
    final myTeam = StaffAccount.current?['primary_org_id'];

    setState(() {
      _area = incident == null ? _area : AreaView(incident);
      _sent = myTeam != null && sent?['organization_id'] == myTeam
          ? sent
          : null;
      _refusal = refusal;
      _incidentAt ??= _area?.reportedAt;
      _fireOutAt ??= _area?.at('resolved_at');
      _unitChoices = units.isEmpty ? kGenericUnits : units;
      _equipmentChoices = equipment;
      _members = [
        ...went,
        for (final m in members)
          if (!went.contains(m)) m,
      ];
      _roles = {
        for (final r in prefill.roster)
          if (r.userId != null && (r.role ?? '').trim().isNotEmpty)
            r.userId!: r.role!.trim(),
      };
      _teamFailed = team == null;

      // Start from what the response already recorded.
      if (!_touched) {
        _water = record?.water ?? const [];
        _backup = record?.backup ?? const [];
        _came
          ..clear()
          ..addAll(_backup.where((b) => b.arrived));
      }
      final truck = prefill.truckLabel?.toLowerCase();
      for (final u in _unitChoices) {
        if (u.name.toLowerCase() == truck) _units.add(u.key);
      }
      _rosterIds.addAll(went.map((m) => m.id));
      final driver = prefill.driverUserId;
      if (driver != null && members.any((m) => m.id == driver)) {
        _driverId ??= driver;
        _rosterIds.add(driver);
      }
      if (went.length > _crewAtFirst) _crewShown = went.length;
      _loading = false;
    });
  }

  String? get _me => (StaffAccount.current?['full_name'] as String?)?.trim();

  // ------------------------------------------------------------- picks ---

  /// Correct what was burning: the fire team that said it may, as on scene.
  Future<void> _fixFireType(AreaView area) async {
    final saved = await askFireType(context, api: _api, area: area);
    if (!saved || !mounted) return;
    try {
      final incident = await _api.getIncident(widget.areaId);
      if (mounted) setState(() => _area = AreaView(incident));
    } catch (_) {
      // Saved; the row catches up when the form is opened again.
    }
  }

  Future<void> _editWater(int index) async {
    final answer = await showWaterUsedSheet(
      context,
      water: _water[index],
      by: _me,
    );
    if (answer == null || !mounted) return;
    _change(() {
      _water = [
        for (final (i, w) in _water.indexed)
          if (i != index) w else ?answer.water,
      ];
    });
  }

  /// A source nobody recorded a level for at the fire: which one, then how
  /// full it was.
  Future<void> _addWater() async {
    if (_findingWater) return;
    setState(() => _findingWater = true);
    final fire = _area?.centre;
    final near = await waterSourcesNear(_api, fire);
    if (!mounted) return;
    setState(() => _findingWater = false);
    if (near == null) {
      _toast(t('Could not load the water sources. Check your signal.'));
      return;
    }
    final listed = {for (final w in _water) w.sourceId};
    final source = await showWaterSourceSheet(
      context,
      sources: [
        for (final s in near)
          if (!listed.contains(s.id)) s,
      ],
      fire: fire,
    );
    if (source == null || !mounted) return;
    final answer = await showWaterUsedSheet(
      context,
      water: WaterUsed.fromSource(source),
      by: _me,
    );
    final added = answer?.water;
    if (added != null && mounted) _change(() => _water = [..._water, added]);
  }

  void _toggleUnit(ReportUnit unit) => _change(() {
    if (!_units.remove(unit.key)) _units.add(unit.key);
  });

  /// One driver. Whoever drives went, so they join the crew too.
  void _pickDriver(OrgMember member) => _change(() {
    _driverId = member.id;
    _rosterIds.add(member.id);
  });

  void _toggleRoster(OrgMember member) => _change(() {
    if (_rosterIds.remove(member.id)) {
      // Taken off the crew, they cannot still be the driver.
      if (_driverId == member.id) _driverId = null;
    } else {
      _rosterIds.add(member.id);
    }
  });

  /// What a member did, for the crew list and the report: the driver picked
  /// here, else what their dispatch says.
  String? _roleOf(OrgMember member) {
    if (member.id == _driverId) return 'Driver';
    final role = _roles[member.id];
    if (role == null || role.toLowerCase().contains('driver')) return null;
    return role[0].toUpperCase() + role.substring(1);
  }

  /// Change a time with the date and time pickers — picked, not typed.
  Future<void> _pickTime({required bool fireOut}) async {
    final now = DateTime.now();
    final current = (fireOut ? _fireOutAt : _incidentAt) ?? now;
    final start = current.isAfter(now) ? now : current;
    final floor = now.subtract(const Duration(days: 30));
    final date = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: start.isBefore(floor) ? start : floor,
      lastDate: now,
      helpText: fireOut ? t('Day the fire was out') : t('Day of the incident'),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
      helpText: fireOut
          ? t('Time the fire was out')
          : t('Time of the incident'),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (picked.isAfter(DateTime.now())) {
      _toast(t('That time has not happened yet.'));
      return;
    }
    _change(() {
      if (fireOut) {
        _fireOutAt = picked;
      } else {
        _incidentAt = picked;
      }
    });
  }

  /// What a false alarm says the team found: the quick pick, the narrative,
  /// or both.
  String? get _falseAlarmNote {
    final notes = _notes.text.trim();
    final parts = [?_falseAlarmReason, if (notes.isNotEmpty) notes];
    return parts.isEmpty ? null : parts.join('. ');
  }

  List<String> get _missing => missingPostIncidentFields(
    units: _units.length,
    hasDriver: _driverId != null,
    roster: _rosterIds.length,
    equipment: _equipment.length,
    incidentAt: _incidentAt,
    fireOutAt: _fireOutAt,
    falseAlarm: _falseAlarm,
    falseAlarmReason: _falseAlarmNote,
  );

  void _toast(String m) =>
      ScaffoldMessenger.of(context).toast(m, ToastTone.error);

  /// The units, in a sheet: every one that went.
  Future<void> _chooseUnits() => showFrameSheet<void>(
    context,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, set) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: t('Truck'),
            title: t('Which vehicles went?'),
            body: t('Pick every unit that went to this fire.'),
          ),
          const SizedBox(height: 12),
          for (final u in _unitChoices)
            CheckRow(
              label: u.label,
              checked: _units.contains(u.key),
              onTap: () => set(() => _toggleUnit(u)),
            ),
          const SizedBox(height: 12),
          AppButton(
            t('Done'),
            run: true,
            onPressed: () => Navigator.of(sheet).pop(),
          ),
        ],
      ),
    ),
  );

  /// The driver, in a sheet: one of the team.
  Future<void> _chooseDriver() => showFrameSheet<void>(
    context,
    builder: (sheet) => SheetFrame(
      children: [
        SheetTitles(
          eyebrow: t('Driver'),
          title: t('Who drove?'),
          body: t('Whoever drove went, so they join the crew too.'),
        ),
        const SizedBox(height: 12),
        for (final m in _members)
          RadioRow(
            label: m.name,
            selected: _driverId == m.id,
            onTap: () {
              _pickDriver(m);
              Navigator.of(sheet).pop();
            },
          ),
      ],
    ),
  );

  // -------------------------------------------------------------- send ---

  Future<void> _send() async {
    final confirm = await showFrameSheet<bool>(
      context,
      builder: (sheet) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: t('Confirm · can\'t be undone'),
            title: t('Send the report?'),
            body: t(
              'It is sent once and cannot be edited. If something in it turns '
              'out wrong, your Admin puts a correction on record.',
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            t('Send report'),
            key: const ValueKey('send-report-confirm'),
            run: true,
            onPressed: () => Navigator.of(sheet).pop(true),
          ),
          const SizedBox(height: 10),
          AppButton.secondary(
            t('Review'),
            onPressed: () => Navigator.of(sheet).pop(false),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _submitting = true);
    final navigator = Navigator.of(context);
    final driver = _members.firstWhere((m) => m.id == _driverId);
    final notes = _notes.text.trim();
    try {
      final report = await _api.filePostIncidentReport(
        widget.areaId,
        incidentAt: _incidentAt,
        fireOutAt: _fireOutAt,
        units: [
          for (final u in _unitChoices)
            if (_units.contains(u.key)) u.toJson(),
        ],
        driverName: driver.name,
        driverUserId: driver.id,
        roster: [
          for (final m in _members)
            if (_rosterIds.contains(m.id))
              RosterMember(
                name: m.name,
                role: _roleOf(m),
                userId: m.id,
              ).toJson(),
        ],
        equipmentTaken: _equipmentTaken,
        smokeColours: [
          for (final s in SmokeColour.values)
            if (_smoke.contains(s)) s.wire,
        ],
        sceneSigns: [
          for (final s in SceneSign.values)
            if (_signs.contains(s)) s.wire,
        ],
        waterUsed: [for (final w in _water) w.toJson()],
        backupArrived: [
          for (final b in _backup)
            if (_came.contains(b)) b.toJson(),
        ],
        notes: notes.isEmpty ? null : notes,
        falseAlarm: _falseAlarm,
        falseAlarmNote: _falseAlarm ? _falseAlarmNote : null,
      );
      if (!mounted) return;
      // COO-14: what sending did, and the CIAR being written. Whoever opened
      // the form still hears that it was sent.
      await navigator.pushReplacement<bool, bool>(
        MaterialPageRoute(
          builder: (_) => ReportSentScreen(
            areaId: widget.areaId,
            designation: widget.designation,
            area: _area,
            report: report,
            api: _api,
          ),
        ),
        result: true,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _toast(e.message);
      // Another captain of the team sent it first: show where that stands.
      if (e.statusCode == 409) await _load();
    } catch (_) {
      if (mounted) {
        setState(() => _submitting = false);
        _toast(t('Could not send the report. Check your connection.'));
      }
    }
  }

  List<String> get _equipmentTaken => [
    for (final item in _equipmentChoices)
      if (_equipment[item] case final count?) equipmentText(item, count),
  ];

  /// There is no draft, so leaving a form that was filled in loses it: ask.
  Future<void> _leave() async {
    final navigator = Navigator.of(context);
    final leave = await showFrameSheet<bool>(
      context,
      builder: (sheet) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: t('Post-incident report'),
            title: t('Leave without sending?'),
            body: t('There is no draft. What you filled in will be lost.'),
          ),
          const SizedBox(height: 16),
          AppButton(
            t('Keep filling it in'),
            run: true,
            onPressed: () => Navigator.of(sheet).pop(false),
          ),
          const SizedBox(height: 10),
          AppButton.secondary(
            t('Leave'),
            onPressed: () => Navigator.of(sheet).pop(true),
          ),
        ],
      ),
    );
    if (leave == true && mounted) navigator.pop();
  }

  // ------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) {
    if (_sent case final sent?) {
      return ReportSentScreen(
        areaId: widget.areaId,
        designation: widget.designation,
        area: _area,
        report: sent,
        api: _api,
      );
    }
    final ready = !_loading && _refusal == null;
    final missing = ready ? _missing : const <String>[];
    return PopScope(
      canPop: !ready || !_touched,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_submitting) _leave();
      },
      child: Scaffold(
        backgroundColor: context.pal.background,
        bottomNavigationBar: !ready
            ? null
            : ActionBar(
                children: [
                  if (missing.isNotEmpty)
                    Text(
                      t('Still needed: {join}', {'join': missing.join(', ')}),
                      textAlign: TextAlign.center,
                      style: context.type.caption.copyWith(
                        color: context.pal.warn,
                      ),
                    ),
                  AppButton(
                    t('Send report'),
                    key: const ValueKey('send-report'),
                    run: true,
                    busy: _submitting,
                    busyLabel: t('Sending…'),
                    onPressed: missing.isEmpty ? _send : null,
                  ),
                ],
              ),
        body: SafeArea(
          bottom: false,
          child: _loading
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(),
                    const Expanded(child: LoadingView()),
                  ],
                )
              // The header leaves with the form, which needs the room
              // (COO-13b and 13c).
              : ScrollFade(
                  child: ListView(
                    padding: const EdgeInsets.only(
                      bottom: kScrollFadeEndPadding,
                    ),
                    children: [
                      _header(),
                      const SizedBox(height: 4),
                      for (final item
                          in _refusal == null ? _form() : _refused())
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: item,
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _header() {
    final area = _area;
    final out = _fireOutAt;
    final subtitle = [
      if (out != null) t('Fire out {time}', {'time': momentText(out)}),
      ?area?.fireType?.label,
    ].join(' · ');
    Widget header(String eyebrow) => DetailHeader(
      eyebrow: eyebrow,
      title: t('Post-incident report'),
      subtitle: subtitle.isEmpty ? null : subtitle,
      onBack: () => Navigator.of(context).maybePop(),
    );
    if (area == null) return header(fireNameOr(widget.designation, t('Fire')));
    return AreaPlace(
      area: area,
      builder: (context, place) => header(placeEyebrow(area, place)),
    );
  }

  /// The team did not join, so it has no report to send.
  List<Widget> _refused() => [
    InlineAlert(
      tone: AlertTone.warning,
      title: t('No report from your team'),
      body: _refusal!,
    ),
  ];

  /// The form, every item 16 px from the next (COO-13).
  List<Widget> _form() {
    final pal = context.pal;
    final help = context.type.detail.copyWith(color: pal.label);
    final items = [
      InlineAlert(
        tone: AlertTone.warning,
        body: t(
          'Send it once — there is no draft. After you send it, corrections '
          'go through your Admin as audit entries.',
        ),
      ),
      ..._fireType(),
      SectionHeader(t('Smoke colour'), meta: t('Tick what you saw')),
      for (final s in SmokeColour.values)
        CheckRow(
          key: ValueKey('smoke-${s.wire}'),
          label: s.label,
          checked: _smoke.contains(s),
          onTap: () => _change(() {
            if (!_smoke.remove(s)) _smoke.add(s);
          }),
        ),
      SectionHeader(t('Sound and visual signs'), meta: t('Tick what you saw')),
      for (final s in SceneSign.values)
        CheckRow(
          key: ValueKey('sign-${s.wire}'),
          label: s.label,
          checked: _signs.contains(s),
          onTap: () => _change(() {
            if (!_signs.remove(s)) _signs.add(s);
          }),
        ),
      SectionHeader(
        t('Water used'),
        meta: t('From hydrant updates · editable'),
      ),
      for (final (i, w) in _water.indexed) _waterRow(w, () => _editWater(i)),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextLink(
          _water.isEmpty
              ? t('Add the water source you used')
              : t('Add another water source'),
          icon: AppIcons.add,
          padding: 0,
          onTap: _addWater,
        ),
      ),
      SectionHeader(
        t('Backup that arrived'),
        meta: t('From the audit log · editable'),
      ),
      if (_backup.isEmpty)
        Text(
          t('No other organization answered this fire.'),
          style: context.type.bodySm,
        ),
      for (final b in _backup)
        CheckRow(
          label: b.label,
          checked: _came.contains(b),
          onTap: () => _change(() {
            if (!_came.remove(b)) _came.add(b);
          }),
        ),
      SectionHeader(t('Unit')),
      _truck(),
      if (_members.isEmpty)
        _noTeam()
      else
        _SelectField(
          label: t('Driver'),
          value: _members.where((m) => m.id == _driverId).firstOrNull?.name,
          placeholder: t('Pick the driver'),
          onTap: _chooseDriver,
        ),
      if (_members.isNotEmpty) ..._crew(),
      _SelectField(
        label: t('Equipment taken'),
        value: _equipment.isEmpty ? null : _equipmentTaken.join(', '),
        placeholder: t('Count what left the unit'),
        helper: t('Only what left the unit.'),
        tall: true,
        onTap: () => showEquipmentSheet(
          context,
          items: _equipmentChoices,
          counts: _equipment,
          onChanged: () => _change(() {}),
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: t('Narrative'),
            builder: (focus) => TextField(
              key: const ValueKey('narrative'),
              inputFormatters: const [NoEmojiFormatter()],
              controller: _notes,
              focusNode: focus,
              minLines: 4,
              maxLines: 12,
              maxLength: 4000,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: context.type.input,
              decoration: InputDecoration(
                hintText: t('What you found and what your team did'),
                counterText: '',
                contentPadding: const EdgeInsets.fromLTRB(16, 15, 16, 25),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t(
              'In your own words. The CIAR keeps it alongside the facts above.',
            ),
            style: help,
          ),
        ],
      ),
      SectionHeader(t('False alarm'), meta: t('Only if there was no fire')),
      CheckRow(
        key: const ValueKey('false-alarm'),
        label: t('The team arrived and found no fire'),
        checked: _falseAlarm,
        onTap: () => _change(() {
          _falseAlarm = !_falseAlarm;
          _falseAlarmReason = null;
        }),
      ),
      if (_falseAlarm)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final reason in kFalseAlarmReasons)
              RadioRow(
                label: t(reason),
                selected: _falseAlarmReason == reason,
                onTap: () => _change(() => _falseAlarmReason = reason),
              ),
            const SizedBox(height: 8),
            Text(
              t(
                'Say what the team found: pick one, or write it in the '
                'narrative.',
              ),
              style: help,
            ),
          ],
        ),
      SectionHeader(t('Times'), meta: t('As recorded · editable')),
      _timeRow(
        label: t('Time of the incident'),
        value: _incidentAt,
        onTap: () => _pickTime(fireOut: false),
      ),
      _timeRow(
        label: t('Time the fire was out'),
        value: _fireOutAt,
        onTap: () => _pickTime(fireOut: true),
      ),
    ];
    return [
      for (final (i, item) in items.indexed) ...[
        if (i > 0) const SizedBox(height: 16),
        item,
      ],
    ];
  }

  List<Widget> _fireType() {
    final area = _area;
    if (area == null || (!area.asksFireType && area.fireType == null)) {
      return const [];
    }
    final fire = area.fireType;
    final mayFix = area.mayAnswerFireType(StaffAccount.current);
    final onTap = mayFix ? () => _fixFireType(area) : null;
    final header = SectionHeader(
      t('Fire type'),
      meta: fire == null
          ? null
          : mayFix
          ? t('Set on arrival · editable')
          : t('Set on arrival'),
    );
    if (fire == null) {
      return [
        header,
        ListRow(
          leading: IconPlate(
            AppIcons.localFireDepartment,
            tint: context.pal.live,
          ),
          title: mayFix ? t('What’s burning?') : t('Not on record'),
          subtitle: mayFix
              ? t('Pick the fire type.')
              : t('A fire team sets it on arrival.'),
          chevron: mayFix,
          onTap: onTap,
        ),
      ];
    }
    final who = fireTypeSetter(area);
    final at = area.at('fire_type_set_at');
    return [
      header,
      ListRow(
        key: const ValueKey('fire-type-set'),
        leading: IconPlate(
          kFireTypeGlyphs[fire.type] ?? AppIcons.localFireDepartment,
        ),
        title: fire.label,
        subtitle: switch ((at, who.isEmpty)) {
          (final at?, false) => t('Set at {time} by {who}', {
            'time': clockText(at),
            'who': who,
          }),
          (final at?, true) => t('Set at {time}', {'time': clockText(at)}),
          (null, false) => t('Set by {who}', {'who': who}),
          (null, true) => null,
        },
        chevron: mayFix,
        onTap: onTap,
      ),
    ];
  }

  Widget _waterRow(WaterUsed water, VoidCallback onTap) {
    final by = water.recordedBy?.trim() ?? '';
    final at = water.recordedAt;
    final who = by.isNotEmpty && by == _me ? t('you') : by;
    final levels = water.levels;
    return ListRow(
      leading: IconPlate(water.kind.marker.glyph),
      title: water.name,
      subtitle: at == null
          ? null
          : who.isEmpty
          ? t('Updated {time}', {'time': clockText(at)})
          : t('Updated by {name} {time}', {'name': who, 'time': clockText(at)}),
      trailing: levels == null ? RowValue(t('Not known')) : RowValue(levels),
      onTap: onTap,
    );
  }

  Widget _truck() {
    final chosen = [
      for (final u in _unitChoices)
        if (_units.contains(u.key)) u.label,
    ];
    return _SelectField(
      label: t('Truck'),
      value: chosen.isEmpty ? null : chosen.join(', '),
      placeholder: t('Pick the units that went'),
      helper: chosen.length > 1
          ? t('Which vehicles went')
          : t('Which vehicle went'),
      onTap: _chooseUnits,
    );
  }

  List<Widget> _crew() {
    final shown = [
      for (final (i, m) in _members.indexed)
        if (i < _crewShown || _rosterIds.contains(m.id)) m,
    ];
    final rest = _members.length - shown.length;
    return [
      SectionHeader(
        t('Crew who went out'),
        meta: t('{count} selected', {'count': _rosterIds.length}),
      ),
      for (final m in shown)
        CheckRow(
          key: ValueKey('crew-${m.id}'),
          label: switch (_roleOf(m)) {
            'Driver' => t('{name} — Driver', {'name': m.name}),
            final role? => '${m.name} — $role',
            null => m.name,
          },
          checked: _rosterIds.contains(m.id),
          onTap: () => _toggleRoster(m),
        ),
      if (rest > 0)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextLink(
            t('Show the rest of the team ({count})', {'count': rest}),
            padding: 0,
            onTap: () => setState(() => _crewShown = _members.length),
          ),
        ),
    ];
  }

  /// A time as the system has it, and a tap to change it.
  Widget _timeRow({
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
  }) => ListRow(
    leading: const IconPlate(AppIcons.schedule),
    title: label,
    subtitle: value == null
        ? t('Tap to set')
        : '${dayText(value)} ${value.year}, ${clockText(value)}',
    chevron: true,
    onTap: onTap,
  );

  /// Nobody to pick: the team did not load, or this captain's account is in
  /// no organisation. Say which, and offer the one thing that can fix it here.
  Widget _noTeam() => InlineAlert(
    tone: _teamFailed ? AlertTone.danger : AlertTone.warning,
    title: _teamFailed
        ? t('Could not load your team')
        : t('No team to pick from'),
    body: _teamFailed
        ? t('Could not load your team. Check your connection.')
        : t(
            'Your account is not in an organization yet, so there is nobody '
            'to pick. Ask the admin to add you to your team.',
          ),
    action: t('Try again'),
    onAction: _load,
  );
}

/// A picked value in the Text field's frame (label above, 54px inset field,
/// helper under): tapping opens the picker. [tall] is the frame of a field
/// with several lines (COO-13c).
class _SelectField extends StatelessWidget {
  const _SelectField({
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.helper,
    this.tall = false,
  });

  final String label;
  final String? value;
  final String placeholder;
  final String? helper;
  final bool tall;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.control);
    return Semantics(
      button: true,
      label: '$label: ${value ?? placeholder}',
      excludeSemantics: true,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: context.type.label.copyWith(color: pal.textSoft)),
          const SizedBox(height: 8),
          Material(
            color: pal.inputBg,
            borderRadius: shape,
            child: InkWell(
              borderRadius: shape,
              onTap: onTap,
              child: Container(
                constraints: BoxConstraints(minHeight: tall ? 128 : 54),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 15,
                ),
                decoration: BoxDecoration(
                  borderRadius: shape,
                  border: Border.all(color: pal.lineStrong),
                ),
                child: Text(
                  value ?? placeholder,
                  style: context.type.input.copyWith(
                    color: value == null ? pal.placeholder : pal.onBackground,
                  ),
                ),
              ),
            ),
          ),
          if (helper != null) ...[
            const SizedBox(height: 8),
            Text(
              helper!,
              style: context.type.detail.copyWith(color: pal.label),
            ),
          ],
        ],
      ),
    );
  }
}
