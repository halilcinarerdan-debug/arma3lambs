#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * KUMANDA MODULU: KANAT MANEVRASI (ates ustunlugu + kusatma; iki grup koordinasyonu).
 *
 * Doktrin (ozet duzeyinde genel ilke; orijinal kaynak okunmadi): bir grup dusmani ATESLE SABITLER (support by fire / fix), ikinci unsur KANATTAN manevra edip hucum eder (flank / envelopment);
 * iki kanattan gelinirse cift kusatma. Sabitleyen grup dusmani basindirir, manevra unsuru dusmanin ates hattinin DIKINDEN yaklasir.
 * Takviye modulunden farki: takviye grup ZOR DURUMDAYKEN yardim gonderir; kanat manevrasi grup SABIT temastayken (zayif degil) ikinci grubu dusmanin yanina yollar.
 *
 * ISTEK SAHIBI (sabitleyen): temasta >= hqKanatTemasS (CBA, 20 sn), commanderAssess durumu taze, guc orani <= hqKanatGucOran (1.15), kayip < hqKanatKayipMax (%40), >= hqKanatIstekMin (3) kisi, en yakin dusman 60-450 m,
 *   retreat / kacis / son direnis YOK, son hqKanatAralikS (150) sn'de kanat emri almamis, taraf basina en cok 2 es zamanli manevra.
 * MANEVRA UNSURU: tahta 'musait' grup, >= hqKanatManevraMin (4) kisi, 80 - hqKanatM (900) m. Skor = -mesafe + 10 * kisi.  >= 3 musait ve dusman >= 4 kisi ise IKI grup (karsit kanatlar: cift kusatma).
 * KANAT NOKTASI: dusmandan 140 m, sabitleyen -> dusman ekseninin +-85 derecesi (musait grubun yakin oldugu kanat; su ise +-70); sabitleyenin ates hattina DIK.
 * VARIS: kanat noktasina < 60 m ya da hqKanatZamanS (CBA, 150) sn -> SALDIRI emri (tacticsAssault, hedef: sabitleyenin bildigi dusman noktasi).
 * Log: [HQ-KANAT] EMIR / SALDIRI (ilk 150 satir). Kapatma: lambs_danger_hqKanatV1 = false; doktrin anahtari hqKanat (varsayilan true), hqKanatM (900).
 *
 * Arguments:
 * 0: Taraf <SIDE>
 * 1: Durum tahtasi <ARRAY of HASHMAP>
 *
 * Return Value: Yeni emir verildi mi <BOOL>
 * Public: No
*/

params [["_taraf", sideUnknown, [sideUnknown]], ["_tahta", [], [[]]]];

if (isNil "lambs_danger_hqKanatlar") then { lambs_danger_hqKanatlar = createHashMap; };

// temas suresi izleme
{
    private _g = _x get "g";
    if (_x get "temasta") then {
        if ((_g getVariable ["lambs_danger_hqTemasBas", -1]) < 0) then { _g setVariable ["lambs_danger_hqTemasBas", time]; };
    } else {
        _g setVariable ["lambs_danger_hqTemasBas", -1];
    };
} forEach _tahta;

