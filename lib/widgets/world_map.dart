import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

/// 墨卡托投影：把经纬度映射到单位平面坐标
///
/// 采用标准 Web 墨卡托（与网络地图一致）：
///   x = (lon + 180) / 360                       → 0..1
///   y = (1 - ln(tan(lat) + sec(lat)) / π) / 2   → 0..1（北为 0）
class MercatorProjection {
  /// 纬度上限（Web 墨卡托截断在 ±85.0511°）
  static const double maxLat = 85.05112878;

  /// 默认可视纬度范围。
  ///
  /// 墨卡托会把极地极度拉伸：南极洲 -84~-63 占整图高度的 24%，
  /// 而热带 46° 跨度仅占 13%，视觉上「南极洲特别大」。
  /// 这是投影本身的特性（不是 bug），但多数地图会裁掉极地以求美观。
  /// 默认裁到 ±72°，既保留格陵兰/北欧/阿拉斯加，又不让南极洲占掉 1/4 屏。
  static const double viewMinLat = -72.0;
  static const double viewMaxLat = 78.0;

  /// 经度 → 归一化 x（0..1）
  static double lonToX(double lon) => (lon + 180.0) / 360.0;

  /// 纬度 → 归一化 y（0..1，北半球在上）
  static double latToY(double lat) {
    final clamped = lat.clamp(-maxLat, maxLat);
    final rad = clamped * math.pi / 180.0;
    final y = math.log(math.tan(math.pi / 4 + rad / 2));
    return (1.0 - y / math.pi) / 2.0;
  }

  /// 归一化坐标 → 像素
  ///
  /// 关键：x 与 y 必须使用同一个缩放基准，否则经纬比例会被拉伸，
  /// 那就不是墨卡托投影了。这里统一以「世界正方形的边长」为基准：
  ///   世界地图在 Web 墨卡托下是 1×1 的正方形（经度 360°、纬度 ±85.05°），
  ///   zoom=1 且世界宽度等于视口宽度时，正方形铺满宽度、高度按比例。
  /// [worldWidth] 为世界正方形在屏幕上的边长。
  static Offset project(
    double lon,
    double lat, {
    required Size size,
    required Offset center, // 归一化中心（0..1）
    required double worldWidth,
  }) {
    final nx = lonToX(lon);
    final ny = latToY(lat);
    return Offset(
      (nx - center.dx) * worldWidth + size.width / 2,
      (ny - center.dy) * worldWidth + size.height / 2,
    );
  }

  /// 反向：像素 → 经纬度
  static Offset unproject(
    Offset px, {
    required Size size,
    required Offset center,
    required double worldWidth,
  }) {
    final nx = (px.dx - size.width / 2) / worldWidth + center.dx;
    final ny = (px.dy - size.height / 2) / worldWidth + center.dy;
    final lon = nx * 360.0 - 180.0;
    final rad = math.atan(_sinh(math.pi * (1 - 2 * ny)));
    final lat = rad * 180.0 / math.pi;
    return Offset(lon, lat);
  }

  static double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
}

/// 地图绘制：世界轮廓 + 命中国家的整块高亮
///
/// 高亮规则（与需求一致）：
/// 测出某地区 N 个 IP → 该地区所属国家的整块轮廓按 N 加深颜色，
/// 角标（数字）由 [WorldMapView] 用 widget 叠加在地区坐标上，便于点击与动画。
class WorldMapPainter extends CustomPainter {
  final List<MapCountry> countries;
  final Offset center;
  final double worldWidth;
  final Map<String, int> labelCounts; // 国家名 → 命中 IP 数
  final int maxHit;
  final List<MapCountry> highlighted; // 命中的国家轮廓（用于整块着色）
  final List<RegionHit> hits; // 用于小国兜底色块定位

  WorldMapPainter({
    required this.countries,
    required this.center,
    required this.worldWidth,
    this.labelCounts = const {},
    this.maxHit = 1,
    this.highlighted = const [],
    this.hits = const [],
  });

