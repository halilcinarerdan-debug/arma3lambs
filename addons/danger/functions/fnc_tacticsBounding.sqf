#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * Grup, USMC doktrinine uygun "Bounding Overwatch" manevrasi yapar.
 * 2026-10-01 v3 — OLUMCUL + GOZLE GORULUR
 *   - Her cycle 3 faz: ATES (1.5 sn) -> HAREKET (varisa kadar) -> ORTAK ATES
 *   - Hareket sprint (UP) ile; siper stance'i VARISTA (eskiden yatarak yola cikiyordu)
 *   - ODAK ATES: tum kapsama ekibi ayni dusmana (doTarget/doFire) + alana baski
 *   - Her 3. cycle FSE ileri sicrar, maneuver ortu verir (gercek leapfrog)
 *   - Buddy ciftleri: 2'li (en guclu + en zayif), MG kosmaz, tek kalan ilerler
 *   - combatMode RED (bitince geri yuklenir), lider jest + callout
 *   - Siper yok / ileri degilse yanal acili 25m atilim (capraz ates)
 * 2026-10-01 v3.1 — SIPERDEN SIPERE
 *   - Siper secimi MESAFE + YOL ACIKLIGI hesabi (6 aday; dusmanin gordugu yol ornekleri cezali)
 *   - Cift ayni / cok yakin siperde: kosucu varinca esi 2-8 m yanina gelir (BND-YAKIN)
 *   - Siper omru: en az ~4-5 sn kal, baski varsa uzar, sonunda PEEK (kalk-nisan-ol)
 *   - Guncel dusman yonu: cycle basinda ve yolda odak kayarsa hedef / siper yenilenir (BND-YON)
*/

params ["_group", "_target", ["_units", []], ["_delay", 180]];

// ---------------------------------------------------------------------------
// Lokal bounding sabitleri (USMC doktrini)
// ---------------------------------------------------------------------------
private _BND_ASSAULT_RANGE   = 40;   // bounding hucuma bu mesafede devreder (eskiden 55: 93 m'de sadece 2 cycle kaliyordu)
private _BND_CYCLE_BASE      = 6;   // ortak ates bekleme (sn)
private _BND_CYCLE_RAND      = 3;
private _BND_SUPPRESSION_MUL = 3;
private _BND_MAX_CYCLES      = 10;
private _BND_COVER_RANGE     = 50;    // ileri siper arama menzili (m)
// v8.507 BOUNDING AGRESIFLIGI (kullanici: 'botlar cover almaya oncelik versin, hep ates ustunlugu kurmaya calisiyorlar, daha agresif cover alsinlar, daha yakinlassinlar, ates altinda cok hantallar'):
//   [temkinli (eski), dengeli, agresif] -> kapi min / max (sn), siperde bekleme taban / rastgele / baski carpani / ek (sn), varis bekleme taban / baski carpani, ezilmis kosucu esigi, yatirma esigi, siper arama menzili
private _agr = ["agr"] call FUNC(cag);   // v8.526: CBA donemi (Soguk Savas = en cok Dengeli, WWII = Temkinli) ile sinirli
private _kapiMin   = [3, 2, 1.2] select _agr;
private _kapiMax   = [5, 3.5, 2.2] select _agr;
private _varisTab  = [9, 7.5, 6] select _agr;
private _varisBas  = [4, 3, 2] select _agr;
private _ekBekle   = [1.5, 1, 0.5] select _agr;
private _kosuEsik  = [0.6, 0.7, 0.8] select _agr;    // kosucu bu baskida 'ezilmis' sayilir, yardim / yakinlasma atlanir
private _yatEsik   = [0.85, 0.9, 0.95] select _agr;  // bu baskida asker siperde YATAR (altinda cokmeden durur)
_BND_CYCLE_BASE      = [6, 4.5, 3] select _agr;
_BND_CYCLE_RAND      = [3, 2, 1.5] select _agr;
_BND_SUPPRESSION_MUL = [3, 2.2, 1.5] select _agr;
_BND_COVER_RANGE     = [50, 55, 60] select _agr;   // v8.513: agresif 70 -> 60 (cok uzak siper)

// ---------------------------------------------------------------------------
// Grup / lider dogrulama
// ---------------------------------------------------------------------------
if (isNull _group) exitWith {false};
if (_group isEqualType objNull) then {_group = group _group;};
// v8.257: hendekte / mevzideki grup bu taktigi uygulamaz (fnc_mevziTutMu)
if ([_group] call FUNC(mevziTutMu)) exitWith {false};
if ((units _group) isEqualTo []) exitWith {false};
private _unit = leader _group;
// DOKTRIN PROFILI: bounding bitis mesafesi / cycle siniri / overwatch kurulum suresi fraksiyona gore
_BND_ASSAULT_RANGE = [_group, "bndBitisM", _BND_ASSAULT_RANGE] call FUNC(dk);
_BND_MAX_CYCLES = [_group, "bndMaxCycle", _BND_MAX_CYCLES] call FUNC(dk);

// ---------------------------------------------------------------------------
// Hedefi normalize et
// ---------------------------------------------------------------------------
_target = +(_target call CBA_fnc_getPos);
if ((count _target) < 3) then { _target pushBack 0; };
if ((_target select 2) > 6) then {
    _target set [2, 0.5];
};

private _targetASL = AGLToASL _target;

// v8.539 YAKIN ARAZI MODU (kullanici: 'catismalar 100 m icinde, vietnam dogasi, gercekci sureler'): kapali arazide (30 m'de >= 8 agac / cali / kaya / duvar) dusman <= 130 m ise
//   sicrama CBA yakinBndAtilim ile (varsayilan 22 m) sinirli, ates ustunlugu kapisi en az 2-3.5 sn, ortak ates bekleme en az 4.5 sn, ileri siper arama 35 m. Ormanda 15-25 m'lik kisa kosular + siperde durup gozleme / ates.
private _kapaliArazi = (count (nearestTerrainObjects [getPosATL (leader _group), ["TREE", "BUSH", "SMALL TREE", "ROCK", "WALL", "HIDE"], 30, false, true])) >= 8;
private _yakinBnd = (missionNamespace getVariable ["lambs_danger_yakinBounding", true])
    && {((leader _group) distance2D _target) <= 130}
    && _kapaliArazi;
private _yakinAt = (missionNamespace getVariable ["lambs_danger_yakinBndAtilim", 22]) max 10 min 40;
if (_yakinBnd) then {
    _kapiMin = _kapiMin max 2;
    _kapiMax = _kapiMax max 3.5;
    _BND_CYCLE_BASE = _BND_CYCLE_BASE max 4.5;
    _BND_COVER_RANGE = _BND_COVER_RANGE min 35;
};

// ---------------------------------------------------------------------------
// CQB ise assault'a devret
// ---------------------------------------------------------------------------
private _boundingCQB = (GVAR(cqbRange) min 20);
if (_unit distance2D _target < _boundingCQB) exitWith {
    if !([_group, "bndAssault"] call FUNC(senaryoKapi)) then { [_group, _target] call FUNC(tacticsAssault); };   // v8.502 senaryo modu: hucum devri yok
    false
};

// ---------------------------------------------------------------------------
// Minimum 4 kisi
// ---------------------------------------------------------------------------
if (count (units _group) < 4) exitWith {
    [_group, _target] call FUNC(tacticsFlank);
    false
};

// ---------------------------------------------------------------------------
// Taktik kilidi + bounding bayragi
// ---------------------------------------------------------------------------
// v8.43: YENIDEN BASLATMA DEBOUNCE — RPT 5ef891c1: ayni grupta ayni saniyede 2 BND-BASLA, onceki dongu 'cycle:1 bizim:false' ile 3 sn'de biter
//   (token ezilir), roller / hareket emirleri surekli yeniden dagitilir -> asker bound'u tamamlayamaz ('formasyon loopu / etkisiz').
//   Son bounding baslangicindan < 8 sn ise yeni baslatma yok (calisan dongu surer).
if ((time - (_group getVariable [QGVAR(bndSonBasla), -999])) < 8) exitWith { false };
_group setVariable [QGVAR(bndSonBasla), time];
_group setVariable [QGVAR(isExecutingTactic), true];
_group setVariable [QGVAR(isBounding), true];
_group setVariable [QGVAR(boundingStartTime), time];
private _bndToken = format ["%1-%2", time, random 1000000];
_group setVariable [QGVAR(bndToken), _bndToken];

// ---------------------------------------------------------------------------
// Cleanup timer
// ---------------------------------------------------------------------------
[
    {
        params [["_group", grpNull], ["_delay", 0], "", "", ["_token", ""]];
        time > _delay
        || {isNull _group}
        || { !(_group getVariable [QGVAR(isExecutingTactic), false]) }
        || { (_group getVariable [QGVAR(bndToken), ""]) isNotEqualTo _token }
    },
    {
        params [["_group", grpNull], "", ["_speedMode", "NORMAL"], ["_formation", "WEDGE"], ["_token", ""]];
        // Token eslesmiyorsa baska bir taktik (Retreat / yeni Bounding) devraldi -> dokunma
        if (!isNull _group && {(_group getVariable [QGVAR(bndToken), ""]) isEqualTo _token}) then {
            _group setVariable [QGVAR(bndToken), nil];
            _group enableAttack true;
            [_group, _group getVariable [QGVAR(bndOrigCombat), "YELLOW"], "bounding-token-son"] call FUNC(cmSet);
            (units _group) allowGetIn true;
            _group setVariable [QGVAR(isExecutingTactic), nil];
            _group setVariable [QGVAR(isBounding), nil];
            _group setVariable [QEGVAR(main,currentTactic), nil];
            _group setSpeedMode _speedMode;

            private _u2 = leader _group;
            private _t2 = _u2 getVariable [QEGVAR(main,currentTarget), [0,0,0]];
            _t2 = _t2 call CBA_fnc_getPos;
            if (_t2 isEqualTo [0,0,0]) then { _t2 = getPosATL _u2 vectorAdd [50, 0, 0]; };
            private _yeniForm = [_u2, _t2, "BOUNDING"] call FUNC(selectFormation);
            [_group, _yeniForm, "bounding-baslat", 0] call FUNC(formSet);

            {
                _x setVariable [QEGVAR(main,currentTask), nil, EGVAR(main,debug_functions)];
                _x setVariable [QGVAR(forceMove), nil];
                _x setUnitPos "AUTO";
                _x doWatch objNull;
                _x doFollow (leader _x);
            } forEach (units _group);
        };
    },
    [_group, time + _delay, speedMode _unit, formation _unit, _bndToken]
] call CBA_fnc_waitUntilAndExecute;

// ---------------------------------------------------------------------------
// Hazir birlikleri bul
// ---------------------------------------------------------------------------
if (_units isEqualTo []) then {
    _units = _unit call lambs_main_fnc_findReadyUnits;
};
if (count _units < 4) then {
    _units = (units _group) select {alive _x && {isNull objectParent _x} && {(_x getVariable [QGVAR(yemBirim), false]) isNotEqualTo true} && {(_x getVariable [QGVAR(sahteGozcu), false]) isNotEqualTo true}};   // v8.694: yem birimi / sahte cekilme gozetleyicisi (ayrilmis eleman) bounding kadrosuna alinmaz (RPT f9c7a1b9: komutan temasta 2 sn icinde BOUNDING baslatip yemin emrini eziyordu)
};
// v8.85: TCCC gorevindeki hekim (tcccBusy) bounding emirlerinden MUAF — RPT 820408cd: hekimin gorevi 'Bound/Cover(Maneuver)' ile eziliyor, yaraliya 25 sn'de varamiyor (IPTAL: sure doldu)
_units = _units select {time > (_x getVariable [QGVAR(tcccBusy), 0])};
_units = _units select {(_x getVariable [QGVAR(yemBirim), false]) isNotEqualTo true && {(_x getVariable [QGVAR(sahteGozcu), false]) isNotEqualTo true}};   // v8.694: ayrilmis eleman (yem birimi / sahte cekilme gozetleyicisi) hazir birlik listesinden de cikarilir (findReadyUnits yolu)
if (count _units < 4) exitWith {
    _group setVariable [QGVAR(bndToken), nil];   // 79. satirdaki temizlik zamanlayicisi bu calismaya dokunmasin
    _group setVariable ["lambs_danger_isBounding", nil];
    _group setVariable ["lambs_danger_isExecutingTactic", nil];
    false
};

// ---------------------------------------------------------------------------
// Araclar
// ---------------------------------------------------------------------------
private _vehicles = [_unit] call EFUNC(main,findReadyVehicles);

// ---------------------------------------------------------------------------
// Hedef cevresindeki potansiyel hedefler
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Gorev degiskenleri
// ---------------------------------------------------------------------------
_unit setVariable [QEGVAR(main,currentTarget), _target, EGVAR(main,debug_functions)];
_unit setVariable [QEGVAR(main,currentTask), "Tactics Bounding", EGVAR(main,debug_functions)];
_group setVariable [QEGVAR(main,currentTactic), "Bounding Overwatch", EGVAR(main,debug_functions)];

