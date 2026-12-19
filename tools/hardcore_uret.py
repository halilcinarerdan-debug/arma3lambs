"""HARDCORE preset uretici (v8.916'dan beri repoda; PROJE_HAFIZASI.md'ye bak).
Kullanim: python3 tools/hardcore_uret.py   (once: python3 tools/cba_kilavuz_uret.py  -> aralik dogrulamasi icin kilavuz guncel olmali)
Surum tools/rpt_ozet.py BEKLENEN_SURUM'dan okunur; kaynak CBA_LAMBS_Danger_BUGUN_TAM_DOSYA_<surum>.txt, cikti CBA_LAMBS_Danger_HARDCORE_<surum>.txt.
Yeni ayar eklemek: sayisal -> OV sozlugu (taraf varyanti otomatik), isim / metin -> OVX. Yeni anahtar taban dosyada yoksa 'TABANDA YOK' verir: once tam presetlere ekle."""
import re, sys, os
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..") + "/"
V = re.search(r'BEKLENEN_SURUM = "(v[\d.]+)"', open(R + "tools/rpt_ozet.py", encoding="utf-8").read()).group(1)
SRC = R + "CBA_LAMBS_Danger_BUGUN_TAM_DOSYA_%s.txt" % V
DST = R + "CBA_LAMBS_Danger_HARDCORE_%s.txt" % V
GUIDE = R + "CBA_AYAR_KILAVUZU.md"

