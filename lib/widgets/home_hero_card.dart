import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/schedule_provider.dart';
import 'qr_pass_dialog.dart';
import 'live_activity_settings_sheet.dart';
import '../constants/moscow_time.dart';
import '../constants/new_year_season.dart';
import '../providers/theme_provider.dart';
import 'festive_decorations.dart';
import '../l10n/l10n.dart';

class HomeHeroCard extends StatefulWidget {
  final VoidCallback onOpenSchedule;

  const HomeHeroCard({
    super.key,
    required this.onOpenSchedule,
  });

  @override
  State<HomeHeroCard> createState() => _HomeHeroCardState();
}

class _HomeHeroCardState extends State<HomeHeroCard> with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTicker();
  }

  // Isolated 1-second ticker for the real-time countdown
  void _startTicker() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  // Nobody sees the countdown while the app is in the background: don't wake up for it
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startTicker();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  String _getBaumanGreeting(String studentName, {required bool festive}) =>
      HomeGreetings.forTime(DateTime.now(), studentName, festive: festive);

  static List<String> get _weekdaysShort => [tr('Пн'), tr('Вт'), tr('Ср'), tr('Чт'), tr('Пт'), tr('Сб'), tr('Вс')];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final auth = context.watch<AuthProvider>();
    final sched = context.watch<ScheduleProvider>();
    // Like BmstuApp, tolerate trees without a ThemeProvider (widget tests)
    var festive = false;
    try {
      festive = context.select<ThemeProvider, bool>((t) => t.showFestive);
    } on ProviderNotFoundException catch (_) {}

    final user = auth.userProfile;
    final status = sched.getLivePairStatus();
    final todayLessons = sched.lessonsForToday;

    final hasQrPass = auth.isFullAuth && user?.qrUrl != null && user!.qrUrl!.isNotEmpty;
    final isInProgress = status.type == LivePairType.inProgress;
    final lesson = isInProgress ? status.currentLesson : status.nextLesson;

    IconData statusIcon;
    switch (status.type) {
      case LivePairType.inProgress:
        statusIcon = Icons.play_circle_fill_rounded;
        break;
      case LivePairType.upcoming:
        statusIcon = Icons.alarm_rounded;
        break;
      case LivePairType.noPairsToday:
      case LivePairType.sunday:
        statusIcon = Icons.beach_access_rounded;
        break;
      default:
        statusIcon = Icons.check_circle_outline_rounded;
        break;
    }

    // A countdown over days is noise; the day and time below say it better
    var headline = status.headline;
    String? when;
    if (lesson != null) {
      if (isInProgress) {
        when = tr('до {0}', [lesson.endTime], 'time');
      } else if (lesson.day != MoscowTime.now().weekday) {
        when = '${_weekdaysShort[(lesson.day - 1).clamp(0, 6)]}, ${lesson.startTime}';
        headline = tr('Следующая пара');
      } else {
        when = tr('в {0}', [lesson.startTime]);
      }
    }

    final onCard = Colors.white;
    final dim = Colors.white.withValues(alpha: 0.85);
    final greeting = _getBaumanGreeting(user?.firstName ?? '', festive: festive).split('\n');
    final countdown = festive ? NewYearSeason.countdownLabel(MoscowTime.now()) : null;

    final content = Padding(
      padding: EdgeInsets.fromLTRB(14, festive ? 18 : 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Greeting + pass
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting.first,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: onCard),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (greeting.length > 1)
                      Text(
                        greeting[1],
                        style: TextStyle(fontSize: 12, color: dim),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (countdown != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '🎁 $countdown',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: onCard),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              if (hasQrPass) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: () => QrPassDialog.show(
                    context,
                    qrUrl: user.qrUrl!,
                    studentName: user.fullName,
                    groupTitle: user.groupTitle,
                  ),
                  tooltip: tr('Пропуск'),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    foregroundColor: onCard,
                  ),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 22),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),

          // Current or next pair: what, where, until when (tap → Live Update settings)
          Material(
            color: Colors.white.withValues(alpha: isDark ? 0.08 : 0.16),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () => LiveActivitySettingsSheet.show(context),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  children: [
                    Icon(statusIcon, color: onCard, size: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            headline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: dim,
                              // Fixed-width digits: the countdown ticks every second without jitter
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            lesson?.disciplineTitle ?? status.subline,
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: onCard, height: 1.2),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (lesson != null) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(Icons.location_on_rounded, size: 14, color: onCard),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    lesson.displayAudiences,
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: onCard),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Icon(Icons.schedule_rounded, size: 14, color: dim),
                                const SizedBox(width: 3),
                                Text(when!, style: TextStyle(fontSize: 12.5, color: dim)),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Footer: today at a glance + link to the schedule
          InkWell(
            onTap: widget.onOpenSchedule,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      todayLessons.isEmpty ? tr('Сегодня пар нет') : tr('Сегодня пар: {0}', [todayLessons.length]),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: dim),
                    ),
                  ),
                  Text(tr('Расписание'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: onCard)),
                  Icon(Icons.chevron_right_rounded, size: 16, color: onCard),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? theme.colorScheme.surfaceContainerHigh : theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(24),
      ),
      child: !festive
          ? content
          : Stack(
              children: [
                content,
                const Positioned(top: 0, left: 12, right: 12, child: Garland()),
              ],
            ),
    );
  }
}

