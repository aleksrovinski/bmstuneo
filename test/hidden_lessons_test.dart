import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bmstu_neo/models/schedule_lesson.dart';
import 'package:bmstu_neo/providers/auth_provider.dart';
import 'package:bmstu_neo/providers/fv_provider.dart';
import 'package:bmstu_neo/providers/homework_provider.dart';
import 'package:bmstu_neo/providers/progress_provider.dart';
import 'package:bmstu_neo/providers/schedule_provider.dart';
import 'package:bmstu_neo/screens/schedule_screen.dart';
import 'package:bmstu_neo/services/auth_storage.dart';
import 'package:bmstu_neo/services/bmstu_api_service.dart';

ScheduleLesson _lesson(
  int day,
  int time,
  String title, {
  String week = 'all',
  String actType = 'seminar',
  List<int> subgroups = const [],
  bool isCustom = false,
}) =>
    ScheduleLesson(
      id: isCustom ? 'custom-$title' : null,
      isCustom: isCustom,
      day: day,
      time: time,
      startTime: '${(8 + time * 2).toString().padLeft(2, '0')}:30',
      endTime: '${(10 + time * 2).toString().padLeft(2, '0')}:05',
      week: week,
      disciplineTitle: title,
      actType: actType,
      audiences: const [],
      teachers: const [],
      subgroups: subgroups,
      subgroupCount: subgroups.isEmpty ? 0 : 2,
    );

/// A provider whose loading from preferences has finished.
Future<ScheduleProvider> _provider(List<ScheduleLesson> lessons) async {
  final sched = ScheduleProvider(apiService: BmstuApiService());
  await sched.loadHiddenLessons();
  sched.lessonsForTest = lessons;
  return sched;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('Hidden pairs', () {
    test('A hidden pair leaves every list, the rest stays', () async {
      final physics = _lesson(1, 1, 'Физика');
      final math = _lesson(1, 2, 'Матанализ');
      final sched = await _provider([physics, math]);

      await sched.hideLesson(physics);

      expect(sched.allLessons.map((l) => l.disciplineTitle), ['Матанализ']);
      expect(sched.getLessonsForDay(1, 'all').map((l) => l.disciplineTitle), ['Матанализ']);
      expect(sched.hiddenLessons.map((l) => l.disciplineTitle), ['Физика']);
      expect(sched.hiddenLessonsForDay(1, 'all'), hasLength(1));
      expect(sched.hiddenLessonsForDay(2, 'all'), isEmpty);

      await sched.unhideLesson(physics);
      expect(sched.allLessons, hasLength(2));
      expect(sched.hiddenLessons, isEmpty);
    });

    test('Survives a restart and a fresh copy of the schedule from LKS', () async {
      final sched = await _provider([_lesson(3, 2, 'Физкультура', week: 'ch')]);
      await sched.hideLesson(sched.allLessons.single);

      // New objects, numerator spelled differently: still the same pair
      final restarted = await _provider([_lesson(3, 2, 'Физкультура', week: 'numerator')]);
      expect(restarted.allLessons, isEmpty);
      expect(restarted.hiddenLessons, hasLength(1));
    });

    test('Only that pair: other weeks, types and subgroups of the discipline stay', () async {
      final lecture = _lesson(2, 1, 'Химия', actType: 'lecture', week: 'ch');
      final sched = await _provider([
        lecture,
        _lesson(2, 1, 'Химия', actType: 'lecture', week: 'zn'),
        _lesson(2, 2, 'Химия', actType: 'lab', subgroups: const [1]),
        _lesson(2, 2, 'Химия', actType: 'lab', subgroups: const [2]),
      ]);

      await sched.hideLesson(lecture);
      expect(sched.allLessons, hasLength(3));
    });

    test('Kept per group, and "Вернуть все" clears only the current one', () async {
      SharedPreferences.setMockInitialValues({
        ScheduleProvider.hiddenLessonsKey: jsonEncode({
          '': [_lesson(1, 1, 'Физика').hideKey],
          'other-group': [_lesson(1, 1, 'Физика').hideKey],
        }),
      });
      final sched = await _provider([_lesson(1, 1, 'Физика')]);
      expect(sched.allLessons, isEmpty);

      await sched.unhideAll();
      expect(sched.allLessons, hasLength(1));
      final saved = jsonDecode((await SharedPreferences.getInstance()).getString(ScheduleProvider.hiddenLessonsKey)!)
          as Map<String, dynamic>;
      expect(saved.keys, ['other-group']);
    });

    test("The student's own lessons can't be hidden (they are deleted instead)", () async {
      final sched = await _provider([]);
      final own = _lesson(1, 1, 'Кружок', isCustom: true);
      await sched.addCustomLesson(own);

      await sched.hideLesson(own);
      expect(sched.allLessons, hasLength(1));
    });
  });

  testWidgets('Schedule: hide a pair, find it under "Скрытые пары" and bring it back', (tester) async {
    final api = BmstuApiService();
    final sched = await tester.runAsync(() => _provider([
          _lesson(1, 1, 'Физика'),
          _lesson(1, 2, 'Матанализ'),
        ]));
    sched!.setSelectedDay(1);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider(apiService: api, authStorage: AuthStorage())),
        ChangeNotifierProvider.value(value: sched),
        ChangeNotifierProvider(create: (_) => ProgressProvider(apiService: api)),
        ChangeNotifierProvider(create: (_) => FvProvider(apiService: api)),
        ChangeNotifierProvider(create: (_) => HomeworkProvider()),
      ],
      child: const MaterialApp(home: ScheduleScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Физика'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Скрыть пару').first);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.text('Физика'), findsNothing);
    expect(find.text('Матанализ'), findsOneWidget);
    expect(find.text('Скрытые пары (1)'), findsOneWidget);

    await tester.tap(find.text('Скрытые пары (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Физика'), findsOneWidget, reason: 'listed dimmed under the day');

    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Вернуть пару'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.text('Физика'), findsOneWidget);
    expect(find.byTooltip('Вернуть пару'), findsNothing);
    expect(sched.hiddenLessons, isEmpty);
  });
}