// ---------------------------------------------------------------------------
// Jest + callout
// ---------------------------------------------------------------------------
// (v8.31: her cycle'da jest = komutan "sayiklama" spami; 35 sn'de bir)
if ((time - (_group getVariable [QGVAR(bndSonJest), 0])) > 35) then {
    _group setVariable [QGVAR(bndSonJest), time];
    [_unit, ["gestureGo"]] call EFUNC(main,doGesture);
    [_units select -1, "gestureGoB"] call EFUNC(main,doGesture);
};

private _sonCallout = _group getVariable [QGVAR(bndSonCallout), 0];
if (time - _sonCallout > 60) then {
    [_unit, "combat", "Advance", 125] call EFUNC(main,doCallout);
    _group setVariable [QGVAR(bndSonCallout), time];
};

// ---------------------------------------------------------------------------
// Grubu hazirla
// ---------------------------------------------------------------------------
// v8.38: yon histerezisi (selectFormation ile ortak): sapma > 35 derece ve >= 40 sn, yoksa slotlara yeniden kosma (ates kesilir)
private _bndYon = _unit getDir _target;
private _bndEski = _group getVariable [QGVAR(selFdirV), -1];
private _bndSapma = if (_bndEski < 0) then {360} else {abs (((_bndYon - _bndEski + 540) mod 360) - 180)};
if (_bndSapma > 35 && {(time - (_group getVariable [QGVAR(selFdirT), -999])) >= 40}) then {
    _group setFormDir _bndYon;
    _group setVariable [QGVAR(selFdirV), _bndYon];
    _group setVariable [QGVAR(selFdirT), time];
};

// Bitiste geri verilecek orijinal degerler
_group setVariable [QGVAR(bndOrigForm), formation _group];
_group setVariable [QGVAR(bndOrigAtk), attackEnabled _group];
_group setVariable [QGVAR(bndOrigSpeed), speedMode _group];

private _formation = [_unit, _target, "BOUNDING"] call FUNC(selectFormation);
[_group, _formation, "bounding-ilk", 0] call FUNC(formSet);
_group setVariable [QGVAR(dangerFormation), _formation];

_group enableAttack false;
// Olumculuk: serbest ates (combatMode RED); bitince orijinal geri yuklenir
_group setVariable [QGVAR(bndOrigCombat), combatMode _group];
[_group, "RED", "bounding-basla"] call FUNC(cmSet);
(_units select {isNull objectParent _x}) allowGetIn false;   // aractakiler (surucu / nisanci) araci terk etmesin
_units doWatch _target;

// forceMove burada TUM askerlere konmaz: LAMBS reaksiyonlarini (cover/dodge) tamamen susturuyor ve
// ates altinda askerler siper alamiyordu. Sadece HAREKET EDEN askerde (kosan) gecici olarak konur.
{
    _x forceSpeed -1;
} forEach (_units select {isNull objectParent _x});

// ---------------------------------------------------------------------------
// FAZ 2: FIRE TEAM SUBDIVISION
// ---------------------------------------------------------------------------
private _teams = [_group] call FUNC(splitFireTeams);
_teams params ["_fse", "_maneuver", "_reserve"];

if (_fse isEqualTo [] || _maneuver isEqualTo []) then {
    _fse = [];
    _maneuver = [];
    {
        if ((_forEachIndex % 2) isEqualTo 0) then {
            _fse pushBack _x;
        } else {
            _maneuver pushBack _x;
        };
    } forEach _units;
    _reserve = [];
};

if (_fse isEqualTo [] || _maneuver isEqualTo []) exitWith {
    _group setVariable [QGVAR(bndToken), nil];
    _group setVariable ["lambs_danger_isBounding", nil];
    _group setVariable ["lambs_danger_isExecutingTactic", nil];
    // combatMode / enableAttack / allowGetIn burada zaten degistirilmisti -> geri ver
    [_group, _group getVariable [QGVAR(bndOrigCombat), "YELLOW"], "bounding-iptal"] call FUNC(cmSet);
    _group enableAttack (_group getVariable [QGVAR(bndOrigAtk), true]);
    (units _group) allowGetIn true;
    false
};

// ---------------------------------------------------------------------------
// Debug
// ---------------------------------------------------------------------------
if (EGVAR(main,debug_functions)) then {
    ["%1 TACTICS BOUNDING (%2 with %3 units [FSE:%4 MVR:%5 RES:%6] @ %7m)", side _unit, name _unit, count _units, count _fse, count _maneuver, count _reserve, round (_unit distance2D _target)] call EFUNC(main,debugLog);

    private _m  = [_unit,   "tactics bounding", _unit call EFUNC(main,debugMarkerColor), "hd_arrow"]    call EFUNC(main,dotMarker);
    private _mt = [_target, "",                 _unit call EFUNC(main,debugMarkerColor), "hd_objective"] call EFUNC(main,dotMarker);
    {_x setMarkerSizeLocal [0.6, 0.6];} forEach [_m, _mt];
    _m setMarkerDirLocal (_unit getDir _target);
    [{{deleteMarker _x; true} count _this;}, [_m, _mt], _delay + 30] call CBA_fnc_waitAndExecute;
};

// ---------------------------------------------------------------------------
// Bounding dongusunu ayri scheduled thread'de baslat
// ---------------------------------------------------------------------------
// v8.546 KANAT BOUNDING (kullanici: 'flank sistemi var mi? ekle'): yakin arazi modunda, >= 6 askerli grup, dusman 45-130 m: manevra ekibi (ALPHA) her cycle YAN YAYLA (+-60 derece) dusmanin kanadina siper-siper doner,
//   kapsama ekibi (BRAVO + MG) yerinde BASTIRMA atesi verir (FSE ileri sicramaz) ta ki manevra ekibi yaklasim eksenine gore >= 50 derece kanada ulasana ya da 7 cycle gecene kadar; sonra normal bounding.
//   Taraf (sag / sol): iki yan noktanin (lider +-60 derece, 40 m) cevresindeki siper yogunlugu + mevzi hafizasi puani yuksek olan secilir. CBA kanatBounding.
private _kanatOn = false;
private _kanatYon = 1;
private _kanatB0 = 0;
// v8.554: kanat mesafesi 75-130 m'den 75 - CBA kanatMaksM (220 m)'ye (RPT 08:08 GM orman testi: temas 220-320 m, yakin arazi modu / kanat hic tetiklenmedi; GM ormani seyrek, gorus uzun)
if (_kapaliArazi && {missionNamespace getVariable ["lambs_danger_kanatBounding", true]} && {(count (units _group)) >= ((missionNamespace getVariable ["lambs_danger_kanatMinAsker", 6]) max 3)}   // v8.919: >= 6 sabiti CBA kanatMinAsker (varsayilan 6; HARDCORE 4)
    && {((leader _group) distance2D _target) >= 75} && {((leader _group) distance2D _target) <= (missionNamespace getVariable ["lambs_danger_kanatMaksM", 220])}) then {   // v8.547: 45 -> 75 m (RPT 15:25: 108-125 m'de baslayan kanat 40-60 sn'de 20-55 m temasa dondu, 13 m'lik sicramalar kanada yetmedi)
    private _lp = getPosATL (leader _group);
    private _th = (leader _group) getDir _target;
    private _puanTaraf = [60, -60] apply {
        private _p = _lp getPos [40, _th + _x];
        (count (nearestTerrainObjects [_p, ["TREE", "BUSH", "SMALL TREE", "ROCK", "WALL", "HIDE"], 15, false, true]))
        + (0.5 * ([side _group, _p, _target] call (missionNamespace getVariable ["lambs_danger_fnc_mevziPuan", {0}])))
    };
    _kanatYon = [1, -1] select ((_puanTaraf select 1) > (_puanTaraf select 0));
    _kanatB0 = _target getDir _lp;
    _kanatOn = true;
    _group setVariable [QGVAR(kanatBndAktif), true];   // v8.921: HQ kanat bu grubu manevra unsuru secmesin (kendi kanadini suruyor)
    diag_log format ["[BND-KANAT] %1 %2 | kanat bounding: %3 kanat | cover puani sag %4 sol %5 | lider xy %6 -> hedef xy %7", str (side _group), groupId _group, ["SAG", "SOL"] select (_kanatYon < 0), (_puanTaraf select 0) toFixed 1, (_puanTaraf select 1) toFixed 1,
        _lp select [0, 2] apply { round _x }, _target select [0, 2] apply { round _x }];
};

