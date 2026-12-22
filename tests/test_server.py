"""Server: a full game over WebSocket with a scripted human (simple bots for speed)."""
import pytest
from tests.weights import requires_weights
from fastapi.testclient import TestClient

from backend import storage
from backend.server.app import app

_real_load_settings = storage.load_settings  # the autouse fixture below replaces it


@pytest.fixture(autouse=True)
def tmp_settings(tmp_path, monkeypatch):
    """Keep settings and saved logs out of the real data/ folder."""
    monkeypatch.setattr(storage, "SETTINGS_FILE", tmp_path / "settings.json")
    monkeypatch.setattr(storage, "DRILLS_FILE", tmp_path / "drills.json")
    monkeypatch.setattr(storage, "load_settings", lambda: storage.Settings(log_dir=str(tmp_path / "games")))
    return tmp_path


def _pick(actions):
    """Win if possible, otherwise pass on calls, otherwise discard the drawn tile."""
    for t in ("hora", "none"):
        for a in actions:
            if a["type"] == t:
                return a
    dahai = [a for a in actions if a["type"] == "dahai"]
    return next((a for a in dahai if a["tsumogiri"]), dahai[0] if dahai else actions[0])


def test_full_game_over_websocket():
    with TestClient(app) as client:
        r = client.post(
            "/api/games",
            json={"length": "tonpuu", "seed": 7, "bots": "simple", "hints": False, "think": [0, 0], "seat": 2},
        )
        game_id = r.json()["game_id"]
        types, decisions = [], 0
        with client.websocket_connect(f"/api/games/{game_id}/ws") as ws:
            while True:
                msg = ws.receive_json()
                assert msg["type"] != "error", msg
                if msg["type"] == "saved":
                    break
                if msg["type"] == "autoplay":
                    continue
                ev = msg["event"]
                types.append(ev["type"])
                if ev["type"] == "start_game":
                    assert ev["id"] == 2 and ev["human"] == 2 and ev["players"][2] == "human"
                if ev["type"] == "tsumo":
                    assert (ev["pai"] == "?") == (ev["actor"] != 2)  # only our own draws are visible
                if "actions" in msg:
                    assert all(a.get("actor", 2) == 2 for a in msg["actions"])
                    decisions += 1
                    ws.send_json({"type": "action", "action": _pick(msg["actions"])})
        assert types[0] == "start_game" and types[-1] == "end_game"
        assert decisions > 20
        assert client.get(f"/api/games/{game_id}").json()["finished"]


def test_illegal_action_is_rejected_and_reconnect_replays():
    with TestClient(app) as client:
        game_id = client.post("/api/games", json={"length": "tonpuu", "seed": 3, "bots": "simple", "hints": False, "think": [0, 0]}).json()["game_id"]
        with client.websocket_connect(f"/api/games/{game_id}/ws") as ws:
            msg = ws.receive_json()
            assert msg == {"type": "autoplay", "on": False}  # status comes first
            while "actions" not in msg:
                msg = ws.receive_json()
            ws.send_json({"type": "action", "action": {"type": "dahai", "actor": 0, "pai": "9z", "tsumogiri": False}})
            err = ws.receive_json()
            assert err["type"] == "error" and not err["fatal"]
        # reconnect: full history replayed, the pending decision comes last with its actions
        with client.websocket_connect(f"/api/games/{game_id}/ws") as ws:
            replayed = [ws.receive_json()]
            while "actions" not in replayed[-1]:
                replayed.append(ws.receive_json())
            replayed = [m for m in replayed if m["type"] == "event"]
            assert replayed[0]["event"]["type"] == "start_game" and replayed[0]["replay"]
            assert replayed[-1]["replay"] is False


