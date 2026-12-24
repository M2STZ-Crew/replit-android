import 'package:flutter/material.dart';

import '../models/alarm.dart';
import '../models/area_view.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import '../i18n/i18n.dart';
import 'no_emoji.dart';

/// What [AlarmAskSheet] decided: a level to ask BFP for, with why — or, with
/// no level, take the waiting request back.
class AlarmAsk {
  const AlarmAsk(this.level, [this.why]) : openRequests = false;

  /// BFP: open the Area's waiting requests instead.
  const AlarmAsk.requests() : level = null, why = null, openRequests = true;

  final String? level;
  final String? why;
  final bool openRequests;
}

/// Ask BFP to raise an Area's alarm (Figma COO-20d; PRD v14 §4.5.3: Fire
/// Volunteer requests, BFP executes), from LIVE or a Fire Volunteer
/// responder's incident screen.
///
/// Offers only the levels above the Area's now, the only ones the server
/// accepts. While a request of theirs waits it says so and lets them take it
/// back; asking for another level replaces it on the server.
class AlarmAskSheet extends StatefulWidget {
  const AlarmAskSheet({
    super.key,
    required this.area,
    this.waiting,
    this.bfp = false,
    this.requestsWaiting = 0,
  });

  final AreaView area;

  /// BFP raises the level itself (v1.12.49, 18 Nov 2026: "bfp coordinator
  /// can raise an alarm without the request of fv"); Fire Volunteers ask.
  final bool bfp;

  /// BFP: Fire Volunteer requests for this Area waiting on an answer.
  final int requestsWaiting;

  /// The asker's request for this Area that BFP has not answered yet.
  final AlarmRequest? waiting;

  @override
  State<AlarmAskSheet> createState() => _AlarmAskSheetState();
}

class _AlarmAskSheetState extends State<AlarmAskSheet> {
  final TextEditingController _why = TextEditingController();
  String? _level;

  /// Send was pressed: say what is missing.
  bool _tried = false;

  @override
  void dispose() {
    _why.dispose();
    super.dispose();
  }

  void _send() {
    final level = _level;
    if (level == null) return setState(() => _tried = true);
    final why = _why.text.trim();
    Navigator.of(context).pop(AlarmAsk(level, why.isEmpty ? null : why));
  }

  @override
  Widget build(BuildContext context) {
    final area = widget.area;
    final waiting = widget.waiting;
    final asked = waiting?.askedAt;
    final levels = levelsAbove(area.alarmLevel);
    final level = _level;
    final pal = context.pal;
    // The sheet rides above the keyboard while the reason is typed.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetFrame(
        children: [
          SheetTitles(
            compact: true,
            eyebrow: [
              '${area.name} — ${area.status == 'arrived' ? t('On scene') : LifecycleChip.word(area.status)}',
              if (area.fireType case final fire?) t(fire.type.label),
            ].join(' · '),
            title: widget.bfp
                ? t('Raise the alarm?')
                : t('Request alarm escalation'),
            body: widget.bfp
                ? t(
                    'Only BFP sets the alarm level. Everyone on this fire sees '
                    'the new level at once, and Fire Volunteer requests it '
                    'meets are answered with it.',
                  )
                : t(
                    'Every BFP Coordinator gets this at once, and you are told '
                    'when they answer. Only BFP sets the alarm level.',
                  ),
          ),
          if (widget.bfp && widget.requestsWaiting > 0) ...[
            const SizedBox(height: 16),
            InlineAlert(
              tone: AlertTone.warning,
              title: widget.requestsWaiting == 1
                  ? t('1 escalation waiting')
                  : t('{n} escalations waiting', {'n': widget.requestsWaiting}),
              body: t('Fire Volunteers asked for a higher level.'),
              action: t('See escalations'),
              onAction: () =>
                  Navigator.of(context).pop(const AlarmAsk.requests()),
            ),
          ],
          if (waiting != null) ...[
            const SizedBox(height: 16),
            InlineAlert(
              tone: AlertTone.warning,
              title: t('Waiting for BFP'),
              body: t(
                'You asked for {alarmWord}{when}. Ask for another level to '
                'replace it.',
                {
                  'alarmWord': alarmWord(waiting.level),
                  'when': asked == null ? '' : ' ${agoText(asked)}',
                },
              ),
              action: t('Take it back'),
              onAction: () => Navigator.of(context).pop(const AlarmAsk(null)),
            ),
          ],
          const SizedBox(height: 16),
          // No alarm before the first fire team on scene says what is
          // burning (v1.12.62; 23 Nov 2026).
          if (area.asksFireType && area.fireType == null)
            InlineAlert(
              tone: AlertTone.warning,
              title: t('What is burning comes first'),
              body: t(
                'The alarm can be raised once the first fire team on scene '
                'says what is burning.',
              ),
            )
          else if (levels.isEmpty)
            InlineAlert(
              body: t('{areaName} is at General alarm, the highest level.', {
                'areaName': area.name,
              }),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.bfp ? t('New level') : t('Propose a level'),
                    style: context.type.label.copyWith(color: pal.textSoft),
                  ),
                ),
                Text(
                  t('Now: {currentLevel}', {
                    'currentLevel': alarmWord(area.alarmLevel),
                  }),
                  style: context.type.detail.copyWith(color: pal.label),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final l in levels)
                  PickChip(
                    label: l == waiting?.level
                        ? t('{alarmWord} · asked', {'alarmWord': alarmWord(l)})
                        : alarmWord(l),
                    selected: l == level,
                    onTap: () => setState(() => _level = l),
                  ),
              ],
            ),
            if (_tried && level == null) ...[
              const SizedBox(height: 8),
              FieldNote(t('Pick a level.'), wrong: true),
            ],
            const SizedBox(height: 14),
            LabeledField(
              label: t('Why (optional)'),
              builder: (focus) => TextField(
                inputFormatters: const [NoEmojiFormatter()],
                controller: _why,
                focusNode: focus,
                // The server keeps 1000 characters of BFP's note.
                maxLength: widget.bfp ? 1000 : 2000,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                style: context.type.input,
                decoration: InputDecoration(
                  hintText: t('Spreading to the next house'),
                ),
              ),
            ),
            if (!widget.bfp) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(AppIcons.send, size: 16, color: pal.onBackground),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t('Goes to BFP · incident attached'),
                      style: context.type.detail.copyWith(color: pal.label),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            AppButton(
              !widget.bfp
                  ? t('Send escalation request')
                  : level == null
                  ? t('Raise the alarm')
                  : t('Raise to {alarmWord}', {'alarmWord': alarmWord(level)}),
              run: true,
              onPressed: _send,
            ),
          ],
          const SizedBox(height: 10),
          AppButton.secondary(
            t('Cancel'),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
