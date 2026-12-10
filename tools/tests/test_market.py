import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from world import World

RESULTS = []
def check(name, cond, detail=""):
    RESULTS.append((name, bool(cond), detail))
    print(("OK   " if cond else "FAIL ") + name + (("  -> " + str(detail)) if detail != "" else ""))

def fresh(saved=None):
    w = World()
    c = w.add("Lenny")
    c.mock.roster = c.lua.table_from([c.lua.table_from({"name": "Lenny-WoWForever", "rankIndex": 1, "class": "WARRIOR", "online": True})])
    c.load(saved); c.login(); w.run(6)
    return w, c

def ah(c, prices):
    """prices = {itemID: [(unitPrice, qty), ...]}"""
    T = c.lua.table_from
    for iid, lst in prices.items():
        c.mock.ah[iid] = T([T({"unitPrice": p, "quantity": q}) for p, q in lst])

# ------------------------------------------------------------------ prix
w, c = fresh()
M = c.ns.Market
check("SCAN_COUNT = objets surveillés", M.SCAN_COUNT == 56, M.SCAN_COUNT)

c.exec("MOCK.ns.Market.SetManualPrice(2770, 500)")
p, src, t = M.GetPrice(2770)
check("prix manuel seul", p == 500 and src == "manuel", (p, src))

# Auctionator en secours
c.exec("Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(owner, id) if id == 2771 then return 777 end end } } }")
p, src, _ = M.GetPrice(2771)
check("secours Auctionator", p == 777 and src == "Auctionator", (p, src))
p, src, _ = M.GetPrice(2770)
check("manuel prioritaire sur Auctionator", p == 500 and src == "manuel", (p, src))

# ------------------------------------------------------------------ bouton de l'HV + scan complet
w, c = fresh()
M = c.ns.Market
ah(c, {
    2770: [(200, 10), (100, 2), (150, 1)],    # moyenne des 5 moins chers : (2*100+150+2*200)/5 = 150
    12360: [(1000000, 1)],                    # une seule unité -> 1000000
    10620: [(300, 3), (300, 2), (900, 50)],   # 300
})
check("pas de bouton avant l'HV", c.ns.AuctionButton.Get() is None)
c.mock.OpenAH()
w.run(10)
check("aucun scan automatique à l'ouverture", not M.IsScanning() and len(c.mock.ahQueries) == 0, len(c.mock.ahQueries))
btn = c.ns.AuctionButton.Get()
check("bouton affiché à l'ouverture de l'HV", btn is not None and btn.IsShown(btn))
check("bouton posé sur la fenêtre de l'HV", c.eval("MOCK.ns.AuctionButton.Get():GetParent() == AuctionHouseFrame"))
check("bouton : texte avec le nombre d'objets", btn.GetText(btn) == "French Kiss : scanner 56 objets", btn.GetText(btn))
check("bouton cliquable", btn.IsEnabled(btn))
c.exec("FK_BTN1 = MOCK.ns.AuctionButton.Get()")
btn.Click(btn)
w.run(0.05)
check("clic : scan lancé", M.IsScanning(), M.Progress())
w.run(2)
check("bouton : progression pendant le scan", btn.GetText(btn).startswith("Scan ") and not btn.IsEnabled(btn), btn.GetText(btn))
n = len(c.mock.ahQueries)
btn.Click(btn); w.run(0.5)
check("second clic pendant le scan : ignoré", len(c.mock.ahQueries) <= n + 2 and M.Progress()[1] == 56, (n, len(c.mock.ahQueries)))
w.run(60)
check("scan terminé", not M.IsScanning(), M.Progress())
check("une requête par objet suivi", len(c.mock.ahQueries) == M.SCAN_COUNT, len(c.mock.ahQueries))
watched = set(c.eval("(function() local t = {} for _, k in ipairs(MOCK.ns.ITEM_ORDER) do t[MOCK.ns.ITEMS[k].id] = true end for _, it in ipairs(MOCK.ns.MINING) do t[it.id] = true end return t end)()").keys())
asked = set(q.id for q in c.mock.ahQueries.values())
check("seuls les objets concernés sont cherchés", asked == watched, asked ^ watched)
check("bouton : revient à l'état prêt", btn.GetText(btn) == "French Kiss : scanner 56 objets" and btn.IsEnabled(btn), btn.GetText(btn))
p = M.GetPrice(2770)[0]; check("prix cuivre = moyenne 5 moins chers", p == 150, p)
p = M.GetPrice(12360)[0]; check("prix arcanite", p == 1000000, p)
p = M.GetPrice(10620)[0]; check("prix thorium", p == 300, p)
qty = c.eval("MOCK.ns.db.prices[2770].scan.q"); check("quantité totale cuivre", qty == 13, qty)
done = [x for x in c.prints() if "scan terminé" in x]
check("message de fin", len(done) == 1 and "3 prix sur 56" in done[0], done)
check("lastScan enregistré", c.eval("MOCK.ns.db.lastScan") is not None)

