# Doktrin doğrulaması: ABD ve DÜZENSİZ profil (v8.870 oturumu, PDF'lerle)

Kaynaklar (kullanıcı verdi): ATP 3-21.8 (C1, Ocak 2024), MCRP 3-10A.4 Marine Rifle Squad, ATP 3-11.50 Battlefield Obscuration (Mayıs 2014), ADP 3-90, TC 7-100.2 Opposing Force Tactics (Aralık 2011). Eski dallarda başka kaynak YOK: `kaynaklar_doktrin/` (TC 3-21.76, MCWP 3-11.1, MCWP 3-11.2 Ch1, ATP 4-25.13, ATP 3-01.8, FM 3-34, ATP 7-100.1) zaten bu dalda.
Etiket: **[K]** kitapta yazan sayı/kural, **[K~]** kavram kitapta, sayı çıkarım, **[T]** tasarım tahmini (kitapta sayı YOK), **[U]** kullanıcı kararı. Sayfa numaraları kitabın kendi sayfalarıdır; taramayı alt ajanlar yaptı, kullanmadan önce kritik olanları kitaptan kontrol edin.

## Ana bulgu
Kitaplar **ilke** verir, **sayı** neredeyse vermez. Aşağıdaki profil sayılarının çoğu bu yüzden [T]'dir; doktrine uygunluk sayı eşleştirmesiyle değil davranış ilkeleriyle ölçülmelidir.

## ABD profili (`ABD` ← `USMC` ← `GENEL`)
| Anahtar | Değer | Durum | Kaynak / not |
|---|---|---|---|
| bantlar (bound uzunluğu 200 / 100 / 0 m) | 75 / 42 / 25 m | **[T]** | Kitapta metre YOK ("arazi ve gözetleyen silah menzili", ATP 3-21.8 s.3-30/3-82). [K] olan tek şey üst sınır: ≤ ⅔ gözetleyen silahın etkili menzili (s.3-39 / 3-103). |
| bndBitisM / assaultM | 38 / 42 m | **[K~]** | Asaltın eşiği "el bombası menzili" (MCRP s.1-25; yakın pusu sınırı 50 m, s.5-30); son 30-40 m hızlı geçiş (ATP B-25, bağlam: dolaylı ateş sonrası). Tam sayı kitapta yok. |
| cekilKayip / erkenKayipOran | 0.40 / 0.20 | **[T]** | Kitapta sayısal eşik YOK. Ayrılma kriteri nitel ve faz hattına bağlı (ADP 3-90 s.4-5; ATP 3-21.8 s.5-10). Tek yüzde ölçeği planlama içindir, tetikleyici değil: savaş gücü yeşil ≥ %85, sarı %70-84, kırmızı %50-69, siyah < %50 (ATP 3-21.8 s.2-27). |
| retreatAdim, peelOran, peelKayip, kucukEkip, yakinM, cekilGuvenM, cekilEkSicrama, uglUzakM | çeşitli | **[T]** | Kitapta karşılığı yok. "Bound back" mesafesi YOK (ATP 3-21.8 s.5-68, MCRP s.5-33). Örnek: saat yönü + 200 m (MCRP s.5-32, ÖRNEK). |
| Hareket tekniği | squad traveling overwatch'ta lead team ≥ 50 m önde | **[K]** | ATP 3-21.8 s.3-28. Formasyon motorunda yok, Arma belirler. |
| Wedge kişi aralığı | 10 m, daralır | **[K]** | ATP 3-21.8 s.3-12. MCRP: tam aralık "kontrol kaybolmadıkça" önemsiz (s.1-17). |
| Bounding: aynı anda kaç eleman | squad'da tek eleman (fire team) hareket eder | **[K]** | ATP 3-21.8 s.3-29/3-80; MCRP: ateş timlerinin 1:2 ya da 2:1 bölünmesi (s.3-13). Modda `bndKosucuOran` bunu temsil eder. |
| Rush süresi | 3-5 sn; "açıkta 5 sn doldu diye yere yatma, örtünün arkasına yat" | **[K]** | ATP 3-21.8 s.3-27; MCRP buddy rush 5-7 adım (s.1-25). Modda henüz YOK (sıçramalar uzun bacak). |
| Fire team / squad büyüklüğü | Marine squad 13 = 1 + 3×4 | **[K]** | MCRP s.1-2. |
| Mevzi gizlenmesi | ≥ 35 m'den fark edilmemeli; hasty mevzi 18 inç | **[K]** | ATP 3-21.8 s.5-84/5-85 (savunma mevzisi için; hareket halindeki piyade için kural değil). |
| Maruz kalma | "yalnızca angaje olmaya yetecek kadar", ateş süresi sınırlı | **[K]** | ATP 3-21.8 s.A-3; süre sayısı YOK. |
| Temas kesme | ateş ve hareketle geriye: biri base of fire, diğeri bound; arazi; duman | **[K]** | ATP 3-21.8 s.5-68/5-195; MCRP s.5-33. Sayı yok. |
| Yakın / uzak pusu | ≤ 50 m: ateş + örtü + el bombası/duman + hücum; > 50 m: ateş + örtü + bastır + duman + kanat | **[K]** | MCRP s.5-30/5-31. |
| Bastırma ateşi oranı (MG) | sustained 100 / rapid 200 atış/dk | **[K]** | ATP 3-21.8 Tablo C-8: önce rapid, bastırınca sustained. |

