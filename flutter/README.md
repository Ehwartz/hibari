# Hibari 桌面界面（Flutter）

用 Flutter 重写的前端，替代浏览器里的网页版。程序启动时在后台拉起 Python 后端（`uvicorn backend.server.app:app`，随机本地端口），通过 HTTP / WebSocket 通信，关闭窗口时停掉后端；后端也会监视程序进程（`HIBARI_PARENT_PID`，见 `backend/server/parent.py`），程序被强制结束时自行退出。

迁移分阶段进行，网页版保留到功能追平：

| 阶段 | 内容 | 状态 |
|---|---|---|
| 1 | 框架、后端启动、API、主页、设置、用户 | 完成 |
| 2 | 牌谱列表、回放、复盘 | 完成 |
| 3 | 开始对局、AI 代打批量、对局（出牌、鸣牌、立直、和牌、结算、退出保存）、辅助（同牌高亮、听牌、振听、铳率、铳牌、别家听牌、进张分析）、牌音和语音 | 完成 |
| 4 | 练习、题目、数据 | |
| 5 | 打包、CI、更新流程，删除网页版和 Chrome 启动器 | |

还没迁移的页面会提示在浏览器里打开网页版的同一页（连的是同一个后端）。

界面开关（辅助、自动理牌等）保存在数据目录的 `ui.json`。牌音由程序合成，语音用 `frontend/src/assets/voice/` 里的片段（第 5 阶段移进 Flutter 工程）。

## 运行

需要 Flutter（Windows 桌面构建要求 VS 2022 Build Tools 的 C++ 工作负载），以及仓库根目录里已经 `uv sync` 好的 `.venv`：

```sh
cd flutter
flutter run -d windows                    # 调试运行
flutter build windows --release           # 构建 build/windows/x64/runner/Release/hibari.exe
```

程序从自身所在位置向上找含 `backend/server/app.py` 的目录作为程序目录，Python 优先用发布包里的 `runtime/python`，其次用 `.venv`（Windows 上用 `pythonw`，不弹控制台）。后端输出写到数据目录的 `server.log`（`HIBARI_DATA` 或 `data/`）。

参数：

- `--backend <url>`：不启动后端，连到已经在运行的后端（例如 `uv run uvicorn backend.server.app:app --port 8000` 后用 `--backend http://127.0.0.1:8000`）。
- `--page <路径>`：打开指定页面（`/`、`/settings`、`/logs`、`/replay/<牌谱 id>?frame=<步>&autoreview` …）。
- `--shot <png> [--wait 毫秒] [--scroll 像素]`：加载后截图并退出。在 Git Bash 里传以 `/` 开头的参数要设 `MSYS_NO_PATHCONV=1`。

## 结构

| 位置 | 内容 |
|---|---|
| `lib/main.dart` | 启动画面、后端启动、页面路由、退出时停后端、截图 |
| `lib/app/backend.dart` | 找程序目录和 Python，启动 / 连接 / 停止后端 |
| `lib/app/api.dart` | `/api` 客户端和数据类型（对应 `frontend/src/lib/api.ts`） |
| `lib/app/app_state.dart` | 全局状态：后端、设置、当前页面；资源与头像地址 |
| `lib/app/theme.dart` | 颜色、字体、桌布和背景预设 |
| `lib/ui/` | 侧边栏框架、卡片和按钮等通用组件、牌的组件、图片裁剪缩放 |
| `lib/pages/` | 各页面；回放是 `replay_page.dart`（点击 / 右键 / 滚轮 / ← → 单步，↑ ↓ 换局，空格播放）和 `review_drawer.dart`（复盘摘要） |
| `lib/table/` | 2D 牌桌：`state.dart` 按事件重建状态（每张牌有固定 id），`layout.dart` 算每张牌的位置，`table_view.dart` 绘制（牌、桌布、中控台、复盘标注、鸣牌喊声），`table_widget.dart` 是带动画的牌桌组件，`describe.dart` 是事件和动作的文字；`replay_prototype.dart.txt` 是原型的主程序，作参考 |

牌面和 logo 暂时直接读取 `frontend/public`（发布包里是 `frontend/dist`），删除网页版时再移入本项目的资源。

所有依赖都钉在发布满两周的版本上（见 `pubspec.yaml` 的 `dependency_overrides`）。`file_selector` 含原生插件，Windows 上构建需要开启开发者模式（插件用符号链接）。
