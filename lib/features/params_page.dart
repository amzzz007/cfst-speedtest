import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/colo_regions.dart';
import '../core/params.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// 参数页
///
/// - 分组展示全部 25 项参数
/// - 端口 / 匹配地区为多选胶囊按钮
/// - 测速模式为 TCPing / HTTPing 二选一
/// - 每项参数都有独立的「恢复默认」按钮
/// - 开关类参数开启时整个胶囊填充橙色
class ParamsPage extends StatelessWidget {
  final AppState state;
  const ParamsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            // 标题
            Row(
              children: [
                const Text(
                  '参数',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: CfstColors.textPrimary,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(width: 8),
                const CfstChip(label: '25 项', color: CfstColors.primarySoft),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _confirmResetAll(context),
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: const Text('全部恢复', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: CfstColors.textTertiary,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 32),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            for (final group in ParamGroup.values) ...[
              _groupHeader(group),
              for (final spec in kParamSpecs.where((e) => e.group == group))
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: _ParamTile(state: state, spec: spec),
                ),
              const SizedBox(height: 6),
            ],
          ],
        );
      },
    );
  }

  Widget _groupHeader(ParamGroup g) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8, left: 2),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 13,
            decoration: BoxDecoration(
              color: CfstColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            g.label,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: CfstColors.textPrimary,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            g.desc,
            style: const TextStyle(fontSize: 10.5, color: CfstColors.textTertiary),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmResetAll(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('全部恢复默认', style: TextStyle(fontSize: 16)),
        content: const Text(
          '所有参数回到默认值（IP 数据源会保留）。',
          style: TextStyle(fontSize: 13.5, color: CfstColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消', style: TextStyle(color: CfstColors.textTertiary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('恢复', style: TextStyle(color: CfstColors.primaryDeep)),
          ),
        ],
      ),
    );
    if (ok == true) {
      state.resetParams();
      if (context.mounted) showCfstSnack(context, '已恢复全部默认参数');
    }
  }
}

/// 常用 Cloudflare 端口
const _commonPorts = <int>[443, 2053, 2087, 2096, 8443, 80, 8080];

/// 常用地区（多选）
const _commonRegions = <String>[
  'HKG', 'TPE', 'NRT', 'KIX', 'ICN', 'SIN', 'BKK', 'KUL',
  'LAX', 'SJC', 'SEA', 'FRA', 'AMS', 'LHR',
];

class _ParamTile extends StatelessWidget {
  final AppState state;
  final ParamSpec spec;
  const _ParamTile({required this.state, required this.spec});

  @override
  Widget build(BuildContext context) {
    final changed = state.params.isChanged(spec.key);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: CfstColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: changed ? const Color(0x33E8823A) : const Color(0x128A6A4A),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题行：名称 + 参数名 + 单项恢复
          Row(
            children: [
              Flexible(
                child: Text(
                  spec.label,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: CfstColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                spec.flag,
                style: const TextStyle(fontSize: 10, color: CfstColors.textTertiary),
              ),
              const Spacer(),
              if (changed)
                _ResetButton(
                  onTap: () {
                    state.resetParam(spec.key);
                    showCfstSnack(context, '「${spec.label}」已恢复默认');
                  },
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            spec.hint,
            style: const TextStyle(
              fontSize: 10.5,
              height: 1.4,
              color: CfstColors.textTertiary,
            ),
          ),
          const SizedBox(height: 10),
          _buildControl(context),
        ],
      ),
    );
  }

  Widget _buildControl(BuildContext context) {
    switch (spec.kind) {
      case ParamKind.boolSwitch:
        return _SwitchCapsule(state: state, spec: spec);

      case ParamKind.choiceOne:
        return _ChoiceOne(state: state, spec: spec);

      case ParamKind.multiChoice:
        if (spec.key == 'port') return _PortPicker(state: state);
        if (spec.key == 'cfcolo') return _RegionPicker(state: state);
        return const SizedBox.shrink();

      case ParamKind.text:
        return _TextField(state: state, spec: spec);

      case ParamKind.intSlider:
      case ParamKind.doubleSlider:
      case ParamKind.choice:
        return _SliderControl(state: state, spec: spec);
    }
  }
}