  /// 世界正方形边长（像素）
  ///
  /// 墨卡托下世界图是 1×1 正方形。要「完整看到全球」，边长必须
  /// **不超过容器较短的一边**——取较长边会让正方形超出容器、两侧被裁掉
  /// （竖屏手机上尤其明显：高度远大于宽度，取高度就会看不到左右半球）。
  /// 世界正方形边长（像素）
  ///
  /// 采用「可视范围内铺满容器」策略：把 [MercatorProjection.viewMinLat, MercatorProjection.viewMaxLat] 这段
  /// 纬度映射到容器高度，同时把经度 360° 映射到容器宽度，
  /// 取两者所需缩放中较小值，保证可视区完整落在容器内、且尽量填满。
  static double worldWidthFor(Size size, {double zoom = 1.0}) {
    if (size.width <= 0 || size.height <= 0) return 1.0;
    // 可视纬度在归一化坐标中的高度
    final viewH = MercatorProjection.latToY(MercatorProjection.viewMinLat) -
        MercatorProjection.latToY(MercatorProjection.viewMaxLat);
    // 需要的世界边长：按高度铺满 → ww_h = h / viewH；按宽度铺满 → ww_w = w
    final wwH = size.height / (viewH <= 0 ? 1.0 : viewH);
    final wwW = size.width;
    // 取较小者 = 完整可见（不会裁掉可视范围）
    final base = wwH < wwW ? wwH : wwW;
    return base * zoom;
  }

  /// 可视范围的中心（归一化 y），用于初始 center
  static double get viewCenterY =>
      (MercatorProjection.latToY(MercatorProjection.viewMaxLat) +
          MercatorProjection.latToY(MercatorProjection.viewMinLat)) /
      2.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = CfstColors.mapBg);

    final landFill = Paint()
      ..color = CfstColors.landFill
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final landStroke = Paint()
      ..color = CfstColors.landStroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // 先画全部陆地（普通色）
    for (final c in countries) {
      final hit = labelCounts[c.name] ?? 0;
      if (hit > 0) continue; // 命中的国家稍后单独画，避免重复叠加
      _drawCountry(canvas, size, c, landFill, landStroke);
    }

    // 再画命中国家的整块高亮
    final drawnNames = <String>{};
    for (final c in highlighted) {
      drawnNames.add(c.name);
      final count = labelCounts[c.name] ?? 0;
      if (count <= 0) continue;
      final intensity = maxHit <= 1 ? 1.0 : (count / maxHit).clamp(0.18, 1.0);
      // 数量越多填充越深、描边越粗
      final fillColor = Color.lerp(
        CfstColors.regionLight.withValues(alpha: 0.55),
        CfstColors.regionDeep.withValues(alpha: 0.85),
        intensity,
      )!;
      final fill = Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      final stroke = Paint()
        ..color = CfstColors.regionDeep
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 + 0.8 * intensity
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;
      _drawCountry(canvas, size, c, fill, stroke);
    }

    // 兜底：world.json 是简化数据，新加坡、巴林等小国没有轮廓，
    // 这些地区用圆形热区表示（半径随强度增长），保证「测到就能看见」。
    // 先建「国家名 → 该国内第一处命中地区」的索引，避免逐国线性查找
    final countryAnchor = <String, RegionHit>{};
    for (final h in hits) {
      for (final n in h.countries) {
        countryAnchor.putIfAbsent(n, () => h);
      }
    }
    for (final e in labelCounts.entries) {
      if (drawnNames.contains(e.key)) continue;
      final hit = countryAnchor[e.key];
      if (hit == null) continue;
      final p = MercatorProjection.project(
        hit.lon,
        hit.lat,
        size: size,
        center: center,
        worldWidth: worldWidth,
      );
      if (p.dx < -40 || p.dx > size.width + 40 || p.dy < -40 || p.dy > size.height + 40) {
        continue;
      }
      final intensity = maxHit <= 1 ? 1.0 : (e.value / maxHit).clamp(0.18, 1.0);
      final r = 6.0 + 10.0 * intensity;
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..color = Color.lerp(
            CfstColors.regionLight.withValues(alpha: 0.5),
            CfstColors.regionDeep.withValues(alpha: 0.8),
            intensity,
          )!,
      );
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..color = CfstColors.regionDeep
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    canvas.restore();
  }

  void _drawCountry(
    Canvas canvas,
    Size size,
    MapCountry c,
    Paint fill,
    Paint stroke,
  ) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    for (final flat in c.normRings) {
      if (flat.length < 6) continue;
      final path = Path();
      var started = false;
      double? prevX;
      for (var i = 0; i + 1 < flat.length; i += 2) {
        // 归一化坐标 → 屏幕坐标（纯线性，无三角函数）
        final px = (flat[i] - center.dx) * worldWidth + cx;
        final py = (flat[i + 1] - center.dy) * worldWidth + cy;
        // 跨 180° 经线时断开，避免横穿整幅地图的连线
        if (prevX != null && (px - prevX).abs() > worldWidth * 0.5) {
          started = false;
        }
        if (!started) {
          path.moveTo(px, py);
          started = true;
        } else {
          path.lineTo(px, py);
        }
        prevX = px;
      }
      path.close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant WorldMapPainter old) {
    if (old.center != center ||
        old.worldWidth != worldWidth ||
        old.maxHit != maxHit) {
      return true;
    }
    if (old.countries != countries) return true;
    if (old.highlighted.length != highlighted.length) return true;
    if (old.labelCounts.length != labelCounts.length) return true;
    for (final e in labelCounts.entries) {
      if (old.labelCounts[e.key] != e.value) return true;
    }
    return false;
  }
}

