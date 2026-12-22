# Hibari 雲雀 — Architecture & Plan

A Riichi Mahjong (4-player) training app: one human plays against three
Mortal AIs, every game is recorded, and the human's decisions are reviewed
against Mortal afterwards.

This is a living document. Update the **Status** and **Decision log**
sections as milestones land.

---

## 1. Goals

- Play 4p riichi mahjong vs 3 Mortal bots. Hanchan (East+South) by default;
  tonpuusen and rule variants configurable.
- Persist every game: results, per-round outcomes, full game log (牌谱).
- Replay any game turn by turn.
- Review: compare each human decision with Mortal's Q-values (agreement
  rate, top-3 suggestions, worst mistakes).
- Stats dashboard: win / deal-in / riichi / call rates, average placement,
  average hand value, trends over time.
- Later: live hints toggle, "what to discard" drills generated from past
  mistakes, desktop packaging.

Non-goals (for now): online multiplayer, 3-player mahjong, training new
models.

## 2. Tech stack

| Layer | Choice | Why |
|---|---|---|
| Backend / engine | Python 3.12, FastAPI, WebSocket | Mortal is Python + PyTorch + a Python extension (`libriichi`); in-process calls are simplest |
| Scoring (yaku/fu/han/points) | [`mahjong`](https://pypi.org/project/mahjong/) | Mature, avoids re-implementing scoring |
| Frontend | Flutter desktop app (Dart, `flutter/`); the table is one `CustomPainter` | Native window on all three OS, no browser; smooth custom drawing (§6b) |
| Tile art | [FluffyStuff/riichi-mahjong-tiles](https://github.com/FluffyStuff/riichi-mahjong-tiles) (SVG, public domain) | Free, clean |
| Storage | A folder of game logs (`.json.gz`, mjai format) + JSON files; no database (§7) | Single-user, zero config; mjai logs are directly consumable by Mortal and libriichi `Stat` |
| Env / deps | `uv` | Pins Python 3.12 and the CPU PyTorch index |
| Packaging | Portable folder: the Flutter app + a bundled CPython for the backend (§10b) | No installer, no external services |

Why not C++: the heavy parts (NN inference in PyTorch, game-state encoding
in Rust `libriichi`) are already native. Engine logic in Python costs
microseconds per step; the human takes seconds. For bulk self-play, batch
inference / ONNX / multiprocessing come before any rewrite.

## 3. Repository layout

```
hibari/
├── docs/ARCHITECTURE.md      # this file; docs/TODO.md: planned features
├── pyproject.toml            # uv project (Python 3.12, CPU torch)
├── mjbot_mortal/             # vendored Mortal bot — treat as read-only
├── backend/
│   ├── mortal/               # thin adapter around mjbot_mortal (path setup, Bot factory)
│   ├── engine/               # game engine (rules, wall, state machine, scoring)
│   ├── agents/               # Agent interface: MortalAgent, HumanAgent
│   ├── server/               # FastAPI app, WebSocket sessions
│   ├── storage/              # settings, log folder, stats, drill results
│   └── analysis/             # Mortal review, stats
├── flutter/                  # desktop app (table, play, replay, review, drills, stats, settings)
├── scripts/                  # release build, update hand-off and updater, dev scripts (smoke tests, self-play)
├── tests/                    # pytest
├── train_mortal/             # training new Mortal models (§10c)
└── data/                     # runtime: settings, logs, assets (gitignored)
```

## 4. Mortal integration

`mjbot_mortal/` is the Akagi v3 packaging of Mortal:

- `model.py` builds the network from `mortal.pth` once (module-level cache)
  and exposes `load_model(seat) -> libriichi.mjai.Bot`. All bots share one
  engine (stateless in eval mode).
- `libriichi.mjai.Bot.react(event_json: str, can_act=True) -> str | None`
  takes **one** mjai event at a time and returns an action JSON when it is
  the bot's turn to act. The action's `meta` contains `q_values`,
  `mask_bits`, etc.
- `_libriichi_loader.load()` picks the prebuilt extension for the running
  Python minor version / OS (`libriichi/libriichi-3.12-x86_64-pc-windows-msvc.pyd`).
  The Python version must be 3.10–3.12; the project uses 3.12.
- `libriichi.state.PlayerState(seat)` tracks a seat's view of the game and
  validates events — used as a rule **referee** for our engine and as a
  source of legal actions / shanten.
- `meta_show.py` turns `q_values` + `mask_bits` into a top-K list with
  probabilities — reused by the review feature.
- Online inference (`ot_settings.json`) must stay `online: false`;
  `backend/mortal` forces it off after import.

We do **not** use `bot.py`'s stdin/stdout subprocess loop; the backend
imports `model` in-process through `backend/mortal/`:

```python
from backend import mortal
bot = mortal.load_bot(seat)            # libriichi.mjai.Bot
ps = mortal.new_player_state(seat)     # libriichi.state.PlayerState
lib = mortal.libriichi()               # the whole extension module
engine = mortal.get_engine()           # shared MortalEngine (for arena)
```

### libriichi API surface (verified in M0)

| Module | Contents | Use in this project |
|---|---|---|
| `mjai.Bot(engine, player_id)` | `.react(event_json) -> str \| None` | AI players, review |
| `state.PlayerState(player_id)` | `.update(event_json) -> ActionCandidate`, `.validate_reaction(...)`, `.tehai`, `.shanten`, `.waits`, `.at_furiten`, `.last_cans`, chi/pon/kan candidates | Engine referee, human legal actions, hints |
| `state.ActionCandidate` | `can_discard`, `can_chi_low/mid/high`, `can_pon`, `can_daiminkan`, `can_ankan`, `can_kakan`, `can_riichi`, `can_tsumo_agari`, `can_ron_agari`, `can_ryukyoku`, `can_pass`, `target_actor` | Building the human action bar |
| `stat.Stat` | `.from_dir(dir, player_name)`, `.from_log(...)`; ~100 metrics (agari / houjuu / riichi / fuuro rates, avg rank, avg points, …) | Stats dashboard — no need to write our own |
| `arena.OneVsThree` / `TwoVsTwo` | Rust self-play: `py_vs_py(challenger, champion, (seed, key), seed_count)`; each seed = 4 hanchan (seat rotation); writes `.json.gz` mjai logs to `log_dir` | Reference logs / fixtures for engine tests |
| `dataset` | `GameplayLoader`, `Grp` (training-data loaders) | Not needed |

Notes:
- Arena logs are full (unmasked) mjai, one event per line. `hora` events
  only have `deltas` and `ura_markers` — **no yaku / han / fu**. Our engine
  must compute those itself (with `mahjong`) for the UI and DB.
- `Stat.from_dir` matches by player name; give the human a unique name in
  `start_game.names`.
- Performance (CPU, no GPU): arena self-play ≈ 18 s per hanchan with batched
  inference; a single `Bot.react` decision is fast enough for interactive
  play.

License: Mortal is AGPL-3.0. Fine for personal use; if this app is ever
distributed, the whole app must be AGPL-compatible (or move Mortal back
behind a subprocess boundary, as Akagi does).

## 5. Engine design

The engine (`backend/engine/`) is the authoritative state machine and the
only producer of events. Its output is a stream of **mjai events**, which is
also the log format.

| File | Role |
|---|---|
| `tiles.py` | mjai tile strings, 34-kinds, dora lookup, 136-id conversion for `mahjong` |
| `rules.py` | `Rules`: length, start / target points, uma, tobi, agari-yame, extension, sanchahou |
| `wall.py` | Seeded shuffle; dead wall (5 dora, 5 ura, 4 rinshan) |
| `state.py` | `KyokuState.apply(event)`: full-information state of one kyoku (hands, melds, rivers, riichi / ippatsu / double riichi, kan owners, pao, tiles left, claimable tile) |
| `scoring.py` | `evaluate_hora` (yaku / han / fu / deltas incl. honba, deposits, pao), tenpai payments, nagashi mangan |
| `game.py` | `Game.play()` generator: the turn loop, call resolution, abortive draws, game end |
| `driver.py` | `run_game(game, agents)` synchronous driver (self-play, tests) |
| `replay.py` | Read / write `.json.gz` logs; replay through `KyokuState` and re-score |

### Generator protocol

```python
gen = Game(rules, seed).play()
prompt = next(gen)                    # Prompt(event, need={seat: ActionCandidate})
while True:
    actions = {seat: ... for seat in prompt.need}
    prompt = gen.send(actions)        # StopIteration at end_game
```

Every event is yielded exactly once, so a driver forwards the whole stream to
all agents (masked per seat with `mask_event`). The same engine can be driven
synchronously (self-play) or from an async WebSocket handler (M2) without
changes.

### Legality: libriichi as referee

The engine keeps four `libriichi.state.PlayerState` referees, each fed that
seat's masked view. Who may act after an event (`need`) comes from their
`ActionCandidate`s, and every reply goes through `validate_reaction`;
illegal replies raise `IllegalAction`. This gives Tenhou-exact legality
(furiten, kuikae, riichi wait-preserving kans, kyuushu, …) for free, and the
human player in M2 gets the same candidates for the action bar.

**Gap found 2026-10-27:** `validate_reaction` only checks that a discarded
tile is in the hand. It accepts any discard after riichi, a riichi
declaration discard that breaks tenpai, and kuikae. Mortal never tries
these, so the arena never needed the checks. `backend/engine/legality.py`
(`discard_error`) enforces them in both the engine and `legal_actions`.
A wait for the fifth copy of a tile (7p 9p with 8p in your own closed kan)
is tenpai, for riichi and at a draw, unless all four copies are in the
concealed hand (`scoring.waits`; Tenhou, and what libriichi offers).
Ankan / kakan options come from libriichi's `ankan_candidates()` /
`kakan_candidates()`, which respect riichi.

Hand-level rules are therefore fixed to Tenhou's (3 red fives, kuitan,
atozuke, no double yakuman, kazoe yakuman). `Rules` only covers game-level
options.

### Event ordering (mirrors libriichi's arena)

- ankan → `dora` → rinshan `tsumo`
- daiminkan / kakan → rinshan `tsumo` → [actor decides] → `dora` → `dahai`.
  The new dora is flipped only right before the kan player's next discard
  (or ankan), so it does **not** count for a rinshan kaihou or a chankan.
  A kakan made while that dora is still pending flips it before the next
  rinshan draw. The `dora` event gives no one a decision.
- A kakan ends ippatsu only at the rinshan draw, so a chankan can have it.
  An ankan ends it at once; kokushi cannot ron an ankan (both as Tenhou).
- `reach` → `dahai` (same actor) → [ron check] → `reach_accepted` → calls
- Call priority: ron > pon / daiminkan > chi. Triple ron aborts the hand.
- Multi-ron: `hora` events in seat order from the discarder; honba and
  deposits go to the first only.
- Abortive draws: kyuushu kyuuhai, suufon renda, suucha riichi, suukaikan,
  sanchahou → `ryukyoku` with `reason` and zero deltas; dealer stays.

### Log extensions

Events are standard mjai plus a few extra fields (libriichi ignores unknown
fields; `PlayerState` and `Stat` both verified):

- `start_game.seed: [seed, 0]` — wall reproducible from the seed
- `hora.pai / tehai / han / fu / yaku / scores` (`tehai`: the winner's revealed
  concealed tiles, without the winning tile)
- `ryukyoku.reason / tenpai / tehais` (`tehais`: revealed hands of tenpai
  players, `null` for the others)
- `end_game.scores` (after leftover deposits go to the top player)

### Game end (Tenhou-style)

At the end of each kyoku in all-last or later: tobi ends the game; the dealer
continues on a win / tenpai unless they are top with ≥ target (agari-yame);
otherwise the game ends once someone has ≥ target, or at the hard limit
(West 4 for hanchan, South 4 for tonpuu, with extension). Abortive draws
always continue. Rank ties break by seat order.

### Verification

- `tests/fixtures/arena/`: 13 libriichi arena logs. Replaying them through
  `KyokuState` + `scoring` reproduces every `hora` / `ryukyoku` delta
  (504 wins and 80 draws in the full reference set, incl. double ron).
- Hand-made cases for paths the arena rarely hits: pao, nagashi mangan,
  tenpai payments, double riichi + ippatsu + ura.
- Fuzzing: `SimpleAgent` (shanten-greedy, random calls / kans) plays full
  hanchan in ~0.6 s each; Mortal ×4 ≈ 27 s per hanchan on CPU.

### Edge rules (verified 2026-10-27)

Checked against libriichi's arena source (`libriichi/src/arena/board.rs`)
and Tenhou's rules; covered by tests:

- **Kan dora timing**: as above (`test_kan_dora_timing`).
- **Pao** (daisangen / daisuushii): the whole hand value counts, composite
  yakuman included. On tsumo the liable player pays all of it plus the
  honba. On ron the liable player and the discarder split it half and half,
  and the liable player pays the honba.
- **Nagashi mangan**: broken by your own non-yaochu discard or by another
  player calling one of your discards; your own calls and ankan don't
  matter. Paid like a mangan tsumo with no honba, replaces the tenpai
  payments; deposits stay; the dealer stays only if tenpai.
- **Tenpai at an exhaustive draw**: waiting only on a tile you already hold
  all 4 of is noten (same as libriichi's `shanten()`).

### mjai event cheat-sheet

```
start_game{names,id} → start_kyoku{bakaze,dora_marker,kyoku,honba,kyotaku,oya,scores,tehais}
tsumo{actor,pai} / dahai{actor,pai,tsumogiri}
chi|pon{actor,target,pai,consumed} / daiminkan{actor,target,pai,consumed}
ankan{actor,consumed} / kakan{actor,pai,consumed} / dora{dora_marker}
reach{actor} / reach_accepted{actor}
hora{actor,target,deltas,ura_markers} / ryukyoku{deltas}
end_kyoku / end_game
```

## 6. Agents & server

```python
class Agent(Protocol):
    def react(self, event: dict) -> dict | None: ...   # one event in, maybe an action out
```

- `MortalAgent` (`backend/agents/mortal_agent.py`): wraps a
  `libriichi.mjai.Bot`. In the server, inference will run in a thread pool so
  the event loop is not blocked.
- `SimpleAgent` (`backend/agents/simple_agent.py`): fast rule-based agent
  for engine fuzzing, no neural net.
- `HumanAgent`: pushes the (masked) event + legal actions to the app over
  WebSocket and awaits the reply.
- Server (`backend/server/`, M2):
  - `POST /api/games` `{length, seed?, player_name?, hints?}` → `{game_id, seed}`
  - `GET /api/games/{id}` → `{finished, scores}`
  - `WS /api/games/{id}/ws`, play (message format in `session.py`).
  - Planned for later milestones: `GET /api/games` (list), `GET /api/games/{id}/log`,
    `GET /api/games/{id}/review`, `GET /api/stats`.
- `GameSession`: drives `Game.play()` in an asyncio task. Bots, plus a
  shadow Mortal in the human's seat for hints, run in `asyncio.to_thread`.
  When the human may act, the message carries `actions` (from
  `legal_actions`) and `hint`; the reply must be one of those actions,
  anything else gets a non-fatal `error`. If another player wins on a tile
  the human could only chi / pon / kan, the human is not asked: ron comes
  first whatever they pick. The same when another player pons / kans a tile
  the human could only chi. If they could win too, they are asked, with no
  sign of the other win. Bots get a simulated thinking time
  (`think`, default uniform 1–3 s) before their
  decisions take effect. Passing on a call is instant, so a pause never
  reveals a possible call; a forced tsumogiri after riichi takes 0.3–1 s. Every message is kept in
  `history`; a (re)connecting client gets all of it again with
  `replay: true`, except the still-pending decision. The full log is saved
  to `data/games/{id}.json.gz` at the end. Sessions live in memory only, so
  a server restart loses running games.
- Client pacing: the app queues messages and plays them back with
  per-event delays (discard animation, opponent draws, calls). It stops at
  decisions and at round results until the player acts, and skips delays
  for `replay` messages. After an accepted riichi, a forced tsumogiri is
  played automatically. Right click passes on a call, or tsumogiris on your
  own turn (which also skips riichi). It does nothing when a win is offered.
  立直 first lights the tiles it can be declared with (`riichi` in the
  message); 取消 or a right click takes it back. Only the picked tile sends
  `reach`, and the discard follows by itself.
- Auto settings (left panel, kept in `data/ui.json`, like Mahjong Soul):
  自动理牌 (on by default; when off, kept tiles go to the right end and the
  hand can be rearranged by drag & drop; the drawn tile joins after the next
  discard; the order lives in the client's table state), 自动和牌,
  不吃碰杠 (never skips ron), 自动摸切 (skips riichi / ankan; not when a win
  is offered). A single legal discard, e.g. after riichi, is always played
  automatically. The client keeps hands in arrangement order; sorting is a
  display choice (`arrange`).
- Calls, riichi and wins show a banner (吃 碰 杠 立直 荣 自摸, with the
  player's name) sweeping in on the actor's side, with longer pauses (calls 1.1 s, riichi 1 s, win 1.4 s
  before the result), so there is time to react.
- The drawn-tile slot always takes space, so a hand doesn't shift on draw
  or discard; only calls change its layout.
- Opponents' hands are treated as unordered: a hand discard animates from a
  random slot, so the position carries no information. A sorted layout
  would leak the tile, which is the classic 手出し位置 read. Review shows
  hands sorted.

### Platforms

Everything except launching and packaging is portable: the backend, the
engine, the UI, and libriichi, which ships prebuilt for py3.10–3.12 on
win-x64, linux-x86_64 and macOS x86_64 / arm64. torch 2.8 has no Intel-Mac
wheels, so the supported targets are Windows x64, Linux x86_64 and Apple
Silicon macOS. Mortal's prebuilt Linux libriichi needs glibc 2.39+
(Ubuntu 24.04, Debian 13, Fedora 40); older distros would need libriichi
rebuilt from Mortal's Rust sources. CI found this on ubuntu-22.04. `uv.lock` already resolves torch for all three (the CPU
index on Windows / Linux, PyPI on macOS).

- The app is a Flutter desktop build per OS (`flutter build windows|linux|macos`). It starts
  the backend itself (`flutter/lib/app/backend.dart`): the bundled `runtime/python` or the
  checkout's `.venv`, on a free local port, with `HIBARI_PARENT_PID` so the backend also exits
  when the app is killed (`backend/server/parent.py`). Linux needs GTK 3, and GStreamer for
  sound (audioplayers); macOS builds a non-sandboxed `Hibari.app` (it starts Python and listens
  on localhost).
- Entry points in a checkout are `start.cmd` / `dev.cmd` (Windows) and `start.sh` / `dev.sh`
  (Linux and macOS). `start.*` builds the app the first time and starts it; `dev.*` runs it in
  debug mode (`dev.sh` also runs the backend with auto-reload and attaches the app with
  `--backend`). `.gitattributes` keeps the shell scripts LF and the batch files CRLF. The shell
  scripts are committed executable.
- CI runs the whole suite, `flutter analyze` / `flutter test`, and a packaged smoke test on
  real Linux and macOS runners.

### Preset avatars

Image files in the bot folder's `*avatars` subfolders (for example
`mjbot_mortal/saki_avatars/`) are preset avatars, listed by
`storage.avatar_presets`. Settings carry their URLs as `avatar_presets`,
and `GET /api/avatar-presets/<dir>/<file>` serves only listed files.

- AI-A/B/C without an uploaded avatar show presets 1–3 (`App.avatarUrl` in
  `flutter/lib/app/app_state.dart`).
- Every avatar picker shows the presets as thumbnails. Picking one fetches
  it and uploads it like a chosen file (square crop).
- The presets are third-party artwork. Like the weights, they are
  git-ignored and travel with them: `build_release` copies them when it
  includes the weights, and `add_weights` adds them too.

### Logo and icons

The logo is a teal skylark (雲雀) gliding over a light-blue cloud on a
mahjong tile; the one-bamboo tile traditionally shows a bird.
`flutter/assets/logo/` holds the full design (`hibari.svg`) and a
simplified one for 32 px and below (`hibari-small.svg`: no cloud, eye or
wing line, bigger bird), each also on a square canvas (`*-square.svg`).
The sidebar shows `hibari-small.svg` next to 雲雀 Hibari.

`scripts/make_icons.py` renders PNGs from the SVGs with a headless Chromium
browser (a developer tool only; the app needs no browser). Each size is
drawn from the vector source, with the simplified design up to 32 px. It
writes `scripts/release/icons/` and the Flutter project's icons:

- `hibari.ico` (PNG entries 16–256): the Flutter Windows app icon
  (`flutter/windows/runner/resources/app_icon.ico`), and compiled into the
  `Hibari.exe` starter with `csc /win32icon`;
- the macOS `AppIcon.appiconset` PNGs (16–1024) and `hibari.icns`;
- `hibari-256.png`, shipped as `hibari.png` in the Linux package.

These outputs are committed, so CI needs no rendering step.

### Same-tile highlight and 进张分析

These aids were built in the web version first and ported to the Flutter app
with the same behaviour. The analysis is in `flutter/lib/table/aids.dart`
(waits, furiten, deal-in risk, ron waits, ukeire), the switches in
`flutter/lib/app/prefs.dart` (`data/ui.json`), the menus and windows in
`flutter/lib/pages/table_ui.dart`, and the marks are drawn by the table
painter (`flutter/lib/table/table_view.dart`).

- **同牌高亮**: the table reports the tile under the mouse, and every tile of
  the same kind (red fives included) in the rivers and melds gets a tint,
  distinct from the gold hint highlight. On by default, shared by the game
  page and the replay viewer (see 辅助 menu below). Replay analyses your own
  view at that step.
- **进张分析**: `POST /api/ukeire {hand, visible}` (`backend/analysis/ukeire.py`)
  works with the `mahjong` library's shanten (chiitoitsu and kokushi from
  13 tiles). With 3n+2 tiles it returns one option per discard kind; with
  3n+1 tiles, the hand itself. Each option lists the draws that lower the
  shanten, with 4 minus the visible copies left. `visible` is counted on the
  client (`visibleCounts`): rivers without the called tiles, every meld (a
  kan counts all four) and the dora indicators. `UkeireDialog` is a
  centered, scrollable window sorted by shanten and then total acceptance.
  It recomputes whenever your hand or the visible tiles change, and closes
  with Esc or a click outside.
- **辅助 menu** (`AidMenu`): 同牌高亮, 听牌提示, 振听提示 and 铳率.
  These are one set of switches in `data/ui.json`, shared by the game page
  and the replay viewer. Each
  header has 「AI 提示」, the 辅助 button (with the count of switches on) and
  进张分析. The replay adds its own 铳牌, 别家听牌, 明牌 and 摸切明暗 below a
  divider in the same menu.
- **Marks on a tile** are drawn with the tile, so they lift with it on
  mouse-over and cover the face plus the edge:
  - `mark`: same-tile highlight, blue tint;
  - `deal`: 铳牌, red tint;
  - `wait`: 听牌提示, green edge;
  - `highlight`: AI hint, gold.
  Each colour has one meaning: gold is the AI, blue the same tile, green
  tenpai, red deal-in, white you.
- **听牌提示 / 振听** (`ownWaits`): it asks `/api/ukeire` for your
  concealed hand with nothing counted as visible. This way a wait stays a
  wait even when all copies are out, which furiten needs. `left` is counted
  on the client.
  - With 3n+2 tiles, every discard that leaves the hand tenpai gets its
    waits. `TileInfo.waits` gives the tile a green edge, and hovering shows
    the wait tiles with the copies left (0 in red). In a game this applies only
    to discardable tiles; in a replay after riichi, only to the drawn tile.
    `furitenAfter` adds a red 振听 tag to that window when a resulting wait is
    already in your river, or is the tile being discarded.
  - With 3n+1 tiles, `isFuriten` checks three cases:
    - a wait in your own river (舍张);
    - a wait let pass since your last discard (同巡);
    - a wait let pass since your riichi (立直后).
  - The newest discard is not counted while it can still be ronned
    (`turn === null` until the next draw).
  - While waiting, the table shows a box above the left end of
    your hand, with 「听」 and the wait tiles with the copies left. It turns red
    with 「振听」 when furiten. Without 听牌提示, only a red 振听 badge is
    shown. The box is anchored to the hand's left end, so melds and draws don't
    move it.
- **铳牌 and 别家听牌** (replay, `ronInfo`,
  `backend/analysis/ron_waits.py`): they work on the open table, since they
  need every hand.
  - 别家听牌: each waiting AI gets a 「听」 button (「振听」 in red) hanging below
    its avatar card. It opens a small window with the wait tiles and the copies
    left, as that player sees them. Tiles without a yaku are faded, since they
    can only be won by tsumo. The button is absolute, so the avatar doesn't
    move.
  - One `POST /api/ron_waits` call sends each seat's concealed tiles, melds,
    riichi and seat wind. It returns, per seat, `waits` (every tile that
    completes the hand) and `ron` (those with a yaku, scored by the `mahjong`
    library as a ron with riichi and the winds; situational yaku are left out).
  - A seat is a threat when it is not furiten (`isFuriten` on all its waits).
  - Tiles of its `ron` kinds in any other hand get the red tint: yours always,
    the others' when 明牌 is on.
- **Review summary** (`flutter/lib/pages/review_drawer.dart`, marks on the progress bar):
  - **Starting a review**: the game's end screen no longer reviews by itself.
    Its 「AI 复盘」 button (active once the log is `saved`) opens
    `/replay/<id>?autoreview`. The replay then runs the review unless one
    exists, and opens the summary.
  - **Progress**: `review_game` takes a `progress(done, total)` callback. The
    server keeps it per game, and the replay polls
    `GET /api/logs/{id}/review/progress` for the progress in its header.
  - **复盘摘要**: a drawer on the right of the table, opened by the
    「复盘摘要 · 一致率」 header button or when a review finishes on the page.
    - It shows agreement, bad moves (your choice under 5 %) and the number of
      differences.
    - Every decision where you differed from the AI is listed by Q loss, in
      order, or bad moves only. Each row shows kyoku, 巡, your choice and the
      AI's; it jumps to that step, and the current step's row is highlighted
      and kept in view.
    - Wheel and right click inside the drawer don't step the replay.
  - **Progress bar**: marks every difference (red: bad move, amber: other); a
    mark jumps there.
- **点差** (`flutter/lib/table/points.dart`, `GapPanel` in `table_widget.dart`): while the mouse is on the
  centre panel, the other players' scores turn into the gap to yours (red:
  ahead of you, green: behind you). A window below lists, for each player
  ahead of you, the smallest hand that overtakes them in three ways:
  - 直击: ron off them; they pay, so the gap closes by twice the ron;
  - 出和: ron off someone else;
  - 自摸: tsumo; they pay their share.
  Honba (300 per ron, 100 per payer on tsumo) and riichi deposits count. On
  equal points, the seat closer to the first dealer ranks higher, as the
  engine ranks. Hands are listed up to 4 han by fu (no kiriage mangan), then
  the limit hands. On equal points, the lower fu is shown, with 25 fu last.
  If even a yakuman is not enough, it says 役满也不够.