// 1) calisan manevralar: varis -> SALDIRI
private _kaldir = [];
{
    private _k = _x;
    private _m = _y;
    _m params ["_yG", "_iG", "_hedef", "_enP", "_t0", "_durum"];
    if (isNull _yG || {!alive (leader _yG)}) then { _kaldir pushBack _k; continue };
    if ((side (leader _yG)) isNotEqualTo _taraf) then { continue };   // v8.887: kayit baska tarafin; o taraf kendi cagrisinda isler (RPT 933c3371: log etiketi yanlis tarafi gosteriyordu)
    if (_durum isEqualTo "YOLDA") then {
        // v8.887 (RPT 933c3371: manevra unsuru olarak secilen 4 kisilik grup WITHDRAW kararindaydi, karari hic degismedi): manevra sirasinda grup cekilmeye / temas kesmeye / son direnise gectiyse ya da komutan kayittan sonra WITHDRAW / PEEL verdiyse manevra IPTAL
        private _yKr = _yG getVariable ["lambs_danger_cmdSonKarar", ""];
        if ((_yG getVariable ["lambs_danger_isRetreating", false]) || {_yG getVariable ["lambs_danger_isBreakingContact", false]} || {_yG getVariable ["lambs_danger_isSonDirenis", false]}
            || {(_yKr in ["WITHDRAW", "PEEL"]) && {(_yG getVariable ["lambs_danger_cmdSonKararZaman", -999]) > _t0} && {!((missionNamespace getVariable ["lambs_danger_hqKanatKomutanKilit", false]) && {missionNamespace getVariable ["lambs_danger_olenKadarSavas", false]})}}) then {   // v8.923: komutan kilidi + olen kadar savas = WITHDRAW / PEEL karari kanat emrini iptal ETMEZ (karar uygulanmiyor, olenKadarSavas BOUNDING'e cevirir)
            _kaldir pushBack _k;
            diag_log format ["[HQ-KANAT] %1 | IPTAL %2 (grup cekiliyor: karar %3; kanat noktasina %4 m)", _taraf, groupId _yG, _yKr, round ((leader _yG) distance2D _hedef)];
            continue
        };
        // v8.923 DURMA BEKCISI (CBA hqKanatBekci, varsayilan KAPALI; RPT a942c231 [HQ-KANAT-IZ]: 8 ornegin 5'inde lider duruyor, 2'si noktadan uzaklasiyor): emirden 30 sn sonra net yaklasma < 20 m ise ayni emir BIR KEZ yenilenir; 90 sn'de hala < 20 m ise 270 sn beklenmeden IPTAL (HQ baska grubu secebilir)
        if (missionNamespace getVariable ["lambs_danger_hqKanatBekci", false]) then {
            private _bGec = time - _t0;
            private _bD0 = _yG getVariable ["lambs_danger_hqKanatD0", -1];
            private _bDn = (leader _yG) distance2D _hedef;
            if (_bD0 < 0) then { _yG setVariable ["lambs_danger_hqKanatD0", _bDn]; _bD0 = _bDn; };
            if (_bGec >= 30 && {(_bD0 - _bDn) < 20} && {(_yG getVariable ["lambs_danger_hqKanatYenile", 0]) < 1} && {_bDn > (missionNamespace getVariable ["lambs_danger_hqKanatIptalM", 150])}) then {
                _yG setVariable ["lambs_danger_hqKanatYenile", 1];
                [_yG, "KANAT", [_hedef, groupId _iG]] call FUNC(hqEmir);
                diag_log format ["[HQ-KANAT-BEKCI] %1 | %2 | t+%3 | yaklasma %4 m < 20 | emir YENILENDI | kanat noktasina %5 m | hiz %6 km/sa", _taraf, groupId _yG, round _bGec, round (_bD0 - _bDn), round _bDn, (speed (leader _yG)) toFixed 1];
            };
            if (_bGec >= 90 && {(_bD0 - _bDn) < 20} && {_bDn > (missionNamespace getVariable ["lambs_danger_hqKanatIptalM", 150])}) then {
                _kaldir pushBack _k;
                _yG setVariable ["lambs_danger_hqKanatBekciT", time];   // v8.927: bekci ile iptal edilen grup 180 sn manevra unsuru secilmez (RPT 00a312e7: ayni 12 kisilik temasli grup 3 emirde de durdu)
                diag_log format ["[HQ-KANAT-BEKCI] %1 | %2 | t+%3 | yaklasma %4 m < 20 | IPTAL (durdu; kanat noktasina %5 m)", _taraf, groupId _yG, round _bGec, round (_bD0 - _bDn), round _bDn];
                continue
            };
        };
        if (((leader _yG) distance2D _hedef) < 60 || {(time - _t0) > (((missionNamespace getVariable ["lambs_danger_hqKanatZamanS", 150]) max 60) min 600)}) then {   // v8.901: CBA hqKanatZamanS (150; RPT 537f3c63: 233-390 m kala zaman asimi, 0 SALDIRI)
            // v8.887 (RPT 933c3371: zaman asiminda kanat noktasina 318 m kala SALDIRI emri verildi): zaman asimi + kanat noktasina > 150 m = kanat yurutulemedi -> SALDIRI degil IPTAL
            // v8.924 (RPT a907e339: Alpha 1-1 kanat noktasina 151 m kala 270 sn'de iptal oldu, kural 150 m): esik CBA hqKanatIptalM (150; HARDCORE 200)
            if (((leader _yG) distance2D _hedef) > (missionNamespace getVariable ["lambs_danger_hqKanatIptalM", 150])) then {
                _kaldir pushBack _k;
                diag_log format ["[HQ-KANAT] %1 | IPTAL %2 (zaman asimi: kanat noktasina %3 m, > %4 m; uzaktan saldiri verilmedi)", _taraf, groupId _yG, round ((leader _yG) distance2D _hedef), missionNamespace getVariable ["lambs_danger_hqKanatIptalM", 150]];
                continue
            };
            // sabitleyenin guncel dusman noktasi
            private _sit = _iG getVariable ["lambs_danger_cmdSit", []];
            private _hp = if (_sit isEqualType [] && {(count _sit) >= 8} && {(_sit select 7) isEqualType []} && {(_sit select 7) isNotEqualTo [0, 0, 0]}) then {_sit select 7} else {_enP};
            [_yG, "SALDIRI", [_hp]] call FUNC(hqEmir);
            // DOKTRIN (TC 3-21.76 / MCWP 3-11.2): hucum baslarken destek ates unsuru atesi dusmanin OBUR kanadina KAYDIRIR (dost atesi onlemi, "handover of responsibility for direct fires").
            //   Arma karsiligi: sabitleyen grup, kanattan gelenin ters yonunde dusmanin 35 m ilerisine bastirma atesi (TASARIM mesafe). Hucum eden dusmana yaklasinca AI kendi hedeflemesiyle yine ates edebilir (kisitli kontrol).
            private _kayPos = _hp getPos [35, _hedef getDir _hp];
            [_iG, "ATES_KAYDIR", [_kayPos]] call FUNC(hqEmir);
            _m set [5, "SALDIRI"];
            _m set [4, time];
            diag_log format ["[HQ-KANAT] %1 | SALDIRI %2 (kanat noktasi %3 m'de) -> hedef %4", _taraf, groupId _yG, round ((leader _yG) distance2D _hedef), mapGridPosition _hp];
        };
    } else {
        if ((time - _t0) > 120) then { _kaldir pushBack _k; };
    };
} forEach lambs_danger_hqKanatlar;
{
    // v8.896: grup ici kanat timi (alt tim) ebeveyne geri katilir
    private _kyG = (lambs_danger_hqKanatlar getOrDefault [_x, []]) param [0, grpNull];
    if (!isNull _kyG && {_kyG getVariable ["lambs_danger_hqKanatET", false]}) then { _kyG setVariable ["lambs_danger_isExecutingTactic", nil]; _kyG setVariable ["lambs_danger_hqKanatET", nil]; };   // v8.902: kanat kaydi silindi (iptal / bitti) -> komutan kilidi birakilir
    if (!isNull _kyG && {!isNull (_kyG getVariable ["lambs_danger_altTimEbeveyn", grpNull])}) then { [_kyG] call FUNC(grupIciKanatBirles); };
    lambs_danger_hqKanatlar deleteAt _x;
} forEach _kaldir;

