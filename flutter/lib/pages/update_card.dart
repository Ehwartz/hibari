// 设置 → 更新 (UpdateCard.tsx): check GitHub for a newer version, download it (or git
// pull in a source checkout), restart. Settings, logs, avatars and weights stay.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../ui/widgets.dart';

String _mb(num n) => '${(n / 1024 / 1024).toStringAsFixed(0)} MB';

class UpdateCard extends StatefulWidget {
  const UpdateCard({super.key});
  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  Map<String, dynamic>? _status;
  Map<String, dynamic>? _found;
  String? _busy, _error, _note;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    App.api.updateStatus().then((s) => setState(() => _status = s)).catchError((Object _) {});
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  bool get _loading => _status?['phase'] == 'downloading' || _status?['phase'] == 'unpacking';

  void _follow() {
    _poll?.cancel();
    if (!_loading) return;
    _poll = Timer.periodic(const Duration(milliseconds: 800), (_) async {
      try {
        final s = await App.api.updateStatus();
        setState(() => _status = s);
        if (!_loading) _poll?.cancel();
      } catch (_) {}
    });
  }

  Future<void> _run(String what, Future<void> Function() f) async {
    setState(() {
      _busy = what;
      _error = null;
    });
    try {
      await f();
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final git = _status?['mode'] == 'git';
    final ready = _status?['phase'] == 'ready';
    final found = _found;
    final newer = found?['newer'] == true;
    final asset = found?['asset'] as Map?;
    return HCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          const CardTitle('更新'),
          const SizedBox(width: 12),
          Text('当前版本 v${_status?['current'] ?? '…'}${git ? '（源码运行）' : ''}', style: TextStyle(fontSize: 13, color: C.w(0.55))),
          const Spacer(),
          LinkText(
            '开源许可',
            onTap: () => showLicensePage(
              context: context,
              applicationName: '雲雀 Hibari',
              applicationVersion: 'v${_status?['current'] ?? ''}',
              applicationLegalese: 'GNU AGPL-3.0 · https://github.com/Ehwartz/hibari',
            ),
          ),
        ]),
        const Hint('从 GitHub 获取新版本。设置、牌谱、头像、练习记录和模型权重都会保留。'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          SoftButton(
            label: _busy == 'check' ? '检测中…' : '检测更新',
            onPressed: _busy != null || _loading ? null : () => _run('check', () async {
                      final f = await App.api.updateCheck();
                      setState(() => _found = f);
                    }),
          ),
          if (newer && !ready)
            PrimaryButton(
              label: git ? (_busy == 'download' ? '拉取中…' : '拉取更新') : '下载更新${asset != null ? '（${_mb(asset['size'] as num)}）' : ''}',
              onPressed: _busy != null || _loading
                  ? null
                  : () => _run('download', () async {
                        final s = await App.api.updateDownload();
                        setState(() {
                          _status = s;
                          if (s.containsKey('pulled')) {
                            _note = (s['pulled'] as String?)?.isNotEmpty == true ? s['pulled'] : '已是最新';
                            _found = null;
                          }
                        });
                        _follow();
                      }),
            ),
          if (ready || (git && _note != null && _error == null))
            PrimaryButton(
              label: ready ? '重启并更新到 v${_status?['version']}' : '重启',
              onPressed: _busy != null
                  ? null
                  : () => _run('restart', () async {
                        final r = await App.api.updateRestart();
                        if (!App.backend.owned) {
                          setState(() => _note = '后端不是由本程序启动的（--backend）：请自行重启后端和程序。');
                          return;
                        }
                        await App.backend.restart(apply: r['apply'] == true);
                      }),
            ),
        ]),
        if (found != null && !newer) const Padding(padding: EdgeInsets.only(top: 12), child: Text('已是最新版本。', style: TextStyle(fontSize: 13, color: C.emerald300))),
        if (newer) ...[
          const SizedBox(height: 12),
          Text(git ? '远端有 ${found!['behind']} 个新提交' : '新版本 v${found!['latest']}', style: TextStyle(fontSize: 13, color: C.w(0.85))),
          if ((found['notes'] as String?)?.isNotEmpty == true) _pre(found['notes'] as String),
        ],
        if (_loading && _status != null) ...[
          const SizedBox(height: 12),
          Text(
            _status!['phase'] == 'unpacking' ? '解压中…' : '下载中 ${_mb(_status!['done'] ?? 0)} / ${_mb(_status!['total'] ?? 0)}',
            style: TextStyle(fontSize: 12, color: C.w(0.6)),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: _status!['phase'] == 'unpacking' ? 1 : ((_status!['done'] ?? 0) as num) / ((_status!['total'] ?? 1) as num).clamp(1, double.infinity),
              minHeight: 6,
              backgroundColor: C.w(0.1),
              color: C.emerald,
            ),
          ),
        ],
        if (ready) Padding(padding: const EdgeInsets.only(top: 12), child: Text('v${_status?['version']} 已下载。重启后完成更新。', style: TextStyle(fontSize: 13, color: C.w(0.7)))),
        if (_note != null) _pre(_note!),
        if (_status?['phase'] == 'error') Padding(padding: const EdgeInsets.only(top: 12), child: Text('下载失败：${_status!['error']}', style: const TextStyle(fontSize: 13, color: C.rose))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(fontSize: 13, color: C.rose))),
      ]),
    );
  }

  Widget _pre(String text) => Container(
        margin: const EdgeInsets.only(top: 8),
        constraints: const BoxConstraints(maxHeight: 160),
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: C.b(0.3), borderRadius: BorderRadius.circular(8)),
        child: SingleChildScrollView(child: SelectableText(text, style: TextStyle(fontSize: 12, height: 1.5, color: C.w(0.6)))),
      );
}
