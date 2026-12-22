"""A real game with a chosen deal and draws, for situations that rarely come up."""
import random

import backend.engine.game as engine
from backend.engine.actions import legal_actions
from backend.engine.tiles import full_set


def tiles(s: str) -> list[str]:
    """``"66s12z0p"`` -> tile names (0 = red five, z = E S W N P F C)."""
    out, digits = [], ""
    for ch in s:
        if ch.isdigit():
            digits += ch
            continue
        out += ["ESWNPFC"[int(d) - 1] if ch == "z" else f"5{ch}r" if d == "0" else d + ch for d in digits]
        digits = ""
    return out


class RiggedWall:
    """``hands`` (filled up to 13), ``draws`` in order from the dealer (seat 0), then the kan draws."""

    revealed = 1

    def __init__(self, hands: list[str], draws: str, rinshan: str = ""):
        pool = full_set()

        def take(s: str) -> list[str]:
            got = tiles(s)
            for t in got:
                pool.remove(t)
            return got

        self.dora = take("9p")
        self.hands = [take(h) for h in hands]
        self.live, self.rinshan = take(draws), take(rinshan)
        random.Random(5).shuffle(pool)
        for h in self.hands:
            while len(h) < 13:
                h.append(pool.pop())
        while len(self.rinshan) < 4:
            self.rinshan.append(pool.pop())
        self.dora += [pool.pop() for _ in range(4)]
        self.ura = [pool.pop() for _ in range(5)]
        self.live += pool

    def deal(self, oya):
        return self.hands

    def draw(self):
        return self.live.pop(0)

    def draw_rinshan(self):
        return self.rinshan.pop(0)

    def reveal_dora(self):
        self.revealed += 1
        return self.dora[self.revealed - 1]

    @property
    def dora_markers(self):
        return self.dora[: self.revealed]

    @property
    def ura_markers(self):
        return self.ura[: self.revealed]


def play_hand(monkeypatch, wall: RiggedWall, choose, limit: int = 400) -> list[dict]:
    """Play one hand; ``choose(seat, event, legal, state)`` picks an action or None (pass / tsumogiri)."""
    monkeypatch.setattr(engine, "Wall", lambda *a: wall)
    game = engine.Game(seed=1)
    gen = game.play()
    prompt = next(gen)
    while prompt.event["type"] != "end_kyoku" and len(game.log) < limit:
        actions = {}
        for seat, cans in prompt.need.items():
            legal = legal_actions(game._refs[seat], cans, game.state, seat, prompt.event)
            assert legal, (seat, prompt.event)
            quiet = [a for a in legal if a["type"] == "none" or a.get("tsumogiri")]
            actions[seat] = choose(seat, prompt.event, legal, game.state) or (quiet or [a for a in legal if a["type"] == "dahai"])[0]
        prompt = gen.send(actions)
    return game.log


def find(legal: list[dict], type_: str) -> dict | None:
    return next((a for a in legal if a["type"] == type_), None)
