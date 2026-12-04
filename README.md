# arma3lambs

> **Modu tanıtan belge: [`MOD_TANITIMI.md`](MOD_TANITIMI.md)** (ne yapıyor, kaynaklar, ölçülen durum, bilinen eksikler). Özellik listesi: [`OZELLIKLER_LISTESI.md`](OZELLIKLER_LISTESI.md).

LAMBS Danger FSM 2.6.2 ELITE fork (Cinar) — Global/NATO piyade doktrini yamaları.

Dosyalar orijinal proje yollarıyla aynı yerleşimde; ilgili `.sqf` dosyalarının üzerine kopyalayıp `hemt build` alın.

## İçerik

| Yol | Değişiklik |
|---|---|
| `addons/danger/functions/fnc_commanderAssess.sqf` | **v2 karar mekanizması**: rol ağırlıklı güç oranı (MG 2.0 / nişancı 1.5 / AT 1.4), zırh + AT farkındalığı, düşman MG sayısı, baskı (getSuppression), 6 faktörlü tehdit skoru artık karara dahil, bina savunma avantajı, bilinen düşman (knowsAbout). Cephane hesabı düzeltildi (`magazinesAmmo`) |
| `addons/danger/functions/fnc_tacticsBounding.sqf` | **Ölümcül overwatch**: cycle 1'de FSE'nin tamamı OVERWATCH pozisyonuna oturur (beklenir), ateş üstünlüğü kapısı (odak düşman baskı ≥0.25 olmadan koşucu kalkmaz), sektör yelpazesi (−12/0/+12°), MG sürekli ateş, AT zırha roket, EVADE_ARMOR kararında bounding bırakılır. Eski: **v3 ölümcül + gözle görülür**: ATEŞ → HAREKET (varışa kadar) → ORTAK ATEŞ fazları, sprint + varışta siper stance, odak ateş (aynı düşmana doTarget/doFire), her 3. cycle FSE sıçraması (leapfrog), combatMode RED, jest + callout. Eski: Cycle başı komutan kontrolü (ağır kayıpta Retreat), temizlik/token. **Buddy team**: en güçlü + en zayıf eşleşir, MG koşmaz, siper yoksa 20 m sınırlı atılım (eskiden doğrudan düşmana koşuyordu), tek kalan bounder ilerler, MG/nişancı OVERWATCH atış pozisyonu, taktik sis |
| `addons/danger/functions/fnc_tacticsRetreat.sqf` | **v13**: iki takım (ALPHA / BRAVO=FSE) 40 m'lik dönüşümlü sıçramalarla çekilir; hareket etmeyen takım ateş eder (kimse boş durmaz); hareket edenlerde `forceMove` + AUTOCOMBAT/COVER/TARGET kapalı + `allowFleeing 0` (rastgele koşma yok); 2'li çiftler halinde. Eski: 45 sn cooldown, `splitFireTeams` ile gerçek FSE, combatMode korunur, suya düşmeyen rally, güvenli valf |
| `addons/danger/functions/fnc_tactics.sqf` | Debug kapalıyken log yok |
| `addons/danger/functions/fnc_splitFireTeams.sqf` | **Rol bazlı dağıtım**: FSE = MG → nişancı → AT; Maneuver = lider + tüfekliler; Reserve = sağlıkçı + artanlar |
| `addons/danger/functions/fnc_eliteCover.sqf` | Raycast siper YEDEĞİ (v8.365 canlandı): `findCover` boş dönerse halka taraması, FIRE-LOD engel testi, duruş, yığılma cezası, AI sayısına göre kalite |
| `addons/danger/functions/fnc_orphanWatchdog.sqf` | Yetim asker toplama (v8.365 canlandı): görevi/mevzisi/hekim-forceMove bayrağı olmayan, liderden ≥ 40 m kopuk asker ~16 sn aynıysa `doFollow` |
| `addons/danger/functions/fnc_selectFormation.sqf` | Retreat FILE kilidi, mükerrer blok silindi |
| `addons/main/functions/fnc_findCover.sqf` | **v4**: FIRE-geometri ile MERMİ KORUNMASI (çalı gizler ama korumaz → −20), omuz testi, EVADE modu (sadece sert siper, bina +12). Eski v3: | **v3 puanlamalı siper**: koruma seviyesi, yan açılardan (±25°) ve diğer bilinen düşmanlardan gizlilik, arazi gizlemesi, mesafe/yaklaşma cezası, yumuşak obje (çalı) cezası, askerler arası rezerv (aynı ağaca yığılma yok). Modlar: DEFEND / ADVANCE / OVERWATCH |
| `addons/main/functions/UnitAction/fnc_doCover.sqf` | Düşmana göre gerçek cover (findCover + 2 sn önbellek) |
| `addons/danger/functions/fnc_tacticsPeel.sqf` | Artık sadece `tacticsRetreat`'i çağırır (eski Peel askerleri `PATH/MOVE` kilidiyle dondurabiliyordu; Zeus test komutu doğrudan Peel'e gidiyordu) |
| `addons/danger/functions/fnc_buddyBond.sqf` | **YENİ** — kalıcı buddy eşi + "tek başına uzakta dolaşma" kontrolü: eşinden >25-30 m veya en yakın dosttan >40-45 m uzaklaşan (hareket etmeyen, bastırılmamış) asker yanına döner. Sağlıkçı / baygın muaf (ACE medical AI), Bounding/Retreat/Evade/AT/temas-kes sırasında devre dışı |
| `addons/danger/functions/fnc_dispersion.sqf` | **YENİ** — dağılma bilinci: 3+ askerlik yığılmayı (tek el bombası / RPG hepsini öldürür) bozar; launcher'lı düşman / zırh biliniyorsa yarıçap 5 → 8 m; sığınak varsa oraya, yoksa merkezden 7-10 m uzağa; buddy çifti yığılma sayılmaz |
| `addons/danger/functions/fnc_roleStation.sqf` | **YENİ** — rol istasyonu: (A) sakin durumda formasyon sırası role göre dizilir (lider, MG, bombaatar, tüfekliler, nişancı, AT, sağlıkçı; kapatma: `lambs_danger_roleReorder = false`); (B) statik çatışmada MG yan kanatta OVERWATCH siperde (liderin önünde değil), nişancı geride/yanda, UGL ikinci hatta, AT/sağlıkçı arkada sert siperde; (C) görevler: UGL piyadeye 40 mm, MG hat kapalıyken alana baskı, nişancı launcher'lı/MG'li düşmanı öncelikli vurur |
| `addons/danger/functions/fnc_hasUGL.sqf` | **YENİ** — askerin 40 mm UGL muzzle'ını döner (silah başına önbellek) |
| `addons/danger/functions/fnc_reloadCover.sqf` | **YENİ** — şarjör koruması: mermi ≤ %25 (min 3) ve yedek şarjör varsa önce sert siper (yoksa yatarak, açıkta ayakta reload yok); eşi (buddy) aynı anda odak ateş + alana baskı ile korur; reload bitince kısa PEEK (peek-reload-peek) |
| `addons/danger/functions/fnc_grenadeAwareness.sqf` | **YENİ** — el bombası farkındalığı: bomba tehlike yarıçapındaki asker hemen yere atar (yatıyorsa beklemeden), fitil yetiyorsa çatışmayı bırakıp yarıçaptan uzaklaşır, yetmiyorsa yatarak sürünür; siperde (bomba siperin öbür yanında) / binadaysa yerinde kalır |
| `addons/danger/functions/fnc_tacticsBreakContact.sqf` | **YENİ** — küçük grup / TEK KALAN ASKER (<4) en yakın SERT siper (`findCover SURVIVE`) → kaç → bekle (25 sn, karşılık verir). Eskiden komutan beyni sadece ≥4 grup için çalışıyordu, tek kalan LAMBS akışına düşüp çatışmaya devam ediyordu |
| `addons/danger/functions/fnc_isATUnit.sqf` | **YENİ** — GERÇEK AT tespiti (LAMBS `getLauncherUnits` bayrakları VEHICLE+ARMOUR): AA / flare / AP launcher artık AT sayılmaz |
| `addons/danger/functions/fnc_atFire.sqf` | **YENİ** — AT roket atışı LAMBS `tacticsHide` yöntemiyle: launcher bir kez seçilir (`CBA_fnc_selectWeapon`), `doFire` 4 sn sonra. Eski kod her tikte `selectWeapon` yapıp AT'nin ateş etmesini engelleyebiliyordu |
| `addons/danger/functions/fnc_tacticsATEngage.sqf` | **YENİ** — AT zırha taarruz + PİYADE KORUMASI: AT korunaklı atış pozisyonuna gider (zırhtan ≥60 m), her AT'ye 2 eskort piyade AT'nin yanına (düşman piyade yönünde) gider ve düşman piyadeyi bastırır (baskı + nişan + UGL); kalan piyade yerinde bastırır. Karar: `AT_ENGAGE` (kendi AT'si var, zırh 70-400 m) |
| `addons/danger/functions/fnc_tacticalUGL.sqf` | **YENİ** — UGL boost: düşman piyadeye 40-320 m, hat kapalı / binada / küme / %50, 5 sn cooldown; atış LAMBS `doUGL` ile. Bounding ateş ekibi ve AT eskortu kullanır |
| `addons/danger/functions/fnc_tacticsEvadeArmor.sqf` | **YENİ** — AT'si olmayan grup tank/APC'den kaçar: 2'li çiftler `findCover EVADE` ile SERT siperlere (bina/duvar, mermi durduran) sprint eder, zırha ateş açmaz (combatMode GREEN), DOWN saklanır 20 sn, sis perdesi. Karar: `commanderAssess` → `EVADE_ARMOR` (en yüksek öncelik) |
| `addons/danger/functions/fnc_buddyPairs.sqf` | **YENİ** — 2'li buddy çiftleri (en güçlü + en zayıf, tek kalan üçlüye eklenir). Bounding ve Retreat aynı eşleştirmeyi kullanır |
| `addons/danger/functions/fnc_getUnitRole.sqf` | **YENİ** — rol tespiti (MG / AT / MARKSMAN / MEDIC / RIFLE). MG şarjör kapasitesiyle (≥75) bulunur; eski `CfgWeapons >> type in [4,5]` kontrolü hiç eşleşmiyordu |
| `addons/danger/functions/fnc_tacticalSmoke.sqf` | **YENİ** — taktik sis: COVER_MOVE (düşmana doğru, hareketin önüne) / BREAK_CONTACT (geri çekilme perdesi, 2 atıcı), rüzgâr telafisi, 45 sn cooldown, sadece beyaz sis. Bounding, Retreat ve DELAY'de kullanılır |
| `addons/danger/XEH_PREP.hpp` | `getUnitRole` ve `tacticalSmoke` kaydı eklendi |

Not: `ELITE_COVER_RANGE` (main/script_component.hpp) 60 m — 30 m önerilir.


## Karar önceliği (üstten alta)

1. **Hayatta kalma (birim):** baskı altında / hareket etmiyorken LAMBS FSM'nin cover/dodge reaksiyonu AÇIK. `forceMove` yalnızca HAREKET EDEN askerde ve sadece hareket süresince; varınca kalkar. Baskı ≥ 0.85 olan koşucu `forceMove`'u bırakır ve yatar.
2. **PUSH:** sayıca/güçte üstün + kayıp ≥ %15 + ≥ 4 kişi + kayıp < %80 + cephane/zırh yok → çekilme DEĞİL, `SUPPRESS_ASSAULT`/`ASSAULT`.
3. **Kaçış (grup):** `EVADE_ARMOR` (AT yok + zırh) > `WITHDRAW`/`PEEL` (ağır kayıp, cephane) > `TEMAS KES` (<4 kişi / tek asker).
4. **AT taarruzu:** `AT_ENGAGE` (kendi AT'si var + zırh 70-400 m).
5. **Manevra:** `BOUNDING` / `FLANK` / `ASSAULT` / `SUPPRESS_ASSAULT`.
6. **Varsayılan:** LAMBS doğal akışı.

## Güncel durum (v8.338)

- Özet özellik listesi: `OZELLIKLER_LISTESI.md` (bölüm 10h: v8.276 – v8.338), ayrıntılı döküm: `OZELLIKLER_DETAYLI.md` (G5), doğrulanmayanlar + test planı: `DOGRULANMAYANLAR.md` / `TEST_SENARYOLARI.md` (toplu test planı v8.338), kitaba uygunluk denetimi: `KITABA_UYGUNLUK_DENETIMI.md`, sürüm sürüm kök neden: `DEVIR_LOGU_v7.0.txt`.
- Bu depo üst LAMBS Danger deposunun **üzerine bindirilen** dosyaları içerir (`script_component.hpp`, `Cfg3DEN.hpp`, `CfgEventHandlers.hpp`, `ZEN_CfgContext.hpp` vb. yoktur). Yeni fonksiyonlar `addons/danger/XEH_PREP.hpp` içinde `PREP(...)` ile kayıtlıdır.
- Araçlar: `tools/rpt_ozet.py` (`--karne / --form / --zeka / --kayip / --tani / --grup`, sürüm kontrolü), `tools/hemtt_kontrol.sh` (HEMTT sözdizimi / lint kontrolü), `tools/faction_export.sqf` (Arsenal'den fraksiyon config'i).
- Kapatma anahtarları `lambs_danger_<ad>Off = true`; ayarlar CBA Addon Options > LAMBS Danger > ELITE ... kategorilerinde.

## Gözlem İHA'sı — vanilla ve mod tüm uçucu İHA'lar (v8.363)
Sistem İHA'ları **sınıf adına değil config ailesine** (`isUav`/`unitIsUAV`, `Air`) göre tanır: vanilla Darter, Pelican, Greyhawk, Ababil, Falcon, Sentinel ve RHS/CUP/Crocus gibi mod İHA'ları aynı yolu kullanır. ACE kendi dronunu getirmez; ACE'li oyunda da vanilla/mod İHA'lar aynen çalışır (ACE'e özel bir bağ yoktur).

**Hiçbir modül olmadan:** AI mürettebatlı (oyuncusuz) herhangi bir İHA, gördüğü düşmanı tarafın ortak resmine verir (`[IHA-GOZLEM]`). Ancak İHA'yı **uçurmaz**; uçuş için aşağıdaki modül gerekir.

**Gözlem İHA'sı kurmak (Zeus):** *ELITE İHA Görevi* modülü → **Görev = Gözlem devriyesi**.
- Yerde/havada duran İHA'nın üstüne bırak (40 m içinde en yakın İHA kullanılır), ya da **Dron yarat** listesinden bir sınıf seç (liste yüklü tüm uçucu İHA'ları içerir; gözlem görevinde hemen yaratılır).
- Gözlem yarıçapı ve **Gözlem süresi (dk)** ayarlanır (0 = CBA ayarı, 20 dk).

**Gözlem İHA'sı kurmak (3DEN):** İHA'yı yerleştir → *ELITE İHA Görevi (3DEN)* modülünü gözlem merkezine koy, İHA'ya SYNC et → Görev = Gözlem devriyesi.

| İHA tipi | Devriye biçimi |
|---|---|
| Quad/helikopter (Darter, Pelican, Crocus, Mavic) | Merkez etrafında rastgele noktalara, 120 m irtifada; süre dolunca konar |
| Uçak (Greyhawk, Ababil, Falcon, Sentinel) | LOITER (daire) 400 m'de; yerdeyse havadan başlatılır (AI pistten kalkış yapmaz); süre dolunca daire sürer, yakıt azsa iner |
| Kara (UGV) | Kara noktalarına sürer (su hariç) |

Ayarlar (CBA > LAMBS Danger > ELITE dron savunması): *Gözlem İHA süresi*, *Gözlem İHA irtifası*, *Uçak İHA irtifası*, *Yerdeki uçak İHA'yı havadan başlat*. Silahlı İHA'lar (Greyhawk dinamik yük vb.) gözlem görevinde **ateş etmez**.
**Durum:** oyunda test edilmedi (bkz. DOGRULANMAYANLAR.md); RPT'de `[IHA-SORTI] ... kategori`, `[IHA-UCAK]`, `[IHA-ENVANTER] ... kategori` satırlarına bak.

## 3DEN (Eden Editor) ile senaryo — Zeus gerekmez (v8.362)
Editörde **Modüller → LAMBS ELITE (3DEN)** altında 9 modül vardır. Modüller sunucuda görev başında bir kez çalışır ve Zeus modüllerinin kullandığı **aynı sunucu olaylarını** tetikler (ELITE hazır olana dek bekler; RPT'de `[EDEN]`). Birimler/araçlar/dronlar modüle **SYNC (bağlantı)** ile bağlanır; ayarlar modülün çift tıkla açılan niteliklerindedir.

| Modül | Konum | SYNC ile bağlanan | Ne yapar |
|---|---|---|---|
| ELITE Koordinasyon | önemsiz | — | Gruplar arası telsiz ağı (istihbarat/takviye/kanat/feint/medevac) |
| ELITE HQ / US Kur | HQ noktası | gruplar | Bağlanan gruplar bu HQ kategorisine atanır (HQ1/HQ2/HQ3/US) |
| ELITE Objektif | objektif | HQ modülü + plan grupları | Komutan planı (ele geçir/savun): tüm Zeus plan ayarları nitelik olarak. "Grup seçimi = Bağlı gruplar" ise yalnız bağlanan gruplar plana girer; HQ bağlanmadıysa ve ele geçir + bağlı grup varsa otomatik HQ kurulur |
| ELITE Görev Ata | önemsiz | asker/grup/araç | MANEVRA/DESTEK/YEDEK/HARIC/MEDEVAC/TOPCU/TASIMA/RECON/OYUNCU… |
| ELITE Karakol / Mevzi | karakol | savunacak gruplar | Karakol kaydı + harita işareti; savunma = hemen ise bağlı gruplarla savunma planı |
| ELITE Karakol Garnizon | karakol içi | — | Nöbetçi/devriye/üst kat/araç mevzisi (Karakol'dan sonra çalışır) |
| ELITE Gözetleme Ata | karakol yakını | gruplar | Bağlı gruplar en yakın karakolda nöbet tutar |
| ELITE IHA Görevi | gözlem merkezi | IHA (dron) + operatör asker | FPV/bomba/gözlem görevi (Zeus ile aynı) |
| ELITE Çatışma Pozisyonu (v8.385) | pozisyonun kendisi (modül yönü = ateş/ilerleme yönü) | — (bağlantı gerekmez) | Elle yerleştirilen **siper / bina içi / çatı-üst kat / ateş mevzii / geçiş yol noktası**. Tip + **önem puanı (1-10)** + duruş + kapasite + sektör + rol tercihi + taraf: botlar siper seçerken (cover, bounding, geri çekilme), karakol nöbetinde ve SAVUN mevzisinde bu pozisyonları puana göre kullanır. Kötü arazide "Geçiş" tipini 40-60 m arayla zincir dizin (yalnız ilerlerken aday). RPT: `[EDEN-POZISYON]`, `[POZISYON-SEC]`, `[MEVZI-POZ]`; CBA "ELITE Çatışma Pozisyonu modülleri" ile kapatılır |

**v8.504 (dal `claude/sade-waypoint`):** HQ / Objektif / Harekât / Karakol / Garnizon katmanı kaldırıldı. Senaryo = 3DEN'de vanilla waypoint + tetik + LAMBS Waypoints (Garrison / Camp / Patrol / Hunt / CQB). ELITE bu gruplara hareket/taktik emri vermez (`fnc_wpSahip`); waypoint'siz gruplarda taktik tepkiler, Kumanda (istihbarat / takviye / kanat / destek / medevac), FPV / İHA ve tıbbi / cephane / IED katmanları çalışır. Eski örnek (HQ + Objektif SYNC) yalnız eski dallarda geçerlidir.