### Sound

`flutter/lib/app/sound.dart` handles two kinds of sound, played through a pool
of `audioplayers` players so they can overlap:

- **Tile clacks** (discard, plus a soft one per dealt group) are synthesized
  at start into a few WAV variants in the temp folder. "BD2", chosen by ear
  from a comparison of variants in the web version, is a crisp band-passed
  click (about 3.8 kHz), a softer second click 20 ms later as the tile
  settles, and a short resin "ding" (2.65 and 3.95 kHz sines, 30–40 ms).
  They use no files and need no license.
- **Call, riichi and win voices** are WAV files bundled with the app in
  `flutter/assets/voice/<player>/{chi,pon,kan,riichi,ron,tsumo}.wav`,
  where `<player>` is human or ai1–3, plus `credits.json`. Each player has a
  different VOICEVOX character, all from the 東北ずん子 project so that one
  set of terms applies. That license asks for the "VOICEVOX:<character>"
  credit, which is shown on the settings page and also in the README and
  `使用说明.txt`. The clips are not covered by the AGPL.
  `scripts/make_voices.py` regenerates them from a local VOICEVOX engine and
  normalizes their peaks; the generated levels differed up to 6×.

The game page plays them for live events, not for replayed history. The
replay plays them when stepping forward by one event, but not on jumps or
when going back. Volumes come from settings `sound_tiles` and `sound_voice`
(0–1, where 0 turns them off); releasing a volume slider in 设置 plays a
preview.

