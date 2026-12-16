# SADELESTIRME ONERISI (dal: claude/sadelestirme-v9, taban: v8.929)

Durum: yeni dal acildi, KOD DEGISMEDI. Bu dosya onayiniz icin bir liste. Onaylanan maddeler uygulanir, onaylanmayanlar kalir.
Olcu: 354 fonksiyon dosyasi, 47.063 satir SQF, 776 CBA kaydi (587 taraf varyantsiz). Satir / CBA sayilari kabaca.

## UYGULAMA DURUMU (v8.930, dal claude/sadelestirme-v9)

**DUZELTME (v8.933): A1 (14 'stale' PREP satiri) YANLIS ALARMDI ve v8.930'da silinmesi 3394 script hatasina yol acti; satirlar GERI KONDU. Bu depoda dosyasi olmayan PREP satirlari upstream LAMBS fonksiyonlaridir.**
ONAYLANAN ve UYGULANAN: B1 (UAV / dron gonderme + topcu LG + Zeus / Eden 'IHA Gorevi' modulleri), C1 (HQ takviye / medevac / feint / istihbarat), D1 (`topcu*` 13 fonksiyon + Zeus 'Topcu TEST'), A1 (14 stale PREP satiri), A6'nin `perfBisect` + `modUyum` kismi, yetim kalan `foHakim`. C0: HQ cekirdek + `hqEmir` + `hqKanat` + `hqDestek` KALDI (gruplar arasi sicrama). Grup ici kanat KALDI. ihaTip KALDI (dron tavri / FPV hasar B2 icin gerekli).
Toplam: 39 dosya silindi, 32 CBA kaydi (+ 298 preset satiri) kalkti, 5 cagiran duzeltildi (dronTepki, pusuTepki, komutanPlanKapi, tccc, hq) + Zeus / Eden Kumanda secenekleri.
G (cache uyumu) v8.931'de UYGULANDI (aktifBirimler / aktifGruplar, CBA cacheUyum; grupSunucuDevir kaldirilmadi, cache edilmis grubu devretmez). TOPCU artiklari (Gorev Ata secenekleri vb.) v8.931'de kaldirildi.
D4 (yem + sahte cekilme) ve D5a (bot EYP / canli bomba karari) v8.932'de UYGULANDI; teslim kodu kaldi, CBA'dan kapali; B2, C2, D2 kullanicinin istegiyle KALDI.
UYGULANMADI: F; A2 ve A3: statik tarayici YANLIS ALARM verdi (`esik_*` bilgiEsik tarafindan dinamik okunuyor; `aktif*`, `doktrin*`, `pusuCagriAktif`, `dronAviAktif` tablo / dongu ile kaydediliyor) - bu iki madde onerimden geri cekildi. A3 / A4 / A5'in gercek yetimleri tek tek dogrulanmadan SILINMEDI.
Dogrulama: HEMTT hata 0, tanimsiz fonksiyon referansi 0 (baz ile ayni), yeni yetim fonksiyon 0, parantez dengesi (XEH_PREP, config.cpp, CfgVehicles*, edenler) baz ile ayni, tutarlilik 0 hata 0 uyari, karne 4 modda 5 RPT'de calisti (traceback 0).

## 0. Karar gerektiren tek belirsizlik

"LAMBS koordinasyonu istemiyorum" ile "gruplar arasi sicrama kalsin" ayni dosyalarda yasiyor: gruplar arasi sicrama (bir grup ilerler, digeri destek verir / kanada gider) kodda yalniz HQ modulleri ile var (`hq`, `hqEmir`, `hqKanat`, `hqDestek`). Bounding'in kendi icindeki FSE / MVR / RES sicramasi ise grup ici ve HQ'dan bagimsiz.
Oneri: HQ cekirdegi + `hqEmir` + `hqKanat` + `hqDestek` KALIR (gruplar arasi sicrama = kanat + destek atesi). Takviye, medevac, feint, istihbarat paylasimi KALKAR (senaryo yapimcisinin isi). Bu dogru mu? (madde C0)

## A. Guvenli temizlik (eski dal kalintilari, etkisiz)  -- onerim: HEPSI KALKSIN

