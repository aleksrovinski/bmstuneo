import 'dart:io';

import 'package:bmstu_neo/models/campus.dart';
import 'package:bmstu_neo/models/schedule_lesson.dart';
import 'package:bmstu_neo/services/lks_parsers.dart';
import 'package:bmstu_neo/widgets/campus_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

Map<String, dynamic> _lesson(List<Map<String, dynamic>> audiences) => {
      'day': 1,
      'time': 1,
      'startTime': '08:30',
      'endTime': '10:05',
      'week': 'all',
      'discipline': {'fullName': 'Физика', 'actType': 'lecture'},
      'audiences': audiences,
      'teachers': [],
    };

void main() {
  const moscow = '8c1b7bb8-e690-11db-89c3-000cf1a7cbf0';
  const kaluga = 'a7b3b974-ae45-11ea-b29b-005056960017';

  test('an LKS audience is placed on its campus map as the LKS site does', () {
    final lessons = LksParsers.schedule([
      _lesson([
        // As LKS gives them in a group schedule
        {'name': '220л', 'building': 'E1 УЛК', 'root_uuid': moscow, 'building_id_block': 4, 'building_id_building': 20},
        {'name': '323', 'building': 'A1 ГУК', 'root_uuid': moscow, 'building_id_block': 2, 'building_id_building': 15},
        {'name': '101', 'building': 'A1 ГУК', 'root_uuid': moscow, 'building_id_block': 2, 'building_id_building': 8},
        {'name': '201', 'building': 'УАК2', 'root_uuid': kaluga, 'building_id_block': 19},
        {'name': 'каф. ФН1', 'uuid': null},
      ]),
    ]);
    final a = lessons.single.audiences;
    expect(a[0].mapBuilding?.code, 'e1');
    expect(a[0].building, 'УЛК');
    expect(a[1].mapBuilding?.label, 'A1');
    // Block A1, building 8 is Engineering Business: A3 on the map
    expect(a[2].mapBuilding?.code, 'a3');
    expect(a[2].building, 'Инженерный бизнес');
    expect(a[3].mapBuilding?.campus, Campus.kaluga);
    expect(a[3].mapBuilding?.label, 'УАК2');
    expect(a[4].mapBuilding, isNull);
  });

  test('the map place survives the cache', () {
    final a = ScheduleAudience(name: '323', building: 'ГУК', campusUuid: moscow, mapCode: 'a1');
    final back = ScheduleAudience.fromJson(a.toJson());
    expect(back.mapBuilding?.name, 'Главный учебный корпус');
    // Cached before maps existed
    expect(ScheduleAudience.fromJson({'name': '323', 'building': 'ГУК'}).mapBuilding, isNull);
  });

  for (final campus in Campus.values) {
    test('${campus.name}: every building of the list is on the map, and it lights up', () {
      final map = CampusMapSvg.parse(File(campus.asset).readAsStringSync());
      expect(map.size.width, greaterThan(0));
      for (final b in campus.buildings) {
        final at = map.badges[b.code];
        expect(at, isNotNull, reason: b.code);
        expect(Offset.zero & map.size, predicate<Rect>((r) => r.contains(at!)), reason: b.code);
      }
      expect(map.badges.keys.toSet(), campus.buildings.map((b) => b.code).toSet());

      final code = campus.buildings.first.code;
      final doc = XmlDocument.parse(map.render(active: code, accent: const Color(0xFF123456)));
      final buildings = doc.descendants
          .whereType<XmlElement>()
          .where((e) => (e.getAttribute('class') ?? '').split(' ').contains('map-element'));
      final picked = buildings.firstWhere((e) => e.getAttribute('data-build') == code);
      final other = buildings.firstWhere((e) => e.getAttribute('data-build') != code);
      expect(picked.descendants.whereType<XmlElement>().any((e) => e.getAttribute('fill') == '#123456'), isTrue);
      expect(other.descendants.whereType<XmlElement>().any((e) => e.getAttribute('opacity') == '.2'), isTrue);
      expect(picked.descendants.whereType<XmlElement>().any((e) => e.getAttribute('opacity') == '.2'), isFalse);

      // Nothing picked: the map as it is
      expect(map.render(accent: const Color(0xFF123456)), isNot(contains('#123456')));
    });
  }
}
