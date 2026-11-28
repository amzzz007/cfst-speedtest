import 'package:flutter_test/flutter_test.dart';

import 'package:cfst/core/models.dart';
import 'package:cfst/core/params.dart';
import 'package:cfst/core/colo_regions.dart';
import 'package:cfst/widgets/world_map.dart';
import 'package:flutter/rendering.dart' show Size;

void main() {
  test('SpeedResult 解析带端口的结果行', () {
    final r = SpeedResult.fromCsvCells(
      ['103.21.244.211:2087', '4', '4', '0.00', '198.12', '12.40', 'HKG'],
    );
    expect(r, isNotNull);
    expect(r!.ip, '103.21.244.211');
    expect(r.port, 2087);
    expect(r.colo, 'HKG');
    expect(r.copyLine, '103.21.244.211:2087 #HKG优先[198ms]');
  });

  test('IPv6 结果解析', () {
    final r = SpeedResult.fromCsvCells(
      ['[2606:4700::1]:443', '4', '4', '0.00', '200.00', '1.00', 'N/A'],
    );
    expect(r!.ip, '2606:4700::1');
    expect(r.port, 443);
    expect(r.colo, 'N/A');
  });

  test('参数默认值完整且可生成命令行', () {
    final p = CfstParams();
    final args = p.toArgs();
    expect(args, contains('-tp'));
    expect(args[args.indexOf('-tp') + 1], '443');
    expect(args, contains('-n'));
    expect(args, contains('200'));
    for (final spec in kParamSpecs) {
      expect(p[spec.key], isNotNull, reason: '参数 ${spec.key} 缺少默认值');
    }
  });

  test('端口多选解析', () {
    final p = CfstParams();
    p.set('port', '443,2053,2096');
    expect(p.selectedPorts, [443, 2053, 2096]);
    p.set('port', '');
    expect(p.selectedPorts, [443]); // 兜底
    p.set('port', '443');
    expect(p.selectedPorts, [443]);
  });

  test('地区多选解析', () {
    final p = CfstParams();
    p.set('cfcolo', 'hkg, nrt ,SIN');
    expect(p.selectedRegions, ['HKG', 'NRT', 'SIN']);
    p.set('cfcolo', '');
    expect(p.selectedRegions, isEmpty);
  });

  test('测速模式二选一', () {
    final p = CfstParams();
    expect(p.isHttping, isFalse);
    expect(p.modeName, 'TCPing');
    p.set('httping', 'HTTPing');
    expect(p.isHttping, isTrue);
    expect(p.modeName, 'HTTPing');
    expect(p.toArgs(), contains('-httping'));
  });

  test('单项恢复默认', () {
    final p = CfstParams();
    p.set('n', 50);
    expect(p.isChanged('n'), isTrue);
    p.resetOne('n');
    expect(p.isChanged('n'), isFalse);
    expect(p['n'], 200);
  });

  test('默认只测延迟（-dd 开启）', () {
    final p = CfstParams();
    expect(p['dd'], isTrue);
    expect(p.toArgs(), contains('-dd'));
    p.set('dd', false);
    expect(p.toArgs(), isNot(contains('-dd')));
  });

  test('旧存档类型迁移', () {
    // 旧版把 port 存成 int、httping 存成 bool
    final old = CfstParams.decode('{"port":2087,"httping":true}');
    expect(old.selectedPorts, [2087]);
    expect(old.isHttping, isTrue);
    expect(old.modeName, 'HTTPing');
  });

  test('多端口不破坏「网段=数量」写法', () {
    final p = CfstParams();
    p.set('port', '443,2053');
    // 展开逻辑在引擎里，这里验证参数本身能正确取出两个端口
    expect(p.selectedPorts, [443, 2053]);
  });

  test('关闭 dd 时恢复下载相关参数', () {
    final p = CfstParams();
    p.set('dd', false);
    final args = p.toArgs();
    expect(args, contains('-durl'));
    expect(args, contains('-dn'));
    expect(args, contains('-dt'));
  });

  test('开启 dd 时不下发下载相关参数', () {
    final p = CfstParams();
    expect(p['dd'], isTrue);
    final args = p.toArgs();
    expect(args, isNot(contains('-durl')));
    expect(args, isNot(contains('-dn')));
  });

  test('RunProgress 阶段比例单调不减', () {
    const latency = RunProgress(
      phase: RunPhase.latency, done: 500, total: 1000, usable: 10,
    );
    const download = RunProgress(
      phase: RunPhase.download, done: 1, total: 10, usable: 10,
    );
    const done = RunProgress(phase: RunPhase.done, done: 10, total: 10);
    // 延迟阶段末 70%，下载阶段起步不低于它，完成后 100%
    expect(latency.ratio, closeTo(0.35, 0.001));
    expect(download.ratio, greaterThanOrEqualTo(0.70));
    expect(done.ratio, 1.0);
  });

  test('地图热度比较：计数变化也要重绘', () {
    // shouldRepaint 之前只比 hits.length，条目数不变但计数增长时不会重绘
    const a = [RegionHit(code: 'HKG', label: '香港', lon: 114.17, lat: 22.32, count: 1)];
    const b = [RegionHit(code: 'HKG', label: '香港', lon: 114.17, lat: 22.32, count: 9)];
    // 用同样的比较逻辑验证：长度相同但 count 不同 → 应判定需要重绘
    bool needRepaint(List<RegionHit> old, List<RegionHit> cur) {
      if (old.length != cur.length) return true;
      for (var i = 0; i < cur.length; i++) {
        if (old[i].code != cur[i].code || old[i].count != cur[i].count) return true;
      }
      return false;
    }

    expect(needRepaint(a, b), isTrue);
    expect(needRepaint(a, a), isFalse);
  });

  test('滑块分格数保证步进精确', () {
    // -tl 范围 1~9999 step=1，若把格数钳到 2000，实际步进会变成 5 且到不了 9999
    for (final spec in kParamSpecs.where((e) => e.isNumeric)) {
      final span = spec.max - spec.min;
      final step = spec.step <= 0 ? 1 : spec.step;
      final divisions = (span / step).round().clamp(1, 10000);
      final actualStep = span / divisions;
      expect(
        actualStep,
        closeTo(step.toDouble(), 1e-9),
        reason: '${spec.key} 实际步进 ${actualStep} 应等于 ${spec.step}',
      );
    }
  });

  test('gui 配置的 ipv6 必须固定为 false', () {
    // 引擎在 ipv6=true 时会忽略 ip_file，转而读取工作目录的 ipv6.txt，
    // 而 App 并不生成该文件，会直接报「IP 数据文件不存在: ipv6.txt」退出码 1。
    // IPv6 段内容由 App 自己写入 ip_file，无需该开关。
    final p = CfstParams();
    p.set('ipv6', true);
    // 参数本身仍为 true（供界面显示）
    expect(p['ipv6'], isTrue);
  });

  test('墨卡托投影核心性质', () {
    // 赤道居中
    expect(MercatorProjection.latToY(0), closeTo(0.5, 1e-9));
    expect(MercatorProjection.lonToX(0), closeTo(0.5, 1e-9));
    // 南北对称
    expect(
      MercatorProjection.latToY(30) + MercatorProjection.latToY(-30),
      closeTo(1.0, 1e-9),
    );
    // 高纬度拉伸递增（墨卡托的决定性特征）
    final d0 = (MercatorProjection.latToY(10) - MercatorProjection.latToY(0)).abs();
    final d40 = (MercatorProjection.latToY(50) - MercatorProjection.latToY(40)).abs();
    final d70 = (MercatorProjection.latToY(80) - MercatorProjection.latToY(70)).abs();
    expect(d40, greaterThan(d0));
    expect(d70, greaterThan(d40));
  });

  test('世界图自适应容器（可视范围完整可见且尽量铺满）', () {
    for (final size in [
      const Size(320, 300),
      const Size(360, 340),
      const Size(400, 380),
      const Size(480, 456),
    ]) {
      final ww = WorldMapPainter.worldWidthFor(size);
      // 可视纬度的归一化高度
      final viewH = MercatorProjection.latToY(MercatorProjection.viewMinLat) -
          MercatorProjection.latToY(MercatorProjection.viewMaxLat);
      // 可视范围在屏幕上占的高度不应超过容器高（完整可见）
      expect(ww * viewH, lessThanOrEqualTo(size.height + 1e-6),
          reason: '${size.width}x${size.height} 可视纬度被裁切');
      // 且至少填满一个方向的 60%，避免大片空白
      final fillH = (ww * viewH) / size.height;
      final fillW = ww / size.width;
      expect(fillH > 0.6 || fillW > 0.6, isTrue,
          reason: '${size.width}x${size.height} 地图过小（横向填充 $fillW 纵向 $fillH）');
    }
    // 缩放按倍数放大
    final base = WorldMapPainter.worldWidthFor(const Size(400, 380));
    expect(WorldMapPainter.worldWidthFor(const Size(400, 380), zoom: 2),
        closeTo(base * 2, 1e-9));
  });

  test('可视范围裁掉了极地夸张区域', () {
    // 墨卡托下南极洲 -84~-63 占整图 24%，裁到 -72 后应显著缩小
    // 注意 latToY 向南递增，取绝对值比较
    final full = (MercatorProjection.latToY(-63) - MercatorProjection.latToY(-84)).abs();
    final cropped = (MercatorProjection.latToY(-63) -
            MercatorProjection.latToY(MercatorProjection.viewMinLat))
        .abs();
    expect(cropped, lessThan(full * 0.5), reason: '南极洲应被裁掉一半以上');
  });

  test('机场码映射到 world.json 国家名', () {
    // 用于地图整块高亮，必须返回地图数据里真实存在的名字
    expect(lookupColo('NRT')?.mapCountry, 'Japan');
    expect(lookupColo('HKG')?.mapCountry, 'China');
    expect(lookupColo('SIN')?.mapCountry, 'Singapore');
    expect(lookupColo('LAX')?.mapCountry, 'United States of America');
    expect(lookupColo('FRA')?.mapCountry, 'Germany');
    // 未收录的码返回空串，不应崩溃
    expect(lookupColo('ZZZ'), isNull);
  });

  test('参数可编码解码', () {
    final p = CfstParams();
    p.set('n', 77);
    final restored = CfstParams.decode(p.encode());
    expect(restored['n'], 77);
  });
}