// 2) yeni manevra
private _calisan = {!isNull (_x select 0) && {(side (leader (_x select 0))) isEqualTo _taraf}} count (values lambs_danger_hqKanatlar);   // v8.887: taraf basina en cok 2 (eskiden iki taraf toplami)
if (_calisan >= 2) exitWith {false};

// v8.895 (kullanici: 'manevra grubu 4 kisi, guc orani / kayip, temas suresi, emir bekleme cok tutucu; 1 3 ve 4 yapalim, CBA'ya bagla'): esikler CBA (varsayilanlar eski sabitlerle ayni)
private _manevraMin = ((missionNamespace getVariable ["lambs_danger_hqKanatManevraMin", 4]) max 2) min 8;
private _istekMin = ((missionNamespace getVariable ["lambs_danger_hqKanatIstekMin", 3]) max 2) min 8;
private _gucOran = ((missionNamespace getVariable ["lambs_danger_hqKanatGucOran", 1.15]) max 0.8) min 3;
private _kayipMax = ((missionNamespace getVariable ["lambs_danger_hqKanatKayipMax", 0.4]) max 0.2) min 0.9;
private _temasS = ((missionNamespace getVariable ["lambs_danger_hqKanatTemasS", 20]) max 0) min 60;
private _aralikS = ((missionNamespace getVariable ["lambs_danger_hqKanatAralikS", 150]) max 30) min 300;

