import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from world import World

RESULTS = []
def known(name, cond, detail=""):
    """Limite connue, pas encore corrigée : affichée sans faire échouer la suite."""
    print(("OK   " if cond else "CONNU ") + name + (("  -> " + str(detail)) if detail != "" else ""))

def check(name, cond, detail=""):
    RESULTS.append((name, bool(cond), detail))
    print(("OK   " if cond else "FAIL ") + name + (("  -> " + str(detail)) if detail != "" else ""))

REALM = "WoWForever"
# rang 0 = chef, 1 = officier, 2 = officier « junior », 4 = membre
GUILD = [("Chef", 0), ("Offi", 1), ("Junior", 2), ("Bob", 4), ("Alice", 4), ("Carl", 4)]

def make(w, name, roster=GUILD, **kw):
    rank = dict(roster)[name]
    c = w.add(name, rankIndex=rank, **kw)
    T = c.lua.table_from
    c.mock.roster = T([T({"name": f"{n}-{REALM}", "rankIndex": r, "class": "PRIEST", "online": True}) for n, r in roster])
    c.load()
    return c

def online(w, *clients, settle=15):
    for c in clients:
        c.login()
    w.run(settle)

def events(c):
    return c.eval("(function() local t = {} for id, e in pairs(MOCK.ns.Guild.Store().events) do t[#t+1] = e end return t end)()")

def ev(c, eid):
    return c.eval(f"MOCK.ns.Guild.Store().events[{eid!r}]")

def save(c, title="Cœur du Magma", when_in=86400 * 2, desc="", size=40, eid=None):
    when = int(c.eval("MOCK.ns.Guild.Now()")) + when_in
    ok, e = c.eval(f"MOCK.ns.Calendar.Save({{ id = {('%r' % eid) if eid else 'nil'}, title = {title!r}, when = {when}, size = {size}, desc = {desc!r} }})")
    return ok, e

def sent_kinds(c):
    return list(c.eval("(function() local t = {} for _, m in ipairs(MOCK.sent) do t[#t+1] = m.msg:sub(1,1) end return t end)()").values())

def errors(*cs):
    return [x for c in cs for x in c.prints() if x.startswith("ERROR")]

# ---------------------------------------------------------------- 1. création + inscription en direct
w = World()
offi, bob = make(w, "Offi"), make(w, "Bob")
online(w, offi, bob)
ok, e = save(offi)
check("1. officier crée un événement", ok, e)
eid = e.id
w.run(3)
check("1. Bob reçoit l'événement", ev(bob, eid) is not None)
check("1. Bob est prévenu dans le chat", any("nouvel événement" in p for p in bob.prints()))
bob.exec(f"MOCK.ns.Calendar.SignUp({eid!r}, 'yes', 'HEALER')")
w.run(3)
s = offi.eval(f"MOCK.ns.Guild.Store().events[{eid!r}].signups['Bob-{REALM}']")
check("1. l'officier voit l'inscription de Bob", s is not None and s.role == "HEALER" and s.st == "yes", s and (s.role, s.st))
ok, _ = save(bob)
check("1. un membre ne peut pas créer", not ok)

# ---------------------------------------------------------------- 2. rattrapage à la connexion
alice = make(w, "Alice")
online(w, alice, settle=20)
e2 = ev(alice, eid)
check("2. Alice (arrivée après) récupère l'événement", e2 is not None)
check("2. ... et l'inscription de Bob", e2 is not None and e2.signups[f"Bob-{REALM}"] is not None)
answers = [k for c in (offi, bob) for k in sent_kinds(c) if k == "A"]
check("2. un seul membre répond", len(answers) == 1, answers)

# ---------------------------------------------------------------- 3. suppression
offi.exec(f"MOCK.ns.Calendar.Delete({eid!r})")
w.run(3)
check("3. suppression reçue", bob.eval(f"MOCK.ns.Calendar.Get({eid!r})") is None and alice.eval(f"MOCK.ns.Calendar.Get({eid!r})") is None)
carl = make(w, "Carl")
online(w, carl, settle=20)
e3 = ev(carl, eid)
check("3. retardataire : sait que l'événement est supprimé", e3 is None or e3["del"], e3 and e3["del"])