def test_think_time_only_for_real_decisions():
    from backend.engine.rules import Rules
    from backend.server.session import GameSession

    s = GameSession("t", Rules(), seed=1, think=(2.0, 8.0))
    s.game.state = type("St", (), {"seats": [type("Seat", (), {"riichi_accepted": False})() for _ in range(4)]})()
    assert s._think_time({1: {"type": "none"}, 2: None}) == 0.0
    assert 2.0 <= s._think_time({1: {"type": "dahai", "actor": 1, "pai": "1m", "tsumogiri": True}}) <= 8.0
    s.game.state.seats[1].riichi_accepted = True
    assert s._think_time({1: {"type": "dahai", "actor": 1, "pai": "1m", "tsumogiri": True}}) <= 1.0
    assert GameSession("t", Rules(), think=(0, 0))._think_time({1: {"type": "pon"}}) == 0.0


def _play_to_end(client, game_id):
    with client.websocket_connect(f"/api/games/{game_id}/ws") as ws:
        while True:
            msg = ws.receive_json()
            if msg["type"] == "saved":
                return msg["path"]
            if "actions" in msg:
                ws.send_json({"type": "action", "action": _pick(msg["actions"])})


def test_logs_and_stats_api(tmp_settings):
    with TestClient(app) as client:
        game_id = client.post(
            "/api/games", json={"length": "tonpuu", "seed": 11, "bots": "simple", "hints": False, "think": [0, 0]}
        ).json()["game_id"]
        path = _play_to_end(client, game_id)
        assert str(tmp_settings) in path

        listed = client.get("/api/logs").json()["games"]
        assert [g["id"] for g in listed] == [game_id]
        meta = listed[0]
        assert meta["finished"] and meta["length"] == "tonpuu" and 1 <= meta["rank"] <= 4

        events = client.get(f"/api/logs/{game_id}").json()["events"]
        assert events[0]["type"] == "start_game" and events[0]["started_at"]

        stats = client.post("/api/stats", json={}).json()
        assert stats["stat"]["game"] == 1 and stats["stat"]["round"] >= 4
        assert stats["stat"]["avg_rank"] == meta["rank"]

        assert client.get(f"/api/logs/{game_id}/review").status_code == 404
        assert client.get("/api/drills").json()["unreviewed"] == [game_id]
        assert client.get("/api/logs/..%2Fsecret").status_code in (400, 404)
        assert client.delete(f"/api/logs/{game_id}").status_code == 200
        assert client.get("/api/logs").json()["games"] == []
        assert client.post("/api/stats", json={}).json()["stat"] is None


@requires_weights
def test_review_breakdown_and_drills_api(tmp_settings):
    with TestClient(app) as client:
        game_id = client.post(
            "/api/games", json={"length": "tonpuu", "seed": 11, "bots": "simple", "hints": False, "think": [0, 0]}
        ).json()["game_id"]
        _play_to_end(client, game_id)
        meta = client.get("/api/logs").json()["games"][0]
        review = client.post(f"/api/logs/{game_id}/review").json()
        assert review["summary"]["decisions"] > 10 and review["human"] == meta["human"]
        assert client.get("/api/logs").json()["games"][0]["review"]["decisions"] == review["summary"]["decisions"]
        assert client.get(f"/api/logs/{game_id}/review").status_code == 200

        breakdown = client.post("/api/stats", json={}).json()["review"]
        kinds = {g["key"]: g for g in breakdown["groups"]}
        assert breakdown["games"] == 1 and set(kinds) == {"kind", "phase", "riichi", "oya"}
        assert sum(r["decisions"] for r in kinds["phase"]["rows"]) == review["summary"]["decisions"]
        assert client.get("/api/quiz/wait?mode=chinitsu&seed=1").json()["waits"]
        assert client.get("/api/quiz/score?seed=1").json()["answer"]["han"] >= 1

        # drills: the discard decisions that differ from Mortal (this player always tsumogiris)
        drills = client.get("/api/drills").json()
        mismatches = [d for d in review["decisions"] if d["discard"] and not d["match"]]
        assert drills["unreviewed"] == [] and len(drills["items"]) == len(mismatches) > 0
        item = drills["items"][0]
        assert item["kyoku"].startswith("东") and item["turn"] >= 1 and item["result"] is None
        ans = client.post("/api/drills/answer", json={"id": item["id"], "choice": item["best"]}).json()
        assert ans["grade"] == "best" and ans["result"] == {**ans["result"], "attempts": 1, "correct": 1, "streak": 1}
        ans = client.post("/api/drills/answer", json={"id": item["id"], "choice": "none"}).json()
        assert ans["grade"] == "miss" and ans["result"]["streak"] == 0 and ans["result"]["attempts"] == 2
        assert client.get("/api/drills").json()["items"][0]["result"]["last"] == "miss"
        assert client.post("/api/drills/answer", json={"id": f"{game_id}:99999", "choice": "1m"}).status_code == 404
        assert tmp_settings.joinpath("drills.json").exists()

        assert client.get("/api/logs/..%2Fsecret").status_code in (400, 404)
        assert client.delete(f"/api/logs/{game_id}").status_code == 200
        assert client.get("/api/logs").json()["games"] == []
        assert not list(tmp_settings.rglob("*.review.json"))  # deleted with the log
        assert client.post("/api/stats", json={}).json()["stat"] is None


