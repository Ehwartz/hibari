// 开始对局 (NewGame.tsx): pick the length and start; or let the AI play a batch of games.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../ui/shell.dart';
import '../ui/widgets.dart';

String lengthName(String l) => l == 'tonpuu' ? '东风' : '半庄';

class NewGamePage extends StatefulWidget {
  const NewGamePage({super.key});
  @override
  State<NewGamePage> createState() => _NewGamePageState();
}

class _NewGamePageState extends State<NewGamePage> {
  late String _length = App.settings.value?.defaultLength ?? 'hanchan';
  bool _busy = false;
  String? _error;

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await App.api.createGame(length: _length);
      App.go('/play/$id');
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _busy = false;
        });
      }
    }
  }

  Widget _choice(String value, String label, String sub) {
    final on = _length == value;
    return Expanded(
      child: Material(
        color: on ? C.emerald500.withValues(alpha: 0.2) : C.w(0.05),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: on ? C.emerald : C.w(0.1))),
        child: InkWell(
          onTap: () => setState(() => _length = value),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              Text(sub, style: TextStyle(fontSize: 13, color: C.w(0.55))),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = App.settings.value;
    return Shell(title: '开始对局', children: [
      HCard(
        width: 520,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('对局长度', style: TextStyle(fontSize: 13, color: C.w(0.7))),
          const SizedBox(height: 8),
          Row(children: [
            _choice('hanchan', '半庄', '东风场 + 南风场'),
            const SizedBox(width: 12),
            _choice('tonpuu', '东风', '只打东风场'),
          ]),
          if (s != null) ...[
            const SizedBox(height: 20),
            Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: C.w(0.6)), children: [
              const TextSpan(text: '昵称：'),
              TextSpan(text: s.playerName, style: const TextStyle(color: C.white)),
              const TextSpan(text: '（在「用户」中修改）'),
            ])),
            const SizedBox(height: 4),
            Text('AI 思考时间：每次 ${_num(s.thinkMin)}–${_num(s.thinkMax)} 秒（在「设置」中修改）', style: TextStyle(fontSize: 13, color: C.w(0.6))),
          ],
          if (_error != null) ...[const SizedBox(height: 16), ErrorBox(_error!)],
          const SizedBox(height: 24),
          PrimaryButton(label: _busy ? '准备中…' : '开始对局', big: true, pill: true, onPressed: _busy ? null : _start),
        ]),
      ),
      const SizedBox(height: 20),
      const BatchCard(),
    ]);
  }
}

String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

/// AI 代打 several games back to back (the AI plays your seat too) to build up logs.
class BatchCard extends StatefulWidget {
  const BatchCard({super.key});
  @override
  State<BatchCard> createState() => _BatchCardState();
}

class _BatchCardState extends State<BatchCard> {
  Map<String, dynamic>? _status;
  String _length = 'tonpuu';
  final _count = TextEditingController(text: '5');
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _count.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final s = await App.api.get('/api/batch') as Map<String, dynamic>;
      if (mounted) setState(() => _status = s);
    } catch (_) {}
  }

  Future<void> _start() async {
    setState(() => _error = null);
    final n = (int.tryParse(_count.text) ?? 1).clamp(1, 200);
    _count.text = '$n';
    try {
      final s = await App.api.post('/api/batch', {'length': _length, 'count': n}) as Map<String, dynamic>;
      if (mounted) setState(() => _status = s);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _cancel() async {
    try {
      final s = await App.api.post('/api/batch/cancel') as Map<String, dynamic>;
      if (mounted) setState(() => _status = s);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    final running = s?['running'] == true;
    final done = (s?['done'] as num?)?.toInt() ?? 0, total = (s?['total'] as num?)?.toInt() ?? 0;
    final err = _error ?? s?['error'] as String?;
    return HCard(
      width: 520,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('AI 代打积攒牌谱'),
        const Hint('AI 替你连续打完设定的局数（不等待思考时间），牌谱照常保存，标记为「代打」，默认不计入你的数据。代打温度在「设置」中调整。'),
        const SizedBox(height: 16),
        if (running) ...[
          Row(children: [
            Text('正在打第 ${s!['current'] ?? '${done + 1}/$total'} 局（${lengthName('${s['length']}')}）', style: TextStyle(fontSize: 13, color: C.w(0.75))),
            const Spacer(),
            Text('已完成 $done/$total', style: TextStyle(fontSize: 13, color: C.w(0.75), fontFeatures: tabular)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: total == 0 ? 0 : done / total, minHeight: 8, backgroundColor: C.w(0.1), color: C.emerald500),
          ),
          const SizedBox(height: 12),
          SoftButton(label: s['cancelled'] == true ? '打完当前这局后停止…' : '停止', onPressed: s['cancelled'] == true ? null : _cancel),
        ] else
          Row(children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: C.w(0.05), borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                for (final l in ['tonpuu', 'hanchan'])
                  Material(
                    color: _length == l ? C.emerald600 : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    child: InkWell(
                      onTap: () => setState(() => _length = l),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: Text(lengthName(l), style: TextStyle(fontSize: 13, color: _length == l ? C.white : C.w(0.65))),
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 72,
              child: TextField(
                controller: _count,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: C.w(0.1),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('局', style: TextStyle(fontSize: 13, color: C.w(0.6))),
            const Spacer(),
            PrimaryButton(label: '开始代打', pill: true, onPressed: _start),
          ]),
        if (s != null && !running && total > 0) ...[
          const SizedBox(height: 12),
          Row(children: [
            Text('上一批：完成 $done/$total 局${s['cancelled'] == true ? '（已停止）' : ''}。', style: TextStyle(fontSize: 12, color: C.w(0.55))),
            LinkText('去牌谱查看', onTap: () => App.go('/logs')),
          ]),
        ],
        if (err != null) ...[const SizedBox(height: 12), ErrorBox(err)],
      ]),
    );
  }
}