### Kyoku intro and leaving a game

- A live (not replayed) `start_kyoku` shows a "东1局 / 0 本场 · 供托 · 亲家"
  banner for 1.3 s. It is followed by a deal animation (per-tile delays in
  the table widget). Dealing is 4 tiles
  per player three times, dealer first, then 1 each, which makes 16 steps
  at 85 ms. Playback pauses for the whole intro, about 2.7 s.
- The game loop starts when the first client attaches
  (`GameSession.start` from `attach`), not when the game is created.
  Otherwise the first kyoku could already be history, replayed without the
  intro, by the time the page connects.
- 「退出对局」 asks for confirmation. Choosing 保存 or 不保存 sends
  `{"type": "quit", "save": bool}`. The session cancels its task and, with
  `save`, writes the log so far (no `end_game`, so it is unfinished: it can
  be replayed but is not in stats or drills). It then answers
  `{"type": "quit", "saved": path | null}` and is dropped. The client goes
  home and does not reconnect. A finished game's button just goes home.

### Server → client contract (M2)

The app rebuilds the table itself from **masked mjai events**
(`flutter/lib/table/state.dart`), so the server only streams
events. When the human may act, the event comes with a list of **concrete
legal actions** (`backend/engine/actions.py: legal_actions`): every discard
tile, each chi / pon / kan variant (red five or not), reach, hora, kyuushu,
pass. Each candidate is generated from the hand and then checked with the
referee's `validate_reaction`. The client just sends one of them back.
Optional `hint`: Mortal's top-3 for the same decision
(`backend.mortal.top_actions`, normalised `{type, label, tiles, prob}`).