A1. 14 stale PREP satiri: `brain`, `brainAdjust`, `brainAssess`, `brainEngage`, `brainForced`, `brainHide`, `brainReact`, `brainVehicle`, `fsmAllowAnimation`, `isForced`, `isForcedExit`, `isLeader`, `tacticsCQB`, `tacticsProfiles` (sqf dosyalari zaten yok, FSM yok, hicbir yerden cagrilmiyor).
A2. 6 CBA kaydi hicbir yerde okunmuyor: `esik_ISARET`, `esik_KESIN`, `esik_SEZILDI`, `esik_SUPHE`, `esik_TAM`, `esik_TESPIT`.
A3. 50 `lambs_danger_*` okuma, CBA'da yok ve baska yerde atanmiyor (yazim hatasi / olu ayar adayi; okuma her zaman varsayilani doner): `aaOverride`, `agirYasak`, `aktifCiv/East/Ind/West`, `cephaneOyuncuEsik`, `dangerRadio`, `doktrinEast/Ind/West`, `dronAtesM`, `dronAviAktif`, `dronAviArac`, `dronIstiksaf`, `dronSesM`, `elBombasiAktif`, `gozetleme`, `havaVolSn`, `hqId`, `ihaDalisHiz`, `ihaGorusMenzil`, `ihaKilitSure`, `ihaSeyirHiz`, `ihaTetik`, `ihaTip`, `ihaTipOverride`, `isSniper`, `konusmaOlcek`, `medevacRezerv`, `olaySay_Casualty`, `paletJetonlari`, `patlayiciAktif`, `planCCPlar`, `planZirh`, `planZirhHide`, `planZirhKilit`, `planlar`, `pusuCagriAktif`, `pusuKanatAktif`, `pusuTepkiAktif`, `sunucuDevirBekleArac`, `sunucuDevirBekleS`, `tcccSurukleAc`, `teslimBirey`, `tohum`, `topcuAralikS`, `topcuPartiN`, `uglSans`, `zihinHiz`. Her biri tek tek okuma satirindan temizlenir (varsayilan davranis ayni kalir).
A4. 13 hic yazilmayan bayrak okumasi (olu dal): `agacMuaf`, `ffvDuzelt`, `hendekNokta`, `hendekYerlesT`, `kinSurus`, `mevziIlk`, `mevziStatikGorev`, `reconArac`, `roleStationOff`, `suMuaf`, `tasimaBekle`, `tasimaMesgul`, `yolcuBirak`. 19 yazilan ama hic okunmayan bayrak: `atesPolitikasi`, `cmdFactors`, `cmdLastThreat`, `dronYon`, `gafilGozlemBas`, `gorulduT`, `halefSkor`, `ihaHazir`, `ihaOperator`, `mermiSayi`, `motorSesMesafe`, `motorSesTip`, `motorSesYon`, `murMesgulT`, `olaySon`, `pusuGuvenlik`, `rotaAci`, `toparlanBitis`, `toparlanT`.
A5. 13 karne etiketi kodda uretilmiyor (`HENDEK-DURUM`, `KAYIP-DEGERLENDIRME`, `OTO-GARNIZON`, `PLAN-ARAC`, `PLAN-GRUP-BOS`, `PLAN-ORAN`, `PLAN-TUT`, `PLAN-ZINCIR`, `TANK-DUELLO`, `ZIRH-GECIT`, `ZIRH-SICRAMA`): karneden silinir.
A6. Gelistirme araci ve kullanilmayan: `perfBisect` (57 satir, tag hic gorulmedi), `modUyum` (68; yalniz PREP'te, cagri yok), `grupIciKanat` + `grupIciKanatBirles` (74; senin istegin: grup bolunmesin, HARDCORE'da kapali). NOT: `uzuv*` (uzuv kiralama; `ezmeKoruma`, `tankAralik`, `mekanizeIzle` kullaniyor) ve `splitFireTeams` (bounding / retreat icinde cagriliyor) BAGIMLILIK nedeniyle kalkmaz, ayri incelenir.