// v8.900 GEVSEK MANEVRA ADAYI (kullanici: 'baya gevset'; RPT 31b59160: 3 grup de temasta + mesgul, musait 0 -> kanat hic cikmadi): CBA hqKanatGevsek acikken 'musait' olmayan ama geri cekilme / kacis / son direnis / pusu / kesif / plan DISINDA,
//   kayip < hqKanatGevsekKayip, en yakin dusman >= hqKanatGevsekDusmanM ve agir baskida (seviye >= 3) <= 1 askeri olan TEMASTAKI / bounding'deki grup da manevra unsuru olabilir (doktrin: bir manga sabitlerken digeri catismadayken de manevra eder).
private _gevsek = missionNamespace getVariable ["lambs_danger_hqKanatGevsek", false];
private _gevsekKayip = ((missionNamespace getVariable ["lambs_danger_hqKanatGevsekKayip", 0.45]) max 0.2) min 0.8;
private _gevsekDusman = ((missionNamespace getVariable ["lambs_danger_hqKanatGevsekDusmanM", 60]) max 20) min 300;
private _gevsekFn = {
    params ["_e", "_kayipMax", "_dusmanM"];
    private _g = _e get "g";
    private _l = leader _g;
    private _sit = _e get "sit";
    private _enY = if (_sit isEqualType [] && {(count _sit) > 1} && {(_sit select 1) isEqualType 0}) then {_sit select 1} else {-1};
    (["lambs_danger_isRetreating", "lambs_danger_isEvading", "lambs_danger_isBreakingContact", "lambs_danger_isSonDirenis", "lambs_danger_isAmbushing", "lambs_danger_sniperTeam", "lambs_danger_disableGroupAI", "lambs_danger_planAktif"] findIf {_g getVariable [_x, false]}) < 0
    && {!isNull _l} && {isNull objectParent _l} && {(_e get "kayip") < _kayipMax} && {_enY < 0 || {_enY >= _dusmanM}}
    && {(({([_x] call FUNC(baskiSeviye)) >= 3} count (units _g)) < 2)}
    && {_g getVariable ["lambs_danger_hqTakviyeKatilim", true]}
    && {!(([_g] call FUNC(wpSahip)) in ["LAMBS", "TUTAN"])}
};

// v8.887 (RPT 933c3371): 'musait' taktik bayragi yoksa true; komutan karari WITHDRAW / PEEL / DELAY olan (son 150 sn) ya da kacis kilidindeki grup manevra unsuru OLAMAZ (hucum ailesi yasak, emir bosa gidiyordu)
private _musaitlar = _tahta select {
    private _mg = _x get "g";
    private _mKr = _mg getVariable ["lambs_danger_cmdSonKarar", ""];
    ((_x get "musait") || {_gevsek && {[_x, _gevsekKayip, _gevsekDusman] call _gevsekFn}}) && {(_x get "n") >= _manevraMin}
    && {!((_mKr in ["WITHDRAW", "PEEL", "DELAY"]) && {(time - (_mg getVariable ["lambs_danger_cmdSonKararZaman", -999])) < 150})}
    && {(_mg getVariable ["lambs_danger_kacisKilitBit", 0]) < time}
    && {(time - (_mg getVariable ["lambs_danger_hqKanatBekciT", -999])) > 180}   // v8.927: durma bekcisinin iptal ettigi grup 180 sn tekrar secilmez
    && {!(_mg getVariable ["lambs_danger_kanatBndAktif", false])}   // v8.921 (RPT 890cf6d3): kendi kanat bounding'ini suren grup HQ kanat manevra unsuru olamaz (HQ emri kanadi kesti)
    && {(time - (_mg getVariable ["lambs_danger_hqGorevT", -999])) > 5}   // v8.887: ayni HQ turunda baska emir (destek / takviye) almis grup (tahta bayat) alinmaz
};
if (_musaitlar isEqualTo [] && {!(missionNamespace getVariable ["lambs_danger_grupIciKanat", false])}) exitWith {false};   // v8.896: grup ici kanat aciksa musait grup olmasa da istek sahibine bakilir