c.fire("AUCTION_HOUSE_CLOSED")
check("bouton caché à la fermeture", not btn.IsShown(btn))
btn.Click(btn); w.run(5)
check("bouton caché : aucun scan", len(c.mock.ahQueries) == M.SCAN_COUNT, len(c.mock.ahQueries))
c.mock.OpenAH(); w.run(5)
check("réouverture : bouton réaffiché, un seul bouton", c.eval("MOCK.ns.AuctionButton.Get() == _G.FK_BTN1") and btn.IsShown(btn))
check("réouverture : toujours pas de scan auto", len(c.mock.ahQueries) == M.SCAN_COUNT, len(c.mock.ahQueries))

# anciens réglages du scan auto effacés de la sauvegarde
w = World()
c = w.add("Lenny")
c.mock.roster = c.lua.table_from([c.lua.table_from({"name": "Lenny-WoWForever", "rankIndex": 1, "class": "WARRIOR", "online": True})])
c.load(c.lua.table_from({"settings": c.lua.table_from({"autoScan": True, "autoScanEvery": 10})})); c.login(); w.run(6)
check("réglages autoScan retirés de la sauvegarde", c.eval("MOCK.ns.db.settings.autoScan") is None and c.eval("MOCK.ns.db.settings.autoScanEvery") is None)
c.exec("SlashCmdList.FRENCHKISS('aide')")
helps = c.prints()
check("/fk aide : commande scan présente, autoscan retirée", any("/fk scan" in x for x in helps) and not any("autoscan" in x for x in helps), [x for x in helps if "scan" in x])

# client sans la fenêtre AuctionHouseFrame : bouton en haut de l'écran
w, c = fresh()
c.mock.noAHFrame = True
c.mock.OpenAH(); w.run(1)
btn = c.ns.AuctionButton.Get()
check("sans AuctionHouseFrame : bouton sur UIParent", btn is not None and c.eval("MOCK.ns.AuctionButton.Get():GetParent() == UIParent") and btn.IsShown(btn))

# client sans l'HV moderne : pas de bouton
w, c = fresh()
c.exec("C_AuctionHouse = nil")
c.mock.OpenAH(); w.run(1)
check("sans C_AuctionHouse : pas de bouton", c.ns.AuctionButton.Get() is None)
errs = [x for x in c.prints() if x.startswith("ERROR")]
check("aucune erreur Lua (bouton)", not errs, errs)

# ------------------------------------------------------------------ délai dépassé + objet muet
w, c = fresh()
M = c.ns.Market
ah(c, {2770: [(100, 5)], 2771: [(50, 5)]})
c.mock.ahDrop[12360] = True
c.mock.OpenAH(); c.ns.Market.StartScan(); w.run(0.1)
first = c.mock.ahQueries[1].id
w.run(5)
check("bloqué sur l'objet muet avant 6 s", M.IsScanning() and len(c.mock.ahQueries) == 1, (first, len(c.mock.ahQueries)))
w.run(1.5)
check("passe à l'objet suivant après 6 s", len(c.mock.ahQueries) >= 2, len(c.mock.ahQueries))
w.run(80)
check("scan fini malgré l'objet muet", not M.IsScanning())
check("prix étain lu", M.GetPrice(2771)[0] == 50)

