import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/campus.dart';
import '../models/schedule_lesson.dart';
import '../widgets/campus_map_view.dart';

/// The campus maps of the LKS site: Moscow and Kaluga, a building picked out.
class CampusMapScreen extends StatefulWidget {
  final Campus campus;
  final String? building;

  /// The audience the map was opened for, shown with its building.
  final String? room;

  const CampusMapScreen({super.key, this.campus = Campus.moscow, this.building, this.room});

  static Future<void> open(BuildContext context, {Campus campus = Campus.moscow, String? building, String? room}) {
    return Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CampusMapScreen(campus: campus, building: building, room: room),
    ));
  }

  /// The map with the building of [audience] picked out.
  static Future<void> openFor(BuildContext context, ScheduleAudience audience) {
    final b = audience.mapBuilding;
    return open(context, campus: b?.campus ?? Campus.moscow, building: b?.code, room: audience.name);
  }

  @override
  State<CampusMapScreen> createState() => _CampusMapScreenState();
}

class _CampusMapScreenState extends State<CampusMapScreen> {
  late Campus _campus = widget.campus;
  late String? _code = widget.building;
  late String? _room = widget.room;
  late Future<CampusMapSvg> _map = CampusMapSvg.load(_campus);
  final _chips = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealChip());
  }

  @override
  void dispose() {
    _chips.dispose();
    super.dispose();
  }

  void _switchCampus(Campus campus) {
    if (campus == _campus) return;
    setState(() {
      _campus = campus;
      _map = CampusMapSvg.load(campus);
      _code = null;
      _room = null;
    });
    if (_chips.hasClients) _chips.jumpTo(0);
  }

  void _pick(String? code) {
    setState(() {
      _code = code;
      _room = null; // the room belongs to the building the map was opened for
    });
  }

  /// Scrolls the chip of the picked building into view.
  void _revealChip() {
    final i = _campus.buildings.indexWhere((b) => b.code == _code);
    if (i < 0 || !_chips.hasClients) return;
    _chips.jumpTo((i * 64.0 - 80).clamp(0, _chips.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final picked = _campus.building(_code);

    return Scaffold(
      appBar: AppBar(title: Text(tr('Карта корпусов'))),
      body: Column(
        children: [
          Expanded(
            child: FutureBuilder<CampusMapSvg>(
              future: _map,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ColoredBox(
                    color: CampusMapView.paper,
                    child: Center(child: Text(tr('Не удалось открыть карту'))),
                  );
                }
                final map = snap.data;
                if (map == null) {
                  return const ColoredBox(
                    color: CampusMapView.paper,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return CampusMapView(map: map, active: _code);
              },
            ),
          ),
          Material(
            color: scheme.surfaceContainerLow,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SegmentedButton<Campus>(
                        segments: [
                          for (final c in Campus.values) ButtonSegment(value: c, label: Text(c.title)),
                        ],
                        selected: {_campus},
                        showSelectedIcon: false,
                        onSelectionChanged: (s) => _switchCampus(s.first),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      alignment: Alignment.topCenter,
                      child: picked == null
                          ? const SizedBox(width: double.infinity)
                          : _PickedBuilding(building: picked, room: _room, onClose: () => _pick(null)),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        controller: _chips,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _campus.buildings.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (context, i) {
                          final b = _campus.buildings[i];
                          return Tooltip(
                            message: b.name,
                            child: ChoiceChip(
                              label: Text(b.label),
                              selected: b.code == _code,
                              showCheckmark: false,
                              onSelected: (on) => _pick(on ? b.code : null),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickedBuilding extends StatelessWidget {
  final CampusBuilding building;
  final String? room;
  final VoidCallback onClose;

  const _PickedBuilding({required this.building, required this.room, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 0),
      child: Row(
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 44),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(12)),
            child: Text(
              building.label,
              style: TextStyle(color: scheme.onPrimary, fontWeight: FontWeight.w800, fontSize: 14),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  building.name,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: scheme.onSurface),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (room != null)
                  Text(
                    tr('Аудитория: {0}', [room!]),
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: tr('Закрыть'),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
