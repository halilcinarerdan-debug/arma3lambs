#!/usr/bin/env python3
"""COMBAT PATROL (SP, 1:1 adil) preset uretici (v8.946).
Taban: CBA_LAMBS_Danger_HARDCORE_v8.946.txt (tools/hardcore_uret.py uretir). Ayni anahtarin West / East / Ind uyeleri de AYNI degere cekilir
(oyuncu ve dost botlar ile dusman AYNI beceri / hiz: 1:1). Aralik dogrulamasi CBA_AYAR_KILAVUZU.md tablosundan.
Kullanim: python3 tools/hardcore_uret.py && python3 tools/patrol_uret.py
"""
import re, sys, os

KOK = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VER = "v8.946"
SRC = os.path.join(KOK, "CBA_LAMBS_Danger_HARDCORE_%s.txt" % VER)
DST = os.path.join(KOK, "CBA_LAMBS_Danger_COMBAT_PATROL_%s.txt" % VER)
GUIDE = os.path.join(KOK, "CBA_AYAR_KILAVUZU.md")

# anahtar -> deger (sayi ya da "true" / "false" / tirnakli metin)
OV = {
    # --- ISABET: HILESIZ, 1:1 (mermi yonu duzeltmesi YOK; yalniz beceri)
    "isabetYardim": 0, "isabetYakinYardim": 0, "isabetCqbYardim": 0, "isabetSeviye": 0,
    "isabetUzakSapma": 0.65, "dogrulukMaks": 0.15,
    "skillIsabetMin": 0.30, "skillIsabetMax": 0.50, "skillTavanIsabet": 0.55, "skillIsabetCarpan": 1,
    "skillTitremeMin": 0.40, "skillTitremeMax": 0.60,
    "skillHizMin": 0.50, "skillHizMax": 0.70, "skillTavanHiz": 0.75, "skillCarpan": 1,
    "skillFarkMin": 0.60, "skillFarkMax": 0.80,
    "skillOptiksizCarpan": 0.75, "skillAcemiOran": 0.15, "skillAcemiCarpan": 0.75,
    "tankEkipSkill": 0.7, "turretEkipSkill": 0.7, "rpgIsabetDuzeltme": 0.5, "dronIsabetOran": 0.3,
    # --- ANIMASYON / HIZ: oyuncu ile ayni (x1.0), donus 1.0
    "animHiz": 0, "donusHizi": 1, "cqbAnimEk": 0,
    # --- REAKSIYON / ALGI: insana yakin
    "dusunHizi": 6, "dusunHiziCqb": 6, "dusunHiziOnemli": 6, "reaksiyonArtis": 2,
    "hizliFarkS": 0.01, "hizliFarkSeviye": 1.5, "hizliFarkM": 120,
    "bilgiArtis": 0, "bilgiTaban": 0, "ortamSkillOlcek": 1,
    "botAdimCarpan": 1.5, "sesCarpan": 1.2, "adimSesCarpan": 1, "ufukSpotM": 700,
    "konusmaM": 100, "yakinAlgiM": 20,
    "penetreM": 60, "penetreOlcek": 1,
    # --- YAPAY BEKLEMELER: CBA izin verdigi en dusuk deger (v8.946: "yapay bariyer koyma, olabildigince hizli tepki")
    "bakisFarkBekle": 0.01, "bakisFarkSure": 0.1, "atAtisGecikme": 0.01, "dronReaksiyon": 0, "durusDisiplinSn": 0.1,
    "korkuKararKilitS": 0, "korkuSiperBekleS": 0.1, "siperMikroBeklemeS": 0.1, "siperMikroKapaliS": 0.01, "siperYeniKilitS": 0,
    "siperliIlkTemasSn": 5, "siperOnTaramaS": 15, "uglCooldown": 1, "uglGrupAralik": 0, "hqKanatTemasS": 0, "hqSisSiddet": 0,
    "kanatBaskiBekleS": 1, "hareketDestekS": 3, "gorunurYerS": 2, "durusAkiciKilitS": 2, "cikmazKirS": 20,
    "rpgBekleS": 0.1, "rpgGrupBekleS": 0, "rpgAtisGecikme": 0, "rpgTaramaS": 0.05,
    # --- BOUNDING / SICRAMA / HAREKET
    "bndAgresif": 1, "bndAtilimCarpan": 1.5, "bndKosucuOran": 0.5, "yakinBndAtilim": 22, "yakinBndOran": 1.1,
    "siperAyniAnda": 2, "atesHareketOran": 0.5, "kanatMinAsker": 6, "kanatMaksM": 220,
    "savunmaTercihi": "true",
    # --- BASTIRMA / MORAL
    # bastirma ayarlari (bastirmaYogunluk 6, atisUstunluk*) HARDCORE degerinde KALIR (kullanici: "bastirma yogunlugu kalsin, cok iyi")
    "ozguven": 0.5, "korkuCarpan": 1.5, "rpgUstunlukKapisi": "true",
}

rng = {}
for ln in open(GUIDE, encoding="utf-8"):
    m = re.match(r"\| `(\w+)` \|[^|]*\| ([-\d.]+)[–-]([-\d.]+) \|", ln)
    if m:
        rng[m.group(1)] = (float(m.group(2)), float(m.group(3)))
bad = [(k, v, rng[k]) for k, v in OV.items() if k in rng and isinstance(v, (int, float)) and not (rng[k][0] <= v <= rng[k][1])]
if bad:
    print("ARALIK DISI:", bad)
    sys.exit(1)

lines = open(SRC, encoding="utf-8").read().split("\n")
yazilan = set()
out = []
for ln in lines:
    m = re.match(r"^(force )?lambs_danger_(\w+?)(West|East|Ind)? = (.*);$", ln)
    if m and m.group(2) in OV:
        k, yan = m.group(2), m.group(3) or ""
        v = OV[k]
        s = v if isinstance(v, str) else ("%g" % v)
        out.append("force lambs_danger_%s%s = %s;" % (k, yan, s))
        yazilan.add(k)
        continue
    out.append(ln)
eksik = [k for k in OV if k not in yazilan]
if eksik:
    print("TABANDA YOK:", eksik)
    sys.exit(1)
govde = [l for l in out if l.strip() and not l.startswith("//")]
hdr = ["// COMBAT PATROL (SP, 1:1 adil): taktikler HARDCORE ile ayni, isabet HILESIZ (mermi yonu duzeltmesi YOK, yalniz beceri), animasyon / donus oyuncu hizinda,",
       "// dost ve dusman bot AYNI beceri ve hizda. Taban: HARDCORE %s; uretici: tools/patrol_uret.py." % VER]
open(DST, "w", encoding="utf-8").write("\n".join(hdr + govde) + "\n")
print("OK", len(yazilan), "anahtar degisti,", len(govde), "satir ->", os.path.basename(DST))
