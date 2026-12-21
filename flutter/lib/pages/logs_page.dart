// 牌谱 (Logs.tsx): every saved game, with replay, AI review and delete.
import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/app_state.dart';
import '../app/theme.dart';
import '../ui/shell.dart';
import '../ui/widgets.dart';

class LogsPage extends StatefulWidget {
  const LogsPage({super.key});
  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  ({String folder, List<GameMeta> games})? _data;
  String? _error;
  String? _confirm;
  final _reviewing = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await App.api.logs();
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = '读取失败：$e');
    }
  }

  Future<void> _review(String id) async {
    setState(() => _reviewing.add(id));
    try {
      await App.api.runReview(id);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = '复盘失败：$e');
    } finally {
      if (mounted) setState(() => _reviewing.remove(id));
    }
  }

  Future<void> _remove(String id) async {
    try {
      await App.api.deleteLog(id);
      setState(() => _confirm = null);
      await _load();
    } catch (e) {
      setState(() => _error = '删除失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Shell(
      title: '牌谱',
      actions: SoftButton(label: '刷新', icon: Icons.refresh, onPressed: _load),
      children: [
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: ErrorBox(_error!)),
        if (d != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: C.w(0.5)), children: [
              const TextSpan(text: '保存位置：'),
              TextSpan(text: d.folder, style: TextStyle(fontFamily: 'Consolas', color: C.w(0.75))),
              const TextSpan(text: '（可在「设置」中修改）'),
            ])),
          ),
          if (d.games.isEmpty)
            EmptyState(title: '还没有牌谱', text: '每局打完会自动保存在这里，可以回放，也可以让 AI 复盘。', action: '开始对局', onAction: () => App.go('/new'))
          else
            HCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _header(),
                for (final (i, g) in d.games.indexed) _row(g, i == d.games.length - 1),
              ]),
            ),
        ] else if (_error == null)
          Text('读取中…', style: TextStyle(color: C.w(0.5))),
      ],
    );
  }

  static const _cols = [150.0, 110.0, 60.0, 90.0, 80.0, 60.0, 170.0];

  Widget _cell(int i, Widget child, {bool right = false}) => SizedBox(
        width: _cols[i],
        child: Align(alignment: right ? Alignment.centerRight : Alignment.centerLeft, child: child),
      );

  Widget _header() {
    final st = TextStyle(fontSize: 12, color: C.w(0.5));
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.w(0.1)))),
      child: Row(children: [
        _cell(0, Text('时间', style: st)),
        _cell(1, Text('类型', style: st)),
        _cell(2, Text('顺位', style: st)),
        _cell(3, Text('终局点数', style: st), right: true),
        _cell(4, Text('pt', style: st), right: true),
        _cell(5, Text('局数', style: st), right: true),
        const SizedBox(width: 20),
        _cell(6, Text('AI 复盘', style: st)),
        const Spacer(),
      ]),
    );
  }

  Widget _row(GameMeta g, bool last) {
    final up = g.point >= 0;
    final r = g.review;
    return _HoverRow(
      last: last,
      child: Row(children: [
        _cell(0, Text(formatDate(g.startedAt), style: TextStyle(fontSize: 13, color: C.w(0.8), fontFeatures: tabular))),
        _cell(
          1,
          Row(children: [
            Text(g.length == 'tonpuu' ? '东风' : '半庄', style: const TextStyle(fontSize: 14)),
            if (g.autoplay != 'none') ...[
              const SizedBox(width: 6),
              Tooltip(
                message: g.autoplay == 'full' ? '整局由 AI 代打' : '部分决策由 AI 代打',
                child: Tag(g.autoplay == 'full' ? '代打' : '部分代打',
                    color: g.autoplay == 'full' ? const Color(0x4DF59E0B) : null,
                    textColor: g.autoplay == 'full' ? const Color(0xFFFDE68A) : null),
              ),
            ],
          ]),
        ),
        _cell(2, g.finished ? RankBadge(g.rank) : Text('未完成', style: TextStyle(fontSize: 13, color: C.w(0.4)))),
        _cell(3, Text('${g.myScore}', style: const TextStyle(fontSize: 14, fontFeatures: tabular)), right: true),
        _cell(
          4,
          Text('${up ? '+' : ''}${g.point.toStringAsFixed(1)}',
              style: TextStyle(fontSize: 14, color: up ? C.emerald300 : C.rose, fontFeatures: tabular)),
          right: true,
        ),
        _cell(5, Text('${g.kyoku}', style: TextStyle(fontSize: 14, color: C.w(0.7), fontFeatures: tabular)), right: true),
        const SizedBox(width: 20),
        _cell(
          6,
          r != null
              ? Tooltip(
                  message: '一致 ${r.matches}/${r.decisions}，恶手 ${r.bad} 处',
                  child: Tag('✓ 一致率 ${r.rate == null ? '—' : '${(r.rate! * 100).toStringAsFixed(1)}%'}',
                      color: const Color(0x66047857), textColor: C.white),
                )
              : g.finished
                  ? SoftButton(label: _reviewing.contains(g.id) ? '复盘中…' : '复盘', onPressed: _reviewing.contains(g.id) ? null : () => _review(g.id))
                  : Text('—', style: TextStyle(color: C.w(0.35))),
        ),
        const Spacer(),
        if (_confirm == g.id) ...[
          _DangerButton(label: '确认删除', onPressed: () => _remove(g.id)),
          const SizedBox(width: 8),
          SoftButton(label: '取消', onPressed: () => setState(() => _confirm = null)),
        ] else ...[
          SoftButton(label: '回放', icon: Icons.article_outlined, onPressed: () => App.go('/replay/${g.id}')),
          const SizedBox(width: 8),
          SoftButton(label: '删除', danger: true, onPressed: () => setState(() => _confirm = g.id)),
        ],
      ]),
    );
  }
}

class _HoverRow extends StatefulWidget {
  const _HoverRow({required this.child, required this.last});
  final Widget child;
  final bool last;
  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: _hover ? C.w(0.03) : null,
            border: widget.last ? null : Border(bottom: BorderSide(color: C.w(0.05))),
          ),
          child: widget.child,
        ),
      );
}

class _DangerButton extends StatelessWidget {
  const _DangerButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Material(
        color: C.rose600,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          hoverColor: C.w(0.1),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(label, style: const TextStyle(fontSize: 13))),
        ),
      );
}