private _istekler = _tahta select {
    private _g = _x get "g";
    private _sit = _x get "sit";
    (_x get "temasta")
    && {(time - (_g getVariable ["lambs_danger_hqTemasBas", time])) >= _temasS}
    && {(_x get "n") >= _istekMin}
    && {(_x get "kayip") < _kayipMax}
    && {(time - (_g getVariable ["lambs_danger_hqKanatT", -999])) > _aralikS}
    && {[_g, "hqKanat", true] call FUNC(dk)}
    && {!(_g getVariable ["lambs_danger_isRetreating", false])} && {!(_g getVariable ["lambs_danger_isBreakingContact", false])} && {!(_g getVariable ["lambs_danger_isSonDirenis", false])}
    && {
        (_sit isEqualType []) && {(count _sit) >= 8} && {(time - (_sit select 0)) < 30}
        && {(_sit select 5) <= _gucOran} && {(_sit select 1) >= 60} && {(_sit select 1) <= 450} && {(_sit select 2) >= 1}
        && {(_sit select 7) isEqualType []} && {(_sit select 7) isNotEqualTo [0, 0, 0]}
    }
};
if (_istekler isEqualTo []) exitWith {false};

// en uzun suredir sabit temasta olan once
private _siraliIstek = [_istekler, [], { time - ((_x get "g") getVariable ["lambs_danger_hqTemasBas", time]) }, "DESCEND"] call BIS_fnc_sortBy;
private _istek = _siraliIstek select 0;
private _iG = _istek get "g";
private _iPoz = _istek get "poz";
private _sit = _istek get "sit";
private _enP = +(_sit select 7);
private _enN = _sit select 2;
private _menzil = ([_iG, "hqKanatM", 900] call FUNC(dk)) min (((missionNamespace getVariable ["lambs_danger_hqKanatManevraMaksM", 900]) max 150) min 900);   // v8.901: CBA hqKanatManevraMaksM (900; RPT 537f3c63: 208-425 m uzak manevra gruplari kanat noktasina 150 sn'de varamadi)

private _adaylar = _musaitlar select {
    private _d = (_x get "poz") distance2D _iPoz;
    (_x get "g") isNotEqualTo _iG && {_d >= 80} && {_d <= _menzil}
};
// v8.896 GRUP ICI KANAT (kullanici: 'alt gruba bol, yap'): baska musait manevra grubu yoksa sabitleyen grup kendi icinden bir tim ayirir (fnc_grupIciKanat), kayit silinince geri katilir
if (_adaylar isEqualTo [] && {missionNamespace getVariable ["lambs_danger_grupIciKanat", false]}) then {
    private _ng = [_iG] call FUNC(grupIciKanat);
    if (!isNull _ng && {!isNull (leader _ng)}) then {
        _adaylar = [createHashMapFromArray [["g", _ng], ["poz", getPosATL (leader _ng)], ["n", count ((units _ng) select {alive _x})]]];
    };
};
if (_adaylar isEqualTo []) exitWith {false};
private _sirali = [_adaylar, [], { -((_x get "poz") distance2D _iPoz) + (10 * (_x get "n")) }, "DESCEND"] call BIS_fnc_sortBy;

private _kac = [1, 2] select ((count _adaylar) >= 2 && {_enN >= 4} && {(count _tahta) >= 3});
private _B = _enP getDir _iPoz;
private _kullanilanYan = [];   // 1 = +85, -1 = -85
private _verilen = 0;

