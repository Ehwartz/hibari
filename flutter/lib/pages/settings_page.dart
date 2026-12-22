// 设置 (SettingsPage.tsx): logs folder, game length, AI thinking time, pt rule, the AI
// program, the three AI opponents, sounds, update, table cloth and background. Edits
// are local until 保存; avatars and images upload at once.
import 'package:material_ui/material_ui.dart';

import '../app/api.dart';
import '../app/app_state.dart';
import '../app/sound.dart';
import '../app/skin.dart';
import '../app/theme.dart';
import '../ui/images.dart';
import '../ui/shell.dart';
import '../ui/widgets.dart';
import 'update_card.dart';

const danNames = ['初段', '二段', '三段', '四段', '五段', '六段', '七段', '八段', '九段', '十段'];

String ptRuleText(Settings s) {
  if (s.ptMode == 'tenhou') {
    final dan = s.ptDan.clamp(1, 10);
    return '天凤段位 pt：半庄 +90/+45/0/−${15 * dan + 15}，东风 +60/+30/0/−${10 * dan + 10}';
  }
  return '点数 + 马：(点数−30000)/1000 + 20/10/−10/−20，头名 +20';
}

String tempLabel(double t) {
  if (t == 0) return '严格';
  if (t <= 0.15) return '接近严格';
  if (t <= 0.4) return '略带随机';
  if (t <= 0.7) return '较随机';
  return '很随机';
}

