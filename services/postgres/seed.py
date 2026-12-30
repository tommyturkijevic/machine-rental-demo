#!/usr/bin/env python3
"""Synthetic Swedish data (SEEDING_SPEC 5-7). Same seed, same data; dates are relative to the day it runs. Replaces everything in schema rental.
env: PGHOST PGPASSWORD SEED"""
import datetime as dt, json, math, os, pathlib, random, time, zoneinfo
import psycopg
from faker import Faker

SEED = int(os.environ.get("SEED") or 20270101); random.seed(SEED); Faker.seed(SEED); fake = Faker("sv_SE")
TZ = zoneinfo.ZoneInfo("Europe/Stockholm"); NOW = dt.datetime.now(TZ).replace(second=0, microsecond=0); TODAY = NOW.date(); D = dt.timedelta
at = lambda day, h=7, m=0: dt.datetime.combine(day, dt.time(h, m), TZ)
MON = TODAY + D(days=(7 - TODAY.weekday()) or 7); FRI = MON + D(days=4)      # "next week, Monday to Friday"
ALL = []; put = lambda table, **row: ALL.append((table, row)) or row
A = {"book": "agent-booking-assistant", "quote": "agent-quote-upsell", "damage": "agent-damage-triage", "route": "agent-logistics-planner"}

DEPOTS = [("depot-goteborg", "Depot Göteborg", "Göteborg", "Ringögatan 12, 417 07 Göteborg", 57.7205, 11.9660), ("depot-stockholm", "Depot Stockholm", "Stockholm", "Västberga allé 36, 126 30 Hägersten", 59.2960, 18.0070),
          ("depot-malmo", "Depot Malmö", "Malmö", "Fosievägen 18, 214 31 Malmö", 55.5740, 13.0290)]
for i, n, c, a, la, lo in DEPOTS: put("depot", id=i, ou_id="ou-" + i, name=n, city=c, address=a, lat=la, lon=lo)
for i, p in (("PA-5", 5), ("PA-8", 8), ("PA-12", 12)): put("price_agreement", id=i, name=f"Ramavtal {p} %", discount_pct=p)
CUST = {"byggpartner-vast": ("Byggpartner Väst AB", "556812-4019", 250000, 8, ["depot-goteborg", "depot-malmo"], 142500), "lindqvist-mark": ("Lindqvist Mark & Anläggning AB", "556903-2281", 400000, 12, ["depot-goteborg"], 196000),
        "sjobris-bygg": ("Sjöbris Bygg AB", "556744-9102", 200000, 5, ["depot-stockholm", "depot-goteborg"], 188000), "kvist-el": ("Kvist El & Installation AB", "556619-7734", 150000, 5, ["depot-goteborg", "depot-stockholm"], 48200),
        "norrstrand-fastighet": ("Norrstrand Fastighetsservice AB", "556531-0887", 180000, 5, ["depot-stockholm"], 61300), "alvhem-anlaggning": ("Älvhem Anläggning AB", "556277-4150", 300000, 8, ["depot-malmo", "depot-goteborg"], 118400)}
for i, (n, o, lim, disc, deps, _) in CUST.items():
    put("customer_company", id=i, ou_id="ou-" + i, name=n, org_number=o, credit_limit=lim, payment_terms_days=30, price_agreement_id=f"PA-{disc}", billing_email=f"faktura@{i}.example")
    for d in deps: put("customer_depot", customer_id=i, depot_id=d)

def person(sub, name, email, role, depot=None, cust=None): put("app_user", sub=sub, display_name=name, email=email, org_kind="CUSTOMER" if cust else "RENTAL", depot_id=depot, customer_id=cust, roles=[role])
G = "depot-goteborg"
for u, n, r, d, c in [("erik", "Erik Sandberg", "customer-orderer", None, "byggpartner-vast"), ("anna", "Anna Lindberg", "customer-admin", None, "byggpartner-vast"), ("maria", "Maria Ek", "customer-admin", None, "sjobris-bygg"), ("johan", "Johan Berg", "counter-sales", G, None),
                      ("karim", "Karim Haddad", "depot-driver", G, None), ("sara", "Sara Nilsson", "service-tech", G, None), ("peter", "Peter Åkesson", "branch-manager", G, None), ("lena", "Lena Holm", "rental-admin", None, None)]:
    person("nordvik-" + u, n, f"{u}@{c or 'nordvik'}.example", r, d, c)
person("staff-mikael", "Mikael Holm", "mikael@nordvik.example", "depot-driver", G)
STAFF = {G: ["nordvik-karim", "staff-mikael"]}
for dep in ("depot-stockholm", "depot-malmo"):
    for r in ("counter-sales", "depot-driver", "depot-driver", "service-tech", "branch-manager"):
        n = fake.unique.first_name() + " " + fake.last_name(); s = f"staff-{len(ALL)}"; person(s, n, s + "@nordvik.example", r, dep)
        if r == "depot-driver": STAFF.setdefault(dep, []).append(s)
ORDERER = {"byggpartner-vast": ["nordvik-erik", "nordvik-anna"], "sjobris-bygg": ["nordvik-maria"]}
for c in CUST:
    for k in range(2):
        s = f"cust-{c}-{k}"; person(s, fake.unique.first_name() + " " + fake.last_name(), f"{s}@{c}.example", "customer-orderer" if k else "customer-admin", cust=c); ORDERER.setdefault(c, []).append(s)

