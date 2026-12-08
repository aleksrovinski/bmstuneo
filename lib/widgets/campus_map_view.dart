import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:xml/xml.dart';

import '../models/campus.dart';

/// A campus map (assets/maps) and the building codes on it.
///
/// The SVG keeps the classes of the LKS site: a building is a `map-element`
/// and its line in the legend a `map-legend-name`, both with `data-build`; their
/// `map-element-code` is the badge with the building's code. [render] does what the
/// site's stylesheet does for a picked building: colours its badges with the
/// accent and dims every other building.
class CampusMapSvg {
  final XmlDocument _doc;

  /// The map's own size (its viewBox).
  final Size size;

  /// Centre of each building's badge on the map, in viewBox units.
  final Map<String, Offset> badges;

  final _rendered = <String, String>{};

  CampusMapSvg._(this._doc, this.size, this.badges);

  static final _loaded = <Campus, Future<CampusMapSvg>>{};

  static Future<CampusMapSvg> load(Campus campus) {
    return _loaded.putIfAbsent(campus, () async {
      try {
        return CampusMapSvg.parse(await rootBundle.loadString(campus.asset));
      } catch (_) {
        _loaded.remove(campus)?.ignore(); // the next open tries again
        rethrow;
      }
    });
  }

  factory CampusMapSvg.parse(String svg) {
    final doc = XmlDocument.parse(svg);
    final box = doc.rootElement.getAttribute('viewBox')!.trim().split(RegExp(r'[\s,]+')).map(double.parse).toList();
    final centres = <String, List<Offset>>{};
    for (final e in doc.descendants.whereType<XmlElement>()) {
      final build = e.getAttribute('data-build');
      if (build == null || !_classes(e).contains('map-element')) continue;
      for (final code in e.descendants.whereType<XmlElement>().where((d) => _classes(d).contains('map-element-code'))) {
        final centre = _badgeCentre(code);
        if (centre != null) centres.putIfAbsent(build, () => []).add(centre);
      }
    }
    return CampusMapSvg._(
      doc,
      Size(box[2], box[3]),
      {
        for (final MapEntry(:key, :value) in centres.entries)
          key: value.reduce((a, b) => a + b) / value.length.toDouble(),
      },
    );
  }

  static Set<String> _classes(XmlElement e) => (e.getAttribute('class') ?? '').split(' ').toSet();

  static double _num(XmlElement e, String name) => double.tryParse(e.getAttribute(name) ?? '') ?? 0;

  static Offset? _badgeCentre(XmlElement code) {
    for (final d in [code, ...code.descendants.whereType<XmlElement>()]) {
      switch (d.name.local) {
        case 'rect':
          return Offset(_num(d, 'x') + _num(d, 'width') / 2, _num(d, 'y') + _num(d, 'height') / 2);
        case 'circle':
          return Offset(_num(d, 'cx'), _num(d, 'cy'));
      }
    }
    return null;
  }

  /// The map with building [active] picked out in [accent]; as is for null or a
  /// building not on this map.
  String render({String? active, required Color accent}) {
    final hex = '#${(accent.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final picked = active != null && badges.containsKey(active) ? active : null;
    return _rendered.putIfAbsent('$picked $hex', () {
      if (picked == null) return _doc.toXmlString();
      final doc = _doc.copy();
      for (final e in doc.descendants.whereType<XmlElement>()) {
        final c = _classes(e);
        final isBuilding = c.contains('map-element');
        if (!isBuilding && !c.contains('map-legend-name')) continue;
        if (e.getAttribute('data-build') == picked) {
          _pickOut(e, hex);
        } else if (isBuilding) {
          _dim(e);
        }
      }
      return doc.toXmlString();
    });
  }

  static void _pickOut(XmlElement building, String hex) {
    for (final d in [building, ...building.descendants.whereType<XmlElement>()]) {
      final c = _classes(d);
      if (c.contains('map-element-opacity')) d.removeAttribute('opacity');
      final fills = c.contains('map-element-background') ||
          (c.contains('map-element-code') && c.contains('map-element-no-build'));
      if (fills) {
        d.setAttribute('fill', hex);
        if (c.contains('map-element-background-stroke')) d.setAttribute('stroke', hex);
      }
      if (c.contains('map-text')) {
        for (final t in [d, ...d.descendants.whereType<XmlElement>()]) {
          if (t == d || t.getAttribute('fill') != null) t.setAttribute('fill', '#fff');
        }
      }
    }
  }

  static void _dim(XmlElement building) {
    for (final d in building.descendants.whereType<XmlElement>()) {
      final c = _classes(d);
      if (c.contains('map-element-opacity') || c.contains('map-element-code')) d.setAttribute('opacity', '.2');
    }
  }
}

/// A campus map to pinch, pan and zoom; flies to building [active] when it is set.
class CampusMapView extends StatefulWidget {
  final CampusMapSvg map;
  final String? active;

  const CampusMapView({super.key, required this.map, this.active});

  /// The background of the maps.
  static const paper = Color(0xFFF4F2F2);