## DÜZENSİZ profil (`DUZENSIZ` ← `GENEL`)
**Uyarı:** TC 7-100.2 devlet OPFOR'unu anlatır; düzensiz/gerilla için ayrı kitap **TC 7-100.3** (bu setta yok, istenebilir). Aşağıdakiler "kitaptan türetilmiş".
| Anahtar | Değer | Durum | Kaynak / not |
|---|---|---|---|
| assaultM / bndBitisM | 30 / 30 m | **[T]** | Kitapta sayı yok. |
| cekilKayip | 0.30 | **[T]** | "Aşırı hasar" / "savaş etkinliğinin tamamen kaybı" nitel (TC s.5-4, 14-12). |
| kucukEkip / pusuMinKisi | 2 / 3 | **[K~]** | Taciz pususu "ambush + security toplam 2-4 kişi" (TC s.3-33); irregular sniper takımı 2-4 (Tablo 16-1). |
| pusu | true | **[K]** | Üç eleman: pusu, güvenlik, destek (TC s.3-27). Pusu ancak düşman üstün güçteyse taciz amaçlı (3-32). |
| pusuAtesM 55 / pusuMaxS 180 | | **[T]** | Kill zone mesafesi YOK ("arazi belirler"); taciz pususu silah menzilinin sonuna kadar (3-32). "Çok günlük savaş değil" (3-36, süre sayısı yok). |
| Çekilme sırası | pusu → destek → güvenlik (taciz: güvenlik sonra) | **[K]** | TC s.3-29 / 3-33. Modda uygulanmıyor. |
| Temas kesme tetikleyicileri | plan; zaman kritik; arazi kaybı önemsiz; düşman çok güçlü / aşırı hasar | **[K]** | TC s.5-4. Yalnız güvenlik elemanı temasta kalır (5-5). |
| Dağılma, sivil ortu | dağınık kal; sivil arasında gizlen | **[K]** | TC s.4-30, 6-9 (aralık metre YOK). |
| teslim | yok (DÜZENSİZ) | **[U]** | Kitapta kendi birliği için teslim kuralı YOK. |
| Hugging / yakın tutunma | | — | Kitapta YOK. |

## Duman (ATP 3-11.50 + ATP 3-21.8 + MCRP)
| Konu | Durum | Kaynak |
|---|---|---|
| Asker başına 1-2 el sisi | **[K]** | ATP 3-11.50 s.2-12. Moddaki `sisPerdeTasi` "en az 2 el sisi" bununla uyumlu (v8.870: yalnız el sisi sayılır). |
| Perde dost ile düşman arasında, dosta konmaz; ekran = hedefin 5 katı | **[K]** | ATP 3-11.50 s.2-16 / 2-10; v8.863 perde merkezi (grup → tehdit) uyumlu. |
| Rüzgâr: < 5 knot elverişli, > 10 knot elverişsiz; HC > 13 knot dağılır | **[K]** | ATP 3-11.50 E-2. Modda rüzgâr eşiği YOK (RPT rüzgârı 4-5 m/sn ≈ 8-10 knot). |
| Görüş: blanket < 50 m, haze 50-150 m | **[K]** | ATP 3-11.50 s.2-15/2-16. |
| Termal: HC görünür sis termale etkisiz | **[K]** | ATP 3-11.50 C-9. |
| Bulut boyutu, yanma/oluşma süresi, bomba aralığı, atış mesafesi, adet (takım) | **[T]** | Kitapta YOK. `sisPerdeAralik` 12 m, `sisPerdeAdet` 3 tasarım. |
| Temas kesmede duman | **[K~]** | Kullanım var, adet/mesafe yok (ATP 3-21.8 s.5-12; MCRP s.5-33). |

## Kodda uygulanabilir, henüz yapılmamış (kitaptan, sayı gerektirmeyen)
1. Rush ≤ 5 sn ve "açıkta durma, örtü arkasına yat" (ATP 3-21.8 s.3-27).
2. ~~Duman: rüzgâr > 10 knot'ta atma~~ YAPILDI (v8.879, CBA `sisRuzgarMaxKnot` 10). Kalan: ilk bombayı rüzgâr probu say (ATP 3-11.50 3-13).
3. Çekilme sırası pusu → destek → güvenlik (DÜZENSİZ).
4. Temas kesmede yalnız güvenlik elemanı temasta kalır (TC s.5-5).
5. ~~Yakın (≤ 50 m) pusuya tepki~~ KISMEN YAPILDI (v8.879, `siperYakinM` 25 → 50: ≤ 50 m'de görünür düşmana uzak siper için koşmaz, dövüşür; > 50 m ayrımı mevcut mantıkla).
6. TC 7-100.3 ve ATP 3-21.8'in şekil sayfaları (3-28 … 3-35; metinde yok) görsel kontrol.

## Doktrin preset dosyaları (v8.907; hepsi BUGUN_TAM_DOSYA'nın kopyası, yalnız 3 doktrin satırı farklı, `doktrinIkili = true`)
| Dosya | BLUFOR | OPFOR | INDEPENDENT |
|---|---|---|---|
| `CBA_LAMBS_Danger_DOKTRIN_ABD_v8.907.txt` | ABD | ABD | ABD (eşit) |
| `CBA_LAMBS_Danger_DOKTRIN_DUZENSIZ_v8.907.txt` | DÜZENSİZ | DÜZENSİZ | DÜZENSİZ |
| `CBA_LAMBS_Danger_DOKTRIN_KARMA_BLUFOR_ABD_OPFOR_DUZENSIZ_v8.907.txt` | ABD | DÜZENSİZ | ABD |