# name, address, city, zone, lat, lon
PROJ = {"byggpartner-vast": [("Skola Mölndal etapp 2", "Kvarnbygatan 14, 431 34 Mölndal", "Mölndal", 2, 57.6560, 12.0180), ("Kv. Älven 4, Hisings Backa", "Älvebacksgatan 4, 422 46 Hisings Backa", "Göteborg", 1, 57.7480, 11.9790), ("Parkeringshus Frölunda", "Marconigatan 21, 421 44 Västra Frölunda", "Göteborg", 2, 57.6530, 11.9110)],
        "lindqvist-mark": [("Gång- och cykelväg Askim", "Sisjövägen 42, 436 32 Askim", "Askim", 2, 57.6310, 11.9470), ("VA-arbete Partille", "Göteborgsvägen 88, 433 63 Sävedalen", "Partille", 2, 57.7330, 12.0830), ("Markarbete Kungälv", "Trankärrsgatan 7, 442 31 Kungälv", "Kungälv", 3, 57.8710, 11.9750)],
        "sjobris-bygg": [("Brf Sjöutsikten", "Hammarby kaj 20, 120 32 Stockholm", "Stockholm", 1, 59.3030, 18.0980), ("Kontor Lindholmen", "Lindholmspiren 9, 417 56 Göteborg", "Göteborg", 1, 57.7070, 11.9380), ("Förskola Nacka", "Värmdövägen 210, 131 42 Nacka", "Nacka", 2, 59.3090, 18.1640)],
        "kvist-el": [("Elinstallation Gårda", "Drakegatan 6, 412 50 Göteborg", "Göteborg", 1, 57.7030, 11.9950), ("Ställverk Solna", "Hagalundsgatan 11, 169 66 Solna", "Solna", 1, 59.3640, 18.0050)],
        "norrstrand-fastighet": [("Fasadrenovering Vasastan", "Odengatan 71, 113 22 Stockholm", "Stockholm", 1, 59.3430, 18.0520), ("Takbyte Bromma", "Drottningholmsvägen 330, 168 74 Bromma", "Stockholm", 2, 59.3380, 17.9390)],
        "alvhem-anlaggning": [("Hyllie kvarter 12", "Hyllie boulevard 12, 215 32 Malmö", "Malmö", 1, 55.5630, 12.9750), ("Hamnplan Limhamn", "Strandgatan 40, 216 12 Limhamn", "Malmö", 2, 55.5820, 12.9300), ("Logistikyta Torslanda", "Torslandavägen 5, 418 79 Göteborg", "Göteborg", 2, 57.7170, 11.8480)]}
PID, CC = {}, {}
for c, ps in PROJ.items():
    for k, (n, a, city, z, la, lo) in enumerate(ps): PID.setdefault(c, []).append(put("project", id=f"PRJ-{c[:4].upper()}-{k+1}", customer_id=c, name=n, site_address=a, city=city, zone=z, lat=la, lon=lo, starts_on=TODAY - D(days=90), ends_on=TODAY + D(days=240)))
    for code, n in [("CC-410", "Mark"), ("CC-520", "Betong"), ("CC-610", "Installation")][: 3 if c in ("byggpartner-vast", "lindqvist-mark", "alvhem-anlaggning") else 2]: CC.setdefault(c, []).append(put("cost_centre", id=f"{c}-{code}", customer_id=c, code=code, name=n))

for i, (e, s, ic) in {"excavators": ("Excavators", "Grävmaskiner", "excavator"), "lifts": ("Lifts", "Liftar", "scissor"), "compactors": ("Compactors", "Vibratorplattor", "plate"), "generators": ("Generators", "Elverk", "generator"), "scaffolding": ("Scaffolding", "Ställningar", "scaffold"), "small-tools": ("Small tools", "Handverktyg", "breaker")}.items():
    put("category", id=i, name_en=e, name_sv=s, icon=ic, sort=len([x for x in ALL if x[0] == "category"]))
ADD = [("tilt-bucket", "Tiltskopa", "Tilt bucket", 1250, "RENTAL", "Grades slopes and trenches without moving the machine.", "Planerar slänter och schakt utan att flytta maskinen."), ("breaker-att", "Hydraulhammare", "Hydraulic breaker", 1650, "RENTAL", "For rock or old concrete in the ground.", "För berg eller gammal betong i marken."),
       ("safety-kit", "Skyddspaket", "Safety kit", 150, "RENTAL", "Helmet, vest and cones, ready on site.", "Hjälm, väst och koner, klart på plats."), ("fuel-can", "Dieseldunk 20 l", "Diesel can 20 l", 240, "RENTAL", "Avoids a stop on the first day.", "Slipp stopp första dagen."),
       ("training", "Operatörsgenomgång", "Operator introduction", 890, "RENTAL", "One hour on site with a technician.", "En timme på plats med tekniker."), ("gps", "GPS-spårning", "GPS tracking", 120, "WEEK", "See where the machine is.", "Se var maskinen är."), ("cable-kit", "Kabelpaket 25 m", "Cable kit 25 m", 320, "RENTAL", "Distribution box and cable.", "Central och kabel.")]
for a in ADD: put("addon", **dict(zip(("id", "name", "name_en", "price", "per", "reason_en", "reason_sv"), a)))