  @override
  State<CampusMapView> createState() => _CampusMapViewState();
}

class _CampusMapViewState extends State<CampusMapView> with SingleTickerProviderStateMixin {
  static const _maxScale = 14.0;

  final _transform = TransformationController();
  late final AnimationController _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
  )..addListener(() {
      final t = _tween;
      if (t != null) _transform.value = t.evaluate(CurvedAnimation(parent: _flight, curve: Curves.easeInOutCubic));
    });
  Matrix4Tween? _tween;

  PictureInfo? _picture;
  String? _pictureKey;
  Size? _viewport;
  bool _placed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadPicture();
  }

  @override
  void didUpdateWidget(CampusMapView old) {
    super.didUpdateWidget(old);
    if (old.map != widget.map) {
      _placed = false; // another campus: start over at its overview
      _picture?.picture.dispose();
      _picture = null;
    } else if (old.active != widget.active) {
      _fly();
    }
    _loadPicture();
  }

  @override
  void dispose() {
    _flight.dispose();
    _transform.dispose();
    _picture?.picture.dispose();
    super.dispose();
  }

  Future<void> _loadPicture() async {
    // The map is light in both themes: the dark theme's primary is too pale for white text
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.brightness == Brightness.dark ? scheme.primaryContainer : scheme.primary;
    final key = '${identityHashCode(widget.map)} ${widget.active} ${accent.toARGB32()}';
    if (key == _pictureKey) return;
    _pictureKey = key;
    final svg = widget.map.render(active: widget.active, accent: accent);
    final PictureInfo info;
    try {
      info = await vg.loadPicture(SvgStringLoader(svg), null);
    } catch (e) {
      debugPrint('[CampusMapView] Map not drawn: $e');
      return;
    }
    if (!mounted || key != _pictureKey) {
      info.picture.dispose();
      return;
    }
    // The previous picture stays on screen until this one is ready: no flicker
    setState(() {
      _picture?.picture.dispose();
      _picture = info;
    });
  }

  /// How the map is laid out in the viewport before zooming: whole, centred.
  ({double scale, Offset offset}) _contain(Size viewport) {
    final size = widget.map.size;
    final scale = math.min(viewport.width / size.width, viewport.height / size.height);
    return (
      scale: scale,
      offset: Offset((viewport.width - size.width * scale) / 2, (viewport.height - size.height * scale) / 2),
    );
  }

  /// Zoomed to fill the viewport, centred on building [code] (closer) or on the map.
  Matrix4 _target(Size viewport, String? code) {
    final size = widget.map.size;
    final fit = _contain(viewport);
    final content = size * fit.scale;
    final cover = math.max(viewport.width / content.width, viewport.height / content.height);
    final badge = code == null ? null : widget.map.badges[code];
    final zoom = badge == null ? cover : math.min(_maxScale, math.max(cover * 2.2, 3.0));
    final focus = fit.offset + (badge ?? size.center(Offset.zero)) * fit.scale;

    double axis(double view, double off, double extent, double point) {
      final lo = view - (off + extent) * zoom;
      final hi = -off * zoom;
      if (lo > hi) return (lo + hi) / 2; // narrower than the viewport: centred
      return (view / 2 - point * zoom).clamp(lo, hi);
    }

    final tx = axis(viewport.width, fit.offset.dx, content.width, focus.dx);
    final ty = axis(viewport.height, fit.offset.dy, content.height, focus.dy);
    return Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(zoom, zoom, 1, 1);
  }

  void _fly() {
    final viewport = _viewport;
    if (viewport == null) return;
    // No building picked: stay where the student panned to
    if (widget.active == null || !widget.map.badges.containsKey(widget.active)) return;
    _tween = Matrix4Tween(begin: _transform.value.clone(), end: _target(viewport, widget.active));
    _flight.forward(from: 0);
  }

  void _place(Size viewport) {
    if (_placed && viewport == _viewport) return;
    _viewport = viewport;
    _placed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _flight.stop();
      _transform.value = _target(viewport, widget.active);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: CampusMapView.paper,
      child: LayoutBuilder(builder: (context, constraints) {
        final viewport = constraints.biggest;
        _place(viewport);
        final fit = _contain(viewport);
        final picture = _picture;
        return InteractiveViewer(
          transformationController: _transform,
          minScale: 1,
          maxScale: _maxScale,
          onInteractionStart: (_) => _flight.stop(),
          child: SizedBox.fromSize(
            size: viewport,
            child: picture == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: EdgeInsets.symmetric(horizontal: fit.offset.dx, vertical: fit.offset.dy),
                    child: RepaintBoundary(child: CustomPaint(painter: _PicturePainter(picture))),
                  ),
          ),
        );
      }),
    );
  }
}

class _PicturePainter extends CustomPainter {
  final PictureInfo info;

  _PicturePainter(this.info);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / info.size.width, size.height / info.size.height);
    canvas.drawPicture(info.picture);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PicturePainter old) => old.info != info;
}