/// Loads the settings into a local copy; saves and uploads, keeping unsaved edits.
mixin SettingsEditor<T extends StatefulWidget> on State<T> {
  Settings? s;
  String? error;
  bool saved = false;

  void loadSettings() {
    App.reloadSettings().then((v) => setState(() => s = v.copy())).catchError((Object e) {
      setState(() => error = '无法连接后端：$e');
    });
  }

  Future<void> save(Settings next) async {
    setState(() {
      error = null;
      saved = false;
    });
    try {
      final fresh = await App.api.saveSettings(next);
      App.settings.value = fresh;
      setState(() {
        s = fresh.copy();
        saved = true;
      });
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => saved = false);
      });
    } catch (e) {
      setState(() => error = '保存失败：$e');
    }
  }

  /// Upload (or with null, reset) an asset; returns false on failure.
  Future<bool> upload(String name, {bool reset = false}) async {
    setState(() => error = null);
    try {
      Settings fresh;
      if (reset) {
        fresh = await App.api.deleteAsset(name);
      } else {
        final bytes = await pickImage();
        if (bytes == null) return false;
        final png = name.startsWith('avatar') ? await squareAvatar(bytes) : await scaledImage(bytes);
        fresh = await App.api.uploadAsset(name, png);
      }
      App.settings.value = fresh;
      setState(() => s?.json['assets'] = fresh.json['assets']);
      return true;
    } catch (e) {
      setState(() => error = '图片保存失败：$e');
      return false;
    }
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with SettingsEditor {
  @override
  void initState() {
    super.initState();
    loadSettings();
  }

  @override
  Widget build(BuildContext context) {
    final s = this.s;
    if (s == null) {
      return Shell(title: '设置', children: [error != null ? ErrorBox(error!) : Text('读取中…', style: TextStyle(color: C.w(0.5)))]);
    }
    void set(void Function() f) => setState(f);
    return Shell(
      title: '设置',
      maxWidth: 1100,
      overlay: Positioned(top: 96, right: 32, child: _SavePanel(saved: saved, onSave: () {
        final names = s.botNames;
        s.botNames = [for (var i = 0; i < 3; i++) (i < names.length ? names[i].trim() : '').isEmpty ? Settings.defaultBotNames[i] : names[i].trim()];
        save(s);
      })),
      children: [
        _section([
          _Field(
            label: '牌谱保存文件夹',
            value: s.logDir,
            mono: true,
            top: 0,
            onChanged: (v) => s.logDir = v,
          ),
          Hint('可以是绝对路径，或相对于项目目录的路径。当前实际位置：${s.logDirResolved}。牌谱列表直接读取这个文件夹，把 .json.gz 牌谱复制进去也会被识别。'),
          _label('默认对局长度'),
          Row(children: [
            for (final (k, l) in const [('hanchan', '半庄'), ('tonpuu', '东风')]) ...[
              SoftButton(label: l, selected: s.defaultLength == k, onPressed: () => set(() => s.defaultLength = k)),
              const SizedBox(width: 8),
            ],
          ]),
          _label('AI 思考时间（每次行动在此范围内随机，秒）'),
          Row(children: [
            SizedBox(width: 96, child: _NumberField(value: s.thinkMin, onChanged: (v) => s.thinkMin = v)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('到', style: TextStyle(color: C.w(0.5)))),
            SizedBox(width: 96, child: _NumberField(value: s.thinkMax, onChanged: (v) => s.thinkMax = v)),
          ]),
          const Hint('放弃鸣牌时不会停顿；立直后的摸切固定 0.3–1 秒。下一局开始生效。'),
          _label('pt 计算方式'),
          for (final (mode, label, desc) in const [
            ('score', '点数 + 顺位马', '(终局点数 − 30000)/1000 + 马 20/10/−10/−20，头名再 +20；东风、半庄相同'),
            ('tenhou', '天凤段位 pt（鳳凰卓）', '只看顺位：半庄 +90/+45/0/4位扣分，东风 +60/+30/0/4位扣分（约为半庄的 2/3）'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Choice(on: s.ptMode == mode, title: label, desc: desc, onTap: () => set(() => s.ptMode = mode)),
            ),
          if (s.ptMode == 'tenhou')
            Row(children: [
              Text('段位（决定 4 位扣分）', style: TextStyle(fontSize: 13, color: C.w(0.7))),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: s.ptDan.clamp(1, 10),
                isDense: true,
                dropdownColor: C.panel,
                underline: const SizedBox(),
                items: [for (var i = 0; i < 10; i++) DropdownMenuItem(value: i + 1, child: Text(danNames[i], style: const TextStyle(fontSize: 13)))],
                onChanged: (v) => set(() => s.ptDan = v ?? 7),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(ptRuleText(s), style: TextStyle(fontSize: 13, color: C.w(0.5)))),
            ]),
          const Hint('切换后，所有牌谱和数据里的 pt 都按新方式重新计算。'),
          const Hint('对局中的自动理牌 / 自动和牌 / 不吃碰杠 / 自动摸切，在对局画面左侧开关。', top: 16),
        ]),
        _section([
          const CardTitle('AI 程序'),
          _Field(
            label: 'AI 名称（显示为「${s.aiName.isEmpty ? 'AI' : s.aiName} 推荐」「${s.aiName.isEmpty ? 'AI' : s.aiName} 复盘」等）',
            value: s.aiName,
            hint: 'Mortal',
            width: 240,
            maxLength: 16,
            onChanged: (v) => set(() => s.aiName = v),
          ),
          _Field(label: 'AI 程序文件夹', value: s.botDir, mono: true, onChanged: (v) => s.botDir = v),
          const Hint('可以是绝对路径或相对项目目录的路径，需与 Akagi 的 Mortal bot 结构一致（含 model.py、权重等）。'),
          Text.rich(TextSpan(style: TextStyle(fontSize: 12, color: C.w(0.45)), children: [
            const TextSpan(text: '当前正在使用：'),
            TextSpan(text: s.botDirLoaded ?? '', style: TextStyle(color: C.w(0.65))),
            if (s.botDirResolved != null && s.botDirLoaded != null && s.botDirResolved != s.botDirLoaded)
              TextSpan(text: '（已改为 ${s.botDirResolved}，保存后重启程序生效）', style: TextStyle(color: C.gold)),
          ])),
        ]),
        _section([
          const CardTitle('AI 对手'),
          const Hint('名字、头像和温度都可以分别设置；名字从下一局开始生效。'),
          const Hint('温度控制出牌的随机度：0 时总是选 AI 认为最好的动作；调高后按概率抽选，越高越随机。设为 0.3 时，正好按「推荐」面板上显示的概率来选。座位每局随机分配。'),
          const SizedBox(height: 12),
          for (var i = 0; i < 3; i++) _botRow(s, i),
          Divider(color: C.w(0.1), height: 28),
          _Temp(
            label: 'AI 代打（AI 替你打）的温度',
            value: s.autoTemp,
            color: C.amber,
            onChanged: (v) => set(() => s.autoTemp = v),
          ),
          const Hint('头像会自动居中裁成正方形。「AI 提示」面板始终按严格（温度 0）的 Mortal 给出建议。', top: 10),
        ]),
        _section([
          const CardTitle('声音'),
          _Volume(
            label: '牌音（打牌、发牌）',
            value: s.soundTiles,
            onChanged: (v) => set(() => s.soundTiles = v),
            onPreview: (v) => Sound.clack(v),
          ),
          _Volume(
            label: '语音（吃、碰、杠、立直、荣和、自摸）',
            value: s.soundVoice,
            onChanged: (v) => set(() => s.soundVoice = v),
            onPreview: (v) => Sound.voice('human', 'riichi', v),
          ),
          const Hint('松开滑块时试听。'),
        ]),
        const Padding(padding: EdgeInsets.only(bottom: 20), child: SizedBox(width: 640, child: UpdateCard())),
        _section([
          const CardTitle('外观'),
          _label('主题'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in Skin.all) _Swatch(on: s.skin == k.id, title: k.name, onTap: () => pickSkin(k.id), child: _SkinPreview(k)),
          ]),
          const Hint('点一下马上换，不用保存。'),
          _label('桌布'),
          _Appearance(
            current: s.felt,
            presets: [
              ('theme', '跟随主题', RadialGradient(colors: [Skin.now.felt.$1, Skin.now.felt.$2]) as Gradient?, null),
              for (final e in felts.entries) (e.key, e.value.$1, RadialGradient(colors: [e.value.$2, e.value.$3]) as Gradient?, null),
            ],
            custom: App.assetUrl(s, 'felt'),
            onPick: (k) => set(() => s.felt = k),
            onUpload: () async {
              if (await upload('felt')) set(() => s.felt = 'custom');
            },
          ),
          _label('背景'),
          _Appearance(
            current: s.background,
            presets: [
              ('theme', '跟随主题', LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: Skin.now.page) as Gradient?, null),
              for (final e in backgrounds.entries) (e.key, e.value.$1, null, backgroundColor(e.key)),
            ],
            custom: App.assetUrl(s, 'background'),
            onPick: (k) => set(() => s.background = k),
            onUpload: () async {
              if (await upload('background')) set(() => s.background = 'custom');
            },
          ),
          Hint('图片保存在 ${s.assetDir}。主题和头像立即生效，其余设置点「保存」后生效。', top: 16),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 16), child: ErrorBox(error!)),
        ]),
      ],
    );
  }

  Widget _section(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: HCard(width: 640, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Text(text, style: TextStyle(fontSize: 13, color: C.w(0.7))),
      );

  Widget _botRow(Settings s, int i) {
    final names = s.botNames;
    final temps = s.botTemps;
    final name = i < names.length ? names[i] : Settings.defaultBotNames[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 200,
          child: AvatarPicker(
            settings: s,
            asset: 'avatar_ai${i + 1}',
            name: name.isEmpty ? Settings.defaultBotNames[i] : name,
            label: '头像',
            size: 52,
            onUpload: (reset) => upload('avatar_ai${i + 1}', reset: reset),
            onPreset: (url) => uploadPreset('avatar_ai${i + 1}', url),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _TextBox(
              value: name,
              hint: Settings.defaultBotNames[i],
              maxLength: 16,
              onChanged: (v) {
                final n = [...s.botNames];
                while (n.length < 3) {
                  n.add(Settings.defaultBotNames[n.length]);
                }
                n[i] = v;
                s.botNames = n;
              },
            ),
            const SizedBox(height: 8),
            _Temp(
              label: '温度',
              value: i < temps.length ? temps[i] : 0,
              color: C.emerald,
              onChanged: (v) => setState(() {
                final t = [...s.botTemps];
                while (t.length < 3) {
                  t.add(0);
                }
                t[i] = v;
                s.botTemps = t;
              }),
            ),
          ]),
        ),
      ]),
    );
  }

  /// A theme applies at once: saved by itself, the page's other edits stay unsaved.
  Future<void> pickSkin(String id) async {
    final before = App.settings.value;
    if (before == null) return;
    setState(() {
      error = null;
      s?.skin = id;
    });
    App.settings.value = before.copy()..skin = id;
    try {
      await App.api.saveSettings(App.settings.value!);
    } catch (e) {
      App.settings.value = before;
      setState(() {
        s?.skin = before.skin;
        error = '保存失败：$e';
      });
    }
  }

  /// A preset avatar goes the same way as an uploaded file: fetched, cropped, stored.
  Future<void> uploadPreset(String asset, String url) async {
    try {
      final bytes = await App.api.fetchBytes(url);
      final fresh = await App.api.uploadAsset(asset, await squareAvatar(bytes));
      App.settings.value = fresh;
      setState(() => s?.json['assets'] = fresh.json['assets']);
    } catch (e) {
      setState(() => error = '图片保存失败：$e');
    }
  }
}