EX, LF, CP, GN, SC, ST = "excavators", "lifts", "compactors", "generators", "scaffolding", "small-tools"
# category, name, maker, kind, scale, daily, weekly, deposit, tank, certificate, specs, units at Göteborg / Stockholm / Malmö
MODELS = [(EX, "Minigrävare 1,8 t", "Kubota", "excavator", .62, 1450, 5200, 5000, 40, None, {"weightKg": 1800, "digDepthM": 2.3, "widthM": 0.99, "powerKw": 12}, (6, 3, 3)), (EX, "Minigrävare 2,7 t", "Yanmar", "excavator", .72, 1750, 6300, 6000, 45, None, {"weightKg": 2700, "digDepthM": 2.8, "widthM": 1.5, "powerKw": 15}, (3, 2, 2)),
    (EX, "Grävmaskin 5 t", "Volvo", "excavator", .85, 2350, 8400, 8000, 75, "ME-bevis", {"weightKg": 5000, "digDepthM": 3.5, "widthM": 1.95, "powerKw": 29}, (2, 2, 1)), (EX, "Grävmaskin 8 t", "Volvo", "excavator", 1, 3200, 11500, 10000, 120, "ME-bevis", {"weightKg": 8200, "digDepthM": 4.2, "widthM": 2.3, "powerKw": 43}, (3, 2, 2)),
    (EX, "Minidumper 1 t", "Wacker Neuson", "dumper", .8, 890, 3200, 3000, 20, None, {"payloadKg": 1000, "widthM": 0.99, "tipHeightM": 1.4}, (3, 2, 2)), (EX, "Hjuldumper 3 t", "Thwaites", "dumper", 1.1, 1650, 5900, 6000, 45, "Hjuldumper", {"payloadKg": 3000, "widthM": 1.85, "tipHeightM": 1.7}, (2, 1, 1)),
    (LF, "Saxlift 8 m", "Genie", "scissor", .9, 890, 3100, 3000, 0, "Liftkort", {"workingHeightM": 7.8, "liftCapacityKg": 230, "widthM": 0.81, "drive": "El"}, (4, 3, 3)), (LF, "Saxlift 10 m", "JLG", "scissor", 1, 1090, 3800, 3500, 0, "Liftkort", {"workingHeightM": 9.9, "liftCapacityKg": 320, "widthM": 1.2, "drive": "El"}, (3, 2, 2)), (LF, "Saxlift diesel 12 m", "Haulotte", "scissor", 1.15, 1490, 5300, 4500, 60, "Liftkort", {"workingHeightM": 12, "liftCapacityKg": 450, "widthM": 1.8, "drive": "Diesel 4x4"}, (2, 1, 1)),
    (LF, "Bomlift 16 m", "JLG", "boom", 1, 1950, 6900, 5000, 65, "Liftkort", {"workingHeightM": 16, "reachM": 9.1, "liftCapacityKg": 230, "drive": "Diesel 4x4"}, (3, 2, 2)), (LF, "Bomlift 20 m", "Genie", "boom", 1.18, 2650, 9400, 7000, 75, "Liftkort", {"workingHeightM": 20, "reachM": 12.4, "liftCapacityKg": 227, "drive": "Diesel 4x4"}, (1, 1, 1)),
    (CP, "Vibratorplatta 100 kg", "Wacker Neuson", "plate", .85, 350, 1200, 1000, 4, None, {"weightKg": 100, "plateWidthM": 0.5, "forceKn": 16}, (6, 4, 3)), (CP, "Vibratorplatta 200 kg", "Bomag", "plate", .95, 490, 1750, 1500, 5, None, {"weightKg": 200, "plateWidthM": 0.6, "forceKn": 32}, (3, 2, 2)), (CP, "Vibratorplatta 450 kg", "Dynapac", "plate", 1.1, 790, 2800, 2500, 7, None, {"weightKg": 450, "plateWidthM": 0.75, "forceKn": 60}, (2, 1, 1)), (CP, "Vält 1,6 t", "Dynapac", "roller", 1, 1250, 4400, 4500, 23, "Vältbevis", {"weightKg": 1600, "drumWidthM": 0.9, "powerKw": 16}, (2, 1, 1)),
    (GN, "Elverk 6 kVA", "Honda", "generator", .65, 290, 990, 1000, 15, None, {"powerKva": 6, "noiseDb": 69, "runtimeH": 8}, (3, 2, 2)), (GN, "Elverk 20 kVA", "Atlas Copco", "generator", .85, 780, 2700, 2000, 80, None, {"powerKva": 20, "noiseDb": 62, "runtimeH": 20}, (4, 2, 2)), (GN, "Elverk 60 kVA", "Atlas Copco", "generator", 1.05, 1450, 5100, 5000, 170, None, {"powerKva": 60, "noiseDb": 64, "runtimeH": 15}, (2, 1, 1)), (GN, "Elverk 100 kVA", "Himoinsa", "generator", 1.2, 1990, 7100, 7000, 240, None, {"powerKva": 100, "noiseDb": 66, "runtimeH": 12}, (1, 1, 1)), (GN, "Ljusmast LED 9 m", "Generac", "lighttower", 1, 590, 2050, 2000, 110, None, {"mastHeightM": 9, "lumens": 180000, "runtimeH": 90}, (3, 2, 1)),
    (SC, "Fasadställning 50 m²", "Layher", "scaffold", 1, 420, 1450, 2000, 0, "Ställningsintyg", {"areaM2": 50, "heightM": 6, "loadClass": 3}, (3, 2, 2)), (SC, "Fasadställning 100 m²", "Layher", "scaffold", 1.15, 760, 2650, 3500, 0, "Ställningsintyg", {"areaM2": 100, "heightM": 8, "loadClass": 3}, (2, 2, 1)), (SC, "Rullställning 6 m", "Instant", "scaffold", .75, 240, 820, 800, 0, None, {"heightM": 6, "platformM": 1.8, "loadClass": 3}, (3, 2, 1)),
    (ST, "Betongbilningsmaskin", "Hilti", "breaker", 1, 290, 950, 500, 0, None, {"weightKg": 15, "impactJ": 68, "powerW": 2100}, (6, 3, 2)), (ST, "Bilhammare 10 kg", "Hilti", "breaker", .85, 220, 720, 400, 0, None, {"weightKg": 10, "impactJ": 26, "powerW": 1600}, (3, 2, 2)), (ST, "Kärnborr 200 mm", "Husqvarna", "coredrill", 1, 480, 1650, 1500, 0, None, {"maxDiameterMm": 200, "powerW": 3200}, (2, 1, 1)), (ST, "Betongsåg 400 mm", "Husqvarna", "saw", 1, 450, 1550, 1500, 4, None, {"bladeMm": 400, "cutDepthMm": 145}, (2, 2, 1)), (ST, "Byggfläkt 9 kW", "El-Björn", "heater", 1, 160, 520, 300, 0, None, {"powerKw": 9, "airflowM3h": 800}, (3, 2, 1)), (ST, "Byggavfuktare 50 l", "Corroventa", "heater", 1.1, 260, 890, 700, 0, None, {"litresPerDay": 50}, (2, 1, 1)), (ST, "Slagborrmaskin SDS-Max", "Bosch", "breaker", .75, 190, 640, 300, 0, None, {"weightKg": 7, "impactJ": 12.5}, (2, 2, 1))]