/// 单项「恢复默认」小按钮
class _ResetButton extends StatelessWidget {
  final VoidCallback onTap;
  const _ResetButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: CfstColors.primaryTint,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.replay_rounded, size: 11, color: CfstColors.primaryDeep),
            SizedBox(width: 3),
            Text(
              '恢复',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: CfstColors.primaryDeep,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 开关：开启时整个胶囊填充橙色
class _SwitchCapsule extends StatelessWidget {
  final AppState state;
  final ParamSpec spec;
  const _SwitchCapsule({required this.state, required this.spec});

  @override
  Widget build(BuildContext context) {
    final on = state.params[spec.key] == true;

    return GestureDetector(
      onTap: () => state.setParam(spec.key, !on),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: on ? CfstColors.primary : const Color(0xFFF7EEE4),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: on ? CfstColors.primaryDeep : const Color(0x1A8A6A4A),
          ),
        ),
        child: Row(
          children: [
            Icon(
              on ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              size: 16,
              color: on ? Colors.white : CfstColors.textTertiary,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                on ? '已开启' : '已关闭',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: on ? Colors.white : CfstColors.textSecondary,
                ),
              ),
            ),
            Text(
              on ? 'ON' : 'OFF',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: on ? Colors.white.withValues(alpha: 0.85) : CfstColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 二选一：TCPing / HTTPing
class _ChoiceOne extends StatelessWidget {
  final AppState state;
  final ParamSpec spec;
  const _ChoiceOne({required this.state, required this.spec});

  @override
  Widget build(BuildContext context) {
    final cur = (state.params[spec.key] ?? spec.choices.first).toString();

    return Row(
      children: [
        for (final c in spec.choices) ...[
          Expanded(
            child: GestureDetector(
              onTap: () => state.setParam(spec.key, c),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cur == c ? CfstColors.primary : const Color(0xFFF7EEE4),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: cur == c ? CfstColors.primaryDeep : const Color(0x1A8A6A4A),
                  ),
                ),
                child: Text(
                  c,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: cur == c ? FontWeight.w700 : FontWeight.w500,
                    color: cur == c ? Colors.white : CfstColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          if (c != spec.choices.last) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

/// 端口多选：常用端口胶囊 + 自定义添加
class _PortPicker extends StatelessWidget {
  final AppState state;
  const _PortPicker({required this.state});

  @override
  Widget build(BuildContext context) {
    final selected = state.params.selectedPorts.toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final p in _commonPorts)
              _SelectChip(
                label: '$p',
                selected: selected.contains(p),
                onTap: () {
                  final next = {...selected};
                  if (!next.remove(p)) next.add(p);
                  if (next.isEmpty) next.add(443);
                  state.setParam('port', next.toList()..sort());
                },
              ),
            for (final p in selected.where((e) => !_commonPorts.contains(e)))
              _SelectChip(
                label: '$p',
                selected: true,
                onTap: () {
                  final next = {...selected}..remove(p);
                  if (next.isEmpty) next.add(443);
                  state.setParam('port', next.toList()..sort());
                },
              ),
            _AddChip(
              label: '自定义',
              onTap: () => _addCustomPort(context),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          '已选 ${selected.length} 个端口${selected.length > 1 ? "，将逐端口各测一遍" : ""}',
          style: const TextStyle(fontSize: 10.5, color: CfstColors.primarySoft),
        ),
      ],
    );
  }

  Future<void> _addCustomPort(BuildContext context) async {
    final ctrl = TextEditingController();
    final port = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('自定义端口', style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '1 ~ 65535',
            hintStyle: TextStyle(fontSize: 13),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v.trim())),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消', style: TextStyle(color: CfstColors.textTertiary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
            child: const Text('添加', style: TextStyle(color: CfstColors.primaryDeep)),
          ),
        ],
      ),
    );
    if (port != null && port > 0 && port <= 65535) {
      final next = {...state.params.selectedPorts, port}.toList()..sort();
      state.setParam('port', next);
    }
  }
}

/// 地区多选
class _RegionPicker extends StatelessWidget {
  final AppState state;
  const _RegionPicker({required this.state});

  @override
  Widget build(BuildContext context) {
    final selected = state.params.selectedRegions.toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            _SelectChip(
              label: '全部地区',
              selected: selected.isEmpty,
              onTap: () => state.setParam('cfcolo', ''),
            ),
            for (final code in _commonRegions)
              _SelectChip(
                label: _regionLabel(code),
                selected: selected.contains(code),
                onTap: () {
                  final next = {...selected};
                  if (!next.remove(code)) next.add(code);
                  state.setParam('cfcolo', next.join(','));
                },
              ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          selected.isEmpty
              ? '当前：全部地区'
              : '已选 ${selected.length} 个：${selected.join(", ")}',
          style: const TextStyle(fontSize: 10.5, color: CfstColors.primarySoft),
        ),
      ],
    );
  }

  static String _regionLabel(String code) {
    final r = lookupColo(code);
    return r == null ? code : '${r.nameZh} $code';
  }
}

/// 多选/单选胶囊
class _SelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SelectChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? CfstColors.primary : const Color(0xFFF7EEE4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? CfstColors.primaryDeep : const Color(0x1A8A6A4A),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? Colors.white : CfstColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _AddChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _AddChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0x55E8823A)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add_rounded, size: 13, color: CfstColors.primaryDeep),
            const SizedBox(width: 3),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: CfstColors.primaryDeep,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 文本输入
