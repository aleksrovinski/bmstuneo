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
import 'package:bmstu_neo/widgets/add_custom_lesson_sheet.dart';

// A pair as LKS gives it: a teacher with an id (their card opens from it) and a room
ScheduleLesson _lks({
  int day = 1,
  int time = 1,
  String title = 'Физика',
  String room = '218л',
  String week = 'all',
  List<int> subgroups = const [],
}) =>
    ScheduleLesson(
      day: day,
      time: time,
      startTime: '08:30',
      endTime: '10:05',
      week: week,
      disciplineTitle: title,
      actType: 'lecture',
      audiences: [ScheduleAudience(name: room, building: 'ГЗ', uuid: 'room-1')],
      teachers: [ScheduleTeacher(firstName: 'Пётр', lastName: 'Петров', middleName: 'Петрович', uuid: 'teacher-1')],
      subgroups: subgroups,
      subgroupCount: subgroups.isEmpty ? 0 : 2,
    );

ScheduleLesson _copy(ScheduleLesson l, {String? room, String? startTime, String? endTime, int? time, String? title}) =>
    ScheduleLesson.fromJson({
      ...l.toJson(),
      if (room != null) 'audiences': [ScheduleAudience(name: room).toJson()],
      'startTime': ?startTime,
      'endTime': ?endTime,
      'time': ?time,
      'disciplineTitle': ?title,
    });

Future<ScheduleProvider> _provider(List<ScheduleLesson> lessons) async {
  final sched = ScheduleProvider(apiService: BmstuApiService());
  await sched.loadLocalChanges();
  sched.lessonsForTest = lessons;
  return sched;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('Editing an LKS pair', () {
    test('The edit replaces the pair, survives a restart and a fresh copy from LKS', () async {
      final original = _lks(subgroups: const [1]);
      final sched = await _provider([original]);

      await sched.editLesson(original, _copy(original, room: '501ю', time: 2, startTime: '10:15', endTime: '11:50'));

      final shown = sched.allLessons.single;
      expect(shown.audiencesFormatted, '501ю');
      expect(shown.startTime, '10:15');
      expect(shown.isEdited, isTrue);
      expect(shown.isCustom, isFalse);
      expect(shown.subgroups, [1], reason: 'what the form does not edit stays as in LKS');

      final restarted = await _provider([_lks(subgroups: const [1])]);
      expect(restarted.allLessons.single.audiencesFormatted, '501ю');
    });

    test('Editing again keeps it tied to the LKS pair; reset brings LKS back', () async {
      final original = _lks();
      final sched = await _provider([original]);
      await sched.editLesson(original, _copy(original, room: '501ю'));
      final once = sched.allLessons.single;

      await sched.editLesson(once, _copy(once, title: 'Физика (практика)'));
      final twice = sched.allLessons.single;
      expect(twice.disciplineTitle, 'Физика (практика)');
      expect(twice.audiencesFormatted, '501ю');
      expect(twice.editedFrom, original.hideKey);

      await sched.resetLesson(twice);
      expect(sched.allLessons.single.audiencesFormatted, '218л (ГЗ)');
      expect(sched.allLessons.single.isEdited, isFalse);
    });

    test('Hiding an edited pair hides the LKS pair it came from', () async {
      final original = _lks();
      final sched = await _provider([original]);
      await sched.editLesson(original, _copy(original, room: '501ю'));

      await sched.hideLesson(sched.allLessons.single);
      expect(sched.allLessons, isEmpty);
      expect(sched.hiddenLessons.single.audiencesFormatted, '501ю', reason: 'listed as the student sees it');
    });

    test('Other pairs of the same discipline are not touched', () async {
      final lecture = _lks(week: 'ch');
      final sched = await _provider([lecture, _lks(week: 'zn')]);
      await sched.editLesson(lecture, _copy(lecture, room: '501ю'));

      expect(sched.allLessons.map((l) => l.audiencesFormatted), unorderedEquals(['501ю', '218л (ГЗ)']));
    });
  });

  test("The student's own lesson is replaced in place, keeping its id", () async {
    final sched = await _provider([]);
    final own = ScheduleLesson.fromJson({..._lks(title: 'Кружок').toJson(), 'id': 'custom_1', 'isCustom': true});
    await sched.addCustomLesson(own);

    await sched.editLesson(own, _copy(own, title: 'Кружок робототехники'));
    expect(sched.customLessons.single.disciplineTitle, 'Кружок робототехники');
    expect(sched.customLessons.single.id, 'custom_1');
    expect(sched.customLessons.single.isEdited, isFalse);
  });

  group('Form', () {
    Future<ScheduleLesson?> openAndSave(WidgetTester tester, ScheduleLesson existing,
        {Future<void> Function()? change}) async {
      ScheduleLesson? result;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await AddCustomLessonSheet.show(context, existing: existing),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await change?.call();
      final save = find.text('Сохранить');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('Opens an LKS pair filled in; untouched teacher and room keep their LKS ids', (tester) async {
      final original = _lks();
      final saved = await openAndSave(tester, original);

      expect(saved, isNotNull);
      expect(saved!.isCustom, isFalse);
      expect(saved.disciplineTitle, 'Физика');
      expect(saved.time, 1);
      expect(saved.startTime, '08:30');
      expect(saved.teachers.single.uuid, 'teacher-1');
      expect(saved.audiences.single.uuid, 'room-1');
    });

    testWidgets('A changed room is saved as typed', (tester) async {
      final original = _lks();
      final saved = await openAndSave(tester, original, change: () async {
        await tester.enterText(find.widgetWithText(TextField, '218л (ГЗ)'), '501ю');
      });

      expect(saved!.audiences.single.name, '501ю');
      expect(saved.teachers.single.uuid, 'teacher-1', reason: 'the teacher was not touched');
    });

    testWidgets('A pair without a room opens with an empty field, not the "—" placeholder', (tester) async {
      final bare = ScheduleLesson.fromJson({..._lks().toJson(), 'audiences': <Object>[]});
      final saved = await openAndSave(tester, bare);
      expect(find.widgetWithText(TextField, '—'), findsNothing);
      expect(saved!.audiences, isEmpty);
    });
  });

  testWidgets('Schedule: edit a pair from its menu, then bring LKS back', (tester) async {
    final api = BmstuApiService();
    final sched = await tester.runAsync(() => _provider([_lks()]));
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

    await tester.tap(find.byTooltip('Действия с парой'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изменить'));
    await tester.pumpAndSettle();
    expect(find.text('Изменить пару'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '218л (ГЗ)'), '501ю');
    final save = find.text('Сохранить');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Изменено вами'), findsOneWidget);
    expect(find.textContaining('501ю'), findsOneWidget);

    await tester.tap(find.byTooltip('Действия с парой'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Вернуть как в ЛКС'));
    await tester.pumpAndSettle();
    expect(find.text('Изменено вами'), findsNothing);
    expect(find.textContaining('218л'), findsOneWidget);
  });
}
