import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/params.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// 参数页：25 项参数全量可调，按分组展示，滑动即时保存
class ParamsPage extends StatelessWidget {
  final AppState state;
  const ParamsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Row(
              children: [
                const Text(
                  '参数',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: CfstColors.textPrimary,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(width: 8),
                const CfstChip(label: '25 项全参数', color: CfstColors.primarySoft),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _confirmReset(context),
                  icon: const Icon(Icons.restore_rounded, size: 16),
                  label: const Text('恢复默认', style: TextStyle(fontSize: 12.5)),
                  style: TextButton.styleFrom(
                    foregroundColor: CfstColors.textTertiary,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final group in ParamGroup.values) ...[
              _groupHeader(group),
              for (final spec in kParamSpecs.where((e) => e.group == group))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ParamTile(state: state, spec: spec),
                ),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }

  Widget _groupHeader(ParamGroup g) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8, left: 2),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              color: CfstColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            g.label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: CfstColors.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            g.desc,
            style: const TextStyle(fontSize: 11, color: CfstColors.textTertiary),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CfstColors.card,
        title: const Text('恢复默认', style: TextStyle(fontSize: 17)),
        content: const Text(
          '所有参数会回到默认值（IP 数据源会保留）。',
          style: TextStyle(fontSize: 14, color: CfstColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消', style: TextStyle(color: CfstColors.textTertiary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('恢复', style: TextStyle(color: CfstColors.primarySoft)),
          ),
        ],
      ),
    );
    if (ok == true) {
      state.resetParams();
      if (context.mounted) showCfstSnack(context, '已恢复默认参数');
    }
  }
}

class _ParamTile extends StatelessWidget {
  final AppState state;
  final ParamSpec spec;
  const _ParamTile({required this.state, required this.spec});

  @override
  Widget build(BuildContext context) {
    final v = state.params[spec.key];

    if (spec.kind == ParamKind.boolSwitch) {
      return CfstCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(),
                  const SizedBox(height: 3),
                  Text(
                    spec.hint,
                    style: const TextStyle(fontSize: 11.5, color: CfstColors.textTertiary, height: 1.35),
                  ),
                ],
              ),
            ),
            Switch(
              value: v == true,
              activeThumbColor: CfstColors.primary,
              onChanged: (nv) => state.setParam(spec.key, nv),
            ),
          ],
        ),
      );
    }

    if (spec.kind == ParamKind.text) {
      return CfstCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [_label(), const Spacer(), _flagChip()]),
            const SizedBox(height: 3),
            Text(
              spec.hint,
              style: const TextStyle(fontSize: 11.5, color: CfstColors.textTertiary, height: 1.35),
            ),
            const SizedBox(height: 10),
            TextFormField(
              initialValue: v as String,
              style: const TextStyle(fontSize: 13.5, color: CfstColors.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                hintText: spec.textDefault.isEmpty ? '留空' : spec.textDefault,
                hintStyle: const TextStyle(fontSize: 12.5, color: CfstColors.textTertiary),
                filled: true,
                fillColor: const Color(0xFF1B1C26),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (t) => state.setParam(spec.key, t),
            ),
          ],
        ),
      );
    }

    // 数值滑块
    final isDouble = spec.kind == ParamKind.doubleSlider;
    final num current = isDouble ? (v as double) : (v as int);
    final display = isDouble
        ? (spec.key == 'tlr' ? current.toStringAsFixed(2) : current.toStringAsFixed(1))
        : current.toString();
    final unit = _unitFor(spec.key);

    return CfstCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _label(),
              const Spacer(),
              Text(
                '$display$unit',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: CfstColors.primarySoft,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            spec.hint,
            style: const TextStyle(fontSize: 11.5, color: CfstColors.textTertiary, height: 1.35),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              activeTrackColor: CfstColors.primary,
              inactiveTrackColor: const Color(0xFF2F303D),
              thumbColor: CfstColors.primary,
              overlayColor: CfstColors.primary.withValues(alpha: 0.14),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: isDouble ? current.toDouble() : current.toDouble(),
              min: spec.min.toDouble(),
              max: spec.max.toDouble(),
              divisions: _divisions(spec),
              onChanged: (nv) {
                if (isDouble) {
                  final rounded = (nv / spec.step).round() * spec.step;
                  state.setParam(spec.key, double.parse(rounded.toStringAsFixed(2)));
                } else {
                  state.setParam(spec.key, nv.round());
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  int? _divisions(ParamSpec s) {
    final span = s.max - s.min;
    if (span <= 0) return null;
    final step = s.step <= 0 ? 1 : s.step;
    final d = (span / step).round();
    return d.clamp(1, 2000);
  }

  String _unitFor(String key) => switch (key) {
        'n' => ' 线程',
        't' => ' 次',
        'dt' => ' 秒',
        'tl' || 'tll' => ' ms',
        'tlr' => '',
        'sl' => ' MB/s',
        'pi' => ' ms',
        'timeout' => ' 秒',
        _ => '',
      };

  Widget _label() => Row(
        children: [
          Text(
            spec.label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: CfstColors.textPrimary,
            ),
          ),
          const SizedBox(width: 6),
          _flagChip(),
        ],
      );

  Widget _flagChip() => Text(
        spec.flag,
        style: const TextStyle(
          fontSize: 10.5,
          color: CfstColors.textTertiary,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      );
}
