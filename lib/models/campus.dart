import '../l10n/l10n.dart';

/// A campus with a building map: the maps are those of the LKS site
/// (assets/maps, see tool/campus_maps.py).
enum Campus {
  moscow('8c1b7bb8-e690-11db-89c3-000cf1a7cbf0', 'assets/maps/msk.svg'),
  kaluga('a7b3b974-ae45-11ea-b29b-005056960017', 'assets/maps/klg.svg');

  /// The `root_uuid` LKS gives an audience of this campus.
  final String rootUuid;
  final String asset;

  const Campus(this.rootUuid, this.asset);

  String get title => switch (this) {
        Campus.moscow => tr('Москва'),
        Campus.kaluga => tr('Калуга'),
      };

  List<CampusBuilding> get buildings => switch (this) {
        Campus.moscow => CampusBuilding._moscow,
        Campus.kaluga => CampusBuilding._kaluga,
      };

  CampusBuilding? building(String? code) {
    if (code == null) return null;
    for (final b in buildings) {
      if (b.code == code) return b;
    }
    return null;
  }

  static Campus? byRootUuid(String? uuid) {
    if (uuid == null) return null;
    final lower = uuid.toLowerCase();
    for (final c in values) {
      if (c.rootUuid == lower) return c;
    }
    return null;
  }
}

/// A building on a campus map. [code] is its `data-build` in the map SVG.
class CampusBuilding {
  final Campus campus;
  final String code;

  /// What the map's badge says: «A1», «УАК1».
  final String label;
  final String _name;

  const CampusBuilding(this.campus, this.code, this.label, this._name);

  String get name => tr(_name);

  /// The building of an LKS audience, as the LKS site finds it: by the campus
  /// ([rootUuid]) and `building_id_block`; in block A1 `building_id_building`
  /// tells the Technology building (A2) and Engineering Business (A3) apart.
  static CampusBuilding? fromLks({String? rootUuid, int? block, int? building}) {
    final campus = Campus.byRootUuid(rootUuid);
    if (campus == null || block == null) return null;
    String? code;
    if (campus == Campus.moscow) {
      code = _moscowBlocks[block];
      if (code == 'a1' && building == 8) code = 'a3';
      if (code == 'a1' && building == 27) code = 'a2';
    } else {
      code = _kalugaBlocks[block];
    }
    return campus.building(code);
  }

  /// The building of a campus and code saved with an audience.
  static CampusBuilding? find(String? rootUuid, String? code) =>
      Campus.byRootUuid(rootUuid)?.building(code);

  // `building_id_block` → map code, as on lks.bmstu.ru. Buildings LKS has no
  // block for (A2, A3 and others) are on the map but never come from a schedule.
  static const _moscowBlocks = {
    2: 'a1', 16: 'b1', 24: 'b2', 15: 'b3', 23: 'b4', 26: 'b5', 25: 'b7', 27: 'b8', 17: 'b9', //
    1: 'c1', 10: 'c2', 11: 'c6', 3: 'd1', 6: 'd2', 7: 'd3-d4', 4: 'e1', 5: 'f3',
  };
  static const _kalugaBlocks = {18: 'yak1', 19: 'yak2', 20: 'yak3', 12: 'ylk4'};

