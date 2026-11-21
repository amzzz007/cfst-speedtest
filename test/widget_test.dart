import 'package:flutter_test/flutter_test.dart';

import 'package:cfst/core/models.dart';
import 'package:cfst/core/params.dart';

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

  test('参数可编码解码', () {
    final p = CfstParams();
    p.set('n', 77);
    final restored = CfstParams.decode(p.encode());
    expect(restored['n'], 77);
  });
}