PRE = {EX: "EX", LF: "LF", CP: "CP", GN: "GN", SC: "SC", ST: "ST"}; HEAVY = ("excavator", "dumper", "roller", "boom")
ADDONS = {"excavator": ["tilt-bucket", "breaker-att", "safety-kit", "fuel-can", "gps"], "generator": ["cable-kit", "fuel-can", "gps"], "scissor": ["safety-kit", "training"], "boom": ["safety-kit", "training", "gps"]}
M, U, cnt = {}, {}, {}
for cat, name, maker, kind, sc, d, w, dep, tank, cert, specs, n in MODELS:
    i = name.lower().translate(str.maketrans("åäöé², ", "aaoe2--")).replace("--", "-").replace("--", "-")
    M[name] = put("machine_model", id=i, category_id=cat, name=name, manufacturer=maker, specs=specs, daily_rate=d, weekly_rate=w, deposit=dep, extra_hour_rate=round(d / 10) if kind in HEAVY else None, required_certificate=cert, service_interval_hours=500 if tank else None,
        kind=kind, scale=sc, tank_litres=tank, heavy=kind in HEAVY, addons=ADDONS.get(kind, ["safety-kit"]))
    put("maintenance_plan", model_id=i, interval_hours=500 if tank else None, interval_months=12, checklist=["Olja och filter", "Hydraulslangar", "Säkerhetsfunktioner"])
    for (dp, *_), k in zip(DEPOTS, n):
        for _ in range(k):
            cnt[cat] = cnt.get(cat, 0) + 1; uid = f"NV-{PRE[cat]}-{cnt[cat]:04d}"; hrs = random.randint(120, 3400); last = hrs - random.randint(20, 430)
            if cat == EX and cnt[cat] == 7: pass
            U[uid] = put("machine_unit", id=uid, model_id=i, depot_id=dp, serial_no=fake.bothify("??######").upper(), year=random.randint(2019, 2026), status="AVAILABLE", meter_hours=hrs, fuel_level_pct=100 if tank else None, last_service_hours=last if tank else None, next_service_due_hours=last + 500 if tank else None)
# Story units: NV-EX-0007, 0012 and 0014 are minigrävare 1,8 t in Göteborg, NV-LF-0008 a saxlift 8 m
MINI, SAX = M["Minigrävare 1,8 t"], M["Saxlift 8 m"]
def swap(uid, model, depot):
    u = U[uid]
    if u["model_id"] == model["id"] and u["depot_id"] == depot: return
    o = next(x for x in U.values() if x["model_id"] == model["id"] and x["depot_id"] == depot and x["id"] not in STORY)
    for k in ("model_id", "depot_id", "last_service_hours", "next_service_due_hours", "fuel_level_pct"): u[k], o[k] = o[k], u[k]
STORY = {"NV-EX-0007", "NV-EX-0012", "NV-EX-0014", "NV-LF-0008"}
for x in ("NV-EX-0007", "NV-EX-0012", "NV-EX-0014"): swap(x, MINI, G)
swap("NV-LF-0008", SAX, G)
U["NV-EX-0007"].update(meter_hours=515, last_service_hours=0, next_service_due_hours=500); U["NV-EX-0012"].update(meter_hours=1286, last_service_hours=1010, next_service_due_hours=1510, fuel_level_pct=30)

BY = {m["id"]: m for m in M.values()}; BUSY = {}
def free(uid, a, b): return all(b + D(hours=2) <= x or a - D(hours=2) >= y for x, y in BUSY.get(uid, []))
def block(uid, a, b, why, ref): BUSY.setdefault(uid, []).append((a, b)); put("availability_block", unit_id=uid, starts_at=a, ends_at=b, reason=why, ref_id=ref)
def price(m, days): return min(w * m["weekly_rate"] + max(0, days - 7 * w) * m["daily_rate"] for w in range(0, math.ceil(days / 7) + 1))
FEE = {1: 650, 2: 950, 3: 1450}
def totals(models, days, disc, zone, delivery, waiver=False):
    rent = sum(price(m, days) for m in models); net = rent - round(rent * disc / 100); w = round(net * .08) if waiver else 0
    return net + w + (2 * FEE[zone] if delivery else 0), sum(m["deposit"] for m in models)
seqs = {}
def seq(p, start): seqs[p] = seqs.get(p, start - 1) + 1; return seqs[p]
YEAR = 2027 if TODAY.year < 2027 else TODAY.year
def pic(kind_, bid, uid, side, state, ins=None, dr=None, when=None):
    k = BY[U[uid]["model_id"]]["kind"]; put("condition_photo", id=f"PH-{seq('ph', 1):05d}", inspection_id=ins, damage_report_id=dr, file_path=f"seed/{k}-{side}-{state}.jpg", caption=f"{uid} {side} {'utlämning' if kind_ == 'CHECK_OUT' else 'återlämning'}", side=side, taken_at=when)
def inspect(bid, uid, kind, when, hours, fuel, clean="OK", sides=("front",), state="clean", notes=None):
    i = f"INS-{seq('ins', 1):05d}"
    put("inspection", id=i, booking_id=bid, unit_id=uid, kind=kind, meter_hours=hours, fuel_level_pct=fuel, cleanliness=clean, performed_by_sub="nordvik-sara" if U[uid]["depot_id"] == G else None, performed_at=when, notes=notes, checklist={"hydraulics": True, "undercarriage": True, "attachment": state != "damaged", "cleaned": clean != "SOILED"})
    for s in sides: pic(kind, bid, uid, s, state if not (state == "damaged" and s != "attachment") else "dirty", i, when=when)
    return i