/// Greeting on the home hero card: a pool of phrases per part of the day.
///
/// The phrase is picked from the date, not at random: the card rebuilds every
/// second for the countdown, so it must stay the same within a part of the day
/// and change from one day to the next.
class HomeGreetings {
  static List<(String, String, String)> get _morning => [
    (tr('Доброе утро'), '☕', tr('Кофе выпит, гранит науки ждёт!')),
    (tr('Доброе утро'), '🌅', tr('Первая пара сама себя не посетит.')),
    (tr('С добрым утром'), '🎒', tr('Пропуск, конспект, зарядка — проверь всё.')),
    (tr('Доброе утро'), '⚙️', tr('Сегодня отличный день, чтобы сдать лабу.')),
    (tr('Подъём'), '⏰', tr('До ГУКа ещё надо доехать — не тяни.')),
  ];
  static List<(String, String, String)> get _day => [
    (tr('Привет'), '🚀', tr('Держи хвост пистолетом, а лабы — сданными!')),
    (tr('Привет'), '🧮', tr('Половина дня позади, половина формул впереди.')),
    (tr('Здравствуй'), '🍜', tr('Не забудь пообедать между парами.')),
    (tr('Привет'), '📐', tr('Чертёж сам себя не начертит.')),
    (tr('Хорошего дня'), '💡', tr('Задай вопрос на семинаре — это засчитывается.')),
  ];
  static List<(String, String, String)> get _evening => [
    (tr('Добрый вечер'), '📚', tr('Время закрывать хвосты и готовиться к РК!')),
    (tr('Добрый вечер'), '📝', tr('Самое время разобрать сегодняшний конспект.')),
    (tr('Добрый вечер'), '🧪', tr('Отчёт по лабе лучше написать сегодня, чем в ночь перед сдачей.')),
    (tr('Вечер добрый'), '🎧', tr('Пары закончились — можно и выдохнуть.')),
    (tr('Добрый вечер'), '🗓', tr('Загляни в расписание на завтра, чтобы утром не бежать.')),
  ];
  static List<(String, String, String)> get _night => [
    (tr('Ночь в Бауманке'), '🌙', tr('Слава роботам и крепким нервам!')),
    (tr('Доброй ночи'), '😴', tr('Сон тоже входит в подготовку к экзамену.')),
    (tr('Доброй ночи'), '🦉', tr('Курсовая подождёт до утра. Наверное.')),
    (tr('Глубокая ночь'), '✨', tr('Закрывай ноутбук — завтра первая пара.')),
  ];
  static List<(String, String, String)> get _weekend => [
    (tr('Хороших выходных'), '🛋', tr('Отдыхай, а дедлайны подождут до понедельника.')),
    (tr('Хороших выходных'), '🌿', tr('Самое время доделать то, что копилось всю неделю.')),
    (tr('Привет'), '🎮', tr('Заслуженный отдых — тоже часть учёбы.')),
    (tr('Привет'), '☀️', tr('В выходные пар нет, а ДЗ — есть. Но можно и погулять.')),
  ];

  // New Year season (see NewYearSeason): December, the holidays, then the winter session
  static List<(String, String, String)> get _december => [
    (tr('Привет'), '🎄', tr('Закрой хвосты до курантов — и в январь налегке.')),
    (tr('Привет'), '❄️', tr('Зачётная неделя: снег идёт, зачёты сдаются.')),
    (tr('Привет'), '🎅', tr('Дед Мороз тоже смотрит, кто сдал лабы вовремя.')),
    (tr('Привет'), '🍊', tr('Мандарины на столе, РК в расписании — держимся!')),
    (tr('Привет'), '⛄', tr('Лепим снеговика после пар, а не вместо них.')),
  ];
  static List<(String, String, String)> get _newYearsEve => [
    (tr('С наступающим'), '🥂', tr('Пусть в новом году все зачёты будут автоматом!')),
    (tr('С наступающим'), '🎆', tr('Загадай желание: сессию без пересдач.')),
  ];
  static List<(String, String, String)> get _holidays => [
    (tr('С Новым годом'), '🎉', tr('Отдыхай — сессия подождёт пару дней.')),
    (tr('С Новым годом'), '🎄', tr('Оливье доеден? Пора открыть билеты.')),
    (tr('С праздниками'), '✨', tr('Новый год — новые зачётки. Ну, почти.')),
  ];
  static List<(String, String, String)> get _winterSession => [
    (tr('Привет'), '❄️', tr('Сессия — это как зима: главное, одеться по погоде.')),
    (tr('Удачи на сессии'), '🍀', tr('Пятёрки — в зачётку, ёлку — до Старого Нового года.')),
    (tr('Привет'), '☃️', tr('Ещё немного — и каникулы. Настоящие.')),
  ];

  static List<(String, String, String)> _festivePool(DateTime now) {
    if (now.month == DateTime.december) return now.day == 31 ? _newYearsEve : _december;
    return now.day <= 8 ? _holidays : _winterSession;
  }

  static String forTime(DateTime now, String studentName, {bool festive = false}) {
    final name = studentName.isNotEmpty ? ', $studentName' : '';
    final hour = now.hour;
    final isNight = hour >= 23 || hour < 6;
    final isWeekend = now.weekday == DateTime.saturday || now.weekday == DateTime.sunday;
    final isNewYearNight = now.month == DateTime.january && now.day == 1 && hour < 6;

    final List<(String, String, String)> pool;
    if (festive && NewYearSeason.isActive(now) && (isNewYearNight || !isNight)) {
      pool = _festivePool(now);
    } else if (isNight) {
      pool = _night;
    } else if (isWeekend) {
      pool = _weekend;
    } else if (hour < 12) {
      pool = _morning;
    } else if (hour < 18) {
      pool = _day;
    } else {
      pool = _evening;
    }

    final dayIndex = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final (hello, emoji, line) = pool[dayIndex % pool.length];
    return '$hello$name! $emoji\n$line';
  }
}