[_group, _fse, _maneuver, _reserve, _target, _targetASL, _vehicles, _unit,
 _BND_ASSAULT_RANGE, _BND_CYCLE_BASE, _BND_CYCLE_RAND, _BND_SUPPRESSION_MUL,
 _BND_MAX_CYCLES, _BND_COVER_RANGE, _bndToken, _delay,
 _kapiMin, _kapiMax, _varisTab, _varisBas, _ekBekle, _kosuEsik, _yatEsik, _yakinBnd, _yakinAt, _kanatOn, _kanatYon, _kanatB0] spawn {

    params [
        "_group", "_fse", "_maneuver", "_reserve", "_target", "_targetASL", "_vehicles", "_leader",
        "_BND_ASSAULT_RANGE", "_BND_CYCLE_BASE", "_BND_CYCLE_RAND", "_BND_SUPPRESSION_MUL",
        "_BND_MAX_CYCLES", "_BND_COVER_RANGE", "_bndToken", "_delay",
        "_kapiMin", "_kapiMax", "_varisTab", "_varisBas", "_ekBekle", "_kosuEsik", "_yatEsik", "_yakinBnd", "_yakinAt", "_kanatOn", "_kanatYon", "_kanatB0"
    ];

    // v8.507: ilerleme odulu (kosucu siper secerken hedefe kazanilan metre basina puan) - temkinli 0 / dengeli 0.12 / agresif 0.25
    private _kazK = [0, 0.12, 0.25] select (["agr"] call FUNC(cag));
    private _cycleCount = 0;
    private _kanatAktif = _kanatOn;   // v8.546: manevra ekibi kanata ulasana kadar true
    private _rushN = 0;   // sadece buddy cycle'larda artar (kosucu dagilimi esit olsun)
    // Zarif bitis: temizlik zamanlayicisindan (delay) 20 sn once dongu kendisi biter
    private _bndEnd = time + ((_delay - 20) max 60);

    // Fonksiyon kayitli degilse (XEH_PREP eksik) hata vermeden devam: rol=TUFEKLI, sis=yok
    private _rolFn = missionNamespace getVariable ["lambs_danger_fnc_getUnitRole", {"RIFLE"}];
    private _sisFn = missionNamespace getVariable ["lambs_danger_fnc_tacticalSmoke", {false}];
    private _pairFn = missionNamespace getVariable ["lambs_danger_fnc_buddyPairs", {[_this select 0]}];
    private _uglFn = missionNamespace getVariable ["lambs_danger_fnc_tacticalUGL", {false}];
    private _atFn = missionNamespace getVariable ["lambs_danger_fnc_isATUnit", {params ["_u"]; (secondaryWeapon _u) isNotEqualTo "" && {(_u ammo (secondaryWeapon _u)) > 0}}];
    private _atFireFn = missionNamespace getVariable ["lambs_danger_fnc_atFire", {params ["_u", "_t"]; _u doTarget _t; _u doFire _t; true}];

    // -----------------------------------------------------------------------
    // YARDIMCI KODLAR
    // -----------------------------------------------------------------------

    // Bounding'i temiz bitirir (bayraklar + enableAttack/allowGetIn/doWatch/combatMode geri)
    private _bndTemizle = {
        params ["_g"];
        _g setVariable [QGVAR(bndToken), nil];
        { _x setVariable [QGVAR(taktikKilit), nil]; } forEach (units _g);   // HAREKET KILIDI (arbitraj) birak
        _g setVariable [QGVAR(isBounding), nil];
        _g setVariable [QGVAR(kanatBndAktif), nil];
        if !(_g getVariable ["lambs_danger_hqKanatET", false]) then { _g setVariable [QGVAR(isExecutingTactic), nil]; };   // v8.923 (RPT a942c231: HQ KANAT emri bounding'i iptal edince bounding dongusu temizlerken hqKanatET kilidini siliyordu; 90 sn'de ET false)
        _g setVariable [QEGVAR(main,currentTactic), nil];
        _g enableAttack (_g getVariable [QGVAR(bndOrigAtk), true]);
        _g setSpeedMode (_g getVariable [QGVAR(bndOrigSpeed), "NORMAL"]);
        [_g, _g getVariable [QGVAR(bndOrigCombat), "YELLOW"], "bounding-bitti"] call FUNC(cmSet);
        private _of = _g getVariable [QGVAR(bndOrigForm), ""];
        if (_of isNotEqualTo "") then { [_g, _of, "bounding-son", 0] call FUNC(formSet); };
        _g setVariable [QGVAR(dangerFormation), nil];
        (units _g) allowGetIn true;
        {
            _x setVariable [QGVAR(forceMove), nil];
            _x doWatch objNull;
            _x setUnitPos "AUTO";
            _x setUnitPosWeak "AUTO";
        } forEach (units _g);
    };

    // Bu bounding HALA bu thread'e mi ait? (token + bayraklar) — iptal / yeni bounding sonrasi eski thread durur
    private _hala = {
        !isNull _group
        && {(_group getVariable [QGVAR(bndToken), ""]) isEqualTo _bndToken}
        && {_group getVariable [QGVAR(isBounding), false]}
        && {_group getVariable [QGVAR(isExecutingTactic), false]}
    };

    // Varis / siper stance'i: ezilen (>=0.85) yatar; siperden 8 m'den uzaktaysa (varmadi) acikta cokmez
    private _durusFn = {
        params ["_b", "_p", "_s"];
        if (!alive _b) exitWith {};
        _b setUnitPosWeak (
            if ((getSuppression _b) >= _yatEsik) then {"DOWN"} else {
                [_s, "AUTO"] select ((_b distance2D _p) > 8)
            }
        );
        // VARDI: sipernin yerinde KAL (doStop) — aksi halde AI formasyon slotuna (liderin yanina) geri yuruyup "ileri-geri" yapiyor.
        // Bounding bitince / sonraki sicramada doMove zaten yeni emir verir; en sonda doFollow gruba doner.
        if ((_b distance2D _p) <= 8 && {(getSuppression _b) < _yatEsik}) then { doStop _b; };
    };

    // ODAK: grubun bildigi en yakin dusman (hepsi AYNI hedefe ates eder = yogun ates)
    private _odakSec = {
        params ["_g"];
        private _l = leader _g;
        private _e = _l findNearestEnemy _l;
        // Arac / zirh odak olursa baski olcumu (getSuppression) calismaz: bilinen en yakin PIYADEYI tercih et
        if (!isNull _e && {!(_e isKindOf "CAManBase")}) then {
            private _pl = (_l nearEntities ["CAManBase", 450]) select {
                alive _x && {((side _l) getFriend (side _x)) < 0.6} && {(side _x) isNotEqualTo civilian} && {(_l knowsAbout _x) > (["SUPHE"] call FUNC(bilgiEsik))}
            };
            if (_pl isNotEqualTo []) then {
                _e = ([_pl, [], {_l distance2D _x}, "ASCEND"] call BIS_fnc_sortBy) select 0;
            };
        };
        // v8.379: baygin / etkisiz dusman odak OLMAZ (kapsama ateşi bosuna mermi harcamasin)
        if (!isNull _e && {(lifeState _e) in ["INCAPACITATED", "UNCONSCIOUS"] || {_e getVariable ["ACE_isUnconscious", false]}}) then {
            private _pl2 = (_l nearEntities ["CAManBase", 450]) select {
                alive _x && {((side _l) getFriend (side _x)) < 0.6} && {(side _x) isNotEqualTo civilian} && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {(_l knowsAbout _x) > (["SUPHE"] call FUNC(bilgiEsik))}
            };
            _e = if (_pl2 isEqualTo []) then {objNull} else {([_pl2, [], {_l distance2D _x}, "ASCEND"] call BIS_fnc_sortBy) select 0};
        };
        if (isNull _e || {!alive _e} || {(_l distance2D _e) > 450}) then {objNull} else {_e}
    };

    // ATES (OLUMCUL OVERWATCH): kapsama ekibi
    //   - SEKTOR YELPAZESI: her asker hedefin -12 / 0 / +12 derece sapmasina baski atar
    //     (eskiden hepsi ayni noktayi doviyordu -> cephe taranmiyordu)
    //   - ODAK: bilinen en yakin dusmana doTarget; MG icin doFire esigi dusuk (surekli ates)
    //   - AT: 40-450m bilinen ZIRHA roket (selectWeapon launcher + doTarget + doFire)
    private _atesEt = {
        params ["_birimler", "_hedef", "_hedefASL", "_odak", "_gorev"];

        private _l = leader _group;
        private _mySide = side _l;
        private _zirhlar = (_l nearEntities [["Tank", "Wheeled_APC_F"], 450]) select {
            alive _x
            && {(_mySide getFriend (side _x)) < 0.6}
            && {((side _x) != civilian)}
        };
        private _zirh = objNull;
        if (_zirhlar isNotEqualTo []) then {
            _zirh = ([_zirhlar, [], {_l distance2D _x}, "ASCEND"] call BIS_fnc_sortBy) select 0;
        };

        // v8.388 MG ONCELIGI: MG listenin basinda (ilk hedef / ilk ates emri) ve sektor yelpazesine girmez (odak hattini surekli doger); digerleri -12 / 0 / +12 yelpaze
        private _mgSira = (_birimler select {alive _x && {([_x] call _rolFn) isEqualTo "MG"}}) + (_birimler select {!alive _x || {([_x] call _rolFn) isNotEqualTo "MG"}});
        {
            if (alive _x && {isNull objectParent _x}) then {
                private _rol = [_x] call _rolFn;

                // Sektor: -12 / 0 / +12 derece (MG: 0)
                private _ofs = if (_rol isEqualTo "MG") then {0} else {[-12, 0, 12] select (_forEachIndex % 3)};
                private _mes = (_x distance2D _hedef) max 20;
                private _sekPos = (getPosATL _x) getPos [_mes, ((_x getDir _hedef) + _ofs)];
                _sekPos set [2, 0.5];

                _x setVariable [QEGVAR(main,currentTask), _gorev, EGVAR(main,debug_functions)];
                _x doWatch _sekPos;
                if ([_x, _sekPos] call FUNC(atesHatiAcik)) then { [_x, AGLToASL _sekPos] call EFUNC(main,doSuppress); };   // v8.386: duvar / bina hatti kesiyorsa bastirma emri yok

                // AT: zirha roket
                private _atAtti = false;
                if (!isNull _zirh && {[_x] call _atFn}) then {
                    private _d = _x distance2D _zirh;
                    if (_d > 40 && {_d < 450} && {(_x knowsAbout _zirh) > (["SUPHE"] call FUNC(bilgiEsik))}) then {
                        [_x, _zirh] call _atFireFn;
                        _atAtti = true;
                    };
                };

                if (!_atAtti) then {
                    // AT piyadeye ates ederken ana silaha don
                    if ((secondaryWeapon _x) isNotEqualTo "" && {(currentWeapon _x) isEqualTo (secondaryWeapon _x)}) then {
                        if !(missionNamespace getVariable ["lambs_danger_silahDegisimOff", false]) then { [_x, primaryWeapon _x] call CBA_fnc_selectWeapon };
                    };
                    if (!isNull _odak && {alive _odak} && {(_x distance2D _odak) < 350}) then {
                        _x doTarget _odak;
                        if ((_x knowsAbout _odak) > ([(["TESPIT"] call FUNC(bilgiEsik)), (["SUPHE"] call FUNC(bilgiEsik))] select (_rol isEqualTo "MG"))) then {
                            _x doFire _odak;
                        };
                        // UGL BOOST: piyade hedefe 40mm (hat kapali / binada / kume / %50; 5 sn cooldown)
                        if (_odak isKindOf "CAManBase") then {
                            [_x, _odak] call _uglFn;
                        };
                    };
                };
            };
        } forEach _mgSira;
    };

    // Kosucu hareketi: ADVANCE modunda ILERI siperli sicrama. SIPER SECIMI mesafe + YOL ACIKLIGI hesabi:
    //   - findCover'in ilk 6 adayi tek tek degerlendirilir (eskiden sadece 1.)
    //   - atilim <= 40 m ve en az 6 m ileri kazanc
    //   - yol aciklik: kosucudan siperine giden hat boyunca 5 m'de bir ornek; dusmanin GORDUGU ornek 'acik'
    //   - puan = -4 x findCover sirasi - 7 x acik ornek - 1.5 x (atilim - 30 m)  -> kisa, korunakli yol kazanir
    // YAKLASIM ACISI (_aci): hedefe dogru hattin +-derece sapmasi; siper puanina aci uyumu eklenir (0.2/derece),
    //   boylece kosucular tek hat yerine yelpaze seklinde ilerler ve kapsama ekibiyle capraz ates olusur
    // Siper yoksa yanal acili 25 m atilim (capraz ates + dagilma). Siper stance'i VARISTA uygulanir.
    // Doner: [birim, hedefPos, varisStance, atilimMetre, acikOrnek] veya []
    private _kosanHareket = {
        params ["_kosan", "_hedef", "_siperMenzil", "_hucumMenzil", "_gorev", ["_aci", 0]];
        if (!alive _kosan || {!isNull objectParent _kosan}) exitWith {[]};

        private _mesafe = _kosan distance2D _hedef;
        private _kPos = getPosATL _kosan;
        private _eASL = AGLToASL (_hedef vectorAdd [0, 0, 1.6]);
        // MESAFEYE GORE ATILIM (doktrin: ates altinda 3-5 sn / 15-30 m atilim; uzak ve ortulu arazide daha uzun):
        //   > 200 m : kazanc >= 15, atilim <= 70   (uzak, dusman etkisiz)
        //   100-200 : kazanc >= 12, atilim <= 40
        //   < 100 m : kazanc >= 8,  atilim <= 25   (yakin temas: kisa, hizli atilim)
        // bantlar doktrin profilinden: [[mesafe_ustu, atilimMax, kazancMin], ...] buyukten kucuge
        private _bantlar = [group _kosan, "bantlar", [[200, 70, 15], [100, 40, 12], [0, 25, 8]]] call FUNC(dk);
        private _bnd = _bantlar select (((_bantlar findIf {_mesafe > (_x select 0)}) max 0) min ((count _bantlar) - 1));
        // v8.21 YORGUNLUK DUYARLI ATILIM: ACE advanced fatigue (anReserve, ~2300 J tam) varsa onun, yoksa vanilla getFatigue; rezerv dustukce atilim kisalir (en az x0.5)
        private _yorgunluk = 0;
        private _anR = _kosan getVariable ["ace_advanced_fatigue_anReserve", -1];
        if (_anR >= 0) then { _yorgunluk = 1 - ((_anR / 2300) min 1); } else { _yorgunluk = (getFatigue _kosan) min 1; };
        private _yorgCarpan = 1 - (0.5 * ([group _kosan, "yorgunlukEtki", 1] call FUNC(dk)) * _yorgunluk);
        // v8.388 DOKTRINE GORE UZUN SICRAMA (kullanici: 'sicrama mesafesini doktrine gore arttir, 2-3 m'de dur kalk'): bant atilimlari CBA carpanla (varsayilan 1.6) buyur; kazanc esigi yariya kadar buyur.
        //   Ust sinirlar: (1) gozetleyen silahin etkili menzilinin 2/3'u (asagida _owCap: tufek 307 m, MG 400 m; M111 8708-8710), (2) dusmana kalan mesafe: hucum menzili (bndBitisM) oncesi dur (kalan x 0.85),
        //   yorgunluk tabani 12 -> 18 m.
        private _bndCarpan = ((missionNamespace getVariable ["lambs_danger_bndAtilimCarpan", 2.2]) max 0.5 min 3) * (["sicrama"] call FUNC(cag));   // v8.526: donem carpani (1 / 0.85 / 0.7)
        private _atMax = (((_bnd select 1) * _yorgCarpan * _bndCarpan) max 18) min (((_mesafe - _hucumMenzil) max 20) * 0.85);
        // v8.547: kanat kosucusu (aci >= 68 derece) icin sicrama tavani 30 m (yan kazanc ~28 m / sicrama); digerleri CBA yakinBndAtilim (22 m)
        if (_yakinBnd) then { _atMax = _atMax min ([_yakinAt, _yakinAt max 30] select ((abs _aci) >= 68)); } else { if (_kanatAktif && {(abs _aci) >= 68}) then { _atMax = _atMax min 45; }; };   // v8.539: yakin arazi: kisa sicrama; v8.554: yakin mod disi kanat kosucusu <= 45 m
        if (_yorgunluk > 0.3) then {
            if (isNil "lambs_danger_yorgLogN") then { lambs_danger_yorgLogN = 0; };
            if (lambs_danger_yorgLogN < 40) then {
                lambs_danger_yorgLogN = lambs_danger_yorgLogN + 1;
                diag_log format ["[YORGUNLUK] %1 | %2 | yorgunluk:%3 (%4) | atilim siniri %5 -> %6 m", groupId (group _kosan), name _kosan, _yorgunluk toFixed 2, ["vanilla", "ACE"] select (_anR >= 0), round (_bnd select 1), round _atMax];
            };
        };

        // v8.548 KANAT KOSUCUSU (aci >= 68 derece): ileri kazanc sarti yok (yan hareket), aci uyumu agirligi 0.2 -> 0.8, ilerleme odulu yok (RPT 15:41: kanat sicramalari hedef hattina gore -81 .. +72 derece dagildi, kanat acisi en fazla 31 derece)
        private _kanatKosucu = (abs _aci) >= 68;
        private _kazMin = [(_bnd select 2) * (1 + (0.5 * (_bndCarpan - 1))), -3] select _kanatKosucu;
        _siperMenzil = _siperMenzil min (_atMax + 10);
        private _cover = [_kosan, _hedef, _siperMenzil, "ASCEND", 6, "ADVANCE"] call EFUNC(main,findCover);
        private _movePos = [];
        private _stance = "MIDDLE";
        private _hop = 0;
        private _acik = 0;

        // v8.367 YIGILMA NEDENI #2 (RPT 20:13:14: 3 kosucu + hekim ayni noktaya 1-2 m aralikla vardi, [DURUM] yigilma 4/8): findCover yalniz KENDI 1. siradaki sonucunu rezerv defterine yaziyordu,
        //   kosucunun gercekten sectigi (1-6. sira) nokta defterde yoktu -> siradaki kosucu ayni siperi yeniden secti. Simdi: (a) aday puanina kalabalik cezasi (baska kosucunun rezervi 4 m icinde -14,
        //   o anda 3 m icinde duran dost -10), (b) siper yokken yelpaze kaymasi dort yone denenir, en bos olan secilir, (c) SECILEN nokta defterine yazilir.
        private _talepB = ((group _kosan) getVariable [QEGVAR(main,coverClaims), []]) select {(time - (_x select 1)) < 10 && {(_x select 2) isNotEqualTo _kosan}};
        private _dostB = ((units (group _kosan)) select {alive _x && {_x isNotEqualTo _kosan}}) apply {getPosATL _x};
        private _kalabalik = {
            params ["_pk"];
            (({((_x select 0) distance2D _pk) < 4} count _talepB) * 14) + (({(_x distance2D _pk) < 3} count _dostB) * 10)
        };

        private _enIyi = -999999;
        // gozetleyen silah etkili menzilinin 2/3'u: tufek 460 -> 307 m, MG (ekipte yasayan MG varsa) 600 -> 400 m (M111 8708-8710)
        private _owCap = [307, 400] select (((_fse select {alive _x && {_x isNotEqualTo _kosan}}) findIf {([_x] call _rolFn) isEqualTo "MG"}) > -1);
        private _secFn = {
        params ["_liste"];
        {
            private _cp = _x select 0;
            private _atilim = _kPos distance2D _cp;
            // en az 6m ILERI kazanc yoksa siper sayma (yerinde saymasin); cok uzak atilim da sayilmaz
            // v8.119 KAYNAKLI: sicrama, gozetleyen silahin etkili menzilinin 2/3'unu asmaz (MCWP 3-11.1; 5.56 icin ~460 m -> ~307 m).
            // Kosucu su an zaten menzildeyse uygulanir (menzil disindaysa kilitlenmesin diye filtre atlanir).
            private _fseYakin = (_fse select {alive _x && {_x isNotEqualTo _kosan}}) apply {_x distance2D _kosan};
            private _ozMin = if (_fseYakin isEqualTo []) then {-1} else {selectMin _fseYakin};
            private _menzilOk = (_ozMin < 0) || {_ozMin > _owCap} || {(selectMin ((_fse select {alive _x && {_x isNotEqualTo _kosan}}) apply {_x distance2D _cp})) <= _owCap};
            if (_menzilOk && {(_mesafe - (_cp distance2D _hedef)) >= _kazMin} && {_atilim <= _atMax}) then {
                private _n = (floor (_atilim / 5)) max 1;
                private _a = 0;
                for "_k" from 1 to _n do {
                    private _p = _kPos vectorAdd ((_cp vectorDiff _kPos) vectorMultiply (_k / _n));
                    private _pASL = AGLToASL (_p vectorAdd [0, 0, 1]);
                    if (!(terrainIntersectASL [_eASL, _pASL]) && {!(lineIntersects [_eASL, _pASL, objNull, objNull])}) then {
                        _a = _a + 1;
                    };
                };
                private _aciFark = abs ((((_kPos getDir _cp) - ((_kosan getDir _hedef) + _aci)) + 540) % 360 - 180);
                private _skor = (-4 * _forEachIndex) - (7 * _a) - (1.5 * ((_atilim - (_atMax * 0.75)) max 0)) - (([0.2, 0.8] select _kanatKosucu) * _aciFark) - ([_cp] call _kalabalik) + (([_kazK, 0] select _kanatKosucu) * (_mesafe - (_cp distance2D _hedef)));
                if (_skor > _enIyi) then {
                    _enIyi = _skor;
                    _movePos = _cp;
                    _stance = _x select 1;
                    _hop = _atilim;
                    _acik = _a;
                };
            };
        } forEach _liste;
        };
        [_cover] call _secFn;
        // v8.388 UZAK ADAY: yakin nesneler findCover'in 30 nesnelik sinirini doldurur, ilerideki siper hic aday olmaz -> hop kisa kalir. Hop < atMax x 0.5 ise hedefe dogru atMax x 0.7 ilerideki NOKTA merkezli ikinci arama.
        if (_atMax >= 40 && {_hop < (_atMax * ([0.5, 0.6, 0.7] select (["agr"] call FUNC(cag))))}) then {
            private _fMerkez = _kPos getPos [_atMax * 0.7, ((_kosan getDir _hedef) + _aci)];
            if (!surfaceIsWater _fMerkez) then {
                private _far = [_kosan, _hedef, (_atMax * 0.4) max 25, "ASCEND", 6, "ADVANCE", _fMerkez] call EFUNC(main,findCover);
                if (_far isNotEqualTo []) then { [_far] call _secFn; };
            };
        };

        // v8.658 PLANLI SICRAMA: kosucu planlanan siper zincirinin gecerli bacagina gider (yan ofset +-2.5 m, kosucu ciftinde); gecerli degilse dinamik secim korunur
        private _planL = (group _kosan) getVariable [QGVAR(bndPlan), []];
        if ((missionNamespace getVariable ["lambs_danger_bndPlanli", true]) && {_planL isNotEqualTo []} && {!_kanatKosucu}) then {
            private _li = (group _kosan) getVariable [QGVAR(bndPlanI), 0];
            while {_li < (count _planL) && {(_kPos distance2D ((_planL select _li) select 0)) < 8}} do { _li = _li + 1; };
            (group _kosan) setVariable [QGVAR(bndPlanI), _li];
            if (_li < (count _planL)) then {
                private _pp = (_planL select _li) select 0;
                private _pq = _pp getPos [[2.5, -2.5] select ((((units (group _kosan)) find _kosan) max 0) % 2), (_kPos getDir _pp) + 90];
                private _atl = _kPos distance2D _pq;
                if (!surfaceIsWater _pq && {_atl >= 6} && {_atl <= (_atMax + 10)} && {(_mesafe - (_pq distance2D _hedef)) >= (_kazMin min 6)}) then {
                    _movePos = _pq;
                    _stance = "MIDDLE";
                    _hop = _atl;
                    _acik = 0;
                    // v8.659 BACAK ILERLEME (RPT c46fdbc6: 3 cycle boyunca hep 'bacak 1 / 2'; her kosucu ayni 1. bacaga gidiyor, grup ilerlemiyor: indeks yalniz SONRAKI kosucu bacagin 8 m yakininda basladiginda artiyordu): kosucu bacak noktasina 8 m yaklasinca (<= 25 sn) plan indeksi bir sonraki bacaga gecer -> siradaki ekip (FSE / es) ONDEKI bacaga sicrar (gercek leapfrog)
                    [_kosan, _pq, group _kosan, _li, _atl] spawn {
                        params ["_k", "_q", "_gr", "_i", "_hopU"];
                        private _bt = time + 25;
                        waitUntil { sleep 0.5; !alive _k || {time > _bt} || {((getPosATL _k) distance2D _q) < 8} };
                        // v8.664 ILERLEME ESIGI (RPT 5b2735f6: Alpha 1-2 3 cycle boyunca hep 'bacak 1 / 8'; kosucu baski / dusman gorusu yuzunden 8 m yakina varamadan duruyordu): bacagin %60'indan fazlasi alindiysa (kalan <= max(12 m, sicramanin %40'i)) bacak SAYILIR
                        if (alive _k && {((getPosATL _k) distance2D _q) < ((_hopU * 0.4) max 12)} && {(_gr getVariable [QGVAR(bndPlanI), 0]) <= _i}) then {
                            _gr setVariable [QGVAR(bndPlanI), _i + 1];
                            _gr setVariable [QGVAR(bndPlanSon), getPosATL _k];
                        };
                    };
                    if ((missionNamespace getVariable ["lambs_danger_bndPlanAdimN", 0]) < 30) then {
                        missionNamespace setVariable ["lambs_danger_bndPlanAdimN", (missionNamespace getVariable ["lambs_danger_bndPlanAdimN", 0]) + 1];
                        diag_log format ["[BND-PLAN-ADIM] %1 | %2 | bacak %3 / %4 (%5) | sicrama %6 m", groupId (group _kosan), name _kosan, _li + 1, count _planL, (_planL select _li) select 1, round _atl];
                    };
                };
            };
        };
        if (_movePos isEqualTo []) then {
            private _kayma = if (_aci isNotEqualTo 0) then {_aci} else {[-30, 30] select ((((units (group _kosan)) find _kosan) max 0) % 2)};
            private _kalan = (_mesafe - _hucumMenzil) max 0;
            _hop = (_atMax * 0.6) min _kalan;
            private _enAz = 1e9;
            {
                private _tp = _kPos getPos [_hop, ((_kosan getDir _hedef) + _x)];
                if (!surfaceIsWater _tp) then {
                    private _kk = [_tp] call _kalabalik;
                    if (_kk < _enAz) then { _enAz = _kk; _movePos = _tp; };
                };
                if (_enAz isEqualTo 0) exitWith {};
            } forEach [_kayma, -_kayma, _kayma * 1.8, -_kayma * 1.8];
            if (_movePos isEqualTo []) then { _movePos = _kPos; _hop = 0; };
            _stance = "MIDDLE";
        };

        // SECILEN nokta ortak rezerv defterine (findCover / eliteCover / acikSiper ile ayni defter, 8-10 sn)
        private _clB = ((group _kosan) getVariable [QEGVAR(main,coverClaims), []]) select {(time - (_x select 1)) < 10};
        _clB pushBack [_movePos, time, _kosan];
        (group _kosan) setVariable [QEGVAR(main,coverClaims), _clB];

        _kosan setVariable [QEGVAR(main,currentTask), _gorev, EGVAR(main,debug_functions)];
        _kosan setVariable [QGVAR(forceMove), true];
        _kosan setUnitPosWeak "UP";
        _kosan moveTo _movePos;
        _kosan doWatch _hedef;
        _kosan forceSpeed -1;

        // v8.533 SICRAMA GUNLUGU (kullanici: 'koordinat eklesene xy'): her sicrama icin kosucu xy -> hedef xy, uzunluk, durus, dusman xy (ilk 80)
        if ((missionNamespace getVariable ["lambs_danger_bndHopLogN", 0]) < 80) then {
            missionNamespace setVariable ["lambs_danger_bndHopLogN", (missionNamespace getVariable ["lambs_danger_bndHopLogN", 0]) + 1];
            diag_log format ["[BND-HOP] %9 %1 | %2 (%10) | xy %3 -> %4 | sicrama %5 m | durus %6 | dusmana %7 m | dusman xy %8",
                groupId (group _kosan), name _kosan, (getPosATL _kosan) select [0, 2] apply { round _x }, _movePos select [0, 2] apply { round _x },
                round (_kosan distance2D _movePos), _stance, round _mesafe, _hedef select [0, 2] apply { round _x }, str (side group _kosan), [_kosan] call _rolFn];   // v8.664: kosucu ROLU logda
        };
        [_kosan, _movePos, _stance, _hop, _acik]
    };

    diag_log format [
        "[BND-BASLA] %8 %1 | hedef:%2m | FSE:%3 MVR:%4 RES:%5 | lider xy:%6 | hedef xy:%7 | yakin arazi modu:%9",
        groupId _group, round ((leader _group) distance2D _target), count _fse, count _maneuver, count _reserve,
        (getPosATL (leader _group)) select [0, 2] apply { round _x }, _target select [0, 2] apply { round _x }, str (side _group), _yakinBnd
    ];
    [_group, "BoundingBasla", round ((leader _group) distance2D _target)] call FUNC(olayGonder);

    // Taktik sis: dusmana dogru, hareket eden birligin onune (tacticalSmoke cooldown'u var)
    [_group, _target, "COVER_MOVE"] call _sisFn;

    // FORMASYON ZORLAMA
    [_group, _bndToken] spawn {
        params ["_g", "_tok"];
        private _zorlaN = 0;
        private _zorlaT0 = time;
        private _zorlaDur = 0;
        while {!isNull _g && {_g getVariable ["lambs_danger_isBounding", false]} && {(_g getVariable [QGVAR(bndToken), ""]) isEqualTo _tok}} do {
            private _df = _g getVariable ["lambs_danger_dangerFormation", ""];
            // Baski altinda (>= 0.4) formasyon ZORLANMAZ: gercek catismada esner, siper icin bozulur
            private _baskida = ((units _g) findIf {alive _x && {([_x] call FUNC(baskiSeviye)) >= 2}}) > -1;
            // v8.388 SALINIM SINIRI (RPT 17:30-17:33: motor / baska yazar formasyonu 6 sn'de bir WEDGE'e geri aliyor, 'bounding-zorla' STAG COLUMN'a geri atiyordu = askerler slot degistire degistire 2-3 m dur-kalk):
            //   90 sn'de 3 zorlamadan sonra 60 sn zorlama birakilir (motorun formasyonu kabul edilir); aralik 6 -> 20 sn.
            if (time > _zorlaDur && {(time - _zorlaT0) > 90}) then { _zorlaT0 = time; _zorlaN = 0; };
            if (time > _zorlaDur && {!_baskida} && {_df isNotEqualTo ""} && {formation _g isNotEqualTo _df} && {(time - (_g getVariable ["lambs_danger_taktikFormT", -999])) > 25}) then {
                [_g, _df, "bounding-zorla", 0, 20] call FUNC(formSet);
                _zorlaN = _zorlaN + 1;
                if (_zorlaN >= 3) then { _zorlaDur = time + 60; diag_log format ["[BND-FORM-SALINIM] %1 | formasyon 3 kez zorlandi (hedef %2, motor %3) -> 60 sn zorlama birakildi", groupId _g, _df, formation _g]; };
            };
            sleep 0.5;
        };
    };

    // =======================================================================
    // ANA DONGU — her cycle: ATES (1.5 sn) -> HAREKET (varisa kadar) -> ORTAK ATES
    //   normal cycle : maneuver BUDDY RUSH (ciftlerde kosan), FSE + reserve + destekler ates eder
    //   her 3. cycle : FSE (+reserve) ILERI sicrar, maneuver ortu atesi verir  (takim leapfrog)
    // =======================================================================
    // v8.920 KANAT KILIDI: baslangic canli sayisi (kayip orani icin)
    private _kilitN0 = ({alive _x} count (units _group)) max 1;
    while {
        (call _hala)
        && {time < _bndEnd}
        && {(leader _group) distance2D _target > _BND_ASSAULT_RANGE}
        && {{alive _x} count (units _group) >= 2}
        && {_cycleCount < _BND_MAX_CYCLES}
    } do {
        _cycleCount = _cycleCount + 1;
        // HAREKET ARBITRAJI: bounding'e katilan HER askere (koşucu + overwatch) taktik kilidi — buddyBond / dispersion / roleStation / rearGuard /
        // coverHug / fieldCraft / cqbReflex bu askerlere hareket emri vermez (RPT: bounding / retreat sirasinda "[BUDDY] ... yanina donuyor")
        { if (alive _x && {time > (_x getVariable [QGVAR(tcccBusy), 0])}) then { _x setVariable [QGVAR(taktikKilit), time + 30]; }; } forEach (units _group);

        // Siste periyodik sis (cooldown 45 sn icinde)
        if ((_cycleCount % 3) isEqualTo 2) then {
            [_group, _target, "COVER_MOVE"] call _sisFn;
        };

        // KAYIP KONTROLU — komutan her cycle'da yeniden degerlendirir.
        private _komutanKarar = [_group, _target] call FUNC(commanderAssess);
        // v8.926 OLEN KADAR SAVAS (RPT cc85d36b: 23 bounding oturumu medyan 5 sn, 14 komutan kesmesinin 10'u WITHDRAW; cycle 1'de WITHDRAW -> tacticsRetreat olenKadarSavas'ta hemen cikiyor -> dispatch bounding'i yeniden kuruyor = kisir dongu, mesafe kazanci 0): cekilme kararlari bounding'i kesmez
        if (_komutanKarar in ["WITHDRAW", "PEEL", "EVADE_ARMOR"] && {missionNamespace getVariable ["lambs_danger_olenKadarSavas", false]}) then { _komutanKarar = "BOUNDING"; };
        // v8.920 KANAT KILIDI (CBA lambs_danger_kanatKilit, varsayilan KAPALI): kanat bounding suruyorken komutanin WITHDRAW / PEEL / HOLD / DELAY
        // karari kanadi yarida kesmesin. Istisnalar: kayip >= %50, manevra ekibi kalmadi, zaman asimi (cycle > 7). Zirh karari (EVADE_ARMOR / AT_ENGAGE) kilitlenmez.
        private _kanatKilit = false;
        if (_kanatAktif && {missionNamespace getVariable ["lambs_danger_kanatKilit", false]} && {_komutanKarar in ["WITHDRAW", "PEEL", "HOLD", "DELAY"]}) then {
            private _kilitCanli = {alive _x} count (units _group);
            private _kilitManevra = ((_maneuver + _reserve) select {alive _x});
            if (_kilitCanli / _kilitN0 > 0.5 && {_kilitManevra isNotEqualTo []} && {_cycleCount <= 7}) then {
                _kanatKilit = true;
                diag_log format ["[BND-KANAT-KILIT] %1 | cycle:%2 | komutan karari %3 kanadi kesemedi | canli %4/%5 | manevra ekibi %6", groupId _group, _cycleCount, _komutanKarar, _kilitCanli, _kilitN0, count _kilitManevra];
            };
        };
        if (!_kanatKilit && {_komutanKarar in ["WITHDRAW", "PEEL", "EVADE_ARMOR", "AT_ENGAGE", "HOLD", "DELAY"]}) exitWith {
            // tani: bounding neden yarida kesildi? (RPT: cycle 2'de, sebebi logda yoktu)
            diag_log format ["[BND-CIKIS] %1 | cycle:%2 | komutan karari: %3 | durum(zaman,yakin,dusman,MG,zirh,oran,kayip): %4", groupId _group, _cycleCount, _komutanKarar, _group getVariable [QGVAR(cmdSit), []]];
            [_group] call _bndTemizle;
            switch (_komutanKarar) do {
                case "EVADE_ARMOR": {
                    // AT'siz grup zirhtan kacar (fonksiyon kayitli degilse Retreat)
                    [_group, _target] call (missionNamespace getVariable ["lambs_danger_fnc_tacticsEvadeArmor", FUNC(tacticsRetreat)]);
                };
                case "AT_ENGAGE": {
                    // AT zirha taarruz + piyade eskort (fonksiyon kayitli degilse Flank)
                    [_group, _target] call (missionNamespace getVariable ["lambs_danger_fnc_tacticsATEngage", FUNC(tacticsFlank)]);
                };
                case "HOLD": {
                    // ezilen / cephanesi kritik grup bounding'e devam etmez (fnc_tactics HOLD ile ayni)
                    _group setVariable [QGVAR(isExecutingTactic), true];
                    [_group, 20] call FUNC(tacticsHold);
                };
                case "DELAY": {
                    if ((time - (_group getVariable [QGVAR(delayBasT), -999])) > 30) then {
                        _group setVariable [QGVAR(delayBasT), time];
                        _group setVariable [QGVAR(isExecutingTactic), true];
                        [_group, _target, false, 25] call FUNC(tacticsHide);
                        [_group, _target, "BREAK_CONTACT"] call _sisFn;
                    };
                };
                // v8.827 (kullanici: 'peeling var mi geri cekilmede'; RPT 62e4a6ff: 22 telemetri satiri karar PEEL, [PEEL] logu 0): bounding cikisinda PEEL karari dogrudan tacticsRetreat'e gidiyordu -> isPeeling bayragi ve [PEEL] logu hic yazilmiyordu (yalniz fnc_tactics dali tacticsPeel'i cagiriyordu)
                case "PEEL": {
                    [_group, _target] call FUNC(tacticsPeel);
                };
                default {
                    [_group, _target] call FUNC(tacticsRetreat);
                };
            };
        };

        // FORMASYON KORUMA
        private _bndFormation = _group getVariable [QGVAR(dangerFormation), "WEDGE"];
        private _mevcutFormation = formation _group;
        private _grupBaskida = ((units _group) findIf {alive _x && {([_x] call FUNC(baskiSeviye)) >= 2}}) > -1;
        if (!_grupBaskida && {_mevcutFormation isNotEqualTo _bndFormation}
            && {!(_group getVariable [QGVAR(isRetreating), false])} && {!(_group getVariable [QGVAR(isEvading), false])} && {!(_group getVariable [QGVAR(isBreakingContact), false])}
            && {time > (_group getVariable [QGVAR(formKorumaT), 0])} && {(time - (_group getVariable [QGVAR(taktikFormT), -999])) > 25}) then {
            _group setVariable [QGVAR(formKorumaT), time + 45];
            [_group, _bndFormation, "bounding-koru", 0] call FUNC(formSet);
        };

        // FORMASYON GUNCELLEME (arazi degisti mi)
        private _sonPos = _group getVariable [QGVAR(bndSonPos), [0,0,0]];
        private _simdiPos = getPosATL (leader _group);
        private _uzaklik = _sonPos distance2D _simdiPos;

        if (_cycleCount isEqualTo 1 || {_uzaklik > 5}) then {
            _group setVariable [QGVAR(bndSonPos), _simdiPos];
            private _yeniFormasyon = [leader _group, _target, "BOUNDING"] call FUNC(selectFormation);
            if (_yeniFormasyon isNotEqualTo _bndFormation && {time > (_group getVariable [QGVAR(formKorumaT), 0])}) then {
                _group setVariable [QGVAR(formKorumaT), time + 20];
                _group setVariable [QGVAR(dangerFormation), _yeniFormasyon];
                [_group, _yeniFormasyon, "bounding-yeni", 0] call FUNC(formSet);
            };
        };

        // Canli birlikleri yeniden ayir
        // v8.383 BAYGIN (INCAPACITATED / ACE_isUnconscious) ASKER KOSUCU / ES / KAPSAMA OLMAZ (RPT 12:07-12:08: baygin al-Ghumari 49 m 'atilim' kosucusu secildi, baygin Dorgan kosucu, esler baygin gövdenin yanina gitti)
        private _aktifMi = { alive _this && {(lifeState _this) in ["HEALTHY", "INJURED"]} && {!(_this getVariable ["ACE_isUnconscious", false])} };
        _fse      = _fse select {_x call _aktifMi};
        _maneuver = _maneuver select {_x call _aktifMi};
        _reserve  = _reserve select {_x call _aktifMi};

        if (count _fse < 2 && {_reserve isNotEqualTo []}) then {
            _fse pushBack (_reserve deleteAt 0);
        };
        if (count _maneuver < 2 && {_reserve isNotEqualTo []}) then {
            _maneuver pushBack (_reserve deleteAt 0);
        };

        private _odak = [_group] call _odakSec;

        // KOMUTAN TAKIP: lider koşucu degil ama bound ekiplerinin ARKASINDAN ilerler (RPT: 6 cycle'da lider hedefe 329 -> 315 m = sadece 14 m,
        // ekipler 42 m'lik atilimlarla ilerlerken lider yerinde kaliyordu). Hedef: ekip agirlik merkezinden 8 m geride; en fazla 10 sn'de bir emir.
        private _ldrT = leader _group;
        if (
            alive _ldrT && {isNull objectParent _ldrT} && {!isPlayer _ldrT}
            && {time > (_group getVariable [QGVAR(bndLiderT), 0])}
        ) then {
            private _uyeler = (units _group) select {alive _x && {_x isNotEqualTo _ldrT} && {isNull objectParent _x} && {time > (_x getVariable [QGVAR(tcccBusy), 0])}};
            if (count _uyeler >= 2) then {
                private _mrk = [0, 0, 0];
                { _mrk = _mrk vectorAdd (getPosATL _x); } forEach _uyeler;
                _mrk = _mrk vectorMultiply (1 / (count _uyeler));
                private _gerid = _mrk getPos [8, _target getDir _mrk];
                if ((_ldrT distance2D _gerid) > 15 && {!surfaceIsWater _gerid}) then {
                    _group setVariable [QGVAR(bndLiderT), time + 10];
                    _ldrT doMove _gerid;
                };
            };
        };

        // GUNCEL DUSMAN YONU: odak dusman hedeften 25 m'den fazla kaydiysa hedef (siper / sektor / mesafe) guncellenir
        if (!isNull _odak) then {
            private _op = getPosATL _odak;
            _op set [2, 0.5];
            if ((_op distance2D _target) > 25 && {(time - (_group getVariable [QGVAR(bndTargetTime), -999])) > 10}) then {
                _group setVariable [QGVAR(bndTargetTime), time];
                diag_log format [
                    "[BND-YON] %1 | cycle:%2 | hedef %3 m kaydi, yon %4 -> %5 derece (odak: %6)",
                    groupId _group, _cycleCount, round (_op distance2D _target),
                    round ((leader _group) getDir _target), round ((leader _group) getDir _op), name _odak
                ];
                _target = _op;
                _targetASL = AGLToASL _target;
                (leader _group) setVariable [QEGVAR(main,currentTarget), _target, EGVAR(main,debug_functions)];
            };
        };

        // -------------------------------------------------------------------
        // HANGI EKIP HAREKET EDIYOR?
        // -------------------------------------------------------------------
        // DOKTRIN — BOUNDING OVERWATCH (FM 3-21.8): IKI EKIP kesin dönüşümlü: bir ekip HAREKET EDERKEN diger ekip DURUP ates eder.
        //   tek cycle : ALPHA (maneuver + reserve) hareket, BRAVO (FSE: MG / nisanci) overwatch
        //   cift cycle: BRAVO hareket, ALPHA overwatch
        // Hareket eden ekibin TUMU ayni anda kalkar (ekip icinde farkli acilardan), diger ekip tamamen durur.
        // (Eskiden: her 3. cycle FSE, digerlerinde her cift icinden sadece biri -> herkes bir arada kalkip duruyordu)
        private _alphaE = (_maneuver + _reserve) select {alive _x};
        private _bravoE = _fse select {alive _x};
        // DENGE: hareket eden ekip toplamin yarisini gecmesin (RPT: 13 kisilik grupta 8 kisi ayni anda kosarken ates altinda 13 -> 4'e dustu).
        // Fazla kisiler (once MG olmayanlar) digerine gecer: iki ekip ~esit, biri kosarken digeri (>= yari) ates eder.
        private _yarim = ceil (((count _alphaE) + (count _bravoE)) / 2);
        while {(count _alphaE) > _yarim && {(count _alphaE) > 1}} do {
            private _gk = _alphaE select {([_x] call _rolFn) isNotEqualTo "MG"};
            private _kk = if (_gk isEqualTo []) then {_alphaE select -1} else {_gk select -1};
            _alphaE = _alphaE - [_kk];
            _bravoE pushBack _kk;
        };
        while {(count _bravoE) > _yarim && {(count _bravoE) > 1}} do {
            private _gk = _bravoE select {([_x] call _rolFn) isNotEqualTo "MG"};
            private _kk = if (_gk isEqualTo []) then {_bravoE select -1} else {_gk select -1};
            _bravoE = _bravoE - [_kk];
            _alphaE pushBack _kk;
        };
        private _fseSicrama = ((_cycleCount % 2) isEqualTo 0) && {_bravoE isNotEqualTo []} && {_alphaE isNotEqualTo []};
        // v8.546 KANAT: manevra ekibi (ALPHA) kanata ulasana kadar HER cycle sicrar; kapsama (BRAVO + MG) sabit bastirma atesi
        if (_kanatAktif) then {
            private _aCanli = _alphaE select {alive _x};
            private _acisal = 0;
            if (_aCanli isNotEqualTo []) then {
                private _ox = 0; private _oy = 0;
                { private _pp = getPosATL _x; _ox = _ox + (_pp select 0); _oy = _oy + (_pp select 1); } forEach _aCanli;
                _acisal = abs ((((_target getDir [_ox / (count _aCanli), _oy / (count _aCanli), 0]) - _kanatB0) + 540) mod 360 - 180);
            };
            if (_acisal >= 50 || {_cycleCount > 7} || {_aCanli isEqualTo []}) then {
                _kanatAktif = false;
                // v8.919 (kullanici: 'kanat bitis nedeni loglansin'; RPT: 27 bitisin %26'si aci <= 15): bitis NEDENI + manevra ekibi canli / toplam + hedefe mesafe
                private _kNeden = if (_aCanli isEqualTo []) then {"manevra ekibi kalmadi (kayip)"} else { if (_acisal >= 50) then {"aci tamam (basari)"} else {"cycle > 7 (zaman asimi)"} };
                diag_log format ["[BND-KANAT-BITTI] %1 | cycle:%2 | kanat acisi %3 derece (hedef >= 50) | normal bounding'e donuldu | neden: %4 | manevra ekibi %5 / %6 canli | hedefe %7 m", groupId _group, _cycleCount, round _acisal, _kNeden, count _aCanli, count _alphaE, round ((leader _group) distance2D _target)];
            } else {
                _fseSicrama = false;
            };
        };
        private _hareketEdecek = [];
        private _kapsama = [];
        private _ciftYakinla = [];   // eski cift yakinlasma: ekip bound'unda gerek yok (bos kalir)

        if (_fseSicrama) then {
            // BRAVO ileri sicrar (MG kosmaz, kapsamada kalir); ALPHA durup ates eder
            private _bk = [_bravoE, [1, ((ceil ((count _bravoE) * ((((missionNamespace getVariable ["lambs_danger_bndKosucuOran", 0.5]) max 0.3) min 1)))) max 2)] select (missionNamespace getVariable ["lambs_danger_bndAktifKosucu", true])] call FUNC(rolManevra);   // v8.674: en az ekibin yarisi (>= 2) kosar (RPT 8f8a8871: 8 askerde sicrama basina 1 kosucu)   // v8.661: yalniz MG degil: saglikci / nisanci / AT de kosucu olmaz (RIFLE / UGL oncelikli)
            if (_bk isEqualTo []) then { _bk = +_bravoE; };
            _hareketEdecek = _bk;
            _kapsama = _alphaE + (_bravoE - _bk);
        } else {
            _rushN = _rushN + 1;
            // ALPHA ileri sicrar (MG kosmaz); BRAVO durup ates eder
            private _ak = [_alphaE, [1, ((ceil ((count _alphaE) * ((((missionNamespace getVariable ["lambs_danger_bndKosucuOran", 0.5]) max 0.3) min 1)))) max 2)] select (missionNamespace getVariable ["lambs_danger_bndAktifKosucu", true])] call FUNC(rolManevra);   // v8.661; v8.674: en az ekibin yarisi (>= 2); v8.866: kosucu orani CBA bndKosucuOran (varsayilan 0.5 = eski)
            if (_ak isEqualTo []) then { _ak = +_alphaE; };
            _hareketEdecek = _ak;
            _kapsama = _bravoE + (_alphaE - _ak);
        };

        // KOMUTAN ONDE KOSMAZ: lider sicramaya katilmaz, kapsama ekibinde (geriden) ates eder ve yonetir;
        // yalnizca baska kosacak kimse kalmadiysa kosar
        private _ldrB = leader _group;
        private _ldrCikti = false;
        if ((_ldrB in _hareketEdecek) && {(count _hareketEdecek) > 1}) then {
            _hareketEdecek = _hareketEdecek - [_ldrB];
            _ciftYakinla = _ciftYakinla select {(_x select 0) isNotEqualTo _ldrB};
            _kapsama pushBackUnique _ldrB;
            _ldrCikti = true;
        };

        // v8.379 BUDDY ATILIMI (kullanici: 'ikisi ayni anda hareket ediyor, senkron degil'): hareket takiminda her buddy cifti icinde ayni anda YALNIZ BIR es kosar, es kapsama ateşi verir;
        //   en eski kosan sirada (bndSonKos) -> sonraki sicramada es kosar (cift ici leapfrog)
        if ((count _hareketEdecek) >= ([2, 4] select (missionNamespace getVariable ["lambs_danger_bndAktifKosucu", true]))) then {   // v8.674: buddy (ciftte tek kosucu) kurali yalniz >= 4 kosucuda; aksi halde 2-3 kisilik ekipten 1 kisi kaliyordu
            private _bciftler = [_hareketEdecek] call _pairFn;
            private _kosacak = [];
            {
                private _bc = _x select {alive _x};
                if ((count _bc) >= 2) then {
                    private _bs = [_bc, [], {(_x getVariable [QGVAR(bndSonKos), -999]) + ((_bc find _x) * 0.001)}, "ASCEND"] call BIS_fnc_sortBy;
                    _kosacak pushBack (_bs select 0);
                    // v8.381 ES YETISIR: kosucu siperine varinca esi 2-8 m yanina atilir (2b); kosucu kapsama verir (RPT 05:26: 'birisi tutarken digeri sicramiyor' - es 2 cevrim eski yerde kaliyor, cift ayrisiyor)
                    _ciftYakinla pushBack [_bs select 0, _bc - [_bs select 0]];
                } else {
                    _kosacak append _bc;
                };
            } forEach _bciftler;
            if (_kosacak isNotEqualTo []) then {
                _kapsama = _kapsama + (_hareketEdecek - _kosacak);
                _hareketEdecek = _kosacak;
            };
        };
        // v8.382 LIDER ES: lider kosu takiminda ise (4 kisilik grupta yarisi) tek kosucu kalir ve ciftsiz kaliyordu (RPT 05:43: hareket:1 kapsama:3, [BND-YAKIN] hic yok) -> lider kosucunun siperine yetisir
        if (_ldrCikti && {_hareketEdecek isNotEqualTo []}) then {
            private _r0 = _hareketEdecek select 0;
            private _ei = _ciftYakinla findIf {(_x select 0) isEqualTo _r0};
            if (_ei > -1) then {
                (_ciftYakinla select _ei) set [1, ((_ciftYakinla select _ei) select 1) + [_ldrB]];
            } else {
                _ciftYakinla pushBack [_r0, [_ldrB]];
            };
        };
        { _x setVariable [QGVAR(bndSonKos), time]; } forEach _hareketEdecek;
        diag_log format [
            "[BND-CIFT] %1 | cycle:%2 | kosucu:%3 | esler:%4 | lider disarda:%5 | takim:%6",
            groupId _group, _cycleCount, _hareketEdecek apply {name _x},
            _ciftYakinla apply {(_x select 1) apply {name _x}}, _ldrCikti, count _hareketEdecek
        ];

        // Kosacak kimse yoksa (manevra ekibi eridi / cift kurulamadi) FSE + rezerv sicrar; donga durmasin
        if (_hareketEdecek isEqualTo [] && {(_fse + _reserve) isNotEqualTo []}) then {
            _hareketEdecek = (_fse + _reserve) select {_x call _aktifMi};
            _kapsama = _maneuver select {_x call _aktifMi};
            _fseSicrama = true;
        };

        // -------------------------------------------------------------------
        // 0) ATES USSU KURULUMU (OVERWATCH)
        //    cycle 1: FSE'NIN TAMAMI korunakli + gorusu olan atis pozisyonuna (findCover OVERWATCH),
        //             varana kadar BEKLENIR; maneuver ancak ates ussu kurulunca kalkar
        //    cycle 5, 9..: MG / nisanci pozisyonu tazelenir (beklemeden)
        // -------------------------------------------------------------------
        if (_cycleCount isEqualTo 1) then {
            private _kurulum = [];
            private _hakimMaxM = 0;   // v8.669: hakim noktaya en uzun yol (kurulum bekleme suresi icin)
            // v8.675 AVANTAJLI YER BAGLANTISI (kullanici: 'mis gibi yer varsa manga orayi kullansin'): ates ekibi (FSE) icin 80 m icinde 'mis gibi' bir yer (fnc_avantajliYer BND: atis alani + yukseklik + koy / ev + siper) varsa
            //   MG / nisanci / AT disindaki ates ekibi askerleri o yerin etrafinda dusman yonune dik hatta 5 m arayla dizilir (MG / nisanci / AT kendi hakimNokta secimini korur). CBA avantajBagla.
            private _yerB = [];
            private _yerBi = 0;
            if ((missionNamespace getVariable ["lambs_danger_avantajBagla", true]) && {missionNamespace getVariable ["lambs_danger_avantajliYer", true]}) then {
                _yerB = [getPosATL (leader _group), _target, 80, "BND"] call FUNC(avantajliYer);
            };
            {
                if (alive _x && {isNull objectParent _x}) then {
                    private _ow = [_x, _target, 30, "ASCEND", 1, "OVERWATCH"] call EFUNC(main,findCover);
                    // v8.669 PLANLI HAKIM NOKTA (madde 12 + 7): MG / nisanci / AT icin yukseklik + atis alani kapsami + menzil + siper puanlamasi (fnc_hakimNokta); yoksa eski araziAnaliz hakim noktasi
                    private _rlH = [_x] call _rolFn;
                    private _hkN = [];
                    if (_rlH in ["MG", "MARKSMAN", "AT"]) then {
                        _hkN = [_x, _target, _rlH] call FUNC(hakimNokta);
                        if (_hkN isNotEqualTo []) then {
                            _ow = [[_hkN select 0, _hkN select 1]];
                            _hakimMaxM = _hakimMaxM max (_x distance2D (_hkN select 0));
                            _x setVariable [QGVAR(hakimT), time];
                        };
                    };
                    // v8.13 KOMUTAN ARAZI BILINCI: MG / nisanci icin HAKIM NOKTA (>= 2.5 m yuksek, tehdidi goren, ufukta olmayan) 45 m icindeyse oraya
                    if (_hkN isEqualTo [] && {_rlH in ["MG", "MARKSMAN"]}) then {
                        private _arz = [getPosATL _x, 45, _target] call FUNC(araziAnaliz);
                        private _hk = _arz getOrDefault ["hakim", []];
                        if (_hk isNotEqualTo []) then {
                            _ow = [[_hk select 0, "DOWN"]];
                            diag_log format ["[ARAZI-KOMUTAN] %1 | %2 hakim noktaya gozetleme: +%3 m yuksek", groupId _group, name _x, (_hk select 1) toFixed 1];
                        };
                    };
                    if (_hkN isEqualTo [] && {_yerB isNotEqualTo []}) then {
                        private _yb = _yerB select 0;
                        private _offB = ((_yerBi mod 5) - 2) * 5;
                        _yerBi = _yerBi + 1;
                        private _pB = _yb getPos [abs _offB, (_yb getDir _target) + ([90, -90] select (_offB < 0))];
                        if (!surfaceIsWater _pB) then {
                            _ow = [[_pB, ["MIDDLE", "DOWN"] select ((_pB distance2D _target) >= 150)]];
                            _hakimMaxM = _hakimMaxM max (_x distance2D _pB);
                        };
                    };
                    if (_ow isNotEqualTo []) then {
                        private _owPos = (_ow select 0) select 0;
                        private _owStance = (_ow select 0) select 1;
                        if ((_x distance2D _owPos) > 4) then {
                            _x setVariable [QGVAR(forceMove), true];
                            _x setUnitPosWeak "UP";
                            _x moveTo _owPos;
                            _kurulum pushBack [_x, _owPos, _owStance];
                        } else {
                            _x setUnitPosWeak _owStance;
                        };
                    };
                };
            } forEach _fse;

            private _kurBitis = time + (([_group, "owKurulumS", 5] call FUNC(dk)) max (if (_hakimMaxM > 0) then { 4 + ((_hakimMaxM / 2.2) min 12) } else { 0 }));   // v8.669: hakim noktaya yuruyen MG icin tavan 4 + mesafe / 2.2 sn (en cok 16 sn)   // spawn icinde: dis kapsam degiskeni (_dkOwKurulum) GORUNMEZ -> dogrudan oku   // overwatch kurulum tavani (eskiden 8 sn: ilk bound'a 14-16 sn gec basliyordu)
            waitUntil {
                sleep 0.5;
                {
                    _x params ["_b", "_p", "_s"];
                    if (alive _b && {(_b distance2D _p) < 4}) then {
                        _b setVariable [QGVAR(forceMove), nil];
                        _b setUnitPosWeak _s;
                    };
                } forEach _kurulum;
                !(call _hala)
                || {time > _kurBitis}
                || {(_kurulum findIf {alive (_x select 0) && {((_x select 0) distance2D (_x select 1)) >= 4}}) isEqualTo -1}
            };
            {
                _x params ["_b", "_p", "_s"];
                if (alive _b) then {
                    _b setVariable [QGVAR(forceMove), nil];
                    _b setUnitPosWeak _s;
                };
            } forEach _kurulum;

            private _fseCanli = _fse select {alive _x};
            diag_log format [
                "[OVERWATCH] %1 | FSE:%2 | pozisyona giden:%3 | MG/nisanci:%4",
                groupId _group, count _fseCanli, count _kurulum,
                count (_fseCanli select {([_x] call _rolFn) in ["MG", "MARKSMAN"]})
            ];
        } else {
            if ((_cycleCount % 4) isEqualTo 1) then {
                {
                    if (alive _x && {isNull objectParent _x} && {([_x] call _rolFn) in ["MG", "MARKSMAN"]}) then {
                        private _ow = [_x, _target, 30, "ASCEND", 1, "OVERWATCH"] call EFUNC(main,findCover);
                        // v8.669: yenilemede de hakim nokta (45 sn'de bir, tasinmak icin marj 14: surekli yer degistirme yok)
                        if ((time - (_x getVariable [QGVAR(hakimT), -999])) > 45) then {
                            private _hk3 = [_x, _target, [_x] call _rolFn, -1, 14] call FUNC(hakimNokta);
                            if (_hk3 isNotEqualTo []) then {
                                _ow = [[_hk3 select 0, _hk3 select 1]];
                                _x setVariable [QGVAR(hakimT), time];
                            };
                        };
                        if (_ow isNotEqualTo []) then {
                            private _owPos = (_ow select 0) select 0;
                            if ((_x distance2D _owPos) > 4) then {
                                _x moveTo _owPos;
                                _x setUnitPosWeak "UP";   // yolda cokerek / surunerek gitmesin
                            } else {
                                _x setUnitPosWeak ((_ow select 0) select 1);
                            };
                        };
                    };
                } forEach _kapsama;
            };
        };

        if (!(call _hala)) exitWith {};

        // overwatch kurulumu 8 sn'e kadar surebilir: odak dusman bayatlamis olabilir -> yenile
        _odak = [_group] call _odakSec;

        // -------------------------------------------------------------------
        // 1) ATES FAZI — kapsama ekibi ates acar; ATES USTUNLUGU KAPISI:
        //    kosucular odak dusman BASTIRILDIKTAN sonra (baski >= 0.25) kalkar; en fazla 5 sn,
        //    odak yoksa / oldu ise 1.5 sn. Dusman ates ediyorken koşulmaz.
        // -------------------------------------------------------------------
        private _atesBasi = time;
        [_kapsama, _target, _targetASL, _odak, ["Bound/Suppress", "Bound/Cover(Maneuver)"] select (_fseSicrama)] call _atesEt;

        waitUntil {
            sleep 0.5;
            !(call _hala)
            || {(time - _atesBasi) >= _kapiMax}
            || {
                ((time - _atesBasi) >= _kapiMin)   // v8.379: 3 sn; v8.507: agresiflige gore 1.2 - 3 sn
                && {isNull _odak || {!alive _odak} || {([_odak] call FUNC(baskiSeviye)) >= 2}}
            }
            // v8.355: odak UZAK makinede (oyuncu / baska makine) ise getSuppression -1 doner -> kapi hic 'bastirildi' demiyor ve 5 sn'in tamamini bekliyordu (RPT 30-10: kapi 5.3-5.9 sn); bu durumda 3 sn
            || {((time - _atesBasi) >= _kapiMin) && {!isNull _odak} && {(getSuppression _odak) < 0}}
        };

        if (!(call _hala)) exitWith {};

        // -------------------------------------------------------------------
        // 2) HAREKET FAZI — kosanlar siperli ileri sicrama
        // -------------------------------------------------------------------
        private _hareketler = [];
        { _x setVariable [QGVAR(bndBaskiYon), nil]; _x setVariable [QGVAR(bndBaskiDevam), nil]; } forEach _hareketEdecek;   // v8.388: hop basi baski yonlendirme bayraklari
        // v8.7 ROTA PLANLAMA: ortulu yaklasma yonu (sapma acisi); yelpaze bu acinin etrafinda kurulur (toplam en fazla +-75 derece)
        private _rotaAci = [_group, _target] call FUNC(rotaPlan);
        // v8.658 PLANLI BOUNDING: siper zinciri (plan yok / hedef > 40 m oynadi / 90 sn'den eski ise yenile)
        if (missionNamespace getVariable ["lambs_danger_bndPlanli", true]) then {
            private _pl = _group getVariable [QGVAR(bndPlan), []];
            private _ph = _group getVariable [QGVAR(bndPlanHedef), []];
            if (_pl isEqualTo [] || {_ph isEqualTo []} || {(_ph distance2D _target) > 40} || {(time - (_group getVariable [QGVAR(bndPlanT), -999])) > 90} || {(_group getVariable [QGVAR(bndPlanI), 0]) >= (count _pl)}) then {
                [_group, _target, _rotaAci] call FUNC(bndPlan);
            };
        };
        {
            private _h = [_x, _target, _BND_COVER_RANGE, _BND_ASSAULT_RANGE, ["TeamBound/Move", "Leapfrog/Move"] select (_fseSicrama), ([(_rotaAci + ([30, -30, 0] select ((_forEachIndex + _cycleCount) % 3))) max -75 min 75, _kanatYon * 70] select (_kanatAktif && {_x in _alphaE}))] call _kosanHareket;
            if (_h isNotEqualTo []) then { _hareketler pushBack _h; };
        } forEach _hareketEdecek;

        // Gozle gorulur: lider jest + callout (30 sn'de bir)
        // JEST + CAGRI: her cycle DEGIL, 45 sn'de bir (surekli "ilerle / ilerle" spam'i olmasin)
        if (_hareketler isNotEqualTo []) then {
            private _sonCycleCallout = _group getVariable [QGVAR(bndSonCycleCallout), 0];
            if ((time - _sonCycleCallout) > 45) then {
                [leader _group, ["gestureGo"]] call EFUNC(main,doGesture);
                [leader _group, "combat", "Advance", 125] call EFUNC(main,doCallout);
                _group setVariable [QGVAR(bndSonCycleCallout), time];
            };

            // Gozlem: her cycle bir satir (debug kapaliyken de). kapi = ates ustunlugu bekleme suresi (max 5)
            diag_log format [
                "[BND] %1 | cycle:%2 | %3 | hareket:%4 kapsama:%5 | kapi:%6s | odak:%7 %8m baski:%9 | atilim:%10 acik:%11",
                groupId _group, _cycleCount, ["buddy", "FSE-sicrama"] select _fseSicrama,
                count _hareketler, count _kapsama, (time - _atesBasi) toFixed 1,
                if (isNull _odak) then {"yok"} else {name _odak},
                if (isNull _odak) then {0} else {round ((leader _group) distance2D _odak)},
                if (isNull _odak) then {"-"} else {(getSuppression _odak) toFixed 2},
                _hareketler apply {round (_x param [3, 0])},
                _hareketler apply {_x param [4, 0]}
            ];
        };

        // Araclar
        // Araclar: sadece ilk cycle'da, hedefin onunde standoff (+40 m) ile dur (hedefe surup girmesin)
        if (_cycleCount isEqualTo 1) then {
            { if (alive _x) then { _x doMove (_target getPos [_BND_ASSAULT_RANGE + 40, _target getDir _x]); }; } forEach _vehicles;
        };

        // Varisa kadar bekle (9 sn + baski kadar ek), varan askere siper stance'i
        private _maxSupp = 0;
        { _maxSupp = _maxSupp max (getSuppression _x); } forEach (_hareketEdecek select {alive _x});
        private _bekleBitis = time + _varisTab + (_maxSupp * _varisBas);
        private _inen = [];
        private _yenidenSecti = [];
        private _yonKontrol = time;

        waitUntil {
            sleep 0.5;

            // DUSMAN YONU DEGISTI (yolda): odak 40 m'den fazla kaydiysa varmamis kosucular siperini yeniden secer
            if ((time - _yonKontrol) > 3) then {
                _yonKontrol = time;
                private _oN = [_group] call _odakSec;
                if (!isNull _oN) then {
                    private _np = getPosATL _oN;
                    _np set [2, 0.5];
                    if ((_np distance2D _target) > 40) then {
                        diag_log format [
                            "[BND-YON] %1 | cycle:%2 | YOLDA hedef %3 m kaydi -> siper yeniden seciliyor",
                            groupId _group, _cycleCount, round (_np distance2D _target)
                        ];
                        _group setVariable [QGVAR(bndTargetTime), time];
                        _target = _np;
                        _targetASL = AGLToASL _target;
                        (leader _group) setVariable [QEGVAR(main,currentTarget), _target, EGVAR(main,debug_functions)];
                        {
                            private _rb = _x select 0;
                            if (alive _rb && {!(_rb in _inen)} && {!(_rb in _yenidenSecti)}) then {
                                _yenidenSecti pushBack _rb;
                                private _yh = [_rb, _target, _BND_COVER_RANGE, _BND_ASSAULT_RANGE, "Bound/YonDegisti"] call _kosanHareket;
                                if (_yh isNotEqualTo []) then { _hareketler set [_forEachIndex, _yh]; };
                            };
                        } forEach _hareketler;
                    };
                };
            };

            {
                _x params ["_b", "_p", "_s"];
                if (alive _b && {!(_b in _inen)} && {(_b distance2D _p) < 4}) then {
                    _inen pushBack _b;
                    _b setVariable [QGVAR(forceMove), nil];
                    _b setUnitPosWeak _s;
                } else {
                    // Baski >= 0.9: kosucu ezildi. v8.388 (kullanici: 'dur kalk yogun ates altinda cok oluyor'): eskiden 0.85'te HEMEN yerinde yatiyordu (hop'un 2-3 m'sinde, her cevrimde tekrar).
                    //   Simdi: hedefe <= 15 m kaldiysa KOSMAYA DEVAM (forceMove kalir); uzaksa en yakin siper (18 m, SURVIVE) YENI hedef olur ve oraya kosar (atilim kisalir, durmaz);
                    //   siper yoksa eskisi gibi yatar. Her kosucu icin hop basina en cok 1 yonlendirme.
                    // v8.898 ESNEK KARAR (kullanici: 'asker sirf sicramaya uyacagim diye sipere oncelik veremeyebiliyor'): kosucunun ezilme seviyesi CBA bndBaskiYonSeviye (4 = eski; 3 = agir baskida da yakin siper), kosmaya devam mesafesi bndBaskiYonYakinM (15)
                    if (alive _b && {!(_b in _inen)} && {([_b] call FUNC(baskiSeviye)) >= (((missionNamespace getVariable ["lambs_danger_bndBaskiYonSeviye", 4]) max 2) min 4)}) then {
                        if ((_b distance2D _p) <= (((missionNamespace getVariable ["lambs_danger_bndBaskiYonYakinM", 15]) max 5) min 40)) then {
                            // kosmaya devam: yalniz bir kez bildir, ezilme sayilmaz
                            if !(_b getVariable [QGVAR(bndBaskiDevam), false]) then { _b setVariable [QGVAR(bndBaskiDevam), true]; };
                        } else {
                            if (_b getVariable [QGVAR(bndBaskiYon), false]) then {
                                _inen pushBack _b;
                                _b setVariable [QGVAR(forceMove), nil];
                                _b setUnitPosWeak "DOWN";
                            } else {
                                _b setVariable [QGVAR(bndBaskiYon), true];
                                private _cvB = [_b, _target, 18, "ASCEND", 1, "SURVIVE"] call EFUNC(main,findCover);
                                if (_cvB isNotEqualTo [] && {((_cvB select 0) select 0) distance2D _b > 2.5}) then {
                                    _x set [1, (_cvB select 0) select 0];
                                    _x set [2, (_cvB select 0) select 1];
                                    _b moveTo ((_cvB select 0) select 0);
                                    diag_log format ["[BND-BASKI-YON] %1 | %2 | baski %3 -> %4 m'deki siper yeni hedef (hedefe %5 m kalmisti)", groupId _group, name _b, (getSuppression _b) toFixed 2, round (_b distance2D ((_cvB select 0) select 0)), round (_b distance2D _p)];
                                } else {
                                    _inen pushBack _b;
                                    _b setVariable [QGVAR(forceMove), nil];
                                    _b setUnitPosWeak "DOWN";
                                };
                            };
                        };
                    };
                };
            } forEach _hareketler;
            !(call _hala)
            || {time > _bekleBitis}
            || {(_hareketler findIf {alive (_x select 0) && {!((_x select 0) in _inen)}}) isEqualTo -1}
        };

        // Varamayanlar da siper stance'ine gecsin
        {
            _x params ["_b", "_p", "_s"];
            if (alive _b) then {
                _b setVariable [QGVAR(forceMove), nil];
                [_b, _p, _s] call _durusFn;
            };
        } forEach _hareketler;

        if (!(call _hala)) exitWith {};

        // -------------------------------------------------------------------
        // 2b) CIFT YAKINLASMA — kosucu siperde iken esi AYNI siperin 2-8 m yanina gelir
        //     (cift ayni / cok yakin siperde: birbirini korur, aralarinda 25 m bosluk kalmaz)
        // -------------------------------------------------------------------
        private _yakinlasan = [];
        private _yMes = [];
        {
            _x params ["_kosan", "_destekler"];
            private _hi = _hareketler findIf {(_x select 0) isEqualTo _kosan};
            if (alive _kosan && {_hi > -1}) then {
                private _cp = (_hareketler select _hi) select 1;
                // v8.382: kosucu planli siperine varamadiysa (baski / engel) bulundugu yer referans alinir; es oraya yetisir (eskiden 12 m kosulu yuzunden hic tetiklenmiyordu)
                if ((_kosan distance2D _cp) >= 12) then { _cp = getPosATL _kosan; };
                if ((getSuppression _kosan) >= _kosuEsik) then {
                    diag_log format ["[BND-YAKIN-ATLA] %1 | cycle:%2 | kosucu %3 bastirilmis (%4)", groupId _group, _cycleCount, name _kosan, (getSuppression _kosan) toFixed 2];
                } else {
                    {
                        private _d = _x;
                        if (
                            alive _d && {isNull objectParent _d}
                            && {(getSuppression _d) < _kosuEsik}
                            && {(_d distance2D _cp) > 8}
                            && {(_d distance2D _cp) < 60}
                        ) then {
                            private _dPos = [];
                            private _dStance = "MIDDLE";
                            private _cv = [_d, _target, 40, "ASCEND", 6, "ADVANCE"] call EFUNC(main,findCover);
                            private _ci = _cv findIf {
                                private _dd = (_x select 0) distance2D _cp;
                                _dd >= 2 && {_dd <= 8}
                            };
                            if (_ci > -1) then {
                                _dPos = (_cv select _ci) select 0;
                                _dStance = (_cv select _ci) select 1;
                            } else {
                                // Yakinda ayri siper yok: kosucunun yaninda 3-6 m (yanal) bosluk
                                private _yan = [-90, 90] select (_forEachIndex % 2);
                                _dPos = _cp getPos [3 + (random 3), (_target getDir _cp) + _yan];
                            };
                            if (!surfaceIsWater _dPos) then {
                                _yMes pushBack (round (_d distance2D _dPos));
                                _d setVariable [QGVAR(forceMove), true];
                                _d setUnitPosWeak "UP";
                                _d moveTo _dPos;
                                _d doWatch _target;
                                _d forceSpeed -1;
                                _yakinlasan pushBack [_d, _dPos, _dStance];
                            };
                        };
                    } forEach _destekler;
                };
            } else {
                diag_log format ["[BND-YAKIN-ATLA] %1 | cycle:%2 | kosucu yok / olu", groupId _group, _cycleCount];
            };
        } forEach _ciftYakinla;

        if (_yakinlasan isNotEqualTo []) then {
            private _yBitis = time + 7;
            private _yInen = [];
            waitUntil {
                sleep 0.5;
                {
                    _x params ["_b", "_p", "_s"];
                    if (alive _b && {!(_b in _yInen)} && {((_b distance2D _p) < 3) || {(getSuppression _b) >= _yatEsik}}) then {
                        _yInen pushBack _b;
                        _b setVariable [QGVAR(forceMove), nil];
                        _b setUnitPosWeak ([_s, "DOWN"] select ((getSuppression _b) >= _yatEsik));
                    };
                } forEach _yakinlasan;
                !(call _hala)
                || {time > _yBitis}
                || {(_yakinlasan findIf {alive (_x select 0) && {!((_x select 0) in _yInen)}}) isEqualTo -1}
            };
            {
                _x params ["_b", "_p", "_s"];
                if (alive _b) then {
                    _b setVariable [QGVAR(forceMove), nil];
                    [_b, _p, _s] call _durusFn;
                };
            } forEach _yakinlasan;
            diag_log format [
                "[BND-YAKIN] %1 | cycle:%2 | esi yanina gelen:%3 | atilim:%4",
                groupId _group, _cycleCount, count _yakinlasan, _yMes
            ];
        };

        if (!(call _hala)) exitWith {};

        // -------------------------------------------------------------------
        // 3) ORTAK ATES — kosanlar siperde, herkes baski + odak ates
        // -------------------------------------------------------------------
        private _odak2 = [_group] call _odakSec;
        [(_hareketEdecek + _kapsama) select {alive _x}, _target, _targetASL, _odak2, "Bound/Fire"] call _atesEt;

        // -------------------------------------------------------------------
        // 4) SIPER OMRU — siperde en az BASE+1.5 .. +RAND sn kal (hemen kalkma); baski varsa 3 sn uzar;
        //    suresinin sonunda, baskida degilse PEEK: kisaca kalkip nisan al, sonra siper stance'ine don
        // -------------------------------------------------------------------
        private _siperde = (_hareketler + _yakinlasan) select {alive (_x select 0)};
        { _maxSupp = _maxSupp max (getSuppression (_x select 0)); } forEach _siperde;   // yola cikmadan onceki deger bayat
        // v8.389 MG YER DEGISTIRME (doktrin: MG kosucuyla sicramaz ama destek ekibi ilerleyince yeni ates mevziine KAYAR; ayni anda yalniz 1 MG, digerleri atesi surdurur):
        //   kosanlar siperde, MG liderden 55 m+ geride VEYA hedefe 45 m+ daha uzak, baski < 0.4, MG basina 40 sn aralik -> findCover OVERWATCH (lider cevresi 35 m) ile ileri mevzi
        private _mgGidis = [];
        if (missionNamespace getVariable ["lambs_danger_mgYerDegistir", true] && {_cycleCount >= 2}) then {
            private _ldrM = leader _group;
            private _mgAdaylar = _kapsama select {
                alive _x && {isNull objectParent _x} && {([_x] call _rolFn) isEqualTo "MG"}
                && {([_x] call FUNC(baskiSeviye)) < 2} && {(time - (_x getVariable [QGVAR(mgYerT), -999])) > 40}
                && {(((_x distance2D _ldrM) > 55) || {((_x distance2D _target) - (_ldrM distance2D _target)) > 45})}
            };
            if (_mgAdaylar isNotEqualTo []) then {
                private _mgB = _mgAdaylar select 0;
                private _mgOw = [_mgB, _target, 35, "ASCEND", 1, "OVERWATCH", getPosATL _ldrM] call EFUNC(main,findCover);
                if (_mgOw isNotEqualTo []) then {
                    private _mgPos = (_mgOw select 0) select 0;
                    private _mgSt = (_mgOw select 0) select 1;
                    if (
                        !surfaceIsWater _mgPos && {(_mgB distance2D _mgPos) > 12} && {(_mgB distance2D _mgPos) < 90}
                        && {((_mgPos distance2D _target) + 10) < (_mgB distance2D _target)}
                    ) then {
                        _mgB setVariable [QGVAR(mgYerT), time];
                        _mgB setVariable [QGVAR(forceMove), true];
                        _mgB setUnitPosWeak "UP";
                        _mgB moveTo _mgPos;
                        _mgB doWatch _target;
                        _mgB forceSpeed -1;
                        _mgGidis = [_mgB, _mgPos, _mgSt];
                        diag_log format [
                            "[BND-MG-YER] %1 | cycle:%2 | %3 | atilim:%4 m | liderden:%5 m | hedefe:%6 -> %7 m",
                            groupId _group, _cycleCount, name _mgB, round (_mgB distance2D _mgPos), round (_mgB distance2D _ldrM),
                            round (_mgB distance2D _target), round (_mgPos distance2D _target)
                        ];
                    };
                };
            };
        };

        private _omurBitis = time + _BND_CYCLE_BASE + _ekBekle + (random _BND_CYCLE_RAND) + (_maxSupp * _BND_SUPPRESSION_MUL);
        if (_mgGidis isNotEqualTo []) then { _omurBitis = _omurBitis + 4; };   // MG nin varmasi icin kisa uzatma
        private _uzatildi = false;
        private _peekte = false;
        private _siperGeri = {
            { if (alive (_x select 0)) then { _x call _durusFn; }; } forEach _this;
        };

        while {
            time < _omurBitis
            && {!isNull _group}
            && {_group getVariable [QGVAR(isBounding), false]}
        } do {
            sleep 0.5;
            // MG vardiysa (ya da yolda baski >= 0.7 aldiysa) durus uygula, kilidi birak
            if (_mgGidis isNotEqualTo []) then {
                private _mgU = _mgGidis select 0;
                if (!alive _mgU) then {
                    _mgGidis = [];
                } else {
                    if (((_mgU distance2D (_mgGidis select 1)) < 3) || {([_mgU] call FUNC(baskiSeviye)) >= 4}) then {
                        _mgU setVariable [QGVAR(forceMove), nil];
                        _mgU setUnitPosWeak (["DOWN", (_mgGidis select 2)] select (([_mgU] call FUNC(baskiSeviye)) < 4));
                        doStop _mgU;
                        _mgU doWatch _target;
                        _mgGidis = [];
                    };
                };
            };
            private _baskiMax = 0;
            { _baskiMax = _baskiMax max (getSuppression (_x select 0)); } forEach (_siperde select {alive (_x select 0)});
            { _baskiMax = _baskiMax max (getSuppression _x); } forEach (_kapsama select {alive _x});

            if (_baskiMax >= 0.5 && {!_uzatildi}) then {
                _uzatildi = true;
                _omurBitis = _omurBitis + 3;
            };
            if (_peekte && {_baskiMax >= 0.5}) then {
                _peekte = false;
                _siperde call _siperGeri;
            };
            if (!_peekte && {_baskiMax < 0.4} && {time > (_omurBitis - 2.2)} && {time < (_omurBitis - 0.5)}) then {
                _peekte = true;
                {
                    private _pb = _x select 0;
                    if (
                        alive _pb && {(_x select 2) isNotEqualTo "UP"}
                        && {([_pb] call FUNC(baskiSeviye)) < 2}
                        && {(_pb distance2D (_x select 1)) < 4}
                    ) then {
                        _pb setUnitPosWeak "UP";
                    };
                } forEach _siperde;
            };
        };
        _siperde call _siperGeri;
        if (_mgGidis isNotEqualTo [] && {alive (_mgGidis select 0)}) then {
            // MG sure bitmeden varamadi: kilidi birak, bulundugu yerde durus al (sonraki sicramada gruba doner)
            (_mgGidis select 0) setVariable [QGVAR(forceMove), nil];
            (_mgGidis select 0) setUnitPosWeak (_mgGidis select 2);
        };
    };

    if (!isNull _group) then {
        diag_log format [
            "[BND-BITTI] %1 | cycle:%2 | mesafe:%3m | bizim:%4",
            groupId _group, _cycleCount, round ((leader _group) distance2D _target),
            (_group getVariable [QGVAR(bndToken), ""]) isEqualTo _bndToken
        ];
        [_group, "BoundingBitti", [_cycleCount, round ((leader _group) distance2D _target)]] call FUNC(olayGonder);
    };

    // Dongu bitti — token eslesiyorsa bu bounding hala bizim (Retreat devralmadi)
    if (
        !isNull _group
        && {(_group getVariable [QGVAR(bndToken), ""]) isEqualTo _bndToken}
    ) then {
        private _yakin = ((leader _group) distance2D _target < (_BND_ASSAULT_RANGE + 10))
            && {({alive _x} count (units _group)) >= 2};
        [_group] call _bndTemizle;
        if (_yakin && {!([_group, "bndAssault"] call FUNC(senaryoKapi))}) then {   // v8.502 senaryo modu: bounding sonu hucum devri yok
            [_group, _target] call FUNC(tacticsAssault);
        } else {
            // Cycle limiti doldu / hedef uzak: kilidi birak, gruba normal davranisi geri ver
            { if (alive _x && {time > (_x getVariable [QGVAR(tcccBusy), 0])}) then { _x doFollow (leader _x); }; } forEach (units _group);
        };
    };
};

// end
true
