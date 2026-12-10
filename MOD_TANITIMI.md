# ELITE (LAMBS Danger FSM 2.6.2 fork) — Mod Tanıtımı

**Sürüm:** v8.894 · **Dal:** `claude/tutarli-karar` · **Platform:** Arma 3 (CBA zorunlu; ACE ve RHS / CUP ile uyumlu denendi, bkz. `MOD_UYUMLULUK.md`)

## 1. Ne bu?
LAMBS Danger'ın üzerine kurulu, **piyade yapay zekâsını doktrine ve gerçekçiliğe yaklaştırmayı** hedefleyen bir fork. Hedef: botlar hile yapmadan (görmedikleri şeyi bilmeden), korkabilen, siper kullanan, birbirini kollayan, kayıp verince çekilen insana benzer askerler gibi davransın. Zorluk düğmesi değil, **doktrin + ölçüm** yaklaşımıdır.

## 2. Tasarım ilkeleri
1. **Hile yok:** Algı yalnızca bilinenle çalışır (ses, parlama, ayak sesi, nefes, görüş). Bilgi sisi ayarı vardır.
2. **Taraflar eşit:** 67 taraf-bazlı CBA ayarının tamamı BLUFOR = OPFOR = INDEPENDENT. Tek bilinçli fark teçhizattır (optiksiz birimin nişanı ×0,75, `skillOptiksizCarpan`).
3. **Doktrin profilleri:** ABD ve DÜZENSİZ (isyancı) profili; her profil CBA'dan taraf başına seçilir (`ABD`, `DUZENSIZ`, `OTO`).
4. **Ölç, sonra değiştir:** Her özellik RPT satırı üretir; `tools/rpt_ozet.py --kabul` karne verir. Bir şey "çalışıyor" sayılmadan önce RPT'de görülür.
5. **Her şey CBA'dan ayarlanır:** 731 ayar, kapatma değişkenleri `lambs_danger_<ad>Off`.

## 3. Neler yapıyor (özet; tam liste `OZELLIKLER_LISTESI.md`, ayrıntı `OZELLIKLER_DETAYLI.md`)
- **Komuta ve karar:** komutan beyni (BOUNDING, DELAY, PEEL, WITHDRAW, PUSH...), doktrin çerçevesi, KUMANDA/HQ istihbaratı, arazi bilinci.
- **Manevra:** bounding overwatch, kademeli çekilme, temas kesme, pusu, kanat; sıçrayan koşucu oranı ayarlı.
- **Siper ve saha:** arazi kıvrımı + nesne arkası, **kırılgan arazi örtüsüne güvenmeme** (yan açı + derinlik testi), yakın nesne önceliği, ilk temas refleksi, bilinen düşman yakınsa siper katmanlarını açma, yakın dövüşte (≤ 50 m) uzak siper için koşmama.
- **İnsan faktörü:** korku ve bastırma, refleks siper, hiperaktiflik freni (`sakinlik`), hızlı fark etme (≈ 0,3 sn), dönüş hızı, deneyimsizlik (düzensiz taraf).
- **Algı:** ses, namlu alevi / parlama, ayak sesi, nefes, konuşma; fark etme becerisi.
- **Ateş desteği:** taktik UGL, **taktik sis** (el sisi kaynağı, atış doğrulama, perde merkezi, rüzgâr), el bombası farkındalığı, RPG tepkisi.
- **Sağlık:** TCCC, medevac, hekim; cephane ve el bombası paslama.
- **Mekanize, bina, lojistik:** `OZELLIKLER_LISTESI.md` §6–§10.

## 4. Kaynaklar
**Doktrin (kitap):** ATP 3-21.8 (C1, 2024), MCRP 3-10A.4 Marine Rifle Squad, ATP 3-11.50 Battlefield Obscuration (2014), ADP 3-90, TC 7-100.2 Opposing Force Tactics (2011); depoda `kaynaklar_doktrin/`: TC 3-21.76 (Ranger Handbook, 2017), MCWP 3-11.1 (2014), MCWP 3-11.2 (2002, Ch1), ATP 4-25.13 (2013), ATP 3-01.8 (2016), FM 3-34 (2014), ATP 7-100.1 (Rus).
**Hangi sayı kitaptan, hangisi tasarım:** `DOKTRIN_DOGRULAMA.md` ([K] kitap, [K~] kavram, [T] tasarım, [U] kullanıcı kararı, sayfa referanslı) ve `SAYISAL_ESIKLER_KAYNAK_TABLOSU.md` (`kaynaklar_doktrin/`).
**Gerçeklik araştırmaları:** `kaynaklar_doktrin/arastirma_gerceklik/` (isabet / menzil, düzensiz-konvansiyonel kayıp, silah etkileri, ACE kalibrasyonu; güven orta-düşük, tam metin doğrulanmadı).
**Görüntü gözlemi:** İç savaş / çatışma kamera karelerinden (20 kare, tek oturum) yakın dövüşte vücudun düşman yönünden ~%20–30 gizli kaldığı gözlendi. Seçilmiş başarılı klipler, nitel veri; **hiçbir ayar buna göre değiştirilmedi.**