## B. Botlarin uzaga UAV / dron gonderme ve dron topcusu  -- onerim: KALKSIN

B1. 18 fonksiyon, ~2271 satir, ~17 CBA, 39 RPT'de hic operasyonel olay yok (yalniz baslangic kayitlari):
    `iha*` (11: ihaSorti 670 satir, ihaBekle, ihaSilahliVur, ihaUcakHiz, ihaGorus, ihaGozlem, ihaTip, ihaSiniflar, ihaEnvanter, ihaCantaSinif, ihaSilah), `sihaLazer`, `topcuLG`, `dronAvi` (HQ dron devriye), `dronGozlemci`, `dronGozlemTalep`, `dronTopcu`, `dronTopcuMisyon`.
B2. (KARAR) Dron / helikopter SAVUNMA tepkisi: `dronTepki` (334), `dronSakla` (140), `dronAtesIzin`, `dronVurusOlasi`, `dronHasar`, `tankDron` (176), `havaAA` (114), `havaFarkindalik` (352). 8 fonksiyon, ~1248 satir, ~5 CBA. Oyuncu drone kullaniyorsa botlarin tepkisi yararli olabilir, ama 0 olay gorulmedi. Oneri: KALSIN (hafif), yalniz `dronVurusOlasi` + `dronHasar` + `dronAtesIzin` kalksin. Karar sizde.

## C. HQ / LAMBS koordinasyonu (senaryo yapimcisinin isi)

C0. KALIR: `hq` (cekirdek tahta), `hqEmir`, `hqKanat`, `hqDestek` (gruplar arasi sicrama). Bunlarla birlikte son oturumlardaki duzeltmeler (komutan kilidi, durma bekcisi, iptal mesafesi) kalir.
C1. KALKAR: `hqTakviye` (112), `hqMedevac` (117, hic olay yok), `hqFeint` (113, 2 olay), `hqIstihbarat` (167; SPOTREP agi: tum tarafin bilgisini paylasir, tasarim dokumani alarm modeliyle cakisir). ~509 satir.
C2. (KARAR) `grupSunucuDevir` (client yerel AI gruplarini her 5 sn sunucuya ceker; HC ve oyunculu gruplari atlar) + `komutanPlanKapi` icindeki `setGroupOwner`: senaryo / sunucu altyapisi ve cache sistemleriyle cakisabilir. Oneri: grupSunucuDevir KALKSIN (varsayilan kapali zaten degilse CBA ile kapat), komutanPlanKapi'daki arac murettebati devri kalsin.

## D. Buyuk / orta olcekli senaryo icerigi (senaryo yapimcisina birakilir)