# ------------------------------------------------------------------ limitation de débit de l'HV
w, c = fresh()
M = c.ns.Market
c.mock.ahThrottled = True
c.mock.OpenAH(); M.StartScan(); w.run(5)
check("attend quand l'HV limite", len(c.mock.ahQueries) == 0 and M.IsScanning(), len(c.mock.ahQueries))
c.mock.ahThrottled = False
c.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY"); w.run(1.2)
check("repart après THROTTLED_SYSTEM_READY", len(c.mock.ahQueries) >= 1, len(c.mock.ahQueries))
dup = {}
for q in c.mock.ahQueries.values():
    dup[q.id] = dup.get(q.id, 0) + 1
w.run(60)
dup = {}
for q in c.mock.ahQueries.values():
    dup[q.id] = dup.get(q.id, 0) + 1
check("aucune requête en double (événement + filet 1 s)", max(dup.values()) == 1, {k: v for k, v in dup.items() if v > 1})

# ------------------------------------------------------------------ fermeture en plein scan
w, c = fresh()
M = c.ns.Market
c.mock.OpenAH(); M.StartScan(); w.run(3)
c.fire("AUCTION_HOUSE_CLOSED"); w.run(10)
check("fermeture : scan arrêté", not M.IsScanning(), M.Progress())
n = len(c.mock.ahQueries)
w.run(10)
check("fermeture : plus aucune requête", len(c.mock.ahQueries) == n)
errs = [x for x in c.prints() if x.startswith("ERROR")]
check("aucune erreur Lua", not errs, errs)

# ------------------------------------------------------------------ recherche manuelle
w, c = fresh()
M = c.ns.Market
c.mock.OpenAH()
ah(c, {3858: [(400, 20)]})
c.exec("C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(3858), {}, true)")
w.run(1)
check("recherche manuelle enregistrée", M.GetPrice(3858)[0] == 400, M.GetPrice(3858))

# ------------------------------------------------------------------ gains mensuels
w, c = fresh()
M = c.ns.Market
c.exec("""
local db = MOCK.ns.db
db.chars['Alchi-WoWForever'] = { cds = { arcanite = { endsAt = 0 } } }
db.chars['Cuir-WoWForever'] = { cds = { salt = { endsAt = 0 } } }
MOCK.ns.Market.SetManualPrice(12360, 1000000)  -- arcanite 100 po
MOCK.ns.Market.SetManualPrice(12363, 300000)   -- cristal 30 po
MOCK.ns.Market.SetManualPrice(12359, 20000)    -- thorium 2 po
""")
r = M.Craft("arcanite")
exp = (1000000 * 0.95 - 320000) * (30 * 86400 / (47 * 3600)) * 1 * 1
check("Craft arcanite : bénéfice mensuel", abs(r.monthly - exp) < 1, (r.monthly, exp))
total, details = M.Monthly()
check("Monthly sans prix du sel = arcanite seul", abs(total - exp) < 1 and details.salt.missing, (total, details.salt.missing))