## 6b. Frontend

A Flutter desktop app in `flutter/` (see `flutter/README.md` for the file map,
the command line options and how to run it). It replaced the React web app
and its Chrome `--app` launcher in December 2026 (§10).

- **Table**: `lib/table/`. `state.dart` rebuilds the state from events, and
  every tile has a fixed id. `layout.dart` gives each tile its place,
  `table_view.dart` draws everything in one `CustomPainter` (cloth, rim,
  console, tiles, marks), and `table_widget.dart` animates the
  sprites between states (discard flights, hand rearranging, draws, calls,
  the deal), handles hover, clicks and drag reordering, and shows 点差.
  Tile faces are the FluffyStuff SVGs (CC0) in `assets/tiles/`, rasterised
  once at start.
- **Game screen layout** (game and replay; `play_hud.dart`, `FrontHud`):
  the cloth spans the window. Your hand (1.85× the others' tiles) and your
  melds (1.35×) form a front row along the cloth's near edge, bottoms in
  line, melds at the right; the cloth runs further toward you to make room,
  with a strip below the hand for the AI's numbers and 铳率 bars. The hand
  starts at a fixed point, so drawing or tsumogiri moves nothing else. Each
  other player's hand and melds form one row centred on their side (as in
  0.3.0); the side players' rows sit a little toward you, which keeps the
  top corners free. A card per player (framed avatar, name below; 庄 / 立直
  tags, gold on their turn) sits beside each hand; the dora indicators
  and the auto switches are top left, the AI panel on the right, and the
  call buttons together above the right end of your hand, right of the right
  player's row, sized to the strip between a full river and your hand
  (`FrontHud.callScale`), several ways to chi in a picker above their button: brushed characters over
  ink, each call a stroke of its own (`ink_shapes.dart`: 吃 a hook, 碰 two
  crossing strokes, 杠 four, 立直 one long line, 自摸 a circle, 荣和 a
  splash, 跳过 a flick), in Ma Shan Zheng (`assets/fonts/calls.ttf`, OFL, cut to the
  characters used; add new ones there as noted in `pubspec.yaml`).
