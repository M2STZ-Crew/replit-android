import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/map_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// v2.0.17 (backend v1.12.74): a layer of the map is sent again only when it
/// changed. Metro Manila's shelters came down in full, 900 kB, every time a
/// citizen opened the map.
void main() {
  const shelters = [
    {'id': 's1', 'name': 'Pasay Sports Complex', 'latitude': 14.5},
  ];

  /// What the server has, and the mark it gives it.
  late List<Map<String, dynamic>> there;
  late String? mark;

  /// The marks the app asked with, null where it had none.
  late List<String?> askedWith;
  late int sentInFull;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    there = [...shelters];
    mark = '"one"';
    askedWith = [];
    sentInFull = 0;
  });

  final api = ApiClient(
    client: MockClient((req) async {
      expect(req.url.path, '/map/evacuation-sites');
      final has = req.headers['If-None-Match'];
      askedWith.add(has);
      if (has != null && has == mark) {
        return http.Response('', 304, headers: {'etag': mark!});
      }
      sentInFull++;
      return http.Response(jsonEncode(there), 200, headers: {'etag': ?mark});
    }),
  );

  /// As the map does it: asks, and keeps what came.
  Future<List<dynamic>> open() async {
    final rows = await api.getEvacuationSites();
    await MapCache.instance.put('evac', rows);
    return rows;
  }

  test('a second look costs a few bytes, and a change comes through', () async {
    expect(await open(), shelters);
    expect(await open(), shelters);
    expect(await open(), shelters);
    expect(askedWith, [null, '"one"', '"one"']);
    expect(sentInFull, 1);

    there = [
      ...shelters,
      {'id': 's2', 'name': 'Cuneta Astrodome', 'latitude': 14.54},
    ];
    mark = '"two"';
    expect(await open(), hasLength(2));
    expect(await MapCache.instance.get('evac'), hasLength(2));
    await open();
    expect(askedWith.last, '"two"');
    expect(sentInFull, 2);
  });

  test('the copy that still holds is as good as new', () async {
    await open();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'map_cache_v1_evac_at',
      DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
    );
    expect(await MapCache.instance.stale(), contains('evac'));
    await open();
    expect(await MapCache.instance.stale(), isNot(contains('evac')));
  });

  test('a copy that is gone is asked for in full', () async {
    await open();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('map_cache_v1_evac');
    expect(await open(), shelters);
    expect(askedWith, [null, '"one"', null]);
    expect(await MapCache.instance.get('evac'), shelters);
  });

  test('a server that gives no mark is asked as before', () async {
    mark = null;
    await open();
    await open();
    expect(askedWith, [null, null]);
    expect(sentInFull, 2);
    expect(await MapCache.instance.get('evac'), shelters);
    // From here on with one: it does not speak for the older copy.
    mark = '"three"';
    await open();
    expect(askedWith.last, isNull);
    await open();
    expect(askedWith.last, '"three"');
  });

  test('a copy saved by an older app has no mark', () async {
    SharedPreferences.setMockInitialValues({
      'map_cache_v1_evac': jsonEncode(const [
        {'id': 'old'},
      ]),
    });
    expect(await open(), shelters);
    expect(askedWith, [null]);
  });
}
