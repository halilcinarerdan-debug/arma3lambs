# PROJE HAFIZASI (kısa; yeni sohbette İLK bunu oku)

LAMBS Danger ELITE fork (Arma 3 bot davranışı). Dal: `claude/tutarli-karar`. Dil: Türkçe. Güncel sürüm: `tools/rpt_ozet.py` → `BEKLENEN_SURUM`.

## 1. Nerede ne aranır
| Soru | Yer |
|---|---|
| Bu sürümde NE değişti, NEDEN, hangi RPT'ye dayanıyor? | `DEVIR_LOGU_v7.0.txt` (sürüm no ile ara: `v8.916`) |
| Özellik / ayar zaten var mı? (yazmadan ÖNCE ara) | `grep -ril <kelime> addons/danger/functions`, `addons/danger/XEH_PREP.hpp` (PREP + CBA kaydı), `OZELLIKLER_LISTESI.md` |
| CBA ayarı ne yapar, aralığı, varsayılanı? | `CBA_AYAR_KILAVUZU.md` (üretilir: `python3 tools/cba_kilavuz_uret.py`) |
| RPT'den teşhis | `python3 tools/rpt_ozet.py --kabul <rpt>` (karne) + `grep` etiket (aşağıda) |
| HARDCORE preset | `python3 tools/hardcore_uret.py` (`OV` sayısal, `OVX` ad/metin); kaynak `..._BUGUN_TAM_DOSYA_<sürüm>.txt` |
| Doktrin / kaynak / test / uyum | `DOKTRIN_*.md`, `TEST_PROTOKOLU.md`, `MOD_UYUMLULUK.md`, `DOGRULANMAYANLAR.md` |
| Denetim | `tools/hemtt_kontrol.sh` ("KONTROL BASARILI"), `tools/tutarlilik_denetimi.py` (0 HATA / 0 UYARI) |

## 2. RPT etiket sözlüğü (grep)
`[PERF-DUSUN]` izleyici döngü gecikmesi (×1–1.5 sağlıklı, ≥2 yavaş) · `[ATESSIZ-OZET]` temasta ateş etmeyen askerin NEDENİ (görüş yok = motor / koşucu, tedavi = tasarım / hedef alma kapalı = mod kapısı) · `[KOSU-PATLAMA]` + `[HAREKET-KURTAR]` hedef alma kapatan kurtarma · `[YAPRAK]` çalı arkası hedefi unutturma · `[ATES-HATI]` bastırma hattı kapalı (yakın duvar) · `[ATIS-USTUNLUK-OZET]` bastırma emri / engel nedenleri · `[YERE-ATES]` baygın / ölüye mag dump (`TEHDIT ENGELI`) · `[TEMAS-KES-USTUN]` sayısal üstünlükte temas kesmeme · `[ATIS-YONU]` / `[KORKU]` ateş alınca tepki · `[HIZLI-FARK]` / `[ADIM-SES]` / `[BILGI-ARTIS]` algı · `[CEPHANE]` / `[RPG-*]` aktarım ve roket · `[TELEMETRI-SUNUCU]` (fps, asker) / `[TELEMETRI-GRUP]` · `[OLUM-TANI]` kim, kaç m. · `[BND-BASLA]` / `[BND-CIKIS]` (komutan kararı ile kesilme) / `[BND-BITTI]` bounding oturumu, `[BND-KANAT-BITTI]` kanat açısı, `[KANAT-BASKI]` bastırma ekibi, `[UZAK-HUCUM]` → karne `BOUNDING SAGLIGI`.

## 3. Kullanıcı tercihleri (sormadan bozma)
- **Hilesiz** nişan (mermi yönü düzeltmesi `isabetYakinYardim`/`isabetCqbYardim` KAPALI; `isabetYardim` 0.17 yalnız kullanıcı onayıyla). Hedef: oyuncuyla **denklik** (oyuncu süper insan), gerçekçilik değil.
- **"Kıvamında"**, abartma; **bir oturumda tek değişiklik**; yeni özellik yazmadan önce "kodda var mı" ara.
- Çekilme / temas kesme / teslim / canlı bomba / bireysel kaçış **kapalı** (`olenKadarSavas`). Panik 0. Grup içi kanat kapalı ("grubu bölme"). Mermi / roket **yere bırakılmaz** (doğrudan envanter). CQB'de konuşma yok (`cqbSessiz`). Siper iyi; çıplak / animasyon şüphesi → `PutDown` kullanma.
- Teslim biçimi: GitHub sorunu var → her sürümde **zip + HARDCORE preset dosyası** (SendUserFile), kısa Türkçe özet; commit sonuna trailer'lar; yalnız `claude/tutarli-karar`'a push, PR yok.