{
    private _y = _x;
    private _yG = _y get "g";
    private _yPoz = _y get "poz";
    private _cP = _enP getPos [140, _B + 85];
    private _cN = _enP getPos [140, _B - 85];
    // yakin kanat; 2. grup icin karsit kanat
    private _yan = [-1, 1] select ((_yPoz distance2D _cP) < (_yPoz distance2D _cN));
    if (_yan in _kullanilanYan) then { _yan = -_yan; };
    private _hedef = [_cN, _cP] select (_yan > 0);
    if (surfaceIsWater _hedef) then {
        _hedef = _enP getPos [140, _B + (70 * _yan)];
    };
    if (surfaceIsWater _hedef) then { continue };
    _kullanilanYan pushBack _yan;

    if ([_yG, "KANAT", [_hedef, groupId _iG]] call FUNC(hqEmir)) then {
        _yG setVariable ["lambs_danger_hqKanatD0", (leader _yG) distance2D _hedef];   // v8.923 bekci: baslangic mesafesi
        _yG setVariable ["lambs_danger_hqKanatYenile", 0];
        lambs_danger_hqKanatlar set [str _yG, [_yG, _iG, _hedef, _enP, time, "YOLDA"]];   // v8.887: anahtar str grup (groupId 'Alpha 1-1' iki tarafta ayni; kayit ezilebiliyordu)
        _verilen = _verilen + 1;
        // v8.921 TIKANIKLIK IZI (RPT 890cf6d3: 7 emir 0 saldiri, grup 270 sn sonra kanat noktasina daha uzakti): emirden 30 ve 90 sn sonra grubun durumunu yaz
        {
            [{
                params ["_izG", "_izHedef", "_izTaraf", "_izSn", "_izM0"];
                if (isNull _izG || {!alive (leader _izG)}) exitWith {};
                if (isNil "lambs_danger_hqKanatIzN") then { lambs_danger_hqKanatIzN = 0; };
                if (lambs_danger_hqKanatIzN >= 80) exitWith {};
                lambs_danger_hqKanatIzN = lambs_danger_hqKanatIzN + 1;
                private _izL = leader _izG;
                diag_log format ["[HQ-KANAT-IZ] %1 | %2 | t+%3 | lider hiz %4 km/sa | kanat noktasina %5 m (emirde %6) | karar %7 | ET %8 | hqET %9 | taktikKilit %10 | bounding %11 | canli %12", _izTaraf, groupId _izG, _izSn, (speed _izL) toFixed 1, round (_izL distance2D _izHedef), _izM0, _izG getVariable ["lambs_danger_cmdSonKarar", ""], _izG getVariable ["lambs_danger_isExecutingTactic", false], _izG getVariable ["lambs_danger_hqKanatET", false], time < (_izL getVariable ["lambs_danger_taktikKilit", 0]), _izG getVariable ["lambs_danger_isBounding", false], {alive _x} count (units _izG)];
            }, [_yG, _hedef, _taraf, _x, round ((leader _yG) distance2D _hedef)], _x] call CBA_fnc_waitAndExecute;
        } forEach [30, 90];
        if (isNil "lambs_danger_hqKanatN") then { lambs_danger_hqKanatN = 0; };
        if (lambs_danger_hqKanatN < 150) then {
            lambs_danger_hqKanatN = lambs_danger_hqKanatN + 1;
            diag_log format [
                "[HQ-KANAT] %1 | EMIR: sabitleyen %2 (%3 kisi, oran %4, dusman %5 kisi / %6 m) | manevra %7 (%8 kisi, %9 m) -> kanat %10 (eksene %11 derece) | %12 | aday %13",
                _taraf, groupId _iG, _istek get "n", (_sit select 5) toFixed 2, _enN, round (_sit select 1),
                groupId _yG, _y get "n", round (_yPoz distance2D _iPoz), mapGridPosition _hedef, ["+85", "-85"] select (_yan < 0), ["tek kanat", "cift kusatma"] select (_kac > 1), ["gevsek (temasli)", "musait"] select (_y get "musait")
            ];
        };
    };
} forEach (_sirali select [0, _kac]);

if (_verilen > 0) then {
    _iG setVariable ["lambs_danger_hqKanatT", time];
    [_iG, "KANAT_EMRI", _verilen] call FUNC(olayGonder);
};
_verilen > 0