## 5. Ölçülen durum (RPT'lerden; test edilmiş sahne: Western Sahara, ~8 + 8 / 16 + 8 asker, uzak mesafe ağırlıklı)
| Alan | Ölçüm | Durum |
|---|---|---|
| Siper (uzak mesafe) | Korunaklı %85–94, açıkta %6–15 (v8.860'ta %68 / %28) | İyi |
| İsabet | >250 m %0,7–1,2; genel 99–113 mermi/isabet | Gerçek çatışma büyüklüğünde (çok düşük) |
| Tepki | Görünür düşmanı fark etme 0,30–0,31 sn | Hedefte ("oyuncu gibi") |
| Duman | Perde hattı kesme: 1/16 → 16/24 → 5/15 → 7/22 (oturumlar arası çok değişken) | **Çözülmedi** |
| Mermi paslama | Bir aktarım tamamlandı; çoğu "ulaşılamadı" ile iptal | **Kısmen** |
| Retreat | Koşucu duran %34–68, varış %40–60 | Oynak |
| Duruş değişimi | Birim başına dakikada 6–9 | Hedefin (≤ 4) üstünde |
| Hareketsiz ayakta | %27–42 | Hedefin (≤ %10) çok üstünde; ölçüt "ayakta ve görünür" olarak düzeltilmeli |
| Öngörü | Hüküm "BELİRSİZ / VERİ AZ"; tahmin hatası 3,5–5,5 m (sabit tahmin 5,4–7,4 m) | Zararı görülmedi, faydası kanıtlanmadı |
| Optik farkı | OPFOR 7 ölü, BLUFOR 1 ölü (aynı sahne, optik + sınıf farkı) | Beklenen / bilinçli |

## 6. Bilinen eksikler ve sınırlar (gerçekçi tutmak için açık yazıyoruz)
1. **Yakın dövüş (≤ 50 m) hiç ölçülmedi.** Testlerdeki atışların %66–77'si > 250 m. Modun CQB davranışının gerçeğe yakınlığı için veri yok.
2. **Duman istikrarsız.** El sisi atışı AI animasyonuna ve duruşa bağlı; ACE ileri fırlatma sis nesnesini fizikli yuvarlıyor. Yuvarlanma ve atış mesafesi düzeltmeleri tahminle konuldu, daha fazla veri gerek.
3. **Doktrin sayılarının çoğu tahmin.** Kitaplar ilke verir, sayı vermez (bound uzunluğu, hücum mesafesi, kayıp eşiği, duman adedi). Düzensiz profilin yazılı kaynağı (TC 7-100.3) elimizde yok; TC 7-100.2 düzenli OPFOR'u anlatır.
4. **Motor sınırları.** `MOVE` emirlerinin bir kısmı yutuluyor (özellikle siper varışı / retreat); zorla koşu kapalı, asker kendi yürümesiyle gider.
5. **Köşeden eğilerek ateş (corner shooting) oyunda yok;** dönüş hızı bunu kısmen telafi etmek için artırıldı, tam karşılığı değil.
6. **Veri tek senaryoya dayanıyor** (aynı harita, küçük gruplar, durağan oyuncu); öngörü katmanı ölçüldü ve v8.885'te kaldırıldı (üç oturumda faydası görünmedi).
7. **Doğrulanmamış özellikler** `DOGRULANMAYANLAR.md`'de ve `OZELLIKLER_LISTESI.md`'de **(T)** ile işaretli.
8. **Çalışmayan / kısmen çalışan:** mermi paslama (aktarım tamamlanması düşük), roket paslama (görevde yedek füze taşıyan yok), araçlı medevac.

## 7. Nasıl denenir / raporlanır
1. Paketin yüklendiğini doğrula: oyun içi RPT'de `[ELITE-BOOT] ... v8.894-SADE`.
2. Preset: `CBA_LAMBS_Danger_BUGUN_TAM_DOSYA_v8.894.txt` (tam) veya `..._BIRLESIK_...` (yalnız son satırlar); doktrin dosyaları `CBA_LAMBS_Danger_DOKTRIN_*`.
   Sert / ölümcül oyun için: `CBA_LAMBS_Danger_HARDCORE_v8.894.txt` (BUGUN_TAM_DOSYA tabanı; isabet, algı, istihbarat, taktik sertleştirilmiş, iki taraf aynı; sunucu FPS ≥ 45 şart).
3. ~15 dk oyna, RPT'yi yükle, `python3 tools/rpt_ozet.py --kabul <rpt>` ile karneyi çıkar. Test senaryoları: `TEST_SENARYOLARI.md`, `TEST_PROTOKOLU.md`.
4. Yakın dövüş verisi için 20–50 m'lik köy / sokak senaryosu önerilir (şu an en büyük bilgi boşluğu).

## 8. Telif / köken
Taban: LAMBS Danger FSM 2.6.2 (orijinal LAMBS projesi). Bu depo onun üzerine yapılan değişiklikleri içerir; lisans koşulları için upstream projeye bakın, bu belge hukuki bir lisans beyanı değildir.