## 4. Doğrulanmış bulgular (deneyle; wiki'de yok)
- Sunucu FPS: 50–60 → döngü ×1.2; **27–34 → ×12–13** (tepki 0.7 sn, siper 5 sn); 19'a sabit plato = duraklatma / arka plan. Bot başına ~0.15 ms; 48 asker ≈ 70–110 FPS, 200 ≈ 25–35.
- Ateşsizlerin çoğu **motor görüşü** (görüş yok %50–70); görünür-serbest-atmayan 0'a yakın. Orman haritasında yaprak kırıcı etkisiz (yalnız BUSH / SMALL TREE sayar).
- Baygın düşman captive → motor hedef almaz; mag dump `fnc_yereAtes` (canlı tehdit ≤ `yereAtesTehditM` ise engel).
- `dusunHizi`×(1+`reaksiyonArtis`) sleep'i küçültür; ölçüm katmanları sabit `sleep` kullanmalı. Dedicated çökme: `basic.cfg` (MinBandwidth=MaxBandwidth=1 Gbit, MaxMsgSend 2048) + `profiling` dalı şüpheli; hosted oyun 150–245 FPS sorunsuz.
- Karne `SURUM` / `CBA AYAR KAYDI` KALDI = kullanıcı eski paketle oynuyor (preset'te olup mod'da kayıtsız ayar).

## 5. Sürüm prosedürü (kod değişince)
`git mv` presetler `vX→vY` · `sed` sürüm: `DOKTRIN_DOGRULAMA.md DOKTRIN_TEST_PRESETI.md DURUM_SOZLESMESI.md MOD_TANITIMI.md USMC_ISIS_PRESETI.md tools/rpt_ozet.py` · `XEH_PREP.hpp` boot satırı (`ELITE build vY-SADE`) · yeni CBA: `XEH_PREP.hpp` kaydı + tam presetlere satır · `OZELLIKLER_LISTESI.md` + `DEVIR_LOGU` ekle · `cba_kilavuz_uret.py` → `hardcore_uret.py` → `hemtt_kontrol.sh` → `tutarlilik_denetimi.py` · commit + push · `git archive` zip.

## 6. Tuzaklar
`//` yorum aynı satırdaki `;` / `}`'yi yutar (HEMTT SPE2) · aynı özelliği tekrar yazma (mag dump, sayaç) · sınıflamada sıra önemli (görünürlük kilitten önce) · "taktik kilidi" ateşi engellemez · açılış taramaları tek birime bakar (harita geneli değil).

## 7. Yapılacaklar (açık işler)
- [x] Karneye `BOUNDING SAGLIGI` satırı eklendi (v8.918 sonrası): 31 RPT / 118 oturumda tur medyan 5, süre medyan 112 sn, mesafe kazancı medyan 51 m, %53 komutan kararıyla kesilmiş (WITHDRAW %35, eski sürümler). v8.909+ ile yeniden ölç.
- [x] **Botlar EYP'yi defuse etsin** → v8.918: CBA `iedImhaHerkes` (HARDCORE açık): EOD yoksa imha kitini (ACE_DefusalKit / ToolKit) TAŞIYAN sağlıklı bir asker imha eder; kitsiz defuse yok ("çok op"); oyunda DOĞRULANMADI (`[IED-FARK-IMHA]` / `[IED-FARK]` satırlarına bak). Eski not: Şu an `fnc_iedFarkindalik` yalnız EOD (`explosiveSpecialist` ya da `ACE_isEOD`) + imha kiti (`ACE_DefusalKit` / ToolKit) olan askerle ve temas yokken imha eder; yoksa yalnız kaçınır (RPT: `[IED-FARK-KARAR] EOD sayisi:0 kitli:0`, `imha:yok(EOD yok)`). Uzaktan tetikli / mod IED'lerinde (örn. `DemoCharge_Remote_Ammo`) imha hiç denenmez. Seçenekler: (a) görevde gruba EOD + kit ver (kodsuz), (b) kitsiz / EOD'suz asker de defuse etsin (CBA), (c) otomatik EOD atama. Karar + test protokolü gerekir.
- [ ] İlk-görme→ilk-ateş süresi sayacı.
- [ ] Anomali anında "kara kutu" (son 10 sn karar dökümü).
- [ ] v8.916 aktarım düzeltmesi ve yaprak eşiği 3'ün oyunda doğrulanması.
- [ ] Uzak isabet (`isabetUzakSapma`) dengesi.
- [ ] Kanat kilidi (v8.920, CBA `kanatKilit`, varsayilan kapali): oyunda test et; `[BND-KANAT-KILIT]` ve `[BND-KANAT-BITTI] neden:` dagilimina bak. HQ-kanat ile grup bounding cakismasi acik.
- [ ] HQ kanat tikanikligi (v8.921): `[HQ-KANAT-IZ]` t+30/t+90 satirlarini oku; duran grup nedeni (taktik kilidi / komut / karar) belirlenirse duzelt. Elle doMove (secenek 3) kullanici istemedi.
- [ ] RPG yamasiz piyade (v8.922, CBA `rpgYamasiz`): oyunda test et; `emir_yamasiz`, `[RPG-ZORLA]` atildi / atilmadi. M136 (atis modu bos) calismazsa senaryoda RPG-7 / SMAW / RShG-2 kullan.
- [ ] HQ kanat v8.923 (komutan kilidi + bekci + C): oyunda test et; karne `HQ KANAT IZI` duran / yaklasmayan sayisi ve `HQ KANAT` SALDIRI > 0 mi.
- [ ] HQ kanat v8.924: hqKanatIptalM 200 + hqKanatZamanS 360; oyunda dogrula (SALDIRI > IPTAL). Roket: kullanici 'sadece atis ustunlugu dusukken' kapisini ISTEYEBILIR (henuz istenmedi, M136 zorlama yapilmayacak).
- [ ] RPG atis ustunlugu kapisi (v8.925, CBA `rpgUstunlukKapisi`): oyunda test et; `[RPG-KAPI]` ACILDI sebepleri, `ret_ustunluk` sayisi, emir sayisi. Esikler CBA (rpgKapi*).
- [ ] v8.926: BOUNDING SAGLIGI karnesinde komutan kesmesi / medyan sure duzeldi mi (olenKadarSavas'ta WITHDRAW artik bounding'i kesmez), HQ KANAT IZI'nde t+90 'bounding true' kalmali 0, HQ kanat SALDIRI sayisi.
- [ ] v8.927: HQ KANAT IZI satirinda 'manevra aday: musait / gevsek' payi; durup bekciyle iptal edilen gruplar gevsek (temasli) mi? Oyleyse hqKanatGevsek kapat denenebilir. Kanat bounding acisi 0 kaliyor mu (tek ornek)?
- [ ] v8.928 kanat baski ekibi konum degisimi (CBA `kanatBaskiYerDegistir`): oyunda test et; 'ilk 5 sn ates eden 0' orani %75-100'den dustu mu, YER DEGISTI vs YER BULUNAMADI orani, ekip kaybi.
- [ ] v8.929: HARDCORE kanatMaksM 150 ile kanat bounding acisi / bitis nedeni (aci tamam bekleniyor); RPG izinli mermiyi motor dogal atiyor (RPG-7 TBG-7V) - atis menzili / isabet izi [RPG-IZI].