def test_settings_roundtrip(tmp_settings):
    with TestClient(app) as client:
        body = {"player_name": "雀士", "log_dir": str(tmp_settings / "logs2"), "default_length": "tonpuu", "think_min": 0.5, "think_max": 2}
        assert client.put("/api/settings", json={**body, "bot_dir": str(tmp_settings)}).status_code == 422  # no model.py
        assert client.put("/api/settings", json={**body, "ai_name": "  "}).json()["ai_name"] == "Mortal"
        r = client.put("/api/settings", json=body)
        assert r.status_code == 200 and (tmp_settings / "logs2").is_dir()
        assert storage.SETTINGS_FILE.exists() and "雀士" in storage.SETTINGS_FILE.read_text(encoding="utf-8")
        assert client.put("/api/settings", json={**body, "think_min": 3, "think_max": 1}).status_code == 422
        named = client.put("/api/settings", json={**body, "bot_names": [" 小A ", "B", "C"]})
        assert named.status_code == 200 and named.json()["bot_names"] == ["小A", "B", "C"]
        assert client.put("/api/settings", json={**body, "bot_names": ["", "B", "C"]}).status_code == 422


def test_assets_upload_get_delete(tmp_settings, monkeypatch):
    monkeypatch.setattr(storage, "ASSET_DIR", tmp_settings / "assets")
    monkeypatch.setattr(storage, "load_settings", lambda: storage.Settings(**_saved(tmp_settings)))
    png = b"\x89PNG\r\n\x1a\n" + b"0" * 64
    with TestClient(app) as client:
        r = client.put("/api/assets/avatar_player", content=png, headers={"Content-Type": "image/png"})
        assert r.status_code == 200 and "avatar_player" in r.json()["assets"]
        assert (tmp_settings / "assets" / "avatars" / "player.png").read_bytes() == png
        assert client.get("/api/assets/avatar_player").content == png
        # settings PUT keeps the asset versions
        body = {"player_name": "A", "log_dir": str(tmp_settings / "g"), "default_length": "hanchan",
                "think_min": 1, "think_max": 2, "felt": "blue", "background": "dark"}
        assert "avatar_player" in client.put("/api/settings", json=body).json()["assets"]
        assert client.put("/api/assets/avatar_player", content=b"x", headers={"Content-Type": "text/plain"}).status_code == 422
        assert client.put("/api/assets/nope", content=png, headers={"Content-Type": "image/png"}).status_code == 404
        assert client.delete("/api/assets/avatar_player").status_code == 200
        assert client.get("/api/assets/avatar_player").status_code == 404