LIVE = ("CONFIRMED", "READY", "ON_RENT", "RETURN_DUE", "RETURNED")
def booking(cust, uids, a, b, status, bid=None, proj=0, cc=0, dep=None, delivery=True, disc=None, source=None, waiver=False, models=None, jobs=True, **more):
    bid = bid or f"B-{YEAR}-{seq('b', 20):06d}"; ms = models or [BY[U[u]["model_id"]] for u in uids]; dep = dep or U[uids[0]]["depot_id"]; p = PID[cust][proj]; days = (b.date() - a.date()).days + 1
    net, deposit = totals(ms, days, CUST[cust][3] if disc is None else disc, p["zone"], delivery, waiver); who = random.choice(ORDERER[cust])
    put("booking", id=bid, customer_id=cust, depot_id=dep, project_id=p["id"], cost_centre_id=CC[cust][cc % len(CC[cust])]["id"], status=status, starts_at=a, ends_at=b, fulfilment="DELIVERY" if delivery else "CUSTOMER_PICKUP", site_address=p["site_address"] if delivery else None,
        requested_by_sub=who, approved_by_sub="nordvik-johan" if status in LIVE + ("CLOSED",) and dep == G else None, hold_expires_at=NOW + D(hours=31) if status == "RESERVED" else None, source=source or random.choice(["PORTAL", "PORTAL", "COUNTER", "ASSISTANT"]), waiver=waiver, net=net, deposit=deposit, created_at=min(a - D(days=random.randint(2, 9)), NOW - D(minutes=40)), **more)
    for k, m in enumerate(ms):
        u = uids[k] if k < len(uids) else None; put("booking_line", booking_id=bid, model_id=m["id"], unit_id=u, daily_rate=m["daily_rate"], weekly_rate=m["weekly_rate"])
        if u and status not in ("REQUESTED", "CANCELLED"): block(u, a, b, "BOOKING", bid)
        if u and status in ("ON_RENT", "RETURN_DUE", "READY", "RESERVED", "CONFIRMED") and a <= NOW + D(days=1): U[u]["status"] = {"READY": "RESERVED", "RETURN_DUE": "ON_RENT", "CONFIRMED": "RESERVED"}.get(status, status)
    if status in LIVE + ("CLOSED",):
        k = f"K-{bid[2:]}"; put("rental_contract", id=k, booking_id=bid, terms_version="2026-1", deposit_amount=deposit, accepted_by_sub=ORDERER[cust][-1], accepted_at=a - D(days=1))
        put("deposit", id="DEP-" + bid[2:], contract_id=k, amount=deposit, status="RELEASED" if status == "CLOSED" else "HELD", settled_at=b + D(days=2) if status == "CLOSED" else None)
    if delivery and jobs and status in LIVE + ("CLOSED",):
        put("transport_job", id=f"TJ-{seq('tj', 100):05d}", booking_id=bid, kind="DELIVERY", address=p["site_address"], window_start=a, window_end=a + D(minutes=90), status="DONE" if a < NOW else "PLANNED", completed_at=a + D(minutes=50) if a < NOW else None, signed_by=fake.first_name() if a < NOW else None)
        if b < NOW: put("transport_job", id=f"TJ-{seq('tj', 100):05d}", booking_id=bid, kind="PICKUP", address=p["site_address"], window_start=b - D(hours=1), window_end=b + D(hours=1), status="DONE", completed_at=b, signed_by=fake.first_name())
    if status in ("ON_RENT", "RETURN_DUE", "RETURNED", "CLOSED") and bid != "B-2027-000118":
        for u in uids:
            h = float(U[u]["meter_hours"]) - random.randint(12, 60); inspect(bid, u, "CHECK_OUT", a - D(hours=3), h, 100, "CLEAN")
            if status in ("RETURNED", "CLOSED"): inspect(bid, u, "CHECK_IN", b + D(hours=1), U[u]["meter_hours"], random.choice([100, 90, 70]), "OK", state="dirty")
    return bid, net
def invoice(cust, bid, net, status, issued, iid=None, proj=0, cc=0, lines=None, agent=None):
    iid = iid or f"INV-{YEAR}-{seq('inv', 240):04d}"; v = round(net * .25, 2)
    put("invoice", id=iid, customer_id=cust, booking_id=bid, project_id=PID[cust][proj]["id"], cost_centre_id=CC[cust][cc % len(CC[cust])]["id"], status=status, issued_on=issued, due_on=issued and issued + D(days=30), net=net, vat=v, gross=net + v, proposed_by_agent=agent, approved_by_sub="nordvik-peter" if issued else None)
    for t, d, q, p in lines or [("RENTAL", "Hyra enligt avtal", 1, net)]: put("invoice_line", invoice_id=iid, line_type=t, description=d, quantity=q, unit_price=p, amount=round(q * p, 2))

# ── Story (SEEDING_SPEC 7) ────────────────────────────────────────────────────────────────────────────────────────────────
Y = TODAY - D(days=1); S0 = at(Y - D(days=4)); S1 = at(Y, 15)
booking("byggpartner-vast", ["NV-EX-0012"], S0, S1, "RETURNED", "B-2027-000118", proj=1, source="PORTAL")
inspect("B-2027-000118", "NV-EX-0012", "CHECK_OUT", S0 - D(hours=2), 1248, 100, "CLEAN", ("front", "left", "right", "back", "attachment"))
ci = inspect("B-2027-000118", "NV-EX-0012", "CHECK_IN", S1 + D(hours=1), 1286, 30, "OK", ("front", "left", "right", "back", "attachment"), "damaged", "Buckla ca 8 cm på skopans skärkant.")
put("damage_report", id="DR-2027-0019", unit_id="NV-EX-0012", booking_id="B-2027-000118", inspection_id=ci, reported_by_sub="nordvik-sara", description="Buckla ca 8 cm på skopans skärkant. Fanns inte vid utlämning.", status="REPORTED", reported_at=S1 + D(hours=1, minutes=12))
invoice("byggpartner-vast", "B-2027-000118", 6084, "DRAFT", None, "INV-2027-0318", proj=1, lines=[("RENTAL", "Minigrävare 1,8 t, 5 dagar, veckopris", 1, 5200), ("DISCOUNT", "Ramavtal 8 %", 1, -416), ("TRANSPORT", "Leverans och hämtning, zon 1", 2, 650)])
# Next week: exactly two minigrävare 1,8 t and one saxlift 8 m are free in Göteborg
WK0, WK1 = at(MON - D(days=1), 12), at(FRI + D(days=1), 12)
def occupy(model, leave, keep):
    pool = [u for u in U.values() if u["model_id"] == model["id"] and u["depot_id"] == G and u["id"] not in keep]
    for u, c in zip(pool[: len([x for x in U.values() if x["model_id"] == model["id"] and x["depot_id"] == G]) - leave], ["lindqvist-mark", "alvhem-anlaggning", "kvist-el"] * 3): booking(c, [u["id"]], at(TODAY - D(days=2)), at(FRI + D(days=5), 15), "ON_RENT", proj=len(PID[c]) - 1 if c != "kvist-el" else 0)