/// 国家轮廓
///
/// 为避免每帧对 2 万个点重复计算 log/tan（墨卡托投影的主要开销），
/// 构造时就把经纬度预转成归一化坐标（0..1），绘制时只需线性变换。
class MapCountry {
  final String name;

  /// 每个环是 [lon, lat] 列表（原始数据，保留以备查询）
  final List<List<List<double>>> rings;

  /// 与 rings 一一对应的归一化坐标 [x, y, x, y, ...]（扁平存储）
  final List<List<double>> normRings;

  MapCountry(this.name, this.rings)
      : normRings = rings.map(_toNorm).toList(growable: false);

  static List<double> _toNorm(List<List<double>> ring) {
    final out = <double>[];
    for (final pt in ring) {
      out.add(MercatorProjection.lonToX(pt[0]));
      out.add(MercatorProjection.latToY(pt[1]));
    }
    return out;
  }
}

/// 某个地区（机场/城市）命中统计
class RegionHit {
  final String code; // 三字码，如 HKG
  final String label; // 中文名，如 香港
  final double lon;
  final double lat;
  final int count;

  /// 该地区所属的world.json 国家名列表（用于整块高亮）
  /// 多数为单个国家；少数地区（如跨境节点）可能列出多个候选。
  final List<String> countries;

  const RegionHit({
    required this.code,
    required this.label,
    required this.lon,
    required this.lat,
    required this.count,
    this.countries = const [],
  });
}

/// 地图数据加载器
class WorldMapData {
  static List<MapCountry>? _cache;

  static Future<List<MapCountry>> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/data/world.json');
    final list = jsonDecode(raw) as List<dynamic>;
    final out = <MapCountry>[];
    for (final f in list) {
      final m = f as Map<String, dynamic>;
      final name = (m['n'] ?? '') as String;
      final type = m['t'] as String;
      final rings = <List<List<double>>>[];

      void addRing(List<dynamic> flat) {
        final pts = <List<double>>[];
        for (var i = 0; i + 1 < flat.length; i += 2) {
          pts.add([(flat[i] as num).toDouble(), (flat[i + 1] as num).toDouble()]);
        }
        if (pts.length >= 3) rings.add(pts);
      }

      if (type == 'P') {
        for (final ring in (m['r'] as List<dynamic>)) {
          addRing(ring as List<dynamic>);
        }
      } else {
        for (final poly in (m['r'] as List<dynamic>)) {
          for (final ring in (poly as List<dynamic>)) {
            addRing(ring as List<dynamic>);
          }
        }
      }
      out.add(MapCountry(name, rings));
    }
    _cache = out;
    return out;
  }
}

/// 地图视图：支持中心/缩放动画、本机定位、测速地区热度打点
class WorldMapView extends StatefulWidget {
  /// 本机位置（用于「定位到所在区域」）
  final double? selfLon;
  final double? selfLat;

  /// 测速命中的地区
  final List<RegionHit> hits;

  /// 是否处于「全球总览」状态（测速开始时设为 true）
  final bool globalView;

  const WorldMapView({
    super.key,
    this.selfLon,
    this.selfLat,
    this.hits = const [],
    this.globalView = false,
  });

  @override
  State<WorldMapView> createState() => _WorldMapViewState();
}