class _SavePanel extends StatelessWidget {
  const _SavePanel({required this.saved, required this.onSave});
  final bool saved;
  final VoidCallback onSave;
  @override
  Widget build(BuildContext context) => Container(
        width: 160,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: C.b(0.6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: C.w(0.1)),
          boxShadow: [BoxShadow(color: C.shadow(0.5), blurRadius: 30)],
        ),
        child: Column(children: [
          SizedBox(width: double.infinity, child: Center(child: PrimaryButton(label: '保存设置', pill: true, onPressed: onSave))),
          const SizedBox(height: 8),
          Text(saved ? '已保存 ✓' : '修改后点此保存', style: TextStyle(fontSize: 12, color: saved ? C.emerald300 : C.w(0.45))),
          const SizedBox(height: 4),
          Text('主题和头像立即生效，无需保存', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.4, color: C.w(0.35))),
        ]),
      );
}

/// Avatar with 更换 / 恢复默认 and the preset avatars from the bot folder.
class AvatarPicker extends StatelessWidget {
  const AvatarPicker({
    super.key,
    required this.settings,
    required this.asset,
    required this.name,
    required this.label,
    required this.size,
    required this.onUpload,
    this.onPreset,
  });
  final Settings settings;
  final String asset, name, label;
  final double size;
  final void Function(bool reset) onUpload;
  final void Function(String url)? onPreset;