- **Pages**: `lib/pages/` (主页, 对局 and the game page, 牌谱 and the replay,
  练习: 何切 / 听牌 / 点数, 数据, 设置, 用户), in a sidebar shell
  (`lib/ui/shell.dart`). Routes are paths such as `/replay/<id>?frame=<n>`,
  `/drill/run?f=&n=`; `--page` opens one at start.
- **Backend**: `lib/app/backend.dart` finds the app folder, the data folder
  and Python, and starts, attaches to (`--backend <url>`) or stops the
  backend; `lib/app/api.dart` is the `/api` client.
- **Tsumogiri vs tedashi**: during play the difference is shown **on the
  discard action**, not on the river tile: tsumogiri flies from the drawn
  tile, tedashi from its slot in the hand (a stable pseudo-random slot for
  hidden hands, since the real slot is not in the event stream). In review
  the 摸切明暗 toggle darkens tsumogiri tiles in the rivers. Called tiles stay
  in the river, translucent, and are shaded the same way.
- **Checks**: `--shot <png>` saves a screenshot of the window (dialogs
  included) and exits, which is how UI changes are checked. Screenshots with
  data come from a backend run with `HIBARI_DATA` in a temporary folder,
  never from `data/`.

## 7. Storage

`backend/storage/__init__.py`. No database for now: the **log folder is the
source of truth**.

- Settings: `data/settings.json` (`player_name`, `log_dir`,
  `default_length`, `think_min` / `think_max`). `POST /api/games` falls
  back to these for anything not given.
- Logs: one `{game_id}.json.gz` per finished game in `log_dir`. Game ids look
  like `20261027-221824-ab12cd`. `start_game` carries `started_at` and
  `length`; `end_game` carries the final `scores`.