minis = [u["id"] for u in U.values() if u["model_id"] == MINI["id"] and u["depot_id"] == G]
FREE = {"NV-EX-0014"} | {next(x for x in minis if x not in STORY)}
block("NV-EX-0012", at(MON, 6), at(MON + D(days=1), 16), "SERVICE", "WO-2027-0084"); block("NV-EX-0007", at(TODAY + D(days=1), 6), at(FRI, 16), "HOLD", "service")
for u in minis:
    if u not in FREE and u not in ("NV-EX-0012", "NV-EX-0007"): booking(random.choice(["lindqvist-mark", "alvhem-anlaggning"]), [u], at(TODAY - D(days=2)), at(FRI + D(days=5), 15), "ON_RENT", proj=0 if random.random() < .5 else 2)
occupy(SAX, 1, {"NV-LF-0008"})
# Over the credit limit
SJ0, SJ1 = at(MON + D(days=1)), at(MON + D(days=15), 15); g8 = [u["id"] for u in U.values() if u["model_id"] == M["Bomlift 16 m"]["id"] and u["depot_id"] == G][0]; gk = [u["id"] for u in U.values() if u["model_id"] == M["Saxlift 10 m"]["id"] and u["depot_id"] == G][0]
_, sjnet = booking("sjobris-bygg", [g8, gk], SJ0, SJ1, "RESERVED", "B-2027-000125", proj=1, source="PORTAL")
# Tomorrow in Göteborg: 7 transport jobs, 2 drivers
T = TODAY + D(days=1); used = {"NV-EX-0014", g8, gk} | FREE | STORY
def pick(names, dep=G, a=None, b=None):
    for n in names:
        for u in U.values():
            if u["model_id"] == M[n]["id"] and u["depot_id"] == dep and u["id"] not in used and u["status"] == "AVAILABLE" and (a is None or free(u["id"], a, b)): used.add(u["id"]); return u["id"]
for v, d, n, kg, crane in [("NV-TR-01", G, "Volvo FM kranbil", 12000, True), ("NV-TR-02", G, "Scania P280 lastväxlare", 9000, False), ("NV-TR-03", "depot-stockholm", "Scania G410 kranbil", 14000, True), ("NV-TR-04", "depot-stockholm", "Volvo FL maskintrailer", 7000, False), ("NV-TR-05", "depot-malmo", "Volvo FM kranbil", 12000, True)]: put("vehicle", id=v, depot_id=d, name=n, capacity_kg=kg, has_crane=crane)
for c, pr, names, kind, h, km in [("byggpartner-vast", 0, ["Elverk 60 kVA"], "DELIVERY", 7, 9.4), ("lindqvist-mark", 0, ["Vibratorplatta 100 kg"], "DELIVERY", 9, 12.8), ("kvist-el", 0, ["Ljusmast LED 9 m"], "DELIVERY", 8, 3.1), ("lindqvist-mark", 1, ["Grävmaskin 8 t"], "DELIVERY", 10, 8.6), ("alvhem-anlaggning", 2, ["Hjuldumper 3 t"], "PICKUP", 13, 11.2), ("byggpartner-vast", 2, ["Vält 1,6 t"], "DELIVERY", 12, 9.9), ("lindqvist-mark", 2, ["Vibratorplatta 200 kg"], "PICKUP", 14, 19.7)]:
    u = pick(names); dl = kind == "DELIVERY"; a, b = (at(T, h), at(T + D(days=random.randint(3, 9)), 15)) if dl else (at(T - D(days=6)), at(T, h + 1)); bid, _ = booking(c, [u], a, b, "CONFIRMED" if dl else "ON_RENT", proj=pr, cc=1, jobs=False, source="PORTAL")
    put("transport_job", id=f"TJ-{seq('tj', 100):05d}", booking_id=bid, kind=kind, address=PID[c][pr]["site_address"], window_start=at(T, h), window_end=at(T, h) + D(minutes=90), status="PLANNED", km=km)

# ── The rest, by chance ───────────────────────────────────────────────────────────────────────────────────────────────────
pool = [u for u in U if u not in used]
for uid, st in ((next(u for u in pool if U[u]["model_id"] == M["Bomlift 20 m"]["id"]), "GROUNDED"), *[(u, "IN_SERVICE") for u in random.sample([x for x in pool if BY[U[x]["model_id"]]["tank_litres"] and U[x]["status"] == "AVAILABLE" and U[x]["model_id"] != MINI["id"]], 6)]): U[uid]["status"] = st; pool = [u for u in pool if u != uid]
def try_booking(status, lo, hi):
    for _ in range(60):
        c = random.choice(list(CUST)); dep = random.choice(CUST[c][4]); days = random.choice([1, 2, 3, 5, 5, 7, 10, 12]); a = at(TODAY + D(days=random.randint(lo, hi))); b = at(a.date() + D(days=days - 1), 15)
        if status == "ON_RENT" and b.date() <= TODAY: b = at(TODAY + D(days=random.randint(2, 6)), 15)
        if status == "RETURN_DUE": b = at(TODAY, 15)
        if status in ("CLOSED", "RETURNED") and b.date() >= TODAY or (dep == G and T in (a.date(), b.date())): continue
        ok_ = [u for u in pool if U[u]["depot_id"] == dep and U[u]["model_id"] not in ((MINI["id"], SAX["id"]) if dep == G and b >= at(TODAY) else ()) and free(u, a, b) and (status in ("CLOSED", "RETURNED", "REQUESTED", "CANCELLED", "CONFIRMED") or U[u]["status"] == "AVAILABLE")]
        near = [i for i, p in enumerate(PID[c]) if (p["lat"] > 58.5) == (dep == "depot-stockholm") and (p["lat"] < 56.5) == (dep == "depot-malmo")]
        if ok_ and near:
            pj = random.choice(near); cc = random.randrange(3); bid, net = booking(c, [random.choice(ok_)], a, b, status, proj=pj, cc=cc, delivery=random.random() < .7, waiver=random.random() < .3, jobs=status != "REQUESTED")
            if status == "CLOSED": iss = min(b.date() + D(days=1), TODAY); invoice(c, bid, net, "PAID" if iss < TODAY - D(days=20) or random.random() < .6 else "ISSUED", iss, proj=pj, cc=cc)
            elif status == "RETURNED": invoice(c, bid, net, "DRAFT", None, proj=pj, cc=cc)
            return bid