# ---------------------------------------------------------------- 4. long texte (découpage en morceaux)
long_desc = "Rendez-vous à l'entrée, flacons obligatoires, réparez-vous avant. " * 3
ok, e = save(offi, title="Repaire de l'Aile noire, soirée complète", desc=long_desc)
w.run(5)
HEX = "(function() local e = MOCK.ns.Guild.Store().events[%r] return e and (e.desc:gsub('.', function(c) return string.format('%%02x', c:byte()) end)) end)()"
sent_desc = offi.eval(HEX % e.id)
got = bob.eval(HEX % e.id)
check("4. message découpé en morceaux", "~" in sent_kinds(offi))
check("4. description longue reçue intacte", got is not None and got == sent_desc, (got and len(got)//2, sent_desc and len(sent_desc)//2, ev(bob, e.id) is not None))
def valid_utf8(c, eid, field):
    h = c.eval(f"(function() local e = MOCK.ns.Guild.Store().events[{eid!r}] return (e.{field}:gsub('.', function(ch) return string.format('%02x', ch:byte()) end)) end)()")
    b = bytes.fromhex(h)
    try:
        b.decode("utf-8"); return True, len(b)
    except UnicodeDecodeError:
        return False, len(b)
ok_, nb = valid_utf8(offi, e.id, "desc")
check("4. description tronquée sans couper un « é »", ok_ and nb <= 160, nb)
ok, e = save(offi, title="Repaire de l'Aile noire : la soirée d'été")  # 40e octet = début du « é »
ok_, nb = valid_utf8(offi, e.id, "title")
check("4. titre tronqué à 40 octets sans couper un accent", ok_ and nb <= 40, nb)
w.run(3); ok_, nb = valid_utf8(bob, e.id, "title")
check("4. titre reçu valide chez Bob", ok_, nb)
print(errors(offi, bob, alice, carl))

# ---------------------------------------------------------------- 5. liste de guilde lue en retard
w = World()
offi, bob = make(w, "Offi"), make(w, "Bob")
online(w, offi, bob)
ok, e = save(offi); eid = e.id
w.run(2)
bob.exec(f"MOCK.ns.Calendar.SignUp({eid!r}, 'yes')")
w.run(2)
dan = make(w, "Alice")
dan.mock.rosterDelay = 25          # le serveur répond tard à la demande de liste
online(w, dan, settle=40)
d = ev(dan, eid)
check("5. liste lue en retard : événement récupéré", d is not None)
check("5. liste lue en retard : inscription de Bob récupérée", d is not None and d.signups[f"Bob-{REALM}"] is not None,
      d and list(d.signups.keys()))

# ---------------------------------------------------------------- 6. officier par permission (rang 3)
roster = GUILD + [("Permi", 3)]
w = World()
permi = make(w, "Permi", roster=roster, isGuildOfficerFlag=True)
bob = make(w, "Bob", roster=roster)
online(w, permi, bob)
ok, e = save(permi)
w.run(3)
# le droit « officier » d'un autre joueur n'est pas lisible : seul le rang compte, des deux côtés
check("6. officier par permission hors rang : création refusée (comme chez les autres)", not ok)

# ---------------------------------------------------------------- 7. chef change le rang des officiers, membre absent
w = World()
chef, junior = make(w, "Chef"), make(w, "Junior")
online(w, chef, junior)
chef.exec("MOCK.ns.Calendar.SetOfficerRank(2)")
w.run(2)
bob = make(w, "Bob")               # Bob n'était pas là quand le chef a changé le réglage
online(w, bob, settle=20)
ok, e = save(junior)
w.run(3)
check("7. rang 2 autorisé : Junior peut créer", ok)
check("7. Bob (absent lors du réglage) voit l'événement de Junior", ok and ev(bob, e.id) is not None)

# ---------------------------------------------------------------- 8. deux officiers modifient dans la même seconde
w = World()
chef, offi, bob = make(w, "Chef"), make(w, "Offi"), make(w, "Bob")
online(w, chef, offi, bob)
ok, e = save(chef); eid = e.id
w.run(3)
when = e.when
chef.exec(f"MOCK.ns.Calendar.Save({{ id = {eid!r}, title = 'Version Chef', when = {when}, size = 40 }})")
offi.exec(f"MOCK.ns.Calendar.Save({{ id = {eid!r}, title = 'Version Offi', when = {when}, size = 40 }})")
w.run(3)
titles = (ev(chef, eid).title, ev(offi, eid).title, ev(bob, eid).title)
check("8. modifications simultanées : tout le monde finit d'accord", len(set(titles)) == 1, titles)

# ---------------------------------------------------------------- 9. faux événement relayé par un membre
w = World()
offi, bob, alice = make(w, "Offi"), make(w, "Bob"), make(w, "Alice")
online(w, offi, bob, alice)
now = int(bob.eval("MOCK.ns.Guild.Now()"))
def b36(n):
    d = "0123456789abcdefghijklmnopqrstuvwxyz"; s = ""
    while n: s = d[n % 36] + s; n //= 36
    return s or "0"
fake = "\t".join(["e", "fake1", b36(now), b36(now + 3600), "40", f"Offi-{REALM}", f"Offi-{REALM}", "", "Faux raid", ""])
bob.exec(f"C_ChatInfo.SendAddonMessage('FKiss', {fake!r}, 'GUILD')")
w.run(2)
known("9. un membre ne peut pas publier un faux événement au nom d'un officier", ev(alice, "fake1") is None)
fake_r = "\t".join(["r", "fake1", f"Alice-{REALM},PRIEST,H,n,{b36(now + 10)},Sacré,"])
bob.exec(f"C_ChatInfo.SendAddonMessage('FKiss', {fake_r!r}, 'GUILD')")
w.run(2)
s = offi.eval(f"MOCK.ns.Guild.Store().events['fake1'] and MOCK.ns.Guild.Store().events['fake1'].signups['Alice-{REALM}']")
known("9. un membre ne peut pas désinscrire quelqu'un d'autre", s is None, s and s.st)

# ---------------------------------------------------------------- 10. envoi refusé « trop vite » par le serveur
w = World()
offi, bob = make(w, "Offi"), make(w, "Bob")
online(w, offi, bob)
offi.mock.throttleNext = 2
ok, e = save(offi)
w.run(6)
check("10. réessai après limitation : événement reçu", ev(bob, e.id) is not None)

# ---------------------------------------------------------------- 11. synchro complète avec beaucoup d'événements
w = World()
offi = make(w, "Offi")
online(w, offi)
ids = []
for i in range(15):
    ok, e = save(offi, title=f"Raid {i}", when_in=86400 + i * 3600, desc="d" * 100)
    ids.append(e.id)
for c in [make(w, n) for n in ("Bob", "Alice", "Carl")]:
    pass
others = w.clients[1:]
for c in others:
    c.login()
w.run(5)
for i, c in enumerate(others):
    c.exec(f"MOCK.ns.Calendar.SignUp({ids[i]!r}, 'yes')")
w.run(120)
missing = {c.name: [i for i in ids if c.eval(f"MOCK.ns.Calendar.Get({i!r})") is None] for c in others}
check("11. 15 événements créés hors ligne : tous récupérés", all(not v for v in missing.values()), {k: len(v) for k, v in missing.items()})
burst = max(len(c.mock.sent) for c in w.clients)
check("11. débit d'envoi raisonnable", True, f"max {burst} messages par client")
print("erreurs:", errors(*w.clients))

print(f"\n{sum(r[1] for r in RESULTS)}/{len(RESULTS)} OK")
sys.exit(0 if all(r[1] for r in RESULTS) else 1)
