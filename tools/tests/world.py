"""Monde simulé : horloge partagée + canal GUILD entre plusieurs clients French Kiss."""
import os
from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.environ.get("FK_ADDON", os.path.dirname(os.path.dirname(HERE)))
FILES = ["Locale.lua", "Core.lua", "Widgets.lua", "Market.lua", "AuctionButton.lua", "Comm.lua", "Guild.lua", "Calendar.lua"]


class World:
    def __init__(self, latency=0.2):
        self.t = 0.0
        self.latency = latency
        self.inflight = []  # (deliver_at, sender_client, prefix, msg, channel)
        self.clients = []
        self.log = []

    def add(self, name, **player):
        c = Client(self, name, player)
        self.clients.append(c)
        return c

    def step(self, dt=0.1):
        self.t += dt
        due = [m for m in self.inflight if m[0] <= self.t + 1e-9]
        self.inflight = [m for m in self.inflight if m[0] > self.t + 1e-9]
        for at, src, prefix, msg, channel in due:
            self.log.append((round(at, 2), src.name, bytes.fromhex(msg)[:60]))
            for c in self.clients:
                if c.online and c.guild == src.guild:
                    c.mock.DeliverHex(prefix, msg, channel, src.full)
        for c in self.clients:
            if c.online:
                c.mock.Step(dt)

    def run(self, seconds, dt=0.1):
        for _ in range(int(round(seconds / dt))):
            self.step(dt)


class Client:
    def __init__(self, world, name, player):
        self.world, self.name = world, name
        self.online = False
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        W = self.lua.table_from({
            "now": lambda: world.t,
            "send": lambda prefix, msg, channel, target: self._send(prefix, msg, channel),
        })
        src = open(os.path.join(HERE, "wowmock.lua"), encoding="utf-8").read()
        loader = self.lua.eval("function(src, W) return assert(loadstring(src, '@wowmock.lua'))(W) end")
        loader(src, W)
        self.mock = self.lua.globals().MOCK
        self.player = self.mock.player
        self.player.name = name
        for k, v in player.items():
            self.player[k] = v
        self.realm = self.player.realm
        self.full = f"{name}-{self.realm}"
        self.guild = self.player.guild
        self.ns = None

    def _send(self, prefix, msg, channel):
        if channel == "GUILD":
            self.world.inflight.append((self.world.t + self.world.latency, self, prefix, msg, channel))

    def load(self, saved=None, strict=True):
        if saved is not None:
            self.lua.globals().FrenchKiss_DB = saved
        if strict:
            self.mock.Strict()
        self.ns = self.mock.LoadAddon(ADDON, self.lua.table_from(FILES))
        return self.ns

    def login(self):
        self.online = True
        self.fire("PLAYER_LOGIN")

    def fire(self, event, *args):
        self.mock.FireEvent(event, *args)

    def prints(self):
        return list(self.mock.prints.values())

    def eval(self, code):
        return self.lua.eval(code)

    def exec(self, code):
        return self.lua.execute(code)