class _TextField extends StatelessWidget {
  final AppState state;
  final ParamSpec spec;
  const _TextField({required this.state, required this.spec});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: '${state.params[spec.key] ?? ''}',
      style: const TextStyle(fontSize: 12.5, color: CfstColors.textPrimary),
      decoration: InputDecoration(
        isDense: true,
        hintText: spec.textDefault.isEmpty ? '留空' : spec.textDefault,
        hintStyle: const TextStyle(fontSize: 11.5, color: CfstColors.textTertiary),
        filled: true,
        fillColor: CfstColors.fieldBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
      ),
      onChanged: (t) => state.setParam(spec.key, t),
    );
  }
}

/// 数值滑块
class _SliderControl extends StatelessWidget {
  final AppState state;
  final ParamSpec spec;
  const _SliderControl({required this.state, required this.spec});

  @override
  Widget build(BuildContext context) {
    final isDouble = spec.kind == ParamKind.doubleSlider;
    final v = state.params[spec.key];
    final current = isDouble ? (v as double) : (v as int).toDouble();
    final display = isDouble
        ? (spec.key == 'tlr' ? current.toStringAsFixed(2) : current.toStringAsFixed(1))
        : current.toInt().toString();

    // 区间大的参数（格数多）额外提供精确输入，避免只能靠拖动微调
    final wide = (spec.max - spec.min) / (spec.step <= 0 ? 1 : spec.step) > 200;

    void commit(num v) {
      final clamped = v.clamp(spec.min, spec.max);
      if (isDouble) {
        final rounded = (clamped / spec.step).round() * spec.step;
        state.setParam(spec.key, double.parse(rounded.toStringAsFixed(2)));
      } else {
        // 整数型：先按 step 对齐，再转成 int 存储
        final aligned = (clamped / spec.step).round() * spec.step;
        state.setParam(spec.key, aligned.round());
      }
    }

    return Column(
      children: [
        Row(
          children: [
            Text(
              '$display${_unitFor(spec.key)}',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: CfstColors.primaryDeep,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const Spacer(),
            if (wide)
              _ExactInput(
                key: ValueKey('${spec.key}_$display'),
                initial: isDouble ? current : current.toInt().toDouble(),
                isDouble: isDouble,
                onCommit: commit,
              ),
          ],
        ),
        Slider(
          value: current.clamp(spec.min.toDouble(), spec.max.toDouble()),
          min: spec.min.toDouble(),
          max: spec.max.toDouble(),
          divisions: _divisions(spec),
          onChanged: commit,
        ),
      ],
    );
  }

  /// 滑块分格数。
  ///
  /// 必须保证 (max-min)/divisions == step，否则拖动时会得到与 step 不符的值
  /// （例如 -tl 范围 1~9999、step=1，若强行钳到 2000 格，实际步进会变成 5，
  /// 且永远拖不到 9999）。
  /// 因此这里不钳断，只限制上限防止极端参数导致渲染卡顿；
  /// 超过上限的参数改用「精确输入」方式设置。
  int? _divisions(ParamSpec s) {
    final span = s.max - s.min;
    if (span <= 0) return null;
    final step = s.step <= 0 ? 1 : s.step;
    final exact = (span / step).round();
    return exact.clamp(1, 10000);
  }

  String _unitFor(String key) => switch (key) {
        'n' => ' 线程',
        't' => ' 次',
        'dt' => ' 秒',
        'tl' || 'tll' => ' ms',
        'sl' => ' MB/s',
        'pi' => ' ms',
        'timeout' => ' 秒',
        'tn' => ' 个',
        'dn' => ' 个',
        'qn' => ' 个',
        'p' => ' 条',
        _ => '',
      };
}

/// 精确数值输入（用在区间大的参数上，如 -tl 的 1~9999）
class _ExactInput extends StatefulWidget {
  final double initial;
  final bool isDouble;
  final void Function(num) onCommit;

  const _ExactInput({
    super.key,
    required this.initial,
    required this.isDouble,
    required this.onCommit,
  });

  @override
  State<_ExactInput> createState() => _ExactInputState();
}

class _ExactInputState extends State<_ExactInput> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.isDouble ? widget.initial.toString() : widget.initial.toInt().toString(),
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit(String v) {
    final parsed = double.tryParse(v.trim());
    if (parsed != null) widget.onCommit(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 30,
      child: TextField(
        controller: _ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: CfstColors.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          filled: true,
          fillColor: CfstColors.fieldBg,
          hintText: '精确值',
          hintStyle: const TextStyle(fontSize: 10.5, color: CfstColors.textTertiary),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
        ),
        onSubmitted: _submit,
        onEditingComplete: () => _submit(_ctrl.text),
      ),
    );
  }
}