  @override
  Widget build(BuildContext context) {
    final uploaded = App.assetUrl(settings, asset) != null;
    final presets = settings.avatarPresets;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Avatar(url: App.avatarUrl(settings, asset), name: name, size: size, ring: true),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 14, color: C.w(0.7))),
          const SizedBox(height: 6),
          Row(children: [
            SoftButton(label: '更换', onPressed: () => onUpload(false)),
            if (uploaded) ...[
              const SizedBox(width: 4),
              TextButton(
                onPressed: () => onUpload(true),
                style: TextButton.styleFrom(foregroundColor: C.w(0.55), padding: const EdgeInsets.symmetric(horizontal: 8)),
                child: const Text('恢复默认', style: TextStyle(fontSize: 13)),
              ),
            ],
          ]),
          if (presets.isNotEmpty && onPreset != null) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 4, children: [
              for (final p in presets)
                Tooltip(
                  message: '预设头像',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => onPreset!(p),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Image.network(App.api.url(p).toString(), width: 24, height: 24, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ),
            ]),
          ],
        ]),
      ),
    ]);
  }
}

/// A text field that keeps its own controller (the value is only read at build time).
class _TextBox extends StatefulWidget {
  const _TextBox({required this.value, required this.onChanged, this.hint, this.mono = false, this.maxLength});
  final String value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final bool mono;
  final int? maxLength;
  @override
  State<_TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<_TextBox> {
  late final _c = TextEditingController(text: widget.value);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        onChanged: widget.onChanged,
        maxLength: widget.maxLength,
        style: TextStyle(fontSize: 14, fontFamily: widget.mono ? 'Consolas' : null),
        decoration: InputDecoration(hintText: widget.hint, counterText: ''),
      );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, required this.onChanged, this.mono = false, this.hint, this.width, this.maxLength, this.top = 14});
  final String label, value;
  final double top;
  final ValueChanged<String> onChanged;
  final bool mono;
  final String? hint;
  final double? width;
  final int? maxLength;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 13, color: C.w(0.7))),
          const SizedBox(height: 6),
          SizedBox(width: width, child: _TextBox(value: value, onChanged: onChanged, mono: mono, hint: hint, maxLength: maxLength)),
        ]),
      );
}

class _NumberField extends StatelessWidget {
  const _NumberField({required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;
  @override
  Widget build(BuildContext context) => _TextBox(
        value: value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value',
        onChanged: (t) {
          final v = double.tryParse(t);
          if (v != null) onChanged(v.clamp(0, 30));
        },
      );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.on, required this.title, required this.desc, required this.onTap});
  final bool on;
  final String title, desc;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: on ? C.emerald500.withValues(alpha: 0.2) : C.w(0.05),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: on ? C.emerald : C.w(0.1))),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: SizedBox(
              width: double.infinity,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 14)),
                Text(desc, style: TextStyle(fontSize: 12, color: C.w(0.5))),
              ]),
            ),
          ),
        ),
      );
}