OV = {
 # EN ZOR (HARDCORE +%30): iki taraf ayni; insan siniri icinde (nisan hizi < 1, farkindalik < 1, kusursuz nisan yok)
 "skillIsabetMin": 1.0, "skillIsabetMax": 1.0, "skillIsabetCarpan": 1.0, "skillTavanIsabet": 1.0,
 "skillTitremeMin": 1.0, "skillTitremeMax": 1.0,
 "skillHizMin": 1.0, "skillHizMax": 1.0, "skillTavanHiz": 1.0, "skillCarpan": 1.0,
 "skillFarkMin": 1.0, "skillFarkMax": 1.0,
 "skillAcemiOran": 0, "skillAcemiCarpan": 0.92, "skillOptiksizCarpan": 1.0,
 "dogrulukMaks": 0.70,
 "isabetUzakSapma": 0.06, "isabetYardim": 0.15, "isabetYakinYardim": 0, "isabetCqbYardim": 0, "isabetCqbM": 50,
 "tankEkipSkill": 0.92, "turretEkipSkill": 0.90,
 # ALGI
 "ufukSpotHiz": 6, "ufukSpotM": 1800, "yakinAlgiM": 40,
 "hizliFarkS": 0.20, "hizliFarkM": 300, "hizliFarkSeviye": 4, "hizliFarkAci": 90,
 "esik_ISARET": 0.05, "esik_SEZILDI": 0.10, "esik_SUPHE": 0.165, "esik_TESPIT": 0.28, "esik_KESIN": 0.49, "esik_TAM": 0.83,
 # ISTIHBARAT / KOORDINASYON
 "bilgiArtis": 0.75, "bilgiTaban": 2.4, "bilgiSure": 160, "bilgiMenzil": 800,
 # TAKTIK / DIRENC
 "bastirmaYogunluk": 6, "kanatMaksM": 150, "kanatBaskiBekleS": 3, "erkenKayipHiz": 6,
 # SUPRESYON FULL: korku olayi x4, azalma 30 sn, korku->baski 1.5, siper esigi 0.25, refleks siper bekleme 1 sn, (bastirma ATESI ayni: yogunluk 4.8, gozlemci 300 m, yakin 100 m)
 "korkuCarpan": 2, "korkuAzalmaS": 10, "korkuBaskiCarpan": 0.8, "korkuM": 60, "korkuSure": 6,
 "korkuSiperEsik": 0.35, "korkuSiperBekleS": 3, "baskiGozlemciM": 600, "baskiYakinM": 300, "baskiEtki": 0.15,
 # EL BOMBASI (taraf anahtari yok -> iki taraf); bombaDostM 20 degismedi (dost zayiati)
 "bombaMinM": 8, "bombaYuzYuzeM": 5, "bombaMesafeMaks": 70, "elBombasiMaxMesafe": 45, "cqbBombaM": 42,
 "elBombasiEk": 4, "spawnBomba": 3,
 "rpgMinM": 10, "rpgGrupBekleS": 0,
 # ANIMASYON: genel +%15 (hareket hizi da ayni oranda), donus katsayisi 2.75 -> 1.5 (keskin donuste ani hizlanma-yavaslama azalsin)
 "animHiz": 40, "donusHizi": 1.8,
 # REAKSIYON GECIKMELERI SIFIR (alt sinirlar: rpgBekleS 5, rpgTaramaS 0.3, atAtisGecikme 0.3, korkuSiperBekleS 1, hizliFarkS 0.2, uglCooldown 1)
 "rpgAtisGecikme": 0, "canliBombaTereddutS": 0, "uglGrupAralik": 0, "uglCooldown": 1, "siperMikroBeklemeS": 1,
 # SUPRESYONDA HAFIF GOZLE GORULUR YAVASLAMA: korku karar kilidi 6 -> 1.5 sn (baskiEtki 1: nisan hizi / titreme baskida duser, ayni)
 "korkuKararKilitS": 1.5,
 # DUSUNME: dusunHizi 3 (tavan) zaten; reaksiyonArtis 0.5 -> 1 (etkin 3 x 1.5 = 4.5 -> 3 x 2 = 6)
 "reaksiyonArtis": 2, "dusunHizi": 6, "dusunHiziOnemli": 6, "dusunHiziCqb": 6,
 # TEK KALAN KATILIM: 300 m dogrudan, hedef grupta >= 2 canli (telsiz: biri yeter, 1500 m)
 "yetimYakinM": 300, "yetimMinHedef": 2,
 # SPOT / ALGI +%25 (tavandakiler sabit: ufukSpotM 1800, yakinAlgiM 40, hizliFarkM 300 / Aci 90, hizliFarkS 0.2)
 "grupIciKanatMin": 6, "panikSans": 0,
 # ALGI / KARSILIK / AGRESIFLIK (RPT 19f7db82): sakinlik freni 0.7 -> 0.25, bounding agresif (2)
 "sakinlik": 0.25, "bndAgresif": 2,
 "atisUstunlukHedefS": 180, "penetreM": 150, "bndKosucuOran": 1.0, "bndAtilimCarpan": 3.0, "yakinBndAtilim": 35, "yakinBndOran": 1.4, "penetreOlcek": 1.5, "atisUstunlukSapmaM": 8, "atisUstunlukRastgele": 0, "bndBaskiYonSeviye": 3, "bndBaskiYonYakinM": 15,
 "hqKanatZamanS": 360, "hqKanatManevraMaksM": 250, "hqKanatGevsekKayip": 0.45, "hqKanatGevsekDusmanM": 60,
 "hqKanatManevraMin": 4, "hqKanatIstekMin": 3, "hqKanatGucOran": 1.6, "hqKanatKayipMax": 0.55, "hqKanatTemasS": 10, "hqKanatAralikS": 90,
 "konusmaM": 350, "botAdimCarpan": 5, "adimSesCarpan": 5,
 # KARARSIZLIK: yoldayken yeni siper secme kilidi 12 -> 4 sn (vurulma / baski >= 0.9 zaten kilidi kirar)
 "siperYeniKilitS": 4,
 # SIPERE COK ONEM: mermi durduran / gorunmeyen siper cezalari yuksek, arazi cukuru onceligi 8, on tarama 20 m
 "siperMermiOncelik": 12, "siperGorunurCeza": 12, "siperArazOncelik": 8, "siperOnTaramaM": 14,
 # SIPERE YAKIN: yakin siper secilsin (arama menzili / 4), siper yuzeyine 8 cm, siper sayilma 2 m, arama yaricapi 25 m, arazi halkasi 25 m; tek kalan kacisi icin 60 m (kod: dostlar 2 x = 120 m disinda)
 "siperUzaklik": 4, "coverHugMesafe": 0.08, "siperYakinlik": 2, "siperYaricap": 25, "siperArazMaxM": 25, "kacisTekM": 60,
 # BASKI ATESI: ates-hareket menzili 500 m, rush sirasinda ates olasiligi 1.0 (taban ates + hareket eden de ates eder)
 "atesHareketMaxM": 500, "atesHareketOran": 1.0,
}
# YALNIZ OPFOR (tam ad): roket / UGL / EYP / canli bomba
OVX = {"mevziOturt": "true", "siperAyniAndaEast": 6, "siperAyniAndaInd": 6, "ozguvenEast": 0.8, "ozguvenInd": 0.8, "savunmaTercihi": "false", "skillFarkMinWest": 0.45, "skillFarkMaxWest": 0.55, "animHizWest": 20, "donusHiziWest": 1.8, "komutanKisilikWest": '"SALDIRGAN"', "komutanKisilikEast": '"SALDIRGAN"', "komutanKisilikInd": '"SALDIRGAN"', "grupIciKanat": "false", "hqKanatGevsek": "true", "baskiKapisi": "false", "rpgMaxMEast": 550, "uglMaxMEast": 500, "uglMinMEast": 12, "uglCooldownEast": 1, "canliBombaEast": "false", "rpgZorlaAtis": "true", "rpgYamasiz": "true", "teslimBomba": "false", "teslimBombaTabanca": "false", "rpgUstunlukKapisi": "false", "hqKanatKomutanKilit": "true", "hqKanatBekci": "true", "hqKanatIptalM": "200", "kanatBaskiYerDegistir": "true", "mgOnde": "true", "kanatMinAsker": 4, "iedImhaHerkes": "true", "yereAtesTehditM": 40, "yaprakEsikAyakta": 3, "yaprakEsikYatik": 3, "bakisFarkAktif": "true", "bakisFarkBekle": 0.6, "cqbHareketAtesOran": 1, "cqbCevikMenzil": 45, "yakinAtesM": 15, "kacisKayip": 0.6, "kacisKilitS": 40, "kacisBireysel": "false", "siperliDisiplin": "false", "susturucuAlt": 0.5, "olenKadarSavas": "true", "ortamSkillOlcek": 0.5, "temasSonrasiAwareS": 150, "combatErkenS": 180, "nefesM": 12, "kacisAktif": "false", "kacisBireysel": "false", "erkenCekilme": "false", "teslimV1": "false", "zirhKacis": "false", "agirKesinti": "false"}
# aralik dogrulama (kilavuz)
rng = {}
for ln in open(GUIDE, encoding="utf-8"):
    m = re.match(r"\| `(\w+)` \|[^|]*\| ([-\d.]+)[–-]([-\d.]+) \|", ln)
    if m: rng[m.group(1)] = (float(m.group(2)), float(m.group(3)))