# ------------------------------------------------------------------ fonte
w, c = fresh()
M, ns = c.ns.Market, c.ns
ores = sorted(k for k in ns.SMELT_BY_ORE.keys())
check("minerais fondables", ores == [2770, 2771, 2772, 2775, 2776, 3858, 7911, 10620, 11370, 248815, 249426], ores)
check("sombrefer : 8 minerais", ns.SMELT_BY_ORE[11370].need == 8)
check("azérothium : 2 pechblendes", ns.SMELT_BY_ORE[249426].need == 2)
c.exec("""
local M = MOCK.ns.Market
M.SetManualPrice(11370, 1000)   -- minerai sombrefer 10 pa
M.SetManualPrice(11371, 10000)  -- barre 1 po
M.SetManualPrice(249426, 5000)  -- pechblende 50 pa
M.SetManualPrice(249726, 20000) -- barre d'azérothium 2 po
M.SetManualPrice(2770, 100) M.SetManualPrice(2840, 50) -- cuivre : la barre vaut moins
""")
i = M.SmeltInfo(11370)
check("sombrefer : gain par minerai", abs(i.gain - (10000 * .95 / 8 - 1000 * .95)) < 1e-6, i.gain)
i = M.SmeltInfo(249426)
check("azérothium sans prix du charbon", abs(i.gain - (20000 * .95 / 2 - 5000 * .95)) < 1e-6 and i.coal == 1, (i.gain, i.coal))
c.exec("MOCK.ns.Market.SetManualPrice(3857, 2000)")
i = M.SmeltInfo(249426)
check("azérothium avec charbon (1 charbon / 2 minerais)", abs(i.gain - (20000 * .95 / 2 - 5000 * .95 - 1000)) < 1e-6, i.gain)
check("charbon absent du scan HV", not c.eval("(function() for _, k in ipairs(MOCK.ns.ITEM_ORDER) do end return false end)()") and c.eval("MOCK.ns.MINING_SET[3857]") is None)
total, lst = M.SmeltGain(c.lua.table_from({11370: 17, 249426: 5, 2770: 40}))
exp = (10000 * .95 / 8 - 950) * 16 + (20000 * .95 / 2 - 4750 - 1000) * 4
check("SmeltGain : arrondi au lot, cuivre ignoré", abs(total - exp) < 1e-6 and len(lst) == 2, (total, exp, len(lst)))
check("SmeltGain : tri par gain", lst[1].gain >= lst[2].gain)

# ------------------------------------------------------------------ butin de minage
w, c = fresh()
link = "|cffffffff|Hitem:2770::::::::60:::::|h[Minerai de cuivre]|h|r"
c.fire("CHAT_MSG_LOOT", "Vous recevez le butin : " + link + "x3.", "", "", "", "Lenny", "", 0, 0, "", 0, 1, "Player-1-0000Lenny")
c.fire("CHAT_MSG_LOOT", "Vous recevez le butin : " + link + ".", "", "", "", "Lenny", "", 0, 0, "", 0, 2, "Player-1-0000Lenny")
c.fire("CHAT_MSG_LOOT", "Vous recevez le butin : " + link + "x2.", "", "", "", "Autre", "", 0, 0, "", 0, 3, "Player-1-0000Autre")
n = c.eval("MOCK.ns.miningSession[2770]")
check("butin : 3 + 1, celui d'un autre ignoré", n == 4, n)
check("butin : filons comptés", c.eval("MOCK.ns.mineStats.nodes") == 1, c.eval("MOCK.ns.mineStats.nodes"))
c.exec("MOCK.ns.Market.SetManualPrice(2770, 100)")
s = M = c.ns.Market.Session()
check("Session : valeur après taxe", abs(s.value - 4 * 100 * .95) < 1e-6, s.value)
c.mock.bags[11370] = 9; c.mock.bank[11370] = 7
c.exec("MOCK.ns.RecordMats()")
m = c.ns.Market.Mining()
check("stock minage : sacs + banque", c.eval("MOCK.ns.charDB.mining[11370]") == 16)

errs = [x for x in c.prints() if x.startswith("ERROR")]
check("aucune erreur Lua (fin)", not errs, errs)
print("UNDEFINED:", sorted(set(k.split(" @")[0] for k in c.mock.undefined.keys())))
print(f"\n{sum(r[1] for r in RESULTS)}/{len(RESULTS)} OK")
sys.exit(0 if all(r[1] for r in RESULTS) else 1)
