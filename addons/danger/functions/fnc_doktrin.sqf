#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * DOKTRIN CERCEVESI — her ordunun taktik degerleri KENDI profilinde, kod ortak (global temel).
 *
 * FELSEFE (VBS4 / egitim simulasyonu yonu): davranis kodu sabit sayi tasimaz; GRUBUN PROFILINI okur. Yeni ordu = yeni profil (veri),
 * kod degismez. Profiller KALITIM zinciriyle kurulur: GENEL (taban) -> ust profil -> ordu profili; alt profil yalniz FARKLI degerleri yazar.
 *
 * KULLANIM (her yerde):   [_grup, "anahtar", varsayilan] call lambs_danger_fnc_dk      -> tek deger
 *                          [_grup] call lambs_danger_fnc_doktrin                        -> tum profil (HASHMAP, grupta onbellekli)
 *
 * ANAHTARLAR (varsayilan = mevcut davranis):
 *   ad                 profil adi
 *   --- taarruz / hareket ---
 *   assaultM 45        komutan: bu mesafenin altinda duz hucum (ustunken); ustunde ates-manevra (BOUNDING)
 *   bndBitisM 40       bounding bu mesafede hucuma devreder
 *   bantlar            [[mesafe_ustu, atilimMax, kazancMin], ...] buyukten kucuge; bound atilim bantlari
 *   owKurulumS 5       overwatch kurulum tavani (sn)
 *   bndMaxCycle 10     bir bounding'de en fazla cycle
 *   --- geri cekilme / kayip ---
 *   retreatAdim [20,30,50]   sicrama boyu [dusman<100 m, 100-200 m, >200 m]
 *   cekilKayip 0.4     bu kayip orani ustunde WITHDRAW
 *   peelOran 1.6, peelKayip 0.1   guc dezavantaji + kayip -> PEEL
 *   kucukEkip 3        bu sayi ve alti VEYA dusman < yakinM: kosarak kacmak yerine DELAY (siper + sis)
 *   yakinM 60
 *   --- ates / silah ---
 *   uglUzakM 300, uglUzakAralik 6 (v8.675; v8.284: 240 / 12, eskiden 200 / 25), uglRezerv 2 (v8.83: 3 -> 2), uglRezervM 120   40mm kullanim kurallari
 *   --- saha ---
 *   arkaGuvenlik true, arkaGuvenlikMinKisi 6    CQB / kent arka guvenlik askeri
 *   cekilGuvenM 450, cekilEkSicrama 9, cekilMaxS 300, cekilGozlemM 280     retreat: dusman bu mesafeye ulasana kadar (en fazla N ek sicrama) cekilmeye devam
 *   baskiKirmaEsik 0.5, baskiKirmaMaxS 14   retreat: ort. baski bu esikten yuksekse once siper + karsi ates (en fazla N sn), sonra sicrama
 *   pusu true, pusuAtesM 70, pusuMaxS 150, pusuMinKisi 4   pusu: kill-box mesafesi, azami bekleme, en az kisi
 *   DUZENSIZ (Taliban-tipi): vur-kac, erken temas kesme, pusu agirlikli (haritada taliban / lop_am / lop_ists / insurgent ...)
 *   sonDirenis true   <= 3 asker son care: yakin binaya yerlesip kale savunmasi;  konsolidasyonS 90   retreat sonrasi LAMBS grup taktigi kapali toparlanma suresi (sn)
 *   cekilTopluM 350   retreat: dusman bu mesafeden uzaksa kapsama takimi yok, herkes birlikte kosar (yakinda ates-manevra)
 *   yorgunlukEtki 1 (bound uzunlugunu yorgunluga gore kisaltma carpani; 0 = kapali)
 *   teslim true, teslimEsik 0.15   moral endeksi bu esigin altina duserse (+ umutsuz kosullar) teslim; DUZENSIZ: teslim yok
 *   mekInisM 300       (v8.789) mekanize: tasiyici arac (IFV x0.85 / APC x1 / KAMYON x1.3) bu mesafede temas + bilinen dusmanda yolcularini indirir (fnc_mekanizeHareket); ABD / USMC 350, RUS 200, CHN 220, PESHMERGA 250, DUZENSIZ 280
 *   yereAtes 0, yereAtesMermi 30   (v8.789) HOSTILE ACT: taze olu / baygin dusmana yere ates olasiligi (0-1) ve mermi sayisi (fnc_yereAtes); RUS 0.15, PESHMERGA 0.35 / 25, DUZENSIZ 0.7 / 30, digerleri 0
 *   kamuflaj true, kamuflajMin 0.6   kamuflaj bilinci (ufuk / hareket / isik; camouflageCoef alt siniri)
 *
 * YENI ORDU EKLEME (kod degistirmeden, misyon init'te):
 *   lambs_danger_doktrinTanimlari = [["ADIM", "UST_PROFIL", [["assaultM", 55], ["bantlar", [[200,60,12],[100,40,10],[0,30,8]]]]]];
 *   lambs_danger_doktrinHaritasi  = [["faction_veya_sinif_parcasi", "ADIM"], ...];   // kucuk harf parca, ilk eslesen kazanir
 *
 * !! Asagidaki ordu degerleri BASLANGIC TAHMINLERIDIR (genel bilgi, yaklasik). Gercek nizamnamelerle (FM 3-21.8 / MCWP, Rus ve Cin piyade
 *    nizamnameleri, Peshmerge uygulamalari) dogrulanip duzeltilmelidir. "GENEL" mevcut davranisla AYNIDIR (degisiklik yok).
 *
 * Arguments:
 * 0: Grup <GROUP> (veya birim)
 *
 * Return Value:
 * Profil <HASHMAP>
 *
 * Public: No
*/

params [["_g", grpNull, [grpNull, objNull]]];
if (_g isEqualType objNull) then { _g = group _g; };
if (isNull _g) exitWith { createHashMap };

private _onb = _g getVariable [QGVAR(doktrin), createHashMap];
private _lider = leader _g;
private _fak = if (isNull _lider) then {""} else {toLower (faction _lider)};
// v8.40: CBA ayari (taraf basina profil); "OTO" = fraksiyondan
private _ovr = switch (side _g) do {
    case west: { missionNamespace getVariable ["lambs_danger_doktrinWest", "OTO"] };
    case east: { missionNamespace getVariable ["lambs_danger_doktrinEast", "OTO"] };
    case independent: { missionNamespace getVariable ["lambs_danger_doktrinInd", "OTO"] };
    default { "OTO" };
};
if !(_ovr isEqualType "") then { _ovr = "OTO"; };
private _agirlik = ((missionNamespace getVariable ["lambs_danger_doktrinAgirlik", 1]) max 0.5) min 3;   // v8.873: doktrin agirligi (profilin GENEL taban degerinden sapmasi bu carpanla buyur)
private _imza = _fak + "|" + _ovr + "|" + (str _agirlik);
if ((count _onb) > 0 && {(_onb getOrDefault ["imza", ""]) isEqualTo _imza}) exitWith { _onb };

// --- TABAN (GENEL) ---
private _p = createHashMapFromArray [
    ["ad", "GENEL"],
    ["assaultM", 45], ["bndBitisM", 40], ["bantlar", [[200, 70, 15], [100, 40, 12], [0, 25, 8]]], ["owKurulumS", 5], ["bndMaxCycle", 10],
    ["retreatAdim", [20, 30, 50]], ["cekilKayip", 0.4], ["peelOran", 1.6], ["peelKayip", 0.1], ["kucukEkip", 3], ["yakinM", 60],
    ["uglUzakM", 300], ["uglUzakAralik", 6], ["uglRezerv", 2], ["uglRezervM", 120],
    ["arkaGuvenlik", true], ["arkaGuvenlikMinKisi", 6],
    ["cekilGuvenM", 450], ["cekilEkSicrama", 9], ["cekilMaxS", 300], ["cekilGozlemM", 280], ["baskiKirmaEsik", 0.5], ["baskiKirmaMaxS", 14],
    ["pusu", true], ["pusuAtesM", 70], ["pusuMaxS", 150], ["pusuMinKisi", 4],
    ["kamuflaj", true], ["kamuflajMin", 0.6],
    ["tasimaInisM", 500], ["tasimaOrpEk", true], ["aracDestekKal", false], ["ifvDestek", true], ["kesifCarpan", 1], ["topcuMermiCarpan", 1], ["kesifAtesHizli", false],
    ["yorgunlukEtki", 1], ["teslim", true], ["teslimEsik", 0.15], ["cekilTopluM", 350], ["sonDirenis", true], ["konsolidasyonS", 90], ["toparlan", true],
    ["mekInisM", 300], ["yereAtes", 0], ["yereAtesMermi", 30]
];

private _taban = createHashMapFromArray (_p toArray false);   // v8.873: GENEL taban kopyasi (doktrin agirligi icin)

// --- ORDU TANIMLARI: [ad, ust, [[anahtar, deger], ...]] ---
private _tanim = [
    // USMC: ates takimi liderleri inisiyatif alir (merkezsiz), agresif ates-manevra, uzun bound, ates ustunlugu + sis
    ["USMC", "GENEL", [["assaultM", 40], ["bndBitisM", 35], ["bantlar", [[200, 80, 15], [100, 45, 12], [0, 25, 8]]], ["retreatAdim", [25, 35, 55]], ["cekilKayip", 0.45], ["mekInisM", 350]]],
    // ABD ordusu / NATO tipi: USMC'ye yakin, biraz daha temkinli
    ["ABD", "USMC", [["assaultM", 42], ["bndBitisM", 38], ["bantlar", [[200, 75, 15], [100, 42, 12], [0, 25, 8]]], ["cekilKayip", 0.4]]],
    // Rus (motorlu piyade): merkezi kontrol, kisa ve kati bound, daha uzak hucum baslangici, daha direncli (yuksek cekilme esigi)
    // v8.143 RUS (kaynak: ATP 7-100.1 "Russian Tactics", taburu / tugay duzeyinde; manga / takim sayisi KITAPTA YOK -> asagidaki degerler TASARIM, NATO ile uyumlu):
    //   - tasimaInisM 300 / tasimaOrpEk false: motorlu piyade "marstan taarruz" ile hedefe son ortulu mevziye (dismount line) kadar ARACLA yaklasir (kitapta mesafe sayisi YOK; NATO'da >= 500 m) [kitap satir 5486-5496]
    //   - aracDestekKal: inis sonrasi arac "bronegruppa" gibi yerinde piyadeyi ates destegiyle izler, RP'ye donmez [4863-4868, 5993-6003]
    //   - kesifCarpan 0.6: tempo / hiz vurgusu, kisa durak (sayi yok; "hiz kritik" 5621, 6438)
    //   - topcuMermiCarpan 2: ana yonde ek topcu, ates agirlikli plan (kitap: 2-4 ek topcu taburu 5458-5460; oran tasarim)
    //   - kesifAtesHizli: kesif-ates kompleksi: kesif raporu gelince hedef hemen vurulur (sensor-atici < 4 dk, 5056)
    //   - ast inisiyatifi kitapta VURGULANIR (5554-5557): merkezilestirilmis degil, o yuzden inisiyatif kisilmadi
    ["RUS", "GENEL", [["assaultM", 50], ["bndBitisM", 45], ["bantlar", [[200, 60, 15], [100, 35, 12], [0, 20, 8]]], ["cekilKayip", 0.5], ["retreatAdim", [20, 30, 45]], ["arkaGuvenlik", false],
        ["tasimaInisM", 300], ["tasimaOrpEk", false], ["aracDestekKal", true], ["kesifCarpan", 0.6], ["topcuMermiCarpan", 2], ["kesifAtesHizli", true], ["mekInisM", 200], ["yereAtes", 0.15]]],
    // Cin (PLA): merkezi, siki duzen, uclu hucum hucreleri; kisa kontrollu atilimlar
    ["CHN", "GENEL", [["assaultM", 50], ["bndBitisM", 45], ["bantlar", [[200, 55, 15], [100, 32, 12], [0, 20, 8]]], ["cekilKayip", 0.5], ["retreatAdim", [20, 28, 45]], ["arkaGuvenlik", false], ["mekInisM", 220]]],
    // Peshmerge: hafif / yari duzensiz, mevzi savunmasi + atik yerel hucum; gevsek bound, daha yakindan hucum
    ["PESHMERGA", "GENEL", [["assaultM", 55], ["bndBitisM", 50], ["bantlar", [[200, 60, 12], [100, 40, 10], [0, 30, 8]]], ["retreatAdim", [25, 35, 45]], ["cekilKayip", 0.35], ["uglRezerv", 2], ["mekInisM", 250], ["yereAtes", 0.35], ["yereAtesMermi", 25]]],
    // DUZENSIZ / TALIBAN-tipi isyanci (TAHMIN, kaynak dogrulanmadi): vur-kac, pusu agirlikli, kucuk dagitik takimlar, ates ustunlugu yoksa ERKEN temas keser,
    //   yakin mesafeden hucum, daha iyi gizlenme (camouflageCoef alt siniri 0.55), uzun dagilarak cekilme
    ["DUZENSIZ", "GENEL", [["assaultM", 30], ["bndBitisM", 30], ["bantlar", [[200, 60, 12], [100, 35, 10], [0, 20, 8]]], ["retreatAdim", [25, 40, 60]], ["cekilKayip", 0.30], ["peelOran", 1.3], ["peelKayip", 0.08], ["konsolidasyonS", 40], ["kucukEkip", 2], ["pusu", true], ["pusuAtesM", 55], ["pusuMaxS", 180], ["pusuMinKisi", 3], ["uglRezerv", 2], ["arkaGuvenlik", false], ["kamuflajMin", 0.55], ["teslim", false], ["mekInisM", 280], ["yereAtes", 0.7], ["yereAtesMermi", 30]]],
    // v8.555 IKINCI DUNYA SAVASI PROFILLERI (kullanici: '2. dunya savasina tutarli hale getir'; Spearhead 1944 / IFA3). TAHMIN, kaynak dogrulanmadi (genel tarih bilgisi + tasarim): tufek takimi 'ates ve hareket', MG agirlikli;
    //   modern ASTE / koruyucu dagilma yok (arkaGuvenlik kapali), tufek bombasi (UGL) rezervi yok, daha uzun direnis (cekilKayip 0.5-0.6), kisa atilimlar, yakina daha cok yaklasarak hucum (assaultM 35).
    ["WW2_ABD", "GENEL", [["assaultM", 35], ["bndBitisM", 32], ["bantlar", [[200, 45, 15], [100, 30, 12], [0, 18, 8]]], ["retreatAdim", [20, 28, 40]], ["cekilKayip", 0.5], ["peelOran", 1.8], ["arkaGuvenlik", false], ["uglRezerv", 0], ["kamuflajMin", 0.7]]],
    ["WW2_ALM", "GENEL", [["assaultM", 35], ["bndBitisM", 32], ["bantlar", [[200, 45, 15], [100, 30, 12], [0, 18, 8]]], ["retreatAdim", [20, 28, 40]], ["cekilKayip", 0.55], ["peelOran", 1.9], ["arkaGuvenlik", false], ["uglRezerv", 0], ["kamuflajMin", 0.7]]],
    ["WW2_SSCB", "GENEL", [["assaultM", 40], ["bndBitisM", 35], ["bantlar", [[200, 45, 15], [100, 30, 12], [0, 20, 8]]], ["retreatAdim", [20, 25, 35]], ["cekilKayip", 0.6], ["peelOran", 2.0], ["arkaGuvenlik", false], ["uglRezerv", 0], ["kamuflajMin", 0.7], ["teslim", false]]]
];
// misyon / kullanici tanimlari (ayni ad = ustune yazar)
{ _tanim pushBack _x; } forEach (missionNamespace getVariable ["lambs_danger_doktrinTanimlari", []]);

// --- FRAKSIYON ESLESMESI (editlenebilir) ---
private _harita = missionNamespace getVariable ["lambs_danger_doktrinHaritasi", [
    // v8.869 (kullanici: 'amac olabildiginca doktrinlere yakin olmasi'; RPT ae90ca80: opf_tura_lxws (Tura: thug / hireling / enforcer / deserter / defector = duzensiz milis) ve ef_b_mjtf_des (EF_B_Marine_* = deniz piyadesi) haritada YOKTU -> GENEL; TAM_ESIT presetindeki doktrin 'ABD' zorlamasi ikisini de ABD yapiyordu): Western Sahara fraksiyonlari
    ["opf_tura", "DUZENSIZ"], ["ef_b_mjtf", "USMC"], ["ef_b_marine", "USMC"],
    ["rhs_faction_usmc", "USMC"], ["usmc", "USMC"],
    ["rhs_faction_usarmy", "ABD"], ["blu_f", "ABD"], ["blu_g_f", "ABD"],
    ["rhsusaf_ranger", "ABD"], ["ff_mfas", "DUZENSIZ"],   // v8.845: RPT c30f0e7f fraksiyonlari (fp_rhsusaf_ranger = ABD Ranger, ff_mfas = duzensiz milis); OTO modunda taraf fark etmez
    ["rhs_faction_msv", "RUS"], ["rhs_faction_vdv", "RUS"], ["rhs_faction_rva", "RUS"], ["rhs_faction_tv", "RUS"],
    ["opf_t_f", "CHN"], ["_chn", "CHN"], ["_pla", "CHN"], ["china", "CHN"],
    ["peshmerga", "PESHMERGA"], ["kurd", "PESHMERGA"], ["_pesh", "PESHMERGA"],
    ["taliban", "DUZENSIZ"], ["lop_am", "DUZENSIZ"], ["lop_ists", "DUZENSIZ"], ["_ists", "DUZENSIZ"], ["insurgent", "DUZENSIZ"], ["irregular", "DUZENSIZ"], ["_isis", "DUZENSIZ"], ["opf_g_f", "DUZENSIZ"], ["ind_g_f", "DUZENSIZ"],
    ["gm_gc_pol", "GENEL"], ["gm_ge_pol", "GENEL"], ["gm_fc_gc", "RUS"], ["gm_fc_ge", "ABD"], ["gm_fc_dk", "ABD"], ["gm_fc_pl", "RUS"], ["gm_gc", "RUS"], ["gm_ge", "ABD"], ["gm_dk", "ABD"], ["gm_pl", "RUS"],
    // v8.526 CDLC: S.O.G. Prairie Fire (vn_) + CSLA / US 1985 (Iron Curtain). Eslesme TAHMINDIR (fraksiyon adlari dogrulanmadi); donemin kendisi CBA 'Cag' ayariyla secilir. VC = duzensiz, NVA = RUS profili
    // v8.555 WW2 fraksiyon eslesmesi (TAHMIN; fraksiyon adlari dogrulanmadi): Spearhead 1944 (spe_), IFA3 (lib_)
    ["spe_us", "WW2_ABD"], ["spe_wehr", "WW2_ALM"], ["spe_ger", "WW2_ALM"], ["spe_ss", "WW2_ALM"], ["spe_fall", "WW2_ALM"], ["lib_us", "WW2_ABD"], ["lib_wehr", "WW2_ALM"], ["lib_ss", "WW2_ALM"], ["lib_rkka", "WW2_SSCB"], ["lib_nkvd", "WW2_SSCB"], ["lib_dak", "WW2_ALM"],
    ["o_vc", "DUZENSIZ"], ["b_macv", "ABD"], ["vn_o_men_vc", "DUZENSIZ"], ["vn_o_men_nva", "RUS"], ["vn_b_", "ABD"], ["vn_i_", "ABD"], ["csla", "RUS"], ["us85", "ABD"],
    ["cup_b_us", "ABD"], ["cup_o_ru", "RUS"], ["cup_i_tk_gue", "DUZENSIZ"], ["tk_gue", "DUZENSIZ"], ["cup_o_chdkz", "DUZENSIZ"], ["chdkz", "DUZENSIZ"], ["cup_i_napa", "DUZENSIZ"],
    // v8.344 RHS / CUP UYUMU: ek fraksiyonlar (alt dize eslesmesi, kucuk harf); bilinmeyen fraksiyon GENEL profile duser
    ["rhs_faction_socom", "ABD"], ["cup_b_baf", "ABD"], ["cup_b_gb", "ABD"], ["cup_b_ger", "ABD"], ["cup_b_cz", "ABD"], ["cup_b_cdf", "GENEL"], ["cup_o_sla", "RUS"],
    ["rhs_faction_insurgents", "DUZENSIZ"], ["rhsgref_faction_chdkz", "DUZENSIZ"], ["rhsgref_faction_tla", "DUZENSIZ"], ["cup_i_pmc", "DUZENSIZ"], ["cup_i_tk_gue", "DUZENSIZ"]
]];
private _ad = "GENEL";
{
    if ((_fak find (_x select 0)) >= 0) exitWith { _ad = _x select 1; };
} forEach _harita;
if (_ovr isNotEqualTo "OTO") then { _ad = _ovr; };
// v8.870 (kullanici: 'sadece amerika ve duzensiz doktrini istiyorum, su anlik'): CBA doktrinIkili acikken yalniz iki profil kullanilir: DUZENSIZ ya da ABD (USMC / RUS / CHN / PESHMERGA / WW2 / GENEL / bilinmeyen -> ABD); profil tanimlari silinmez (kapatinca geri gelir)
if ((missionNamespace getVariable ["lambs_danger_doktrinIkili", false]) && {_ad isNotEqualTo "DUZENSIZ"}) then { _ad = "ABD"; };

// --- KALITIM ZINCIRI: ad -> ust -> ... -> GENEL; en uzaktan uygula, en son kendi degerleri ---
private _zincir = [];
private _n = _ad;
private _guv = 0;
while {_n isNotEqualTo "" && {_n isNotEqualTo "GENEL"} && {_guv < 6}} do {
    private _ix = -1;
    { if ((_x select 0) isEqualTo _n) then { _ix = _forEachIndex; }; } forEach _tanim;   // SON tanim kazanir (misyon tanimi yerlesikin ustune yazar)
    if (_ix < 0) exitWith {};
    private _t = _tanim select _ix;
    _zincir pushBack _t;
    _n = _t select 1;
    _guv = _guv + 1;
};
reverse _zincir;
{
    { _p set [_x select 0, _x select 1]; } forEach (_x select 2);
} forEach _zincir;
// v8.873 DOKTRIN AGIRLIGI (kullanici: 'doktrinlerin agirliklarini biraz daha arttir, elemanlar hissetsin'): CBA doktrinAgirlik (0.5-3; 1 = eski). Profil degeri = GENEL taban + (profil - taban) x agirlik: ABD / DUZENSIZ'in GENEL'den farki belirginlesir (ornegin DUZENSIZ assaultM 30 vs 45 -> agirlik 2'de 15; cekilKayip 0.30 vs 0.40 -> 0.20). Sayi sinirlari asagida; mantiksal (true / false) anahtarlar degismez.
if (_agirlik != 1 && {_ad isNotEqualTo "GENEL"}) then {
    private _sinir = createHashMapFromArray [["assaultM", [15, 80]], ["bndBitisM", [15, 80]], ["cekilKayip", [0.1, 0.9]], ["peelOran", [1, 3]], ["peelKayip", [0.02, 0.5]], ["yakinM", [20, 150]], ["pusuAtesM", [30, 150]], ["pusuMaxS", [30, 400]], ["konsolidasyonS", [15, 300]], ["teslimEsik", [0.02, 0.5]], ["kamuflajMin", [0.3, 0.9]]];
    {
        private _k = _x;
        private _b = _taban getOrDefault [_k, nil];
        private _v = _p getOrDefault [_k, nil];
        if (!isNil "_b" && {!isNil "_v"} && {_b isEqualType 0} && {_v isEqualType 0}) then {
            private _lim = _sinir get _k;
            _p set [_k, (((_b + ((_v - _b) * _agirlik)) max (_lim select 0)) min (_lim select 1))];
        };
    } forEach (keys _sinir);
    // sicrama bantlari [[mesafe_ustu, atilimMax, kazancMin], ...] ve cekilme adimlari: atilim / adim uzunlugu agirlikla sapar
    private _bb = _taban getOrDefault ["bantlar", []];
    private _bv = _p getOrDefault ["bantlar", []];
    if ((count _bb) isEqualTo (count _bv) && {_bb isNotEqualTo _bv}) then {
        private _yb = [];
        { private _i = _forEachIndex; private _a = _bb select _i; _yb pushBack [_x select 0, (((_a select 1) + (((_x select 1) - (_a select 1)) * _agirlik)) max 10) min 150, _x select 2]; } forEach _bv;
        _p set ["bantlar", _yb];
    };
    private _rb = _taban getOrDefault ["retreatAdim", []];
    private _rv = _p getOrDefault ["retreatAdim", []];
    if ((count _rb) isEqualTo (count _rv) && {_rb isNotEqualTo _rv}) then {
        private _yr = [];
        { private _i = _forEachIndex; _yr pushBack ((((_rb select _i) + ((_x - (_rb select _i)) * _agirlik)) max 10) min 120); } forEach _rv;
        _p set ["retreatAdim", _yr];
    };
    _p set ["kucukEkip", ((round (((_taban get "kucukEkip") + (((_p get "kucukEkip") - (_taban get "kucukEkip")) * _agirlik)))) max 1) min 6];
};
_p set ["ad", _ad];
_p set ["imza", _imza];

_g setVariable [QGVAR(doktrin), _p];
if ((count _onb) isEqualTo 0 || {(_onb getOrDefault ["ad", ""]) isNotEqualTo _ad}) then {
    diag_log format ["[DOKTRIN-PROFIL] %1 | faction:%2 -> %3 | assaultM:%4 bndBitisM:%5 cekilKayip:%6 | agirlik:%7 bantlar:%8", groupId _g, _imza, _ad, _p get "assaultM", _p get "bndBitisM", _p get "cekilKayip", _agirlik, _p get "bantlar"];
};
_p