## SADELESTIRME DALI (claude/sadelestirme-v9, v8.930)
- KALDIRILDI: UAV / dron gonderme (iha*, dronAvi, dronGozlemci, dronTopcu*), topcu*, HQ takviye / medevac / feint / istihbarat, Zeus / Eden IHA ve Topcu TEST modulleri. KALDI: HQ cekirdek + hqEmir + hqKanat + hqDestek (gruplar arasi sicrama), grup ici kanat, B2 dron / FPV tavri (ihaTip, dronTepki ...), arac / zirh tavirlari.
- BEKLEYEN (onay): B2 kismi, C2 grupSunucuDevir, D2 mekanize / aracSenkron / aracMedevac, D4 yem + sahteCekilme, D5 eyp*, D6 teslim*, F cakismalar, G cache uyumu (aktifMi yardimcisi: simulationEnabled / isObjectHidden / dynamicSimulation; global setVariable azaltma). SADELESTIRME_ONERISI.md bolum 'UYGULAMA DURUMU'.
- UYARI: statik olu-kod tarayicisi (tools/olu_kod_tara.py) tablo / format ile kaydedilen CBA'lari 'kayitsiz' diye isaretliyor; silmeden once XEH_PREP'te `["lambs_danger_ad"` ile ara.
- G (cache uyumu) UYGULANDI v8.931: izleyiciler `FUNC(aktifBirimler)` / `FUNC(aktifGruplar)` kullanir (yeni izleyicide `allUnits` / `allGroups` YAZMA, bunlari kullan; telemetri / diag haric). CBA `cacheUyum` kapatilirsa eski davranis. Oyunda cache modu ile DENENMEDI: test icin RPT'de `[CACHE-UYUM]` satirlarina bak.
- v8.932: D4 (yem + sahte cekilme) ve D5a (bot EYP / canli bomba karari) KALDIRILDI. Kalan adaylar artik yalniz: B2, C2, D2 (kullanici: dokunma), D6 teslim (kod kalir, CBA kapali), F. `teslimBomba` HARDCORE'da false.
- UYARI (v8.933 dersi): bu depoda dosyasi OLMAYAN PREP satirlari (brain*, isForced*, tacticsCQB / Profiles / Reinforce / Assess, module*, set* / show* ...) UPSTREAM LAMBS fonksiyonlaridir: SILME. tools/tutarlilik_denetimi.py UPSTREAM kumesi bunlari korur (silinirse HATA). Statik 'tanimsiz referans' taramasi upstream cagrilarini goremez: sadelestirmeden sonra mutlaka OYUN RPT'sinde karne 'SCRIPT HATASI' satirina bak.
- v8.936: hqIstihbarat geri (TEMKINLI: seviye tavani hqIstihbaratMaks 0.45 < SUPHE) + mevziOturt (HOLD/GUARD/SENTRY waypoint'inde basit mevzilere yerlestirme; elite_post* isareti). Oyunda dogrulanmadi.