- `list_games` scans the folder and reads metadata (date, length, names,
  scores, the human's rank / pt, kyoku count). It is cached by
  (path, mtime), so files copied in show up and deleted ones disappear.
- Assets: avatars (you + Mortal-A/B/C), custom table cloth and background in
  `data/assets/` (`avatars/{player,ai1,ai2,ai3}.png`, `felt.*`,
  `background.*`). `PUT /api/assets/{name}` takes a raw image body (png /
  jpeg / webp, ≤ 8 MB). The app has already center-cropped avatars to
  1:1 at 256 px and scaled other images to ≤ 1920 px. Versions are kept in
  `settings.assets` for cache busting. `settings.felt` / `background` are
  `theme` (the theme's own), a preset key or `custom`. The presets are in
  `flutter/lib/app/theme.dart`. Settings saved before themes existed (no
  `skin`) read the old defaults `green` / `dark` as `theme`.
- Themes: `settings.skin` is `sakura` (default), `sky` (light), `coral` or
  `onyx`; colours, motifs and tile backs are in `flutter/lib/app/skin.dart`.
  Pages take colours from `C` (`theme.dart`), which reads `Skin.now`, so do
  not keep them in statics: a theme switch rebuilds every element. Tiles on
  the table and on pages share `flutter/lib/table/tile_paint.dart`.
- API: `GET/PUT /api/settings`, `GET /api/logs`, `GET /api/logs/{id}`
  (events), `DELETE /api/logs/{id}`, `POST /api/stats {game_ids?}`,
  `GET /api/drills`, `POST /api/drills/answer`, `DELETE /api/drills/results`.
- Drill results: `data/drills.json` (see §8, Discard drills).
- Tests point `storage.load_settings` / `SETTINGS_FILE` at a temp dir and
  never write to `data/`.

## 8. Analysis

### Mortal review (M4)

`backend/analysis/review.py`, `POST /api/logs/{id}/review` (≈1–3 s per game)
and `GET /api/logs/{id}/review`.

- The log is replayed, masked for the human's seat, into a **greedy**
  Mortal bot. Wherever the bot emits a reaction with `q_values` is exactly
  a point where the human had a decision. Its probabilities are
  softmax(Q / 0.3) over the legal actions, the same scale as the hint panel
  and bot temperature.
- A chance to call a tile that another player won on, or to chi one that
  another player ponned, is not a decision.
- The actual action is the human's next action event after the decision
  (skipping `dora`, `reach_accepted` and other players' `hora`), or `none`
  if they passed. Labels follow Mortal's action space: tiles incl.
  `5mr/5pr/5sr`, `reach`, `chi_low/mid/high`, `pon`, `kan_select`, `hora`,
  `ryukyoku`, `none`.
- Saved as `{id}.review.json` next to the log, and deleted with it.
  Summary: decisions, matches, agreement rate, bad moves (actual < 5 %).
  It shows on the logs table, which offers 复盘 for unreviewed games.
- Self-check test: when greedy Mortal itself plays the reviewed seat,
  agreement must be 100 %. This catches any misalignment of decision points
  or labels.
- Replay UI:
  - Mortal's probability above each tile, with the best one in gold.
  - The tile you actually discarded has the label 「你 12%」 (white, or gold
    when it is also the best). With two copies, only one is tagged.
  - A top-3 panel. Your choice, a call or a pass included, is tagged 「你」
    and added as a fourth row when it is not in the top 3.
  - The agreement rate and a 下一处不一致 button. Left click = next step, wheel =
  step forward / back.

### Deal-in risk (铳率)

`computeDanger` in `flutter/lib/table/aids.dart`, client-side. It uses public information only
(rivers incl. called tiles, melds, riichi, dora indicators) plus your own
hand, so it is the same during play and in review.

- risk = P(tenpai) × P(deal in | tenpai, tile category).
- P(tenpai): 1 after riichi; otherwise a function of the turn and the number
  of open melds.
- Genbutsu = 0: the opponent's own discards, plus anything discarded after
  their riichi (needs the global discard order: `RiverTile.seq`,
  `SeatView.riichiSeq`).
- Honors by unseen copies. Number tiles by how many ryanmen sides are still
  possible; a side is closed by suji (genbutsu on the other end) or kabe
  (all 4 of a needed neighbour visible). Roughly the usual stats vs riichi:
  musuji 4–6 ≈ 12.5 %, suji 1/9 ≈ 1.8 %.
- UI: three bars under each own tile (上家 #3d93dc, 对家 #c98420, 下家
  #d9579a on a #10201a track; full bar = 15 %). This categorical set
  passed the dataviz palette validator. Each opponent's avatar card has a
  small button (color + riichi / est. tenpai %) that opens a 34-tile risk
  popover below it. On by default in replay; a 铳率 toggle in play (off by
  default). The Mortal hint panel sits right-lower, above the action bar.
- Replay input: left click = next step, wheel = step, right click =
  previous step.
- Known limits: a heuristic. No dora / yaku weighting, no per-turn
  calibration, no read of the opponent's hand shape. A better model could
  be Monte-Carlo over unseen tiles, or a learned danger head.

### AI 代打 (Mortal plays your seat)

- Live: the 「AI 代打」 toggle (`{"type":"autoplay","on":…}` over the
  WebSocket) makes the session play the human's seat. It reuses the hint
  shadow's reaction: at temperature 0 the shadow's own action, otherwise a
  label sampled from softmax(Q / `settings.auto_temp`) mapped to a concrete
  legal action (`backend/agents/autopilot.py`). It uses the bots' think
  time, takes over an open decision immediately, and round results close
  by themselves. `end_game.auto_decisions` records how many decisions it
  made → the log is tagged `partial`.
- Batch: `POST /api/batch {length, count}` (`backend/server/batch.py`)
  plays N games back to back with Mortal in all four seats (yours at
  `auto_temp`) and no think time. `start_game.autoplay = "full"`.
  `GET /api/batch` gives progress, `POST /api/batch/cancel` stops after the
  current game. UI: a card on the 对局 page.
- Fully AI-played games are excluded from stats by default (数据 has a
  「计入代打对局」 toggle; the default `/api/stats` selection skips them).

### Discard drills (何切练习, M5)

- Questions come from existing reviews, with no extra AI runs: every discard
  decision (`discard: true`) where you did not pick Mortal's top choice, in
  finished games that were not fully AI-played (`storage.list_drills`).
  Each item carries the kyoku label, your turn number, whether an opponent's
  riichi stood, the best and actual labels with probabilities, and the
  q-gap. Items are cached per game by (log mtime, review mtime). Drill id =
  `"<game_id>:<event index>"`.
- Answers: `POST /api/drills/answer {id, choice}`. The grade is computed on
  the server from the review: `best` = top choice, `good` = prob ≥ 0.2,
  otherwise `miss`. Results go to `data/drills.json`, keyed by drill id,
  with attempts / correct / streak / last. Two right answers in a row
  count as mastered and drop the item out of 错题. `DELETE
  /api/drills/results` resets them.
- UI (`flutter/lib/pages/drill_page.dart`): 练习 in the sidebar shows totals, filters
  (全部 / 恶手 < 5% / 错题 / 未练习 / 有人立直), the question count, a
  「全部复盘」 button for unreviewed games, and the question list.
  `/drill/run?f=&n=` replays the log (masked to your seat) up to the
  decision event and lets you click a tile, or a 立直 / 杠 / … button for
  non-tile labels. It then shows the grade, Mortal's probabilities on every
  tile, the top 3, what you played in the game, and a link to
  `/replay/<id>?frame=<index>`.
- Practice tabs (练习 page header): 何切练习 `/drill`, 听牌练习
  `/drill/wait`, 点数计算 `/drill/score`.

### Generated quizzes (听牌 / 点数)

- `backend/analysis/quiz.py`, `GET /api/quiz/wait?mode=mixed|chinitsu`,
  `GET /api/quiz/score`. Both are stateless and take an optional `seed`.
  The client grades the answer, and the session tally is not stored.
- A complete hand (4 groups + a pair, at most 4 copies of a kind) is
  drawn at random.
  - Wait quiz: one tile is removed and the waits are computed with
    `Agari.is_agari`. Kinds held 4× are not counted as waits. Multi-sided
    waits are preferred (≥ 3 for chinitsu, ≥ 2 otherwise). `forms` holds
    `HandDivider` splits for the explanation.
  - Score quiz: 0–2 groups become open pon / chi. Some fives are made red,
    and a suit's red five is forced when all four fives of that suit are in
    the hand. The quiz also randomizes riichi (closed hands only),
    tsumo / ron, dealer, round wind and one dora indicator. Scoring uses the
    engine's `_OPTIONS`. No-yaku hands and yakuman are re-drawn. The answer
    has han, fu, yaku, `fu_details` and the payment
    (ron / all / ko + oya). Fu is only graded below mangan.

### Review breakdown and trends (数据 page)

- `storage.review_breakdown`, returned as `review` by `POST /api/stats`
  for the selected games that have a review, groups every reviewed
  decision four ways:
  - decision kind: 打牌 / 立直判断 / 鸣牌判断 / 和牌·其他
  - phase by your draw count: 1–6 / 7–12 / 13+
  - opponent riichi standing or not
  - dealer or not
  Per bucket: decisions, matches, bad moves and the mean q-gap.
  `_event_context` (shared with drills) provides the per-event kyoku,
  turn, riichi and dealer info.
- Trend charts (agreement and bad-move rate per game, with a 5-game moving
  average) are drawn on the client from `GameMeta.review`. They are two
  charts, not a dual axis.

### Q-gap view

- The review stores Mortal's q per legal action. The q-gap is
  q(best) − q(option), so 0 is the AI's choice. The replay has a 「Q 差」
  toggle that shows q-gaps instead of probabilities on the tiles and in
  the hint panel. Drill answers show the q-gap of your choice and of the
  game move. It is Mortal's value estimate, not points, so the UI says so.

- Partial-autoplay games stay in the pool. Their AI-made decisions are not
  marked in the log, but at `auto_temp` 0 they match the review and so
  never become questions.

## 9. Milestones & status

Planned features: see [TODO.md](TODO.md).

| # | Milestone | Status |
|---|---|---|
| M0 | Env: uv + Python 3.12 + CPU torch; load Mortal in-process; bot answers sample events; `PlayerState` works | ✅ done 2026-10-27 |
| M1 | Engine: Mortal ×4 self-play finishes hanchan; `PlayerState` referee; 1000+ hanchan without errors | ✅ done 2026-10-27 |
| M2 | Human vs 3 bots in the browser (WebSocket + React table) | ✅ done 2026-10-27 |
| M3 | Persist games, replay viewer | ✅ done 2026-10-27 (log folder + list / replay / delete) |
| M4 | Mortal review | ✅ done 2026-10-28 (review + replay annotations + deal-in risk) |
| M5 | Stats dashboard, training features | ✅ done 2026-10-28 (stats dashboard, 何切 drills, wait / score quizzes, review breakdown + trends, Q-gap view) |
| M6 | Desktop packaging | ✅ done 2026-10-28 (portable zip: `scripts/build_release.py`) |
| M7 | Flutter desktop app replaces the web UI and the Chrome launcher | ✅ done 2026-12-21 (in 5 phases; packages, CI and updates included) |

## 10. Decision log

- 2026-12-22 — Game screen layout, chosen from previews: the 0.3.0 layout
  (cards beside each hand, each player's hand and melds as one centred
  row, dora indicators in a panel) on a cloth across the window, with a
  Mahjong Soul–like front row for your own tiles. The call effect is a
  sweeping banner, and the call buttons were made smaller and finer so they
  don't cover the river.
- 2026-12-21 — The UI is a Flutter desktop app (`flutter/`), replacing the
  React web app and the Chrome `--app` launcher: a native window without a
  browser, good-looking and fast. Replay prototypes were built in Godot
  (3D) and Flutter (2D) and compared; Flutter was taken, building on its
  prototype's table. The app starts the Python backend itself, so the
  backend stays as it was. It was ported page by page in five phases, with
  the web version kept until every feature was in the app.
- 2026-10-27 — Python backend, React frontend, SQLite, pywebview + PyInstaller
  packaging. Own engine in Python instead of forking Mortal's Rust arena.
  Mortal runs in-process (not via `bot.py` subprocess).
- 2026-10-27 — M0: uv-managed Python 3.12 venv with torch 2.8.0+cpu. Stats
  will use `libriichi.stat.Stat` instead of hand-written aggregation.
  Arena logs serve as engine test fixtures.
- 2026-10-27 — M1: engine is a generator (`Game.play()`), so sync self-play
  and the async server share it. Legality is delegated to libriichi
  `PlayerState` referees (Tenhou hand rules, fixed); scoring uses `mahjong`
  2.x and matches libriichi's arena deltas exactly (multi-ron: honba and
  deposits to the first winner only). Logs carry extra fields (han / fu /
  yaku, ryukyoku reason) — libriichi tolerates them.
- 2026-10-27 — Seats and bot randomness. Seat 0 stays the first dealer (mjai
  convention), so the human's seat is drawn at random and Mortal-A/B/C fill
  the other seats in random order. `start_game` records `human`, `players`
  (per seat: human / ai1..3) and the bots' `temperatures`; storage and the
  UI use `human` instead of assuming seat 0. Each bot has a sampling
  temperature (`settings.bot_temps`): 0 is greedy, otherwise
  softmax(Q / T) over the legal actions, via a `MortalEngine` per
  temperature that shares the loaded network
  (`backend.mortal.sampling_engine`). T = 0.3 matches the hint panel's
  probabilities. The hint shadow is always greedy. The wall was already
  random: a random seed per game and a fresh shuffle every kyoku.
- 2026-10-28 — 何切 drills are built from saved reviews instead of a
  separate puzzle set, so they reflect your own mistakes and cost no extra
  inference. "Good" (prob ≥ 0.2) counts as right, because close second
  choices are not real mistakes.
- 2026-10-28 — pt rule is a setting (`pt_mode`). "score" = (points − 30000)
  / 1000 + uma 20/10/−10/−20 + oka 20, the same for both lengths. "tenhou" =
  Tenhou 鳳凰卓 dan pt, rank only: hanchan +90/+45/0/−(15·dan+15), tonpuu
  +60/+30/0/−(10·dan+10), with `pt_dan` 1–10. The 4th-place values are from
  memory of Tenhou's table, not from an official page. pt is never stored;
  `storage.game_point` / `flutter/lib/app/pt.dart` compute it from the final scores, so
  switching re-rates all logs. A Mahjong Soul preset was left out because
  its per-room rank pt could not be verified.
- 2026-10-28 — Configurable AI: `settings.bot_dir` (default `mjbot_mortal`,
  read by `backend.mortal` at startup, so a restart is needed; it must follow
  the Akagi Mortal layout) and `settings.ai_name` (default "Mortal", shown as
  "<name> 推荐" / "<name> 复盘"). The default opponent names are now
  AI-A/B/C (only for fresh settings; saved names are never rewritten — an
  automatic Mortal-A/B/C → AI-A/B/C migration was removed because it undid
  users deliberately choosing those names).
- 2026-10-28 — Wide stage: `ScaledStage` gives the table the window's spare
  width (1280–1800 virtual px). The table stays centred (`cx = width / 2`)
  and side panels hug the edges. Deal-in popovers moved off the avatars into
  the margins (上家 left, 对家 top-right, 下家 right), so they never cover
  hands, melds or rivers.
- 2026-10-27 — Avatars and appearance: avatar cards are attached to the
  hand rows, so identity is obvious. Yours sits at the left end of your
  hand; the top player's at their row's left end, which is point-symmetric
  to yours. The left / right players' cards sit behind their hands, away
  from the centre and centred on the row. Cards are counter-rotated inside
  a square slot so they stay upright. The name labels behind the tiles were dropped as
  redundant. Dora / auto / hint panels are back in the corners. A
  corner-symmetric layout was tried and rejected: hard to tell who is who,
  and it displaced the dora panel. Table cloth and background are presets or uploaded images.
- 2026-10-27 — M3: app shell with a left sidebar (主页 / 对局 / 牌谱 / 数据分析 / 设置 / 用户);
  主页 has quick start, headline stats and recent games. Logs are
  files in a configurable folder, with no database; stats come from
  libriichi `Stat`. The replay viewer is shared with the UI preview
  (`components/ReplayViewer.tsx`).
- 2026-10-27 — Desktop: Chrome `--app` launcher for now (local WebView2
  is v98, too old for Tailwind 4). Electron stays the option for
  distribution (M6). The backend serves `frontend/dist`, so the app needs a
  single process.
- 2026-10-27 — M2: FastAPI + WebSocket. The client rebuilds state from
  masked mjai events and the server sends concrete legal actions, so the
  client holds no rules logic. Pacing happens on the client; reconnects
  replay the session history. Hash routing (`#/`, `#/play/{id}`,
  `#/preview`), no router library.
- 2026-10-27 — Edge rules aligned with the arena / Tenhou: minkan dora no
  longer counts for rinshan kaihou; pao uses the whole hand value, and on a
  ron the liable player pays the honba.

## 10b. Portable release (M6)

`uv run python -m scripts.build_release` builds the package for the current
OS. Nothing is downloaded: it uses the tested `.venv`.

| OS | Archive | Entry point |
|---|---|---|
| Windows | `Hibari-<v>-win64.zip` | `Hibari.exe` (`scripts/release/Hibari.cs`, compiled with the .NET Framework `csc.exe` that ships with Windows), which starts `ui/hibari.exe` |
| Linux | `Hibari-<v>-linux-x86_64.tar.gz` (tarfile keeps modes and symlinks) | `start.sh`, which starts `ui/hibari` |
| macOS | `Hibari-<v>-macos-arm64.zip` (`ditto`) | `Hibari/Hibari.app`, the Flutter app itself |

- The Flutter build (`flutter build <os> --release --build-name=<v>`) goes
  into `ui/` on Windows and Linux: it has a `data/` folder of its own next to
  the exe, which must not mix with the user's `data/`. The small
  `Hibari.exe` starter stays at the top, so shortcuts and the updater of
  older versions keep working.
- On macOS the Flutter `Hibari.app` is the bundle, and the app folder is
  `Contents/Resources/app`. User data goes to
  `~/Library/Application Support/Hibari/data` (the app chooses it when it
  runs from a bundle), and the bundle is signed again ad hoc after the
  backend is added.

- `runtime/python/` is the standalone CPython that `.venv` is based on (from
  `pyvenv.cfg` `home`; on posix that is `…/bin`, so its parent), plus
  `.venv`'s site-packages. Build-only files are left out: `*.lib` / `*.a`
  (about 2.6 GB of `.lib` in torch on Windows) and `torch/include` and
  `torch/share`. CI sets `UV_PYTHON_PREFERENCE=only-managed`, so `.venv`
  never sits on a system Python.
- The app folder keeps the repo layout, so `ROOT`-relative paths work.
  `backend/paths.py` defines `ROOT` and `DATA`: `ROOT/data`, or
  `$HIBARI_DATA`. A relative `log_dir` resolves against `DATA.parent`.
- `data/` in the package is only a seed: the AI-A/B/C avatars from the
  build machine. On macOS the app copies it to Application Support on the
  first run.
- `mjbot_mortal/` has only the runtime files and this OS's py3.12
  libriichi. `mortal.pth` is included if present; `--no-weights` leaves it
  out, and `--allow-no-weights` builds even when it is missing (CI).
  `scripts/add_weights.py PACKAGE` adds the weights and the local AI
  avatars to any of the three archive kinds, from any OS, writing
  `release/full/`. Without weights the AI features report the missing
  file, and the quizzes still work.
- `scripts/smoke_release.py PACKAGE` unpacks into a fresh folder whose path
  has spaces and CJK characters, and checks the following with only the
  bundled interpreter:
  - the app and its tile art are there, `sys.path` stays inside the
    package, and the update scripts import;
  - the server starts and plays a tonpuu over the WebSocket (rule-based
    bots, so no weights are needed), the log is written under the data
    folder, and a quiz works;
  - with weights, an AI 代打 game and a review run too;
  - on Windows and macOS (CI's Linux has no display), the app itself is
    started: it must bring up the backend, which must stop when the app is
    killed.
- CI (`.github/workflows/ci.yml`) runs a matrix of windows-latest,
  ubuntu-24.04 (glibc 2.39, for libriichi) and macos-15 (arm64; macos-14 was retired). Each job sets up Flutter (`subosito/flutter-action`, pinned version) and,
  on Linux, the GTK / GStreamer build packages, then runs `uv sync`,
  `flutter analyze` and `flutter test`, the
  tests (the ones that need weights are skipped; see `tests/weights.py`),
  the package build, and the smoke test, then uploads the package as an
  artifact. A `v*` tag publishes the three packages as a GitHub release.
- macOS packages are not signed or notarized. Users clear the quarantine
  once (`xattr -dr com.apple.quarantine Hibari.app`), as `使用说明.txt`
  explains.
- Licensing: `LICENSE` (AGPL-3.0) and `使用说明.txt` ship in the package,
  together with the app's sources. The weights are not covered by the
  license and should not be redistributed publicly.

### Updates (设置 → 更新)

`backend/update.py`, `scripts/handoff.py`, `scripts/updater.py`, and the
app's `UpdateCard` and `Backend.restart` (`flutter/lib/app/backend.dart`).

- **Version**: a package carries `VERSION`, written by `build_release`. A
  checkout reads `pyproject.toml`.
- **Release install**:
  - **Check**: 检测更新 reads the latest GitHub release
    (`HIBARI_UPDATE_API` overrides the URL for tests) and compares versions
    numerically.
  - **Download**: 下载更新 fetches this platform's asset into `DATA/update`
    in a background thread; the page polls the progress. It is unpacked to
    `DATA/update/staged`. A zip keeps its Unix modes and symlinks, for macOS
    and Linux. On Windows, the extended-length `\\?\` form is used, because
    the runtime's deepest package paths pass 260 characters.
  - **Restart**: 重启并更新 asks `POST /api/update/restart` whether a package
    is staged (`apply`). The app then starts `python -m scripts.handoff <app pid>`
    (detached) and quits, stopping the backend.
  - **Hand-off**: `handoff.py` waits for the app to exit, copies the
    interpreter and its standard library to `DATA/update/runner`, and starts
    the updater from there, so no file of the app is in use.
  - **Updater**: it waits for the hand-off to exit, then merges the new root
    into the installed one:
    - `data` is skipped;
    - `runtime`, `backend`, `scripts` and `ui` (and an old `frontend`) are
      replaced as a whole;
    - everything else is merged file by file, so `mortal.pth` and the preset
      avatars stay.
    Every move is journalled and undone on failure. Then it starts Hibari again
    (`Hibari.exe`, `open -n Hibari.app`, `start.sh`). On macOS the whole bundle
    is the root. Logs: `DATA/update/handoff.log` and `updater.log`.
  - **Clean-up**: the next start of the app removes `runner`.
  - **From older versions**: packages up to v0.3.0 hand over from the Chrome
    launcher, whose updater merges the new `ui/` file by file and relaunches
    `Hibari.exe`, which is now the starter of the Flutter app. Their
    `frontend/` and `scripts/launch.py` stay behind unused.
- **Source checkout** (`.git` present): 检测更新 fetches and counts the
  commits behind upstream. 拉取更新 runs `git pull --ff-only`. 重启 starts the
  app again, which restarts the backend with the new code. UI changes need a
  `flutter build`, and a dependency change `uv sync`; both are manual.
- **Tests**: `tests/test_update.py` covers the merge, the undo, and the updater
  end to end in a subprocess. The whole flow was also run on a built Windows
  package: check, download, unpack, hand-over, install and relaunch against
  a local fake release, keeping data, `mortal.pth` and preset avatars (with
  the Chrome launcher), and again with the Flutter app: a staged package,
  重启并更新, install, relaunch of the new version, `runner` removed.
- **Bootstrap**: packages up to v0.1.3 don't have this feature (it ships from v0.2.0), so the first
  update to a version with it is done by hand.

## 10c. Training new Mortal models (train_mortal/)

`train_mortal/` continues a Mortal checkpoint with Mortal's own online
training (by default `mjbot_mortal/mortal.pth`, now mortal-582500; Akagi's
model is `mortal_akagi.pth`): GRP self-play logs, then GRP, then server + self-play client(s)
+ trainer. The student plays 1v3 against frozen baselines. The style comes
from `[env] pts`; Akagi's model was trained with `[3, 1.5, 0, -4.5]`
(Tenhou ratio, avoid-4th).

- `make_config.py` writes the config (style, pilot or full scale, device).
- `prepare.py` turns `mortal.pth` into `baseline.pth` and `trainee.pth`.
  Akagi's file is a complete training checkpoint, but it holds numpy
  scalars that Mortal's `weights_only=True` loads reject, so they are
  converted to plain numbers. With AMP it also gets a fresh scaler state.
- `pilot.py` runs the whole pipeline end to end with timings.
- `mortal_shim/sitecustomize.py` makes Mortal's CUDA-only calls no-ops when
  there is no GPU, so the pilot also runs on a CPU, and starts worker
  processes with spawn on a GPU.

The Mortal clone, its venv and the runs are git-ignored. The local CPU
pilot passed: 1v3 self-play ran at about 310 games/hour, and the online
loop did 3 rounds of play, submit, train and new params.
See `train_mortal/README.md`.

## 11. Dev quickstart

`mjbot_mortal/mortal.pth` (131 MB) is not in git — copy it in manually
(the README says where to get it).

Needs `uv`, and Flutter on `PATH` with the desktop build tools for your OS
(Windows: Visual Studio's C++ desktop workload and Developer Mode, for the
plugins' symlinks; Linux: clang, cmake, ninja, GTK 3 and GStreamer dev
packages; macOS: Xcode).

```
uv sync                             # creates .venv with Python 3.12
uv run pytest
uv run python -m scripts.m0_smoke --seeds 1   # arena self-play → data/reference_logs/
uv run python -m scripts.selfplay --agent mortal --games 1   # our engine, Mortal x4
uv run python -m scripts.selfplay --agent simple --games 500 # fast fuzzing
```

App:

```
cd flutter
flutter analyze; flutter test
flutter run -d windows              # debug, hot reload; starts the backend from .venv
flutter build windows --release     # build/windows/x64/runner/Release/hibari.exe
```

**App**: double-click `start.cmd` (or `./start.sh`). It builds the app the
first time and starts it; the app starts the backend on a free port and
stops it when its window closes. The backend log is `data/server.log`.

**Development**: `dev.cmd` runs the app in debug mode. To work on the backend
with auto-reload, run it yourself and attach the app (`dev.sh` does both):

```
uv run uvicorn backend.server.app:app --reload --port 8000
cd flutter; flutter run -d windows --dart-entrypoint-args=--backend --dart-entrypoint-args=http://127.0.0.1:8000
```