for st, n, lo, hi in (("CLOSED", 42, -58, -8), ("RETURNED", 3, -12, -6), ("ON_RENT", 12, -8, -2), ("RETURN_DUE", 3, -7, -4), ("CONFIRMED", 8, 3, 24), ("REQUESTED", 3, 5, 20), ("CANCELLED", 4, -20, 15)):
    for _ in range(n): try_booking(st, lo, hi)
# Open invoices bring every customer to the planned exposure
ex = {c: 0 for c in CUST}
for t, r in ALL:
    if t == "booking" and r["status"] in LIVE: ex[r["customer_id"]] += r["net"] * 1.25 + r["deposit"]
    if t == "invoice" and r["status"] in ("ISSUED", "OVERDUE"): ex[r["customer_id"]] += r["gross"]
for c, (_, _, _, _, _, goal) in CUST.items():
    gap = goal - ex[c]
    if gap > 2000: invoice(c, None, round(gap / 1.25, 2), "OVERDUE" if c in ("lindqvist-mark",) else "ISSUED", TODAY - D(days=36 if c == "lindqvist-mark" else 12), lines=[("RENTAL", "Samlingsfaktura föregående månad", 1, round(gap / 1.25, 2))])

# Quotes
def quote(cust, ms, days, status, qid=None, disc=0, agent=None, start=None, pj=0, note=None, reasons=()):
    qid = qid or f"Q-{YEAR}-{seq('q', 12):04d}"; a = at(start or TODAY + D(days=random.randint(4, 25))); ag = CUST[cust][3]; rent = sum(price(m, days) for m in ms); d1 = round(rent * ag / 100); d2 = round((rent - d1) * disc / 100); z = PID[cust][pj]["zone"]; tot = rent - d1 - d2 + 2 * FEE[z]
    put("quote", id=qid, customer_id=cust, depot_id=G if G in CUST[cust][4] else CUST[cust][4][0], project_id=PID[cust][pj]["id"], status=status, valid_until=TODAY + D(days=-3 if status == "EXPIRED" else 14), discount_pct=disc, subtotal=rent + 2 * FEE[z], total=tot, created_by_sub="nordvik-johan", proposed_by_agent=agent, starts_at=a, ends_at=at(a.date() + D(days=days - 1), 15), note=note, agent_reasons=list(reasons), created_at=NOW - D(days=random.randint(1, 20)))
    for m in ms: put("quote_line", quote_id=qid, line_type="RENTAL", model_id=m["id"], description=m["name"], days=days, unit_price=price(m, days), amount=price(m, days))
    put("quote_line", quote_id=qid, line_type="TRANSPORT", description=f"Transport zon {z} (leverans + hämtning)", quantity=2, unit_price=FEE[z], amount=2 * FEE[z]); put("quote_line", quote_id=qid, line_type="DISCOUNT", description=f"Ramavtal {ag} %", unit_price=-d1, amount=-d1)
    if d2: put("quote_line", quote_id=qid, line_type="DISCOUNT", description=f"Manuell rabatt {disc} %", unit_price=-d2, amount=-d2)
    return qid
for k in range(23): c = random.choice(list(CUST)); quote(c, random.sample(list(M.values()), random.choice([1, 1, 2])), random.choice([3, 5, 7, 14]), ["ACCEPTED", "ACCEPTED", "DECLINED", "EXPIRED", "SENT", "ACCEPTED"][k % 6], pj=random.randrange(len(PID[c])))
quote("lindqvist-mark", [M["Grävmaskin 8 t"]], 21, "DRAFT", "Q-2027-0045", 14, A["quote"], TODAY + D(days=18), 2, "Vinterprojekt på flera veckor.", [{"item": "discount", "en": "Three-week winter project; the customer asked for a volume match.", "sv": "Treveckors vinterprojekt; kunden bad om volympris."}])

def approval(action, ot, oid, title_en, title_sv, why_en, why_sv, now_en, now_sv, prop_en, prop_sv, role="branch-manager", depot=G, agent=None, for_=None, hours=3, edit=None, **values):
    put("approval_request", id=f"AP-{seq('ap', 1):05d}", action=action, object_type=ot, object_id=oid, proposal={"title": {"en": title_en, "sv": title_sv}, "why": {"en": why_en, "sv": why_sv}, "now": {"en": now_en, "sv": now_sv}, "proposed": {"en": prop_en, "sv": prop_sv}, "values": values, **({"edit": edit} if edit else {})}, reason=why_en, proposed_by_agent=agent, proposed_for_sub=for_, approver_role=role, approver_depot_id=depot, status="PENDING", created_at=NOW - D(hours=hours))
over = round(188000 + sjnet * 1.25 + next(r["deposit"] for t, r in ALL if t == "booking" and r["id"] == "B-2027-000125") - 200000); f = lambda n: f"{int(n):,}".replace(",", " ") + " kr"
approval("CREDIT_OVERRIDE", "booking", "B-2027-000125", "Credit override: B-2027-000125, Sjöbris Bygg AB", "Kreditundantag: B-2027-000125, Sjöbris Bygg AB", f"The booking takes the customer {f(over)} over the credit limit. Payment history is on time.", f"Bokningen gör att kunden överskrider kreditgränsen med {f(over)}. Betalar i tid.", "Reserved, 48 h hold", "Reserverad, 48 h", "Confirm the booking once, limit unchanged", "Bekräfta bokningen en gång, gränsen ändras inte", for_="nordvik-johan", over=over)
approval("DISCOUNT_OVERRIDE", "quote", "Q-2027-0045", "14% manual discount: Q-2027-0045, Lindqvist Mark", "14 % manuell rabatt: Q-2027-0045, Lindqvist Mark", "Three-week winter project; the customer asked for a volume match.", "Treveckors vinterprojekt; kunden bad om volympris.", "Draft, above the 10% limit", "Utkast, över gränsen på 10 %", "Allow 14% and send the quote", "Tillåt 14 % och skicka offerten", agent=A["quote"], for_="nordvik-johan", hours=5, edit={"field": "discountPct", "unit": "%", "value": 14, "max": 25}, discountPct=14)