class _WorldMapViewState extends State<WorldMapView>
    with SingleTickerProviderStateMixin {
  List<MapCountry>? _countries;

  /// 视口中心（归一化 0..1）
  Offset _center = Offset(0.5, WorldMapPainter.viewCenterY);

  /// 缩放倍数（1 = 全球铺满）
  double _zoom = 1.0;

  /// 是否已锁定视野（测速开始后不再被本机定位拉走）
  bool _focusLocked = false;

  /// 最近一次 LayoutBuilder 给出的容器尺寸（用于中心钳制）
  Size? _lastSize;

  /// 手势状态
  double _gestureZoomStart = 1.0;

  /// 用户是否手动操作过（之后自动定位不再抢视野）
  bool _userInteracted = false;

  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  Offset _fromCenter = const Offset(0.5, 0.5);
  Offset _toCenter = const Offset(0.5, 0.5);
  double _fromZoom = 1.0;
  double _toZoom = 1.0;

  @override
  void initState() {
    super.initState();
    WorldMapData.load().then((c) {
      if (mounted) setState(() => _countries = c);
    });
    // 若创建时已带本机坐标，首帧后就定位过去
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.globalView) return;
      if (widget.selfLon != null && widget.selfLat != null) {
        _focusOnSelf(widget.selfLon!, widget.selfLat!);
      }
    });
    _anim.addListener(() {
      final t = Curves.easeInOutCubic.transform(_anim.value);
      setState(() {
        _center = Offset.lerp(_fromCenter, _toCenter, t)!;
        _zoom = _fromZoom + (_toZoom - _fromZoom) * t;
      });
    });
  }

  @override
  void didUpdateWidget(covariant WorldMapView old) {
    super.didUpdateWidget(old);

    // 测速开始：缩放到全球范围，便于观察各地分布
    if (widget.globalView && !old.globalView) {
      _focusLocked = true;
      // 用户手动缩放过就不再强制拉回全球
      if (!_userInteracted) {
        _animateTo(Offset(0.5, WorldMapPainter.viewCenterY), 1.0);
      }
      return;
    }

    // 测速前：定位到本机所在区域
    final selfChanged =
        widget.selfLon != old.selfLon || widget.selfLat != old.selfLat;
    if (selfChanged && widget.selfLon != null && widget.selfLat != null) {
      _focusOnSelf(widget.selfLon!, widget.selfLat!);
    }
  }

  /// 把视口聚焦到本机所在区域（放大到区域级）
  void _focusOnSelf(double lon, double lat) {
    if (_focusLocked || _userInteracted) return;
    final cx = MercatorProjection.lonToX(lon);
    final cy = MercatorProjection.latToY(lat);
    _animateTo(Offset(cx, cy), 3.6);
  }

  void _animateTo(Offset center, double zoom) {
    if (!mounted) return;
    _fromCenter = _center;
    _fromZoom = _zoom;
    _toCenter = _clampCenter(center, zoom);
    _toZoom = zoom;
    _anim.forward(from: 0);
  }

  /// 当前世界正方形边长（像素）
  double _worldWidth(Size size) =>
      WorldMapPainter.worldWidthFor(size, zoom: _zoom);

  /// 按缩放钳制中心，保证视野内仍有地图内容
  ///
  /// 可见归一化宽度 = 视口宽 / 世界边长。世界边长恒 ≥ 视口宽时不会露出空白，
  /// 但放大后仍需钳制中心，避免拖到地图外。
  Offset _clampCenter(Offset c, double zoom) {
    final size = _lastSize;
    if (size == null) return Offset(c.dx.clamp(0.0, 1.0), c.dy.clamp(0.0, 1.0));
    final ww = WorldMapPainter.worldWidthFor(size, zoom: zoom);
    final halfX = (size.width / ww) / 2.0;
    final halfY = (size.height / ww) / 2.0;
    // 世界比视口小则居中，否则钳制
    final minX = halfX >= 0.5 ? 0.5 : halfX;
    final maxX = halfX >= 0.5 ? 0.5 : 1.0 - halfX;
    final minY = halfY >= 0.5 ? 0.5 : halfY;
    final maxY = halfY >= 0.5 ? 0.5 : 1.0 - halfY;
    return Offset(
      c.dx.clamp(minX, maxX),
      c.dy.clamp(minY, maxY),
    );
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  /// 命中国家名 → 命中 IP 总数（用于整块高亮）
  Map<String, int> get _countryCounts {
    final m = <String, int>{};
    for (final h in widget.hits) {
      for (final name in h.countries) {
        m[name] = (m[name] ?? 0) + h.count;
      }
    }
    return m;
  }

  /// 命中的国家轮廓对象（避免每帧线性查找）
  List<MapCountry> get _highlightedCountries {
    final names = _countryCounts.keys.toSet();
    if (names.isEmpty) return const [];
    return (_countries ?? const <MapCountry>[])
        .where((c) => names.contains(c.name))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final maxHit = widget.hits.fold<int>(1, (m, h) => h.count > m ? h.count : m);

    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        _lastSize = size;
        return GestureDetector(
          // 支持拖动与双指缩放；用户手动操作后不再被自动定位打断
          onScaleStart: (d) {
            _gestureZoomStart = _zoom;
            _userInteracted = true;
          },
          onScaleUpdate: (d) {
            if (!mounted) return;
            final newZoom = (_gestureZoomStart * d.scale).clamp(1.0, 12.0);
            // 以手指位置为锚点平移中心
            final wwNow = WorldMapPainter.worldWidthFor(size, zoom: _zoom);
            final dx = d.focalPointDelta.dx / wwNow;
            final dy = d.focalPointDelta.dy / wwNow;
            setState(() {
              _zoom = newZoom;
              _center = _clampCenter(
                Offset(_center.dx - dx, _center.dy - dy),
                newZoom,
              );
              // 同步动画端点，避免下次自动动画从旧值开始跳变
              _fromCenter = _center;
              _fromZoom = _zoom;
            });
          },
          child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: WorldMapPainter(
                  countries: _countries ?? const [],
                  center: _center,
                  worldWidth: _worldWidth(size),
                  labelCounts: _countryCounts,
                  maxHit: maxHit,
                  highlighted: _highlightedCountries,
                  hits: widget.hits,
                ),
              ),
            ),
            // 本机定位标记
            if (widget.selfLon != null && widget.selfLat != null)
              _buildSelfPin(size),
            // 地区数量标签
            ..._buildHitLabels(size),
            // 底部渐隐
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: size.height * 0.18,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        CfstColors.mapBg.withValues(alpha: 0),
                        CfstColors.mapBg.withValues(alpha: 0.9),
                        CfstColors.mapBg,
                      ],
                      stops: const [0, 0.8, 1],
                    ),
                  ),
                ),
              ),
            ),
          ],
          ),
        );
      },
    );
  }

  /// 本机位置：蓝色脉冲点
  Widget _buildSelfPin(Size size) {
    final p = MercatorProjection.project(
      widget.selfLon!,
      widget.selfLat!,
      size: size,
      center: _center,
      worldWidth: _worldWidth(size),
    );
    if (p.dx < -40 || p.dx > size.width + 40 || p.dy < -40 || p.dy > size.height + 40) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: p.dx,
      top: p.dy,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: _PulsingDot(color: CfstColors.selfPin),
      ),
    );
  }

  /// 每个命中地区上方显示 IP 个数标签
  ///
  /// 相邻机场（如 NRT/HND、SHA/PVG）投影后几乎重合，标签会叠在一起；
  /// 这里按已放置标签做简单碰撞避让：与已有标签太近时向下错开一行。
  List<Widget> _buildHitLabels(Size size) {
    final out = <Widget>[];
    final placed = <Offset>[];
    for (final h in widget.hits) {
      final p = MercatorProjection.project(
        h.lon,
        h.lat,
        size: size,
        center: _center,
        worldWidth: _worldWidth(size),
      );
      if (p.dx < 0 || p.dx > size.width || p.dy < 0 || p.dy > size.height) {
        continue;
      }
      var top = p.dy - 26.0;
      // 与已放置标签距离过近时逐行下移，最多错开 4 行
      for (var k = 0; k < 4; k++) {
        final candidate = Offset(p.dx, top);
        final clash = placed.any((q) => (q - candidate).distance < 22);
        if (!clash) break;
        top += 22;
      }
      placed.add(Offset(p.dx, top));
      out.add(
        Positioned(
          left: p.dx,
          top: top,
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: _CountBadge(count: h.count, code: h.code),
          ),
        ),
      );
    }
    return out;
  }
}

/// 地区上方的数量标签：只显示数字
class _CountBadge extends StatelessWidget {
  final int count;
  final String code;
  const _CountBadge({required this.count, required this.code});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: CfstColors.badgeBg,
            borderRadius: BorderRadius.circular(9),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              fontSize: 10.5,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: CfstColors.badgeText,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        // 小三角指向地区
        CustomPaint(
          size: const Size(8, 4),
          painter: _ArrowPainter(CfstColors.badgeBg),
        ),
      ],
    );
  }
}

class _ArrowPainter extends CustomPainter {
  final Color color;
  _ArrowPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ArrowPainter old) => old.color != color;
}

/// 呼吸脉冲点
class _PulsingDot extends StatefulWidget {
  final Color color;
  const _PulsingDot({required this.color});

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: 56,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              for (final d in [0.0, 0.5])
                Transform.scale(
                  scale: 0.5 + ((t + d) % 1.0) * 1.5,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.color.withValues(
                          alpha: (0.55 * (1 - ((t + d) % 1.0))).clamp(0.0, 1.0),
                        ),
                        width: 1.6,
                      ),
                    ),
                  ),
                ),
              Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.5),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