def test_settings_from_before_themes(tmp_path, monkeypatch):
    f = tmp_path / "settings.json"
    monkeypatch.setattr(storage, "SETTINGS_FILE", f)
    f.write_text('{"felt": "green", "background": "dark"}', encoding="utf-8")
    s = _real_load_settings()
    assert (s.skin, s.felt, s.background) == ("sakura", "theme", "theme")
    f.write_text('{"felt": "blue", "background": "custom"}', encoding="utf-8")  # a choice stays
    s = _real_load_settings()
    assert (s.felt, s.background) == ("blue", "custom")
    f.write_text('{"skin": "sky", "felt": "green", "background": "dark"}', encoding="utf-8")
    s = _real_load_settings()
    assert (s.skin, s.felt, s.background) == ("sky", "green", "dark")


def _saved(tmp):
    import json

    f = tmp / "settings.json"
    if not f.exists():
        return {"log_dir": str(tmp / "games")}
    return {k: v for k, v in json.loads(f.read_text(encoding="utf-8")).items() if k in storage.Settings.__dataclass_fields__}


def test_random_seat_and_bot_assignment():
    from backend.engine.rules import Rules
    from backend.server.session import GameSession

    seats = set()
    for i in range(40):
        sess = GameSession(f"t{i}", Rules(), bot_temps=(0.0, 0.3, 1.0), bot_names=("东", "南", "西"))
        seats.add(sess.human)
        assert sorted(sess.players) == ["ai1", "ai2", "ai3", "human"]
        assert sess.players[sess.human] == "human"
        assert sess.game.names[sess.human] == "You"
        named = {p: sess.game.names[s] for s, p in enumerate(sess.players)}
        assert (named["ai1"], named["ai2"], named["ai3"]) == ("东", "南", "西")
    assert seats == {0, 1, 2, 3}
    assert sess.bot_temps == {"ai1": 0.0, "ai2": 0.3, "ai3": 1.0}


def test_saved_bot_names_are_kept(tmp_path, monkeypatch):
    """Whatever names are saved come back unchanged, including the old Mortal-A/B/C defaults."""
    monkeypatch.setattr(storage, "SETTINGS_FILE", tmp_path / "settings.json")
    for names in (["Mortal-A", "Mortal-B", "Mortal-C"], ["小A", "小B", "小C"]):
        storage.save_settings(storage.Settings(bot_names=names))
        assert _real_load_settings().bot_names == names


def test_pt_rules():
    s = storage.Settings()
    scores = [47200, 30000, 15000, 7800]
    assert storage.game_point(scores, 1, 0, "tonpuu", s) == 57.2  # (47200-30000)/1000 + 20 + 20
    assert storage.game_point(scores, 1, 0, "hanchan", s) == 57.2  # same for both lengths
    t = storage.Settings(pt_mode="tenhou", pt_dan=7)
    assert storage.game_point(scores, 1, 0, "hanchan", t) == 90
    assert storage.game_point(scores, 1, 0, "tonpuu", t) == 60
    assert storage.game_point(scores, 4, 3, "hanchan", t) == -120  # 七段 東南 4th
    assert storage.game_point(scores, 4, 3, "tonpuu", t) == -80  # 七段 東風 4th
    assert storage.game_point(scores, 3, 2, "tonpuu", t) == 0


def test_quit_saves_unfinished_log(tmp_settings):
    with TestClient(app) as client:
        new = {"length": "tonpuu", "seed": 3, "bots": "simple", "hints": False, "think": [0, 0]}
        game_id = client.post("/api/games", json=new).json()["game_id"]
        with client.websocket_connect(f"/api/games/{game_id}/ws") as ws:
            decisions = 0
            while decisions < 3:  # play a few of our decisions, then leave mid-kyoku
                msg = ws.receive_json()
                if "actions" in msg:
                    ws.send_json({"type": "action", "action": _pick(msg["actions"])})
                    decisions += 1
            ws.send_json({"type": "quit", "save": True})
            while (msg := ws.receive_json())["type"] != "quit":
                pass
            assert msg["saved"] and msg["saved"].endswith(f"{game_id}.json.gz")
        games = client.get("/api/logs").json()["games"]
        assert [g["id"] for g in games] == [game_id] and not games[0]["finished"]
        assert client.get(f"/api/games/{game_id}").status_code == 404  # session is gone
        assert client.post("/api/stats", json={}).json()["stat"] is None  # unfinished: not counted

        # quitting without saving leaves no log
        other = client.post("/api/games", json=new).json()["game_id"]
        with client.websocket_connect(f"/api/games/{other}/ws") as ws:
            ws.send_json({"type": "quit", "save": False})
            while (msg := ws.receive_json())["type"] != "quit":
                pass
            assert msg["saved"] is None
        assert [g["id"] for g in client.get("/api/logs").json()["games"]] == [game_id]


