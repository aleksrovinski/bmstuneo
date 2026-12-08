import '../models/discipline_progress.dart';
import '../l10n/l10n.dart';

/// One notification about the student's progress.
class ProgressAlert {
  /// Stable id: the same event never produces the same alert twice.
  final String key;
  final String title;
  final String body;
  /// The discipline it is about; tapping the notification opens it in "Прогресс"
  final String discipline;

  const ProgressAlert({required this.key, required this.title, required this.body, this.discipline = ''});

  @override
  String toString() => '$title — $body';
}

/// Decides what to notify about when fresh LKS progress replaces the cached one.
///
/// [previous] is null on the very first sync: then only deadlines are reported,
/// so turning notifications on doesn't flood the student with every past grade.
/// [current] must already have the student's manual marks applied, so work they
/// marked as done is never nagged about. [alreadyNotified] holds keys of alerts
/// sent before.
List<ProgressAlert> computeProgressAlerts({
  required List<DisciplineProgress>? previous,
  required List<DisciplineProgress> current,
  required int currentWeek,
  required Set<String> alreadyNotified,
}) {
  final alerts = <ProgressAlert>[];
  void add(ProgressAlert alert) {
    if (!alreadyNotified.contains(alert.key) && alerts.every((a) => a.key != alert.key)) {
      alerts.add(alert);
    }
  }

  final before = <String, ControlEvent>{
    for (final d in previous ?? const <DisciplineProgress>[])
      for (final e in [...d.controls, ...d.laboratory]) e.markKey: e,
  };

  for (final d in current) {
    for (final e in [...d.controls, ...d.laboratory]) {
      final old = before[e.markKey];

      // 1. A module got its score
      final score = e.moduleScore;
      if (previous != null && score != null && old?.moduleScore != score) {
        add(ProgressAlert(
          discipline: d.title,
          key: 'module|${e.markKey}|$score',
          title: tr('Баллы за {0}', [e.title.toLowerCase()]),
          body: '${d.title}: ${_moduleVerdict(e, score)}',
        ));
      }

      // 2. Homework issued or a control scheduled since the last sync
      final newlyIssued = e.isIssued && e.manualMark == null && old != null && !old.isIssued && !old.isSubmitted;
      if (previous != null && newlyIssued && e.type != 'М') {
        add(ProgressAlert(
          discipline: d.title,
          key: 'issued|${e.markKey}',
          title: e.type == 'РК' || e.type == 'КР' ? tr('Назначен {0}', [e.title]) : tr('Выдано {0}', [e.title]),
          body: tr('{0} • срок — {1} неделя', [d.title, e.week]),
        ));
      }

      // 3. Due this week and still not done (manual "Сдано" counts as done)
      if (e.isIssued && !e.isSubmitted && e.week == currentWeek && e.type != 'М') {
        add(ProgressAlert(
          discipline: d.title,
          key: 'due|${e.markKey}|$currentWeek',
          title: tr('Срок на этой неделе: {0}', [e.title]),
          body: tr('{0} • {1} неделя', [d.title, e.week]),
        ));
      }
    }
  }
  return alerts;
}

String _moduleVerdict(ControlEvent module, int score) {
  final max = module.threshold('point_all');
  final scored = max != null ? tr('{0} из {1}', [score, max]) : tr('{0} б.', [score]);
  if (module.isBelowThreshold) return tr('{0} — недобор, порог {1}', [scored, module.threshold('point_3')]);
  final p5 = module.threshold('point_5');
  final p4 = module.threshold('point_4');
  if (p5 != null && score >= p5) return tr('{0} — на «5»', [scored]);
  if (p4 != null && score >= p4) return tr('{0} — на «4»', [scored]);
  return tr('{0} — зачтено', [scored]);
}
