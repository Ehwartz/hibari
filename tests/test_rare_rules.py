"""Rules that rarely come up, played through the engine with a rigged wall (Tenhou's rules)."""
import pytest

from backend.engine.scoring import waits
from backend.engine.state import Meld, SeatState
from backend.engine.tiles import kind
from tests.rigged import RiggedWall, find, play_hand, tiles


def _types(legal):
    return {a["type"] for a in legal}


@pytest.mark.parametrize(
    "hand, draw, kan",
    [
        ("111m234p567p78s22z", "1m", True),
        ("055m234p567p78s22z", "5m", True),  # with the red five
        ("111z234p567p3334s", "1z", True),
        ("111z234p567p3334s", "3s", False),  # 3334s waits on 2s 4s 5s
        ("33345m22p567p789s", "3m", False),
        ("111123m456p78s88p", "9m", False),  # four held already, another tile drawn (okuri-kan)
    ],
)
def test_ankan_after_riichi_only_with_the_same_waits(monkeypatch, hand, draw, kan):
    offers = []

    def choose(seat, ev, legal, st):
        if seat == 0 and st.seats[0].riichi_accepted and ev["type"] == "tsumo":
            offers.append(_types(legal))
        return find(legal, "reach") if seat == 0 else None

    # junk for the others that cannot call the first tiles
    play_hand(monkeypatch, RiggedWall([hand, "", "", ""], f"4z7z7z6z{draw}"), choose, limit=14)
    assert ("ankan" in offers[0]) == kan
    assert "dahai" in offers[0]


def _chankan(monkeypatch, draws):
    def choose(seat, ev, legal, st):
        if seat == 0:
            return find(legal, "kakan") or (find(legal, "pon") if ev["pai"] == "6s" else None)
        if seat == 1 and st.seats[0].melds:
            return find(legal, "hora") or find(legal, "reach")

    log = play_hand(monkeypatch, RiggedWall(["66s147m147p12355z", "234m567m23499p78s", "", ""], draws), choose)
    assert [e["type"] for e in log[-3:]] == ["kakan", "hora", "end_kyoku"]
    return {name for name, _ in log[-2]["yaku"]}


def test_chankan_keeps_ippatsu(monkeypatch):
    # seat 0 pons 6s, seat 1 declares riichi, seat 0 adds the fourth 6s within the go-around
    assert {"Riichi", "Ippatsu", "Chankan"} <= _chankan(monkeypatch, "4z6z6s1z2z2z6s")


def test_chankan_later_has_no_ippatsu(monkeypatch):
    yaku = _chankan(monkeypatch, "4z6z6s1z2z2z3z1z2z3z6s")
    assert "Chankan" in yaku and "Ippatsu" not in yaku


def test_riichi_on_a_wait_for_the_fifth_tile(monkeypatch):
    """7p 9p with 8p in your own closed kan: riichi is allowed (it used to end the game with an
    error), and the hand is tenpai at the draw."""
    discards = []

    def choose(seat, ev, legal, st):
        if seat == 0:
            if ev["type"] == "reach":
                discards.extend(a["pai"] for a in legal)
            return find(legal, "ankan") or find(legal, "reach")

    log = play_hand(monkeypatch, RiggedWall(["8888p79p666p777m2s", "", "", ""], "2s", "7z"), choose)
    assert "C" in discards
    assert {"type": "reach_accepted", "actor": 0} in log
    end = log[-2]
    assert end["type"] == "hora" or end["tenpai"][0]


def test_waits_on_a_tile_held_four_times():
    kan = Meld("ankan", None, ["8p"] * 4, None)
    assert waits(SeatState(hand=tiles("79p666p777m22s"), melds=[kan])) == [kind("8p")]
    # all four in the concealed hand (a single 1z beside its own triplet): not tenpai
    assert waits(SeatState(hand=tiles("1111z234m567p789s"))) == []


def test_passed_ron_is_furiten_until_your_discard(monkeypatch):
    asked = []

    def choose(seat, ev, legal, st):
        if seat == 1 and "hora" in _types(legal):
            asked.append((ev["type"], ev["actor"], ev["pai"]))
        return None

    # seat 1 waits on 6s 9s: passes 9s, is not offered 6s right after, is offered 9s next time around
    play_hand(monkeypatch, RiggedWall(["", "234m567m23499p78s", "", ""], "4z6z9s6s1z3z9s"), choose, limit=17)
    assert asked == [("dahai", 2, "9s"), ("dahai", 2, "9s")]


def test_passed_ron_after_riichi_is_furiten_for_good(monkeypatch):
    asked = []

    def choose(seat, ev, legal, st):
        if seat == 1 and "hora" in _types(legal):
            asked.append((ev["type"], ev["actor"], ev["pai"]))
        return find(legal, "reach") if seat == 1 else None

    play_hand(monkeypatch, RiggedWall(["", "234m567m23499p78s", "", ""], "4z6z9s1z1z3z6s2z3z9s"), choose, limit=26)
    assert asked == [("dahai", 2, "9s"), ("tsumo", 1, "9s")]  # the later 6s is gone, a tsumo is not