  static const _moscow = [
    CampusBuilding(Campus.moscow, 'a1', 'A1', 'Главный учебный корпус'),
    CampusBuilding(Campus.moscow, 'a2', 'A2', 'Технологический корпус'),
    CampusBuilding(Campus.moscow, 'a3', 'A3', 'Корпус «Инженерный бизнес»'),
    CampusBuilding(Campus.moscow, 'b1', 'B1', 'ХимЛаб'),
    CampusBuilding(Campus.moscow, 'b2', 'B2', 'Квантум Парк'),
    CampusBuilding(Campus.moscow, 'b3', 'B3', 'Фанагорийский дворец'),
    CampusBuilding(Campus.moscow, 'b4', 'B4', 'Конгресс-холл'),
    CampusBuilding(Campus.moscow, 'b5', 'B5', 'Технологии защиты природы'),
    CampusBuilding(Campus.moscow, 'b6', 'B6', 'Цифровое материаловедение'),
    CampusBuilding(Campus.moscow, 'b7', 'B7', 'Информационные технологии'),
    CampusBuilding(Campus.moscow, 'b8', 'B8', 'Федеральный испытательный центр'),
    CampusBuilding(Campus.moscow, 'b9', 'B9', 'ПИШ'),
    CampusBuilding(Campus.moscow, 'c1', 'C1', 'Медицинский центр'),
    CampusBuilding(Campus.moscow, 'c2', 'C2', 'Биомедицинская инженерия'),
    CampusBuilding(Campus.moscow, 'c3', 'C3', 'Роботоцентр'),
    CampusBuilding(Campus.moscow, 'c4', 'C4', 'Общежитие №1'),
    CampusBuilding(Campus.moscow, 'c5', 'C5', 'Липгарт'),
    CampusBuilding(Campus.moscow, 'c6', 'C6', 'НТС'),
    CampusBuilding(Campus.moscow, 'd1', 'D1', 'Энерго'),
    CampusBuilding(Campus.moscow, 'd2', 'D2', 'СМ'),
    CampusBuilding(Campus.moscow, 'd3-d4', 'D3–D4', 'Общежития №10 и №11'),
    CampusBuilding(Campus.moscow, 'e1', 'E1', 'УЛК'),
    CampusBuilding(Campus.moscow, 'e2', 'E2', 'Общежитие №16'),
    CampusBuilding(Campus.moscow, 'e3', 'E3', 'Общежитие №17'),
    CampusBuilding(Campus.moscow, 'e4', 'E4', 'Общежитие №18'),
    CampusBuilding(Campus.moscow, 'f1', 'F1', 'Общежитие №14 «Спектр»'),
    CampusBuilding(Campus.moscow, 'f2', 'F2', 'Общежитие №15 «Парус»'),
    CampusBuilding(Campus.moscow, 'f3', 'F3', 'СК'),
    CampusBuilding(Campus.moscow, 'f4', 'F4', 'Общежитие №2'),
    CampusBuilding(Campus.moscow, 'zone-g', 'G', 'Стадион «Металлург»'),
  ];

  static const _kaluga = [
    CampusBuilding(Campus.kaluga, 'yak1', 'УАК1', 'Учебно-административный корпус №1'),
    CampusBuilding(Campus.kaluga, 'yak2', 'УАК2', 'Учебно-административный корпус №2'),
    CampusBuilding(Campus.kaluga, 'yak3', 'УАК3', 'Учебно-административный корпус №3'),
    CampusBuilding(Campus.kaluga, 'ylk4', 'УЛК4', 'Учебно-лабораторный корпус №4'),
    CampusBuilding(Campus.kaluga, 'moaz', 'МОАЗ', 'Многофункциональное общественно-административное здание'),
    CampusBuilding(Campus.kaluga, 'leisure-center', 'ДЦ', 'Досуговый центр'),
    CampusBuilding(Campus.kaluga, 'central-square', 'ЦП', 'Центральная площадь'),
    CampusBuilding(Campus.kaluga, 'sport', 'С', 'Спортивный комплекс'),
    CampusBuilding(Campus.kaluga, 'sport-zone', 'СО', 'Спортивные объекты'),
    CampusBuilding(Campus.kaluga, 'o6', 'О6', 'Общежитие №6'),
    CampusBuilding(Campus.kaluga, 'o7', 'О7', 'Общежитие №7'),
    CampusBuilding(Campus.kaluga, 'o8', 'О8', 'Общежитие №8'),
    CampusBuilding(Campus.kaluga, 'o9', 'О9', 'Общежитие №9'),
  ];
}