# Work orders, damage
put("work_order", id="WO-2027-0084", unit_id="NV-EX-0012", depot_id=G, kind="INSPECTION", status="SCHEDULED", assigned_to_sub="nordvik-sara", scheduled_start=at(MON, 6), scheduled_end=at(MON + D(days=1), 16), notes="Kontroll efter återlämning")
svc = [u for u in U.values() if u["status"] in ("IN_SERVICE", "GROUNDED")]
for k, u in enumerate(svc):
    w = f"WO-{YEAR}-{60 + k:04d}"; a = at(TODAY - D(days=1), 7); b = at(TODAY + D(days=random.randint(1, 4)), 16); put("work_order", id=w, unit_id=u["id"], depot_id=u["depot_id"], kind="REPAIR" if u["status"] == "GROUNDED" else "SCHEDULED_SERVICE", status=random.choice(["IN_PROGRESS", "WAITING_PARTS"]), assigned_to_sub="nordvik-sara" if u["depot_id"] == G else None, scheduled_start=a, scheduled_end=b, notes=random.choice(["500 h service", "Byte av hydraulslang", "Bromsar och band", "Väntar på tätningssats"]), priority="HIGH" if u["status"] == "GROUNDED" else "NORMAL")
    if free(u["id"], a, b): block(u["id"], a, b, "SERVICE" if u["status"] == "IN_SERVICE" else "DOWNTIME", w)
    put("downtime", unit_id=u["id"], work_order_id=w, starts_at=a, ends_at=b, reason="Service")
for k in range(12): u = random.choice(pool); d = TODAY - D(days=random.randint(10, 60)); put("work_order", id=f"WO-{YEAR}-{20 + k:04d}", unit_id=u, depot_id=U[u]["depot_id"], kind="SCHEDULED_SERVICE", status="DONE", scheduled_start=at(d), scheduled_end=at(d, 15), completed_at=at(d, 14), notes="500 h service")
closed = [r for t, r in ALL if t == "booking" and r["status"] == "CLOSED"]; unit_of = {r["booking_id"]: r["unit_id"] for t, r in ALL if t == "booking_line"}
for k, r in enumerate(random.sample(closed, 9)): put("damage_report", id=f"DR-{YEAR}-{4 + k:04d}", unit_id=unit_of[r["id"]], booking_id=r["id"], description=random.choice(["Repa på sidoplåt", "Trasig arbetslampa", "Spräckt kåpa", "Slitet däck"]), severity=random.choice(["COSMETIC", "MINOR"]), status=random.choice(["CHARGED", "WAIVED", "CHARGED"]), estimated_cost=900, proposed_charge=900, decided_by_sub="nordvik-peter", decided_at=r["ends_at"], reported_at=r["ends_at"])
# Past routes
done = [r for t, r in ALL if t == "transport_job" and r["status"] == "DONE"]; days = sorted({(r["window_start"].date()) for r in done}, reverse=True); dep_of = {r["id"]: r["depot_id"] for t, r in ALL if t == "booking"}
for k, d in enumerate(days[:13]):
    js = [r for r in done if r["window_start"].date() == d]; dp = dep_of[js[0]["booking_id"]]; rid = f"R-{YEAR}-{k + 1:03d}"; put("route", id=rid, depot_id=dp, route_date=d, driver_sub=STAFF[dp][0], vehicle_id={"depot-goteborg": "NV-TR-01", "depot-stockholm": "NV-TR-03", "depot-malmo": "NV-TR-05"}[dp], status="DONE")
    for o, r in enumerate(x for x in js if dep_of[x["booking_id"]] == dp): r["route_id"], r["stop_order"] = rid, o + 1
for cid, n, h, ow, ou in [(A["book"], "Booking assistant", "AMP", "nordvik-lena", "ou-customers"), (A["quote"], "Quote and upsell agent", "AMP", "nordvik-johan", "ou-nordvik"), (A["damage"], "Damage and maintenance triage agent", "AMP", "nordvik-sara", "ou-depot-goteborg"), (A["route"], "Logistics planner", "AMP", "nordvik-peter", "ou-depot-goteborg")]: put("agent_registry", client_id=cid, name=n, thunderid_agent_id=cid, amp_agent_id=cid.replace("agent-", "nordvik-"), owner_sub=ow, ou_id=ou, hosting=h)
put("audit_log", at=NOW - D(hours=5), actor_type="SYSTEM", action="seed", object_type="database", object_id="rental", outcome="OK", details={"seed": SEED})
put("meta", key="seeded_on", value=TODAY.isoformat()); put("meta", key="next_monday", value=MON.isoformat())

ORDER = "depot price_agreement customer_company customer_depot app_user project cost_centre category addon machine_model maintenance_plan machine_unit availability_block vehicle quote quote_line booking booking_line rental_contract deposit route transport_job inspection damage_report condition_photo work_order downtime invoice invoice_line approval_request agent_registry audit_log meta".split()
def connect():      # a new pod is let through the network policy after a moment
    for left in range(40, -1, -1):
        try: return psycopg.connect(host=os.environ.get("PGHOST", "postgres"), dbname="rental", user="rental", password=os.environ["PGPASSWORD"], connect_timeout=5)
        except psycopg.OperationalError:
            if not left: raise
            time.sleep(1)
with connect() as db, db.cursor() as cur:
    if not cur.execute("SELECT to_regclass('rental.depot')").fetchone()[0]: cur.execute(pathlib.Path(__file__).with_name("schema.sql").read_text())
    cur.execute("SET TIME ZONE 'Europe/Stockholm'"); cur.execute("TRUNCATE " + ", ".join("rental." + t for t in ORDER + ["notification"]) + " RESTART IDENTITY CASCADE")
    for t in ORDER:
        rows = [r for x, r in ALL if x == t]
        for r in rows:
            v = [json.dumps(x, ensure_ascii=False) if isinstance(x, dict) or (isinstance(x, list) and k in ("checklist", "agent_reasons")) else x for k, x in r.items()]
            cur.execute(f"INSERT INTO rental.{t} ({', '.join(r)}) VALUES ({', '.join(['%s'] * len(r))})", v)
        print(f"{t} {len(rows)}")