bad = []
for k, v in OV.items():
    if k in rng and not (rng[k][0] <= v <= rng[k][1]): bad.append((k, v, rng[k]))
    if k not in rng: print("UYARI: kilavuzda aralik yok:", k)
for k, v in OVX.items():
    kk = re.sub(r'(West|East|Ind)$', '', k) if k not in rng else k
    if k in rng and isinstance(v,(int,float)) and not (rng[k][0] <= v <= rng[k][1]): bad.append((k, v, rng[k]))
if bad: print("ARALIK DISI:", bad); sys.exit(1)

lines = open(SRC, encoding="utf-8").read().split("\n")
out, done = [], set()
for ln in lines:
    mx = re.match(r"^(force )?lambs_danger_(\w+) = (.*);$", ln)
    if mx and mx.group(2) in OVX:
        v = OVX[mx.group(2)]; out.append("force lambs_danger_%s = %s;" % (mx.group(2), v if isinstance(v,str) else ("%g" % v))); done.add(mx.group(2)); continue
    m = re.match(r"^(force )?lambs_danger_(\w+?)(West|East|Ind)? = (.*);$", ln)
    if m and m.group(2) in OV:
        k, side, val = m.group(2), m.group(3), m.group(4)
        if side and val.strip() == "-1": out.append(ln); continue
        v = OV[k]; s = ("%g" % v)
        out.append("force lambs_danger_%s%s = %s;" % (k, side or "", s)); done.add(k); continue
    out.append(ln)
miss = [k for k in list(OV)+list(OVX) if k not in done]
if miss: print("TABANDA YOK:", miss); sys.exit(1)
hdr = ["// HARDCORE: profesyonel, olumcul, zeki, yuksek algi (gerceklik biraz esnetildi). Iki taraf AYNI profil.",
       "// Taban: BUGUN_TAM_DOSYA. Degisen: isabet / beceri / algi / istihbarat / taktik. Sunucu FPS >= 45 sart."]
body = [l for l in out if l.strip()]
head = [l for l in body if l.startswith("//")]
rest = [l for l in body if not l.startswith("//")]
open(DST, "w", encoding="utf-8").write("\n".join(hdr + [l for l in head if l not in hdr] + rest) + "\n")
print("OK", len(done), "anahtar,", len(rest), "satir")
