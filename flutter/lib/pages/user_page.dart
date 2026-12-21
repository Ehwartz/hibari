// 用户 (User.tsx): your avatar and name, and a record summary.
import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/app_state.dart';
import '../app/theme.dart';
import '../ui/shell.dart';
import '../ui/widgets.dart';
import 'settings_page.dart';

class UserPage extends StatefulWidget {
  const UserPage({super.key});
  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> with SettingsEditor {
  List<GameMeta>? _games;

  @override
  void initState() {
    super.initState();
    loadSettings();
    App.api.logs().then((r) => setState(() => _games = r.games.where((g) => g.finished && g.autoplay != 'full').toList())).catchError((Object _) {
      setState(() => _games = []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = this.s;
    final games = _games ?? const <GameMeta>[];
    final n = games.length;
    return Shell(title: '用户', children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: HCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('个人资料', size: 14),
                  const SizedBox(height: 16),
                  if (s == null)
                    error != null ? ErrorBox(error!) : Text('读取中…', style: TextStyle(color: C.w(0.5)))
                  else ...[
                    AvatarPicker(
                      settings: s,
                      asset: 'avatar_player',
                      name: s.playerName,
                      label: '头像（自动居中裁成 1:1）',
                      size: 88,
                      onUpload: (reset) => upload('avatar_player', reset: reset),
                    ),
                    const SizedBox(height: 16),
                    Text('昵称（对局中显示，牌谱里记录）', style: TextStyle(fontSize: 13, color: C.w(0.7))),
                    const SizedBox(height: 6),
                    _NameField(initial: s.playerName, onChanged: (v) => s.playerName = v),
                    const Hint('改名不影响历史统计：统计按座位识别你，而不是按名字。'),
                    if (error != null) Padding(padding: const EdgeInsets.only(top: 16), child: ErrorBox(error!)),
                    const SizedBox(height: 16),
                    Row(children: [
                      PrimaryButton(
                        label: '保存',
                        onPressed: () {
                          s.playerName = s.playerName.trim().isEmpty ? 'You' : s.playerName.trim();
                          save(s);
                        },
                      ),
                      const SizedBox(width: 12),
                      if (saved) const Text('已保存 ✓', style: TextStyle(fontSize: 13, color: C.emerald300)),
                    ]),
                  ],
                ]),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: HCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('战绩概要', size: 14),
                  const SizedBox(height: 16),
                  if (n == 0)
                    Text(_games == null ? '读取中…' : '还没有已完成的对局。', style: TextStyle(fontSize: 14, color: C.w(0.55)))
                  else ...[
                    _row('已完成对局', '$n 局'),
                    _row('平均顺位', (games.fold<int>(0, (a, g) => a + g.rank) / n).toStringAsFixed(2)),
                    _row('最高终局点数', '${games.map((g) => g.myScore).reduce((a, b) => a > b ? a : b)}'),
                    _row('第一局', formatDate(games.last.startedAt)),
                    const SizedBox(height: 4),
                    Row(children: [
                      Text('最近', style: TextStyle(fontSize: 14, color: C.w(0.55))),
                      const Spacer(),
                      for (final g in games.take(10)) Padding(padding: const EdgeInsets.only(left: 4), child: RankBadge(g.rank)),
                    ]),
                    const SizedBox(height: 12),
                    LinkText('查看详细数据 →', onTap: () => App.go('/stats')),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Text(k, style: TextStyle(fontSize: 14, color: C.w(0.55))),
          const Spacer(),
          Text(v, style: const TextStyle(fontSize: 14, fontFeatures: tabular)),
        ]),
      );
}

class _NameField extends StatefulWidget {
  const _NameField({required this.initial, required this.onChanged});
  final String initial;
  final ValueChanged<String> onChanged;
  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _c = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        maxLength: 16,
        onChanged: widget.onChanged,
        style: const TextStyle(fontSize: 14),
        decoration: const InputDecoration(counterText: ''),
      );
}