D1. `topcu*` (13 fonksiyon, 743 satir, 0 olay): yapay zeka topcu taciz atisi, havan, risk mesafesi, dron gozlemli atis. KALKAR (tasarim dokumani ROE ile dost destegi sorumlulugunu ayri tutuyor).
D2. Arac / piyade koordinasyonu: `mekanizeHareket` (164), `mekanizeIzle` (124), `aracSenkron` (156), `aracMedevac` (230). KALKAR (senaryo yapimcisi arac / piyade kosullarini kurar).
D3. KALIR (komutan zekasi, arac ve zirh bireysel taktik): `aracUnstuck`, `aracZirhKac`, `aracUzak`, `aracGitGel`, `aracFfvDuzelt`, `aracSinif`, `tank*` (9), `tacticsEvadeArmor`, `tacticsATEngage`.
D4. (KARAR) `yemGonder` (yem birimi: oyuncunun dikkatini dagitma, 7 CBA) ve `sahteCekilme` (sahte geri cekilme + alan hakimiyeti, 9 CBA, 417 log): hikaye / senaryo mantigina yakin. Oneri: ikisi de KALKSIN (sahte cekilme `olenKadarSavas` ile zaten celisir).
D5. (KARAR) EYP ailesi: `eypSistem`, `eypKos`, `eypKomut`, `eypBombaYap`, `eypHedefBul`, `eypPatlat`, `eypAtesTepki` (7 fonksiyon, ~981 satir, ~30 CBA; canli bomba ve EYP tuzakla HARDCORE'da kapali). `iedFarkindalik` (EOD / imha) ayri tutulur. Oneri: `eyp*` KALKSIN (senaryo yapimcisi tuzak kurar), `iedFarkindalik` KALSIN, `patlayici` (el bombasi / roket disiplini) KALSIN.
D6. `teslim*` (14 CBA, `teslimBirey`, `teslimOl`, `teslimMi`, `teslimBaskiKes`): HARDCORE'da kapali. Oneri: KALKSIN, ama `teslimMi` tek satirlik yardimci olarak kalabilir (baygin / teslim olan hedefe ates etme).

## E. KORUNACAKLAR (komutan zekasi)

`commanderAssess`, `tactics` ve butun `tactics*` (bounding, flank, retreat kodu dahil: olenKadarSavas icin), `kanatBaski`, `hq` + `hqEmir` + `hqKanat` + `hqDestek`, `siper*` / `cover*` / `acikSiper`, `korku`, `tccc`, `rpg*` (kapi, yamasiz, mühimmat), `ugl`, `cqb*`, `pusu*`, `buddy*`, `senaryoKapi` + `senaryoRota` (senaryo modu: generator ile uyumlu kanca), `atisUstunlugu`, `yereAtes`, `hizliFark`, `yaprakGorus`, `atessizTani` ve karne araclari.

## F. Tasarim dokumani (SOF senaryo jeneratoru v1.1) ile cakisma ihtimali olanlar

| # | Mod ozelligi | Karar no | Cakisma | Oneri |
|---|---|---|---|---|
| F1 | `disableAI` PATH / MOVE / AUTOTARGET / AUTOCOMBAT / COVER / TARGET gecici kullanimi (`tacticsRetreat`, `tacticsEvadeArmor`, `tacticsATEngage`, `tacticsBreakContact`, `grenadeAwareness`, `panikFelc`, `leaderSync`, `tankDron`, `tacticsIkili`) | 2.5 Hands-Off AI | Jenerator disableAI'a dokunmuyor, mod calisma zamaninda geciciyle yapiyor; yeniden acma garantisi olmazsa asker donuk kalir | Geri cekilme / panik / leaderSync yolu `olenKadarSavas` ve panik 0 ile zaten pasif: kaldir. `grenadeAwareness` (bomba kacma) kalsin ama sureli ve test edilsin |
| F2 | UAV / dron dogurma (`ihaSorti`, `ihaBekle`, `dronAvi`) | 2.6 gizli dogurma | Oyuncu goz onunde `createVehicle` ile dron olusturabilir | B1 ile kalkar |
| F3 | HQ takviye / istihbarat | 3.9, 3.10, 3.11 alarm + telsiz + QRF | Mod, tek mermiyle haritanin bilgi paylasmasini saglar; jenerator AMBER yerel, RED telsiz operatorune bagli | C1 ile kalkar |
| F4 | Ortam yetenegi (`ortamSkill`, `ortamSkillOlcek`: gece, sis, yagmur algi cezasi) | 3.12 sabotaj ve gece | Isik / NVG durumuna ayni alanda ikinci bir ceza ekler | Kalsin ama cezayi jeneratorun karartma durumu ile tek yerden almak icin bir kanca ekle (sonra) |
| F5 | `rpgMuhimmat`, `cephanePaylas`, `atPaylas`, `cephaneOyuncuAl` (envantere mermi / canta ekleme ve paylastirma) | 4.15 kisitli cephane, 6.23 birlik donanimi | Senaryo yapimcisinin tanimladigi donanimi degistirir | `rpgMuhimmat` yalniz mevcut mermi ile yer degistirsin (canta ekleme kalksin); paylasma kalsin |
| F6 | `savunmaYerlesim`, `mevzi*`, `buildingClear*` (bina / mevzi yerlesimi) | 2.7 garrison / checkpoint / overwatch | Jenerator binaya ve mevziye kendi yerlestirecek | Kalsin (savas ici yeniden yerlesim); acilista yerlesimi mod yapmiyor |
| F7 | `senaryoKapi` / `senaryoRota` | 6.21 isaretciler, waypoint akisi | Cakisma yok, uyum kancasi | KORU |
| F8 | `grupSunucuDevir`, `setGroupOwner` | sunucu tarafi tekil calisma | Cache / HC sistemleriyle cakisabilir | C2 |
| F9 | `teslim*` + sivil / ROE | 4.16 ROE | Cakisma yok ama kapali ozellik | D6 |
| F10 | COMBAT -> AWARE gevseme (`combatGevset`, `temasSonrasiAwareS`, `combatErkenS`) | 3.9 durum makinesi | Jeneratorun GREEN / AMBER / RED durumu davranis modunu ayarlarsa mod geri alabilir | Kalsin; jenerator davranisi `lambs_danger_combatGevset` ile kapatilabilir (CBA) |

## G. Botlari cacheleyen sistemler (ALiVE / ZBE / dynamic sim vb.) icin kod incelemesi

Yontem: statik tarama. Hicbir cache modu ile OYUNDA denenmedi.
Bulgular:
1. Kod `simulationEnabled`, `isObjectHidden`, `dynamicSimulationEnabled` HIC kontrol etmiyor. Cache edilmis (simulasyonu kapali / gizli / profile'a cevrilmis) birimler 77 `allUnits` ve 121 `allGroups` taramasina dahil. Sonuc: bosuna CPU, kismen anlamsiz komut (`doMove`, `setUnitPos`), cache cikinca bayat durum.
2. 242 yerde `setVariable [..., true]` (global yayin): cache grubu silip yeniden olusturursa degiskenler kaybolur; sik yayin agi doldurur (onceki dedicated cokmesiyle ayni aile risk: ag mesajlari).
3. Nesne olusturma / silme: `createVehicle` 21, `deleteVehicle` 19, `createGroup` 6, `deleteGroup` 1, `joinSilent` 19, `setGroupOwner` 4, `setOwner` 2. Cogu B1 / D5 / D1 ile kalkacak ozellikler (iha, dron, eyp, topcu). Kalanlar: `firedHub`, `patlayici`, `rpgKapisi` (roket silme), `buildingClearRun` (bina giris bombasi), `girisBombasi`, `cephane*`, `tacticalSmoke`.
4. Cokme riski (durust): SQF komutlari tek basina oyunu cokertmez. Gordugum tek gercek cokme `basic.cfg` ag degerlerindendi. Cache ile cokme icin kanitim yok; riskli desenler: silinen / profile'a alinan birime sakli nesne referansi uzerinde komut (cogu yerde `isNull` / `alive` korumasi var, her yerde kanitlanmadi), `setGroupOwner` ve `joinSilent` cache gecisi sirasinda, cok sayida global `setVariable`.
Oneri (kod yazilmadan once onayiniz): tek bir `aktifMi` yardimcisi (`simulationEnabled` + `!isObjectHidden` + uyku halinde degil), merkezi tarayicilara (izleyici dongusu, `allUnits` filtreleri) eklenir; cache edilen birim / grup atlanir. `setVariable ... true` kullanimi, baska makinede okunmayanlar icin yerel yapilir. `grupSunucuDevir` kaldirilir. Cache modu algilanirsa (`ALiVE_`, `ZBE_`) uyari logu.

## H. Beklenen sonuc (onerilen A + B1 + C1 + D1 + D2 + D4 + D5 + D6 uygulanirsa)

~5.900 satir SQF (~%12.5) ve ~85-100 CBA kaydi (taraf varyantlari dahil daha fazla) azalir, 40+ fonksiyon kalkar. Davranis degisikligi: yok (hepsi kapali / 0 olay). Karne, ayar kilavuzu ve preset uretici ayni gecisle guncellenir; `hemtt_kontrol.sh` ve `tutarlilik_denetimi.py` her adimda calisir.

## Onay tablosu (cevap sekli: "A tamam, B1 tamam, B2 kalsin ..." ya da "oneriler tamam")

A1-A6 | B1 | B2 (oneri: kismi) | C0 (oneri: HQ cekirdek+kanat+destek kalsin) | C1 | C2 | D1 | D2 | D4 | D5 | D6 | F1-F10 | G (cache uyumu)
