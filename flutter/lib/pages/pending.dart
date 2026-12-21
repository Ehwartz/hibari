// Pages not moved to this app yet: say so, and offer the web version (same backend).
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../ui/shell.dart';
import '../ui/widgets.dart';

class PendingPage extends StatelessWidget {
  const PendingPage({super.key, required this.title, required this.webPath, this.phase});
  final String title, webPath;
  final String? phase;

  @override
  Widget build(BuildContext context) => Shell(title: title, children: [
        EmptyState(
          title: '「$title」还在迁移中',
          text: '新界面会分阶段替换网页版${phase != null ? '，这一页在「$phase」阶段完成' : ''}。现在可以先在浏览器里打开网页版的这一页，它连的是同一个后端。',
          action: '在浏览器中打开',
          onAction: () => App.openWeb(webPath),
        ),
      ]);
}
