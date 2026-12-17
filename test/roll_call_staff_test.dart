// The safety roll call on the team's screens (backend v1.12.55; Figma C11c,
// C11d): the models and helpers behind the cards. The screens themselves are
// in coordinator_experience_test.dart and responder_app_test.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/api/notification_router.dart';
import 'package:replit/models/field_ops.dart';
import 'package:replit/privacy/contact_mask.dart';

void main() {
  group('the number on a Help alert (04 · Contact value (inline))', () {
    test('masked to its last four digits, and read out in full', () {
      expect(ContactMask.lastFour('+639171230142'), '•••• ••• 0142');
      expect(ContactMask.lastFour('0142'), '•••• •••');
      expect(ContactMask.spaced('+639171230142'), '0917 123 0142');
      expect(ContactMask.spaced('09171230142'), '0917 123 0142');
      expect(ContactMask.spaced('9171230142'), '0917 123 0142');
      // Any other shape stays as it came.
      expect(ContactMask.spaced(' 8123 4567 '), '8123 4567');
      // The Profile's own mask is unchanged.
      expect(ContactMask.mobile('+639171234567'), '09•• ••• ••67');
    });
  });

  group('where a resident who needs help is', () {
    const fire = LatLng(14.5378, 121.0014);

    test('how far and which way from the fire, then their street', () {
      expect(
        helpWhere(
          fire: fire,
          at: const LatLng(14.5382, 121.0018),
          street: 'Leveriza Street',
        ),
        '62 m north-east of the fire · Leveriza Street',
      );
      expect(
        helpWhere(fire: fire, at: const LatLng(14.5370, 121.0014)),
        endsWith('m south of the fire'),
      );
      // A street still being looked up is left out.
      expect(
        helpWhere(fire: fire, at: const LatLng(14.5378, 121.0024), street: ''),
        endsWith('m east of the fire'),
      );
    });

    test('at the fire, or with no location', () {
      expect(helpWhere(fire: fire, at: fire), 'At the fire');
      expect(
        helpWhere(fire: fire, at: null),
        'Location not shared. Call them to find them.',
      );
      expect(helpWhere(at: fire), 'Location shared');
    });

    test('the eight compass points', () {
      expect(
        [for (var b = 0.0; b < 360; b += 45) compassWord(b)],
        [
          'north',
          'north-east',
          'east',
          'south-east',
          'south',
          'south-west',
          'west',
          'north-west',
        ],
      );
      expect(compassWord(-90), 'west');
      expect(compassWord(350), 'north');
      expect(compassWord(-135), 'south-west');
    });
  });

  group('the roll call as the server sends it', () {
    Map<String, dynamic> wire({bool visible = true}) => {
      'safe': 12,
      'need_help': 1,
      'not_in_area': 4,
      'updated_at': '2026-12-16T13:53:00Z',
      'help_visible': visible,
      'help': [
        {
          'user_id': 'u9',
          'name': 'Maria',
          'phone': '+639171230142',
          'lat': 14.5382,
          'lng': 121.0018,
          'accuracy_m': 12.0,
          'raised_at': '2026-12-16T13:43:00Z',
        },
        {
          'user_id': 'u10',
          'name': 'Jo',
          'phone': '',
          'raised_at': '2026-12-16T13:44:00Z',
        },
      ],
      'fire_out_votes': 3,
      'fire_out_window_minutes': 10,
    };

    test('the counts, who needs help and the votes', () {
      final roll = RollCallView(wire());
      expect(roll.any, isTrue);
      expect(roll.counts.safe, 12);
      expect(roll.counts.needHelp, 1);
      expect(roll.counts.notInArea, 4);
      expect(roll.updatedAt, DateTime.utc(2026, 12, 16, 13, 53).toLocal());
      expect(roll.fireOutVotes, 3);
      expect(roll.fireOutWindowMinutes, 10);

      final [maria, jo] = roll.help;
      expect(maria.name, 'Maria');
      expect(maria.phone, '+639171230142');
      expect(maria.at, const LatLng(14.5382, 121.0018));
      expect(maria.raisedAt, DateTime.utc(2026, 12, 16, 13, 43).toLocal());
      expect(maria.key, 'u9@2026-12-16T13:43:00Z');
      // No number and no location: the card says so.
      expect(jo.phone, isNull);
      expect(jo.at, isNull);
    });

    test('who needs help only for the team going to the fire', () {
      expect(RollCallView(wire(visible: false)).help, isEmpty);
    });

    test('nobody has answered yet', () {
      final roll = RollCallView(const {});
      expect(roll.any, isFalse);
      expect(roll.help, isEmpty);
      expect(roll.fireOutVotes, 0);
      expect(roll.fireOutWindowMinutes, 10);
      expect(roll.updatedAt, isNull);
    });
  });

  test('"I need help" opens the incident for staff, nothing for residents', () {
    const responder = {'role': 'response_team'};
    const coordinator = {'role': 'sub_admin', 'agency_type': 'fire_volunteer'};
    const resident = {'role': 'general_user'};
    expect(
      targetFor('help_requested', responder),
      NotificationTarget.staffIncident,
    );
    expect(
      targetFor('help_requested', coordinator),
      NotificationTarget.staffIncident,
    );
    expect(targetFor('help_requested', resident), NotificationTarget.none);
    // As urgent as a fire: the red banner that stays longer.
    expect(fireAlertTypes, contains('help_requested'));
  });
}