def test_avatar_presets(tmp_path, monkeypatch):
    bot = tmp_path / "bot"
    (bot / "saki_avatars").mkdir(parents=True)
    (bot / "model.py").write_text("")
    (bot / "saki_avatars" / "b.jpg").write_bytes(b"\xff\xd8jpeg")
    (bot / "saki_avatars" / "a.png").write_bytes(b"\x89PNGpng")
    (bot / "saki_avatars" / "notes.txt").write_text("not an image")
    (bot / "other").mkdir()
    (bot / "other" / "c.png").write_bytes(b"png")
    monkeypatch.setattr(storage, "load_settings", lambda: storage.Settings(log_dir=str(tmp_path / "games"), bot_dir=str(bot)))
    with TestClient(app) as client:
        presets = client.get("/api/settings").json()["avatar_presets"]
        assert [u.split("?")[0] for u in presets] == ["/api/avatar-presets/saki_avatars/a.png", "/api/avatar-presets/saki_avatars/b.jpg"]
        assert client.get(presets[1]).content == b"\xff\xd8jpeg"
        assert client.get("/api/avatar-presets/other/c.png").status_code == 404
        assert client.get("/api/avatar-presets/saki_avatars/notes.txt").status_code == 404
        assert client.get("/api/avatar-presets/..%2Fmodel.py").status_code == 404


def test_ron_does_not_wait_for_a_call_that_cannot_count(tmp_path, monkeypatch):
    """Another player's ron comes at once when the human could only call the tile."""
    import asyncio
    import json

    from backend import mortal
    from backend.engine.game import mask_event
    from backend.engine.rules import Rules
    from backend.server.session import GameSession, _overruled

    ron, pon, none = {"type": "hora"}, {"type": "pon"}, {"type": "none"}
    assert _overruled([pon, none], {1: ron, 2: None})
    assert not _overruled([ron, pon, none], {1: ron})  # a double ron: the human decides
    chi = {"type": "chi"}
    assert _overruled([chi, none], {1: pon, 2: none})  # a pon goes before a chi
    assert not _overruled([ron, chi, none], {1: pon})
    assert not _overruled([chi, none], {1: none, 2: None})

    beaten = overtaken = 0
    for seed in range(12):
        s = GameSession(f"r{seed}", Rules(), seed=seed, bots="simple", hints=False, think=(0, 0), human_seat=0, log_dir=tmp_path)

        async def reply(legal):
            return _pick(legal)

        monkeypatch.setattr(s, "_wait_human", reply)
        asyncio.run(s._run())
        msgs = [m for m in s.history if m["type"] == "event"]
        assert s.history[-1]["type"] == "saved"
        ref = mortal.libriichi().state.PlayerState(0)
        for i, ev in enumerate(s.game.log):
            cans = ref.update(json.dumps(mask_event(ev, 0)))
            if ev["type"] != "dahai" or not cans.can_act or ev["actor"] == 0:
                continue
            nxt = s.game.log[i + 1]
            if nxt["type"] == "hora" and nxt["actor"] != 0 and not cans.can_ron_agari:
                beaten += 1
                assert "actions" not in msgs[i]
            elif nxt["type"] in ("pon", "daiminkan") and nxt["actor"] != 0 and not (cans.can_ron_agari or cans.can_pon):
                overtaken += 1
                assert "actions" not in msgs[i]
            else:
                assert "actions" in msgs[i]  # every other chance is still asked
    assert beaten and overtaken