class _Temp extends StatelessWidget {
  const _Temp({required this.label, required this.value, required this.onChanged, required this.color});
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [
          Text(label, style: TextStyle(fontSize: 13, color: C.w(0.75))),
          const Spacer(),
          Text(value.toStringAsFixed(2), style: const TextStyle(fontSize: 13, fontFeatures: tabular)),
          const SizedBox(width: 8),
          Text(tempLabel(value), style: TextStyle(fontSize: 13, color: C.w(0.5))),
        ]),
        const SizedBox(height: 8),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(activeTrackColor: color, thumbColor: color),
          child: Slider(value: value.clamp(0, 1), divisions: 20, onChanged: onChanged),
        ),
      ]);
}

class _Volume extends StatelessWidget {
  const _Volume({required this.label, required this.value, required this.onChanged, required this.onPreview});
  final String label;
  final double value;
  final ValueChanged<double> onChanged, onPreview;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(children: [
          Row(children: [
            Text(label, style: TextStyle(fontSize: 13, color: C.w(0.7))),
            const Spacer(),
            Text(value == 0 ? '关' : '${(value * 100).round()}%', style: TextStyle(fontSize: 13, color: C.w(0.55), fontFeatures: tabular)),
          ]),
          const SizedBox(height: 8),
          Slider(value: value.clamp(0, 1), divisions: 20, onChanged: onChanged, onChangeEnd: onPreview),
        ]),
      );
}

/// Preset swatches + a custom-image swatch, for the table cloth or the background.
class _Appearance extends StatelessWidget {
  const _Appearance({required this.current, required this.presets, required this.custom, required this.onPick, required this.onUpload});
  final String current;
  final List<(String, String, Gradient?, Color?)> presets; // key, label, gradient | colour
  final String? custom;
  final ValueChanged<String> onPick;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (k, label, g, c) in presets)
            _Swatch(
              on: current == k,
              title: label,
              onTap: () => onPick(k),
              child: Container(
                width: 56,
                height: 40,
                decoration: BoxDecoration(gradient: g, color: c, borderRadius: BorderRadius.circular(4), border: Border.all(color: C.w(0.15))),
              ),
            ),
          _Swatch(
            on: current == 'custom',
            title: '自定义图片',
            onTap: () => custom != null ? onPick('custom') : onUpload(),
            child: custom != null
                ? ClipRRect(borderRadius: BorderRadius.circular(4), child: Image.network(custom!, width: 56, height: 40, fit: BoxFit.cover))
                : Container(
                    width: 56,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: C.w(0.1), borderRadius: BorderRadius.circular(4)),
                    child: const Text('＋', style: TextStyle(fontSize: 18)),
                  ),
          ),
        ]),
        const SizedBox(height: 8),
        LinkText('上传图片…', onTap: onUpload),
      ]);
}

/// A theme in small: its backdrop, table, accent and a tile's back.
class _SkinPreview extends StatelessWidget {
  const _SkinPreview(this.skin);
  final Skin skin;
  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(128, 76), painter: _SkinPainter(skin));
}

class _SkinPainter extends CustomPainter {
  const _SkinPainter(this.skin);
  final Skin skin;
  @override
  void paint(Canvas c, Size size) {
    c.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)));
    BackdropPainter(skin).paint(c, size);
    final table = RRect.fromRectAndRadius(const Rect.fromLTWH(26, 10, 92, 56), const Radius.circular(8));
    c.drawRRect(table, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: skin.rim).createShader(table.outerRect));
    final felt = table.deflate(4);
    c.drawRRect(felt, Paint()..shader = RadialGradient(radius: 0.9, colors: [skin.felt.$1, skin.felt.$2]).createShader(felt.outerRect));
    for (var i = 0; i < 3; i++) {
      final t = RRect.fromRectAndRadius(Rect.fromLTWH(50.0 + i * 15, 30, 13, 19), const Radius.circular(2.5));
      c.drawRRect(t, Paint()..color = i == 1 ? skin.back.$1 : const Color(0xFFFAFAF8));
    }
    for (var i = 0; i < 3; i++) {
      final b = RRect.fromRectAndRadius(Rect.fromLTWH(7, 14.0 + i * 12, 12, 5), const Radius.circular(3));
      c.drawRRect(b, Paint()..color = i == 0 ? skin.accentMid : skin.ink.withValues(alpha: 0.3));
    }
  }

  @override
  bool shouldRepaint(_SkinPainter old) => old.skin != skin;
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.on, required this.title, required this.onTap, required this.child});
  final bool on;
  final String title;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
        color: on ? C.emerald500.withValues(alpha: 0.2) : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: on ? C.emerald : C.w(0.1), width: on ? 2 : 1)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(children: [child, const SizedBox(height: 4), Text(title, style: TextStyle(fontSize: 12, color: C.w(0.75)))]),
          ),
        ),
      );
}
