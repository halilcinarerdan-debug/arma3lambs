#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * Kademeli Geri Cekilme — iki takim, 40m'lik DONUSUMLU sicramalar (bounding retreat)
 * 2026-10-01 v13
 *
 * Sorunlar (v11/v12):
 *   - "olduğu yerde durma": takimlar 0 / 25 / 50 sn'de sirayla kalkiyordu, bekleyenler ATES BILE ETMIYORDU
 *   - "rastgele kosma": forceMove yoktu, allowFleeing 1 + AUTOCOMBAT acikti -> LAMBS dodge/cover/panik
 *     reaksiyonlari emri eziyordu
 *
 * v13:
 *   - ALPHA (maneuver + reserve) ve BRAVO (FSE: MG'ler) dönüşümlü sıçrar:
 *       sicrama 1: ALPHA -> 40m   (BRAVO ortu atesi)
 *       sicrama 2: BRAVO -> 80m   (ALPHA ortu atesi)
 *       sicrama 3: ALPHA -> 120m  (BRAVO ortu atesi)
 *       sicrama 4: BRAVO -> 120m  (ALPHA ortu atesi)
 *     Hareket etmeyen takim doSuppress ile ates eder -> kimse bos durmaz.
 *   - Hareket eden askerlerde forceMove + AUTOCOMBAT/COVER/TARGET kapali + allowFleeing 0:
 *     LAMBS reaksiyonlari emri bozamaz, rastgele kosma yok.
 *   - Her asker kendi varis noktasina (waypoint etrafinda 7m) gider -> yigilma yok.
 *   - 45 sn cooldown, orijinal combatMode geri yuklenir, guvenlik valfi sadece KENDI cekilmesini temizler.
 *   - BASLA / sicrama / TAMAM satirlari debug kapaliyken de RPT'ye yazilir (tani icin).
 * v8.386 (kullanici: 'geri cekilirken silahlarini indirmesinler, karsilik vermeyecek duruma dusuyorlar'; RPT 17:34-17:35): kosan asker artik COMBAT (tufek yukarda) + TARGET / AUTOTARGET ACIK (kosarken gordugunu vurur);
 *   AUTOCOMBAT / COVER kapali kalir. Yakin temasta (< cekilTopluM) kosu NORMAL hiz (sprint tufegi indirir), uzakta FULL. 4 askerde 2 + 2 kapsama takimi (eskiden herkes birlikte, kapsama 0).
 *   Bastirma atesi yalniz hat acikken (fnc_atesHatiAcik: duvar / bina hatti kesiyorsa emir yok). 'EZME' tespiti COMBAT'i ve ates ederken ATTACK komutunu ezme saymaz.
*/

params [
    ["_group", grpNull, [grpNull, objNull]],
    ["_target", objNull, [objNull, []]]
];

if (_group isEqualType objNull) then {_group = group _group;};
if (isNull _group) exitWith {false};
if (missionNamespace getVariable ["lambs_danger_olenKadarSavas", false]) exitWith {false};   // v8.909 OLEN KADAR SAVAS ana anahtari (CBA olenKadarSavas): geri cekilme / peel / feint cekilmesi yok
// v8.825 BOMBACI HARIC (kullanici: 'bomba retreat atmasin'; RPT 62e4a6ff: canli bomba (Alpha 1-4, tek kisilik izole grup) bayrak [BRK] = temas kesme + EYP-KOS DURAKLAMA): bombaci / bomba kosusundaki grup geri cekilme / temas kesme / son direnis akislarina GIRMEZ
if (_group getVariable [QGVAR(disableGroupAI), false] || {(_group getVariable [QGVAR(gorev), ""]) isEqualTo "HARIC"} || {((units _group) findIf { (_x getVariable [QGVAR(bombaKosuyor), false]) isEqualTo true || {!isNil {_x getVariable QGVAR(eypBomba)}} }) >= 0}) exitWith {false};
if ((units _group) isEqualTo []) exitWith {false};
if (({alive _x} count (units _group)) < 1) exitWith {false};   // v8.10: bos (hepsi olu) grup retreat baslatmaz (RPT: toplam:0)
// v8.678: etkin (saglikli / yarali, yaya) asker <= 1 ise GRUP geri cekilmesi anlamsiz (RPT 19e02c4e: 'ALPHA:1 BRAVO:0 toplam:1', emir 8 kez STOP'a dondu, 75 sn takildi); tek kalani fnc_kacis (TEK KALAN) yonetir.
if (({alive _x && {isNull objectParent _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {!captive _x}} count (units _group)) <= 1) exitWith {false};

private _unit = leader _group;
if (isNull _unit) exitWith {false};

if (_group getVariable [QGVAR(isRetreating), false]) exitWith {false};
if (_group getVariable [QGVAR(isEvading), false]) exitWith {false};
if (_group getVariable [QGVAR(isBreakingContact), false]) exitWith {false};

private _targetPos = _target call CBA_fnc_getPos;
if ((_targetPos select 2) > 6) then { _targetPos set [2, 0.5]; };
if (_targetPos isEqualTo [0, 0, 0]) exitWith {false};

// ---------------------------------------------------------------------------
// COOLDOWN — cekilme biteli 45 sn dolmadiysa tekrar kacma, pozisyon tut
// ---------------------------------------------------------------------------
private _sonBitis = _group getVariable [QGVAR(retreatEndTime), -999];
if ((time - _sonBitis) < 45) exitWith {
    _group setVariable [QGVAR(isExecutingTactic), true];
    [_group, 20] call FUNC(tacticsHold);
    // (kilit + enableAttack geri verme tacticsHold'un kendi 20 sn callback'inde)
    false
};

// ---------------------------------------------------------------------------
// CQB-IPTAL — 40m altinda + meskun mahal: kacmak olu demek, tut
// ---------------------------------------------------------------------------
private _cqbMesafe = _unit distance2D _targetPos;
private _cqbBinalar = nearestTerrainObjects [
    getPosATL _unit,
    ["BUILDING", "HOUSE", "CHURCH", "FUELSTATION"],
    30, false, true
];
private _cqbUrban = (count _cqbBinalar) >= 3;

if (_cqbMesafe < 40 && _cqbUrban) exitWith {
    _group setVariable [QGVAR(isExecutingTactic), true];
    [_group, 20] call FUNC(tacticsHold);
    // (kilit + enableAttack geri verme tacticsHold'un kendi 20 sn callback'inde)
    false
};

// ---------------------------------------------------------------------------
// WAYPOINT'LER — dusmandan uzaga, suya dusmesin
// ---------------------------------------------------------------------------
private _leaderPos = getPosATL _unit;
private _threatDir = [_targetPos, _leaderPos] call BIS_fnc_dirTo;

private _suKontrol = {
    params ["_p", "_o"];
    private _i = 0;
    while {surfaceIsWater _p && {_i < 6}} do {
        _p = _o getPos [((_p distance2D _o) * 0.7), (_o getDir _p)];
        _i = _i + 1;
    };
    _p
};

// v14: noktalar BINA / DUVAR / CIT icine dusmesin (0/5 varis, 20 sn zaman asimi sorunu: nokta binanin icindeydi)
// Her sicrama kendi oncekinden 40 m; dusman yonunun tersinde +-75 derece kon icinde acik / engelsiz aday secilir.
// MESAFEYE GORE SICRAMA BOYU (doktrin: yakin temasta kisa/hizli sicrama + sis, uzakta daha uzun):
//   tehdit < 100 m : 20 m | 100-200 m : 30 m | > 200 m : 50 m  (kisa, hizli atilim; acikta uzun kosu olum)
private _retAdim = [_group, "retreatAdim", [20, 30, 50]] call FUNC(dk);
// v8.388: geri cekilme adimi da CBA atilim carpaniyla uzar (en cok x1.5; baski altinda cok uzun kosu istenmez)
private _adimBoy = (_retAdim select ([2, [1, 0] select (_cqbMesafe < 100)] select (_cqbMesafe < 200))) * ((missionNamespace getVariable ["lambs_danger_bndAtilimCarpan", 2.2]) max 1 min 1.5);
// SIPER HEDEFLI SICRAMA (v7.38): her sicrama noktasi artik rastgele "acik nokta" degil, dusmandan GIZLI / dogal siperli (agac, kaya, cali, duvar) aday;
//   - dusman -> nokta gorus hatti kesiliyorsa (+35)  : gercekten siper arkasi
//   - 3 m'de agac / kaya / cali / duvar / siper varsa (+10)
//   - BINA icine dusmesin (-25 / bina): duvar korumasi + navmesh askeri kapida tutuyordu (RPT: retreat lideri 40 sn kipirdamadi)
//   - aday hat boyunca yol engelliyse (-15); su (-500); dusmana yaklasma (-40: aday dusmana mevcut konumdan yakinsa)
// 3 yaricap x 7 aci = 21 aday (adim boyu x 0.7 / 1.0 / 1.3)
private _wpSec = {
    params ["_o", "_dir"];
    private _best = [];
    private _bestS = -9999;
    private _eASL = AGLToASL (_targetPos vectorAdd [0, 0, 1.6]);
    {
        private _r = _adimBoy * _x;
        {
            private _c = _o getPos [_r, _dir + _x];
            private _s = -((abs _x) * 0.08) - (abs (_r - _adimBoy)) * 0.2;
            if (surfaceIsWater _c) then { _s = _s - 500; };
            // v8.814 ARKA ALAN (kullanici: 'arkada su vardi'): WP'nin retreat yonundeki ilerisi su / ucurum ise sonraki bacak sikisir = puan duser (CBA kacisArkaTara / kacisArkaCeza)
            private _kaW = [_c, _dir] call FUNC(kacisArka);
            _s = _s - ((1 - (_kaW select 0)) * (missionNamespace getVariable ["lambs_danger_kacisArkaCeza", 40])) - ([0, 15] select (_kaW select 4));
            private _bina = count (nearestTerrainObjects [_c, ["BUILDING", "HOUSE", "CHURCH", "FUELSTATION", "BUNKER"], 6, false, true]);
            _s = _s - (_bina * 25);
            private _cASL = AGLToASL (_c vectorAdd [0, 0, 1.2]);
            if (terrainIntersectASL [_eASL, _cASL] || {lineIntersects [_eASL, _cASL, objNull, objNull]}) then { _s = _s + 35; };
            if ((nearestTerrainObjects [_c, ["TREE", "ROCK", "HIDE", "BUSH", "WALL"], 3, false, true]) isNotEqualTo []) then { _s = _s + 10; };
            // v8.805 YOL TARAMA (kullanici: 'raycast sisteminin hakkini son damlasina kadar ver; retreatlar daha iyi olsun'): eski tek isin (1.4 m) yerine fnc_yolTara (3 yukseklik + govde isini, dolasma kordu, su / yamac) ve
            //   fnc_rotaRiski (hat 3 ornek, dusman gozunden aciklik): erisilemez WP -60, dolasma orani > 1.15 ise -(oran - 1) x 20, dusmana ACIK her hat ornegi -yolMaruziyetCeza (5). CBA lambs_danger_yolTara kapaliysa eski -15.
            if (missionNamespace getVariable ["lambs_danger_yolTara", true]) then {
                private _yt = [_o, _c, 0] call FUNC(yolTara);
                if (!(_yt select 0)) then { _s = _s - 60; } else { if ((_yt select 1) > 1.15) then { _s = _s - (((_yt select 1) - 1) * 20); }; };
                private _yca = (missionNamespace getVariable ["lambs_danger_yolMaruziyetCeza", 5]) max 0;
                if (_yca > 0) then { _s = _s - (([_o, _c, [[_eASL, 1]], objNull] call FUNC(rotaRiski)) * _yca); };
            } else {
                if (lineIntersects [AGLToASL (_o vectorAdd [0, 0, 1.4]), AGLToASL (_c vectorAdd [0, 0, 1.4])]) then { _s = _s - 15; };
            };
            // v8.669 BACAK ORTASI GIZLI (yol haritasi madde 4 / 6): kosu yolunun orta noktasi da dusman gozunden arazi / nesneyle kesiliyorsa (olu arazi) +15; sicrama acikta gecen sure azalir
            if (missionNamespace getVariable ["lambs_danger_cekilBacakYenile", true]) then {
                private _mASL = AGLToASL [((_o select 0) + (_c select 0)) / 2, ((_o select 1) + (_c select 1)) / 2, 1.0];
                if (terrainIntersectASL [_eASL, _mASL] || {lineIntersects [_eASL, _mASL, objNull, objNull]}) then { _s = _s + 15; };
            };
            if ((_c distance2D _targetPos) < (_o distance2D _targetPos)) then { _s = _s - 40; };
            if (_s > _bestS) then { _bestS = _s; _best = _c; };
        } forEach [0, 25, -25, 50, -50, 75, -75];
    } forEach [1, 0.7, 1.3];
    _best
};
// v8.674 AVANTAJLI YER (kullanici: 'araziye gore avantajli yer analiz edilsin, koy / ev barindiran bolgeler avantajli sayilsin'; RPT 8f8a8871 'retreat avantajli pozisyonu ele gecirmiyor'): geri cekilme
//   yalniz 'dusmandan uzaga' degil, fnc_avantajliYer ile secilen yere (yukseklik + gizlilik + koy / ev kumesi + gizli gidis yolu) yonelir; yer yoksa eski yon (tehdidin tersi).
private _yer = [];
if (missionNamespace getVariable ["lambs_danger_avantajliYer", true]) then { _yer = [_leaderPos, _targetPos, -1, "GERI"] call FUNC(avantajliYer); };
private _yonK = {
    params ["_o"];
    if (_yer isNotEqualTo [] && {(_o distance2D (_yer select 0)) > 25}) then { _o getDir (_yer select 0) } else { _threatDir }
};
private _wp1 = [_leaderPos, [_leaderPos] call _yonK] call _wpSec;
private _wp2 = [_wp1, [_wp1] call _yonK] call _wpSec;
private _wp3 = [_wp2, [_wp2] call _yonK] call _wpSec;
if (_yer isNotEqualTo [] && {(_wp2 distance2D (_yer select 0)) <= (_adimBoy * 1.6)}) then { _wp3 = _yer select 0; };   // son bacak dogrudan avantajli yer
// v8.756 GERI CEKILME WP'LERINI SIPERE OTURT (kullanici: '1 yap'): R (12 m) icinde sert nesnenin tehdide gore ARKASI gizli + mermi durdurucu ise WP oraya kayar (tehdide yaklasma <= 3 m); avantajli yer korunur
private _snapGeri = {
    params ["_w"];
    if (_yer isNotEqualTo [] && {_w isEqualTo (_yer select 0)}) exitWith { _w };
    private _snR = ((missionNamespace getVariable ["lambs_danger_bndSiperSnapM", 12]) max 4) min 25;
    private _sn = [_w, _targetPos, _snR, { params ["_c"]; (_c distance2D _targetPos) >= ((_w) distance2D _targetPos) - 3 }] call FUNC(siperSnap);
    private _sy = missionNamespace getVariable ["lambs_danger_snapSay", createHashMap];
    missionNamespace setVariable ["lambs_danger_snapSay", _sy];
    _sy set ["geri_aranan", (_sy getOrDefault ["geri_aranan", 0]) + 1];
    if (_sn isEqualTo []) exitWith { _w };
    _sy set ["geri_bulunan", (_sy getOrDefault ["geri_bulunan", 0]) + 1];
    private _ln = missionNamespace getVariable ["lambs_danger_snapLogN", 0];
    if (_ln < 40) then { missionNamespace setVariable ["lambs_danger_snapLogN", _ln + 1]; diag_log format ["[SIPER-SNAP] geri cekilme | %1 | WP %2 m kaydirildi", groupId _group, round (_w distance2D _sn)]; };
    _sn
};
_wp1 = [_wp1] call _snapGeri;
_wp2 = [_wp2] call _snapGeri;
_wp3 = [_wp3] call _snapGeri;
_wp1 = [_wp1, _leaderPos] call _suKontrol;
_wp2 = [_wp2, _wp1] call _suKontrol;
_wp3 = [_wp3, _wp2] call _suKontrol;
private _wps = [_wp1, _wp2, _wp3, _wp3];

private _baslangic = time;
_group setVariable [QGVAR(isRetreating), true];
_group setVariable [QGVAR(retSifirArd), 0];
_group setVariable [QGVAR(retDurgunArd), 0];
// LAMBS taban "sympathetic assault / Advance" tepkileri retreat emrini eziyordu (RPT: RET sirasinda "TACTICS ASSAULT (... with 2 units)").
// Retreat boyunca grup LAMBS reaksiyonlarina kapatilir (disableGroupAI); bitisinde / valfte ESKI degere donulur.
_group setVariable [QGVAR(retreatEskiDGA), _group getVariable [QGVAR(disableGroupAI), false]];
_group setVariable [QGVAR(disableGroupAI), true];
// RPT (11:53): disableGroupAI = true iken bile retreat sirasinda LAMBS "TACTICS FLANK", gestureGo, "OnYourFeet" ve "Group Suppress (Move)"
// gorevi calisti (vardi:0/7). Grup bayragi FSM'in birim duzeyindeki tepkilerini durdurmuyor -> BIRIM DUZEYI bayrak: lambs_danger_disableAI
// (LAMBS API: o birimde Danger FSM tamamen kapali). Retreat bitince / guvenlik valfinde birim basina ESKI deger geri verilir.
{
    _x setVariable [QGVAR(retreatEskiDAI), _x getVariable [QGVAR(disableAI), false]];
    _x setVariable [QGVAR(disableAI), true];
} forEach (units _group);
_group setVariable [QGVAR(isExecutingTactic), true];
_group setVariable [QGVAR(retreatStartTime), _baslangic];

// ---------------------------------------------------------------------------
// GUVENLIK VALFI — sadece bu cekilmenin bayraklarini + AI kilitlerini temizler
// ---------------------------------------------------------------------------
[_group, _baslangic, time + 340] spawn {
    params ["_g", "_start", "_limit"];
    waitUntil { time > _limit || {isNull _g} };
    if (!isNull _g && {((_g getVariable [QGVAR(retreatStartTime), -1]) isEqualTo _start)}) then {
        if (_g getVariable [QGVAR(isRetreating), false]) then {
            _g setVariable [QGVAR(isRetreating), nil];
            _g setVariable [QGVAR(disableGroupAI), [nil, true] select (_g getVariable [QGVAR(retreatEskiDGA), false])];
            _g setVariable [QGVAR(retreatEskiDGA), nil];
            {
                _x setVariable [QGVAR(disableAI), [nil, true] select (_x getVariable [QGVAR(retreatEskiDAI), false])];
                _x setVariable [QGVAR(retreatEskiDAI), nil];
            } forEach (units _g);
            _g setVariable [QGVAR(isExecutingTactic), nil];
            _g setVariable [QGVAR(retreatEndTime), time];
            _g setSpeedMode "NORMAL";
            _g enableAttack true;
            {
                if (alive _x) then {
                    _x enableAI "PATH";
                    _x enableAI "MOVE";
                    _x enableAI "TARGET";
                    _x enableAI "AUTOTARGET";
                    _x enableAI "AUTOCOMBAT";
                    _x enableAI "COVER";
                    [_x] call FUNC(kosuFsmBirak);   // v8.811: kosu FSM kapamasini geri ac
                    _x enableAI "FSM";
                    _x setVariable [QGVAR(forceMove), nil];
                    _x setBehaviour (["AWARE", "COMBAT"] select ((_g getVariable [QGVAR(contact), 0]) > time));
                    _x allowFleeing 0;
                    _x setAnimSpeedCoef 1.0;
                    _x setUnitPos "AUTO";
                };
            } forEach (units _g);
            diag_log format ["[GERI-CEKILME-VALF] %1 guvenlik valfi temizledi", groupId _g];
        };
    };
};

// Tani icin BASLA / sicrama / TAMAM satirlari debug kapaliyken de RPT'ye yazilir
private _msgBasla = format [
    "[GERI-CEKILME-BASLA] %1 | tehdit:%2m | WP1:%3 WP2:%4 WP3:%5",
    groupId _group, round (_unit distance2D _targetPos), _wp1, _wp2, _wp3
];
diag_log _msgBasla;
[_group, "RetreatBasla", round (_unit distance2D _targetPos)] call FUNC(olayGonder);
if (EGVAR(main,debug_functions)) then {
    systemChat _msgBasla;
};

[_group, _unit, _targetPos, _wps, _baslangic, _wpSec, _suKontrol, _adimBoy, _yer] spawn {
    params ["_group", "_unit", "_targetPos", "_wps", "_baslangic", "_wpSec", "_suKontrol", "_adimBoy", ["_yer", []]];

    private _origCombat = combatMode _group;
    private _origBeh = behaviour (leader _group);   // v7.5b: bitince AWARE'de KALMASIN
    private _targetASL = AGLToASL _targetPos;

    // Eski kilitleri temizle: onceki Peel/Retreat PATH/MOVE/TARGET'i kapali birakmis olabilir
    {
        _x enableAI "PATH";
        _x enableAI "MOVE";
        _x enableAI "TARGET";
        _x enableAI "AUTOTARGET";
        _x enableAI "AUTOCOMBAT";
        _x enableAI "COVER";
        [_x] call FUNC(kosuFsmBirak);   // v8.811: kosu FSM kapamasini geri ac
        _x enableAI "FSM";
    } forEach (units _group);

    [_group, "FILE", "retreat", 2] call FUNC(formSet);
    _group setFormDir (_unit getDir _targetPos);
    _group setSpeedMode "FULL";
    _group enableAttack false;

    private _tumBirimler = (units _group) select {alive _x && {isNull objectParent _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {!(_x getVariable ["ACE_isUnconscious", false])}};   // v8.383: baygin asker geri cekilme takiminda sayilmaz

    // -----------------------------------------------------------------------
    // TAKIMLAR — ALPHA = maneuver + reserve (once sicrar), BRAVO = FSE (MG'ler, ortu atesi)
    // -----------------------------------------------------------------------
    private _takimlar = [_group] call FUNC(splitFireTeams);
    _takimlar params ["_fse", "_maneuver", "_reserve"];

    private _alpha = _reserve + _maneuver;
    private _bravo = +_fse;

    // Yedek: bir takim bos kalirsa (4 kisiden az vb.) ikiye bol
    if (_alpha isEqualTo [] || {_bravo isEqualTo []}) then {
        _alpha = [];
        _bravo = [];
        {
            if ((_forEachIndex % 2) isEqualTo 0) then {
                _alpha pushBack _x;
            } else {
                _bravo pushBack _x;
            };
        } forEach _tumBirimler;
    };

    // v7.5: "sadece lider cekiliyor, digerleri catismaya devam ediyor" duzeltmesi:
    //   - <= 4 asker: BOLME YOK, herkes birlikte (cift cift) cekilir (eskiden 3 kisilik grupta biri ates ediyordu)
    //   - > 4 asker: ortu takimi en fazla n/3 (MG'ler), geri kalan herkes sicrar
    private _nCek = count _tumBirimler;
    // v8.23 TOPLU KOSU: dusman >= cekilTopluM (180 m) ise etkili ates menzili disinda: kapsama takimi gereksiz, herkes BIRLIKTE kosar (dönüsümlü sicrama hizi yariya indiriyordu;
    //   RPT 17:41: dusman 271 m, 5 kisi, 4 sicrama / 64 sn, vardi 0/9). Yakin mesafede (< 180 m) ates-manevra sicramasi korunur.
    private _topluM = [_group, "cekilTopluM", 350] call FUNC(dk);
    private _topluKosu = (_unit distance2D _targetPos) >= _topluM;
    if (_topluKosu) then {
        diag_log format ["[GERI-CEKILME] %1 toplu kosu | dusman:%2 m >= %3 m | kapsama takimi yok, %4 kisi birlikte", groupId _group, round (_unit distance2D _targetPos), _topluM, _nCek];
    };
    // v8.386: 4 askerde de kapsama takimi (2 + 2); eskiden <= 4 askerde HERKES birlikte kosuyor, kapsama 0 + TARGET kapali = kimse karsilik vermiyordu (RPT 17:34:25 ALPHA:4 BRAVO:0)
    private _hizMod = ["NORMAL", "FULL"] select _topluKosu;   // yakin temasta (< cekilTopluM) NORMAL (tufek yukarda kosu), uzakta FULL (sprint)
    // v8.500q BUDDY TEAM GERI CEKILME (kullanici: '2 kisilik buddy takiminda biri ates etsin digeri hareket etsin; ikisi ayni anda hareket ve ates ediyor'): 2-3 askerde de (yakin temas < cekilTopluM) bolme acik: alfa SICRAR, bravo KAPSAR, sonra rol degisir.
    //   Eskiden <= 3 askerde bolme hic yoktu ('yedek bolme' bu satir yuzunden iptal oluyordu). Geri almak: lambs_danger_cekilKucukBolmeOff = true. Tek asker (1) ve uzak dusman (toplu kosu) degismedi.
    private _kucukBolme = !(missionNamespace getVariable ["lambs_danger_cekilKucukBolmeOff", false]);
    if (_nCek <= ([1, 3] select !_kucukBolme) || {_topluKosu}) then {
        _alpha = +_tumBirimler;
        _bravo = [];
    } else {
        private _bMax = ceil (_nCek / 3);
        if (count _bravo > _bMax) then {
            _alpha append (_bravo select [_bMax, count _bravo]);
            _bravo = _bravo select [0, _bMax];
        };
    };

    diag_log format [
        "[GERI-CEKILME] %1 takimlar | ALPHA:%2 BRAVO(FSE):%3 | toplam:%4",
        groupId _group, count _alpha, count _bravo, _nCek
    ];

    // Genel ayarlar: kacma YOK. forceMove burada TUM askerlere konmaz (ates altinda siper
    // alamiyorlardi); sadece HAREKET EDERKEN konur (_sicra icinde), varinca kalkar.
    {
        _x allowFleeing 0;
        _x setBehaviour "COMBAT";   // hareket etmeyen/ortu veren AWARE'de ayakta durmasin; kosarken _sicra AWARE yapar
        _x setAnimSpeedCoef 1.15;
        _x forceSpeed -1;
    } forEach _tumBirimler;

    // v8.386: bastirma atesi YALNIZ hat acikken (duvar / bina / kaya FIRE LOD hatti kesiyorsa emir verilmez; kapsama askeri yine COMBAT + TARGET acik, gordugunu vurur)
    private _bastir = {
        params ["_u", "_asl"];
        if ([_u, ASLToAGL _asl] call FUNC(atesHatiAcik)) then { [_u, _asl] call EFUNC(main,doSuppress); };
    };

    // Buddy ciftleri (2'li, en guclu + en zayif); fonksiyon yoksa takim tek grup sayilir
    private _pairFn = missionNamespace getVariable ["lambs_danger_fnc_buddyPairs", {[_this select 0]}];

    // -----------------------------------------------------------------------
    // SICRAMA — kapsama takimi ates eder, hareket eden takim 2'li CIFTLER halinde kosar
    // -----------------------------------------------------------------------
    private _sicra = {
        params ["_grup", "_hareketEdenler", "_kapsama", "_wp", "_hedefASL", "_no"];
        // HAREKET ARBITRAJI: retreat'e katilan herkes taktik kilidinde (diger watchdog'lar hareket emri vermez)
        { if (alive _x) then { _x setVariable [QGVAR(taktikKilit), time + 32]; }; } forEach (units _grup);

        diag_log format [
            "[GERI-CEKILME] %1 sicrama %2 | hareket:%3 kapsama:%4",
            groupId _grup, _no, count _hareketEdenler, count _kapsama
        ];

        // v8.10: sis perdesi sadece basta degil, tek numarali sicramalarda da tazelenir (cooldown 30 sn korur)
        if (_no > 1 && {(_no % 2) isEqualTo 1}) then {
            [_grup, ASLToAGL _hedefASL] spawn {
                params ["_g", "_tp"];
                [_g, _tp, "BREAK_CONTACT"] call (missionNamespace getVariable ["lambs_danger_fnc_tacticalSmoke", {false}]);
            };
        };

        // 1) Kapsama: hedef alanina baski atesi (kimse bos durmaz)
        {
            if (alive _x && {isNull objectParent _x}) then {
                // v8.6: kapsama veren (ozellikle LIDER) durdurulmazsa grup/gorev waypoint'ine yurur = dusmana dogru kosuyordu
                // (RPT 12:38: lider 13351->13311, digerleri 100 m geride). Once doStop, sonra ortu atesi.
                doStop _x;
                _x enableAI "TARGET";
                _x enableAI "AUTOTARGET";
                _x setBehaviour "COMBAT";
                _x setUnitPosWeak "MIDDLE";
                [_x, _hedefASL] call _bastir;
            };
        } forEach _kapsama;

        sleep 0.4;

        // 2) Hareket: 2'li BUDDY CIFTLERI — her cift ayni noktaya (ciftin icinde 3m), ciftler
        //    waypoint etrafinda 12m'e yayilir: kimse tek basina kosmaz, yigilma da yok
        private _varis = [];
        private _ciftler = [_hareketEdenler] call _pairFn;
        {
            private _cift = _x;
            private _ciftNokta = _wp getPos [random 12, random 360];
            if (surfaceIsWater _ciftNokta) then { _ciftNokta = _wp; };
            {
                if (alive _x && {isNull objectParent _x}) then {
                    _x forceSpeed -1;      // v8.29: LAMBS doAssaultSpeed (brainForced: ATTACK komutunda) lider icin forceSpeed 2-3 m/s birakir; her sicramada sifirla
                    _x setSpeedMode _hizMod;
                    _x enableAI "PATH";    // baska watchdog (komutan bekle vb.) PATH / MOVE kapatmis olabilir -> kosamazdi
                    _x enableAI "MOVE";
                    // v8.386 (kullanici: 'geri cekilirken silahlarini indirmesinler, karsilik vermeyecek duruma dusuyorlar'): eskiden TARGET / AUTOTARGET kapali + AWARE (indirilmis tufek) = kosarken hic ates yok.
                    //   Simdi TARGET / AUTOTARGET ACIK + COMBAT (tufek yukarda); AUTOCOMBAT / COVER kapali kalir (LAMBS / FSM siper-kacma reaksiyonu emri bozmasin).
                    _x enableAI "TARGET";
                    _x enableAI "AUTOTARGET";
                    _x disableAI "AUTOCOMBAT";
                    _x disableAI "COVER";
                    _x setBehaviour "COMBAT";
                    _x setVariable [QGVAR(forceMove), true];
                    _x setVariable [QEGVAR(main,currentTask), "Retreat/Bound", EGVAR(main,debug_functions)];
                    _x setUnitPos "UP";   // v8.22: SERT durus (zayif "UP" yetmedi: RPT 17:30 lider 2 dk boyunca PRONE surunerek ilerledi)
                    // v8.670 BIRINCIL SILAH (RPT c6c1f3e6: tek kalan lider durbunle yuruyordu, sonra Binocular -> PKM silah degisimi, 9 sn yerinde kaldi): elde durbun / roketatar / tabanca ise kosu oncesi birincil silaha gec (silahDegisimOff kapatir)
                    if (!(missionNamespace getVariable ["lambs_danger_silahDegisimOff", false]) && {(primaryWeapon _x) isNotEqualTo ""} && {(currentWeapon _x) isNotEqualTo (primaryWeapon _x)}) then { _x selectWeapon (primaryWeapon _x); };
                    _x setVariable [QGVAR(kacisTok), nil];   // v8.670: bireysel kacis (fnc_kacis) bu cekilmeyle ayni askere emir vermesin; kacis geri cagrilari belirtece bakar
                    private _p = _ciftNokta getPos [random 4, random 360];
                    if (surfaceIsWater _p) then { _p = _ciftNokta; };
                    // v8.816 BACAK KISALTMA (kullanici: 'retreat coz'; RPT 7ba225b8 v8.815: [GERI-CEKILME-IZ] kosucularin sicrama basindaki hedef mesafesi 32-151 m (ortanca ~92 m), 'mesafe kazanci -15 / +8 / +24 m', 'vardi 0/3' (sicrama penceresi en cok 26 sn x ~3.5 m/s = 91 m'e yetmiyor);
    //   WP lider konumundan hesaplaniyor ama manga uyeleri dagik: uzaktaki kosucu 100+ m kosup WP'ye yigiliyor (hatta dusmana dogru). Kural: kosucunun KENDI konumundan hedefe mesafe adim boyu x CBA retBacakCarpan'i (1.2; en az 30 m) asarsa hedef, kosucudan o yone o kadar uzakta bir ARA NOKTA olur (sonraki sicrama yeniden planlanir). CBA retBacakKap kapaliysa eski.
                    if (missionNamespace getVariable ["lambs_danger_retBacakKap", true]) then {
                        private _rp = getPosATL _x;
                        // v8.817 (RPT a8638e70: adim boyu 90 m -> tavan 108 m; 16 kosucu serisinde ilk ~20 sn'de katedilen mesafe ortanca 21 m, p75 38 m, en cok 81 m; varis 3 / 17): tavan ayrica retBacakMaxM (45 m) ile sinirli
                        private _kap = (((_adimBoy * (((missionNamespace getVariable ["lambs_danger_retBacakCarpan", 1.2]) max 0.8) min 2)) min ((missionNamespace getVariable ["lambs_danger_retBacakMaxM", 45]) max 25)) max 25);
                        if ((_rp distance2D _p) > _kap) then {
                            private _hp = _rp getPos [_kap, _rp getDir _p];
                            if (!surfaceIsWater _hp) then {
                                private _eskiM = round (_rp distance2D _p);
                                _p = _hp;
                                if ((missionNamespace getVariable ["lambs_danger_retBacakLogN", 0]) < 15) then {
                                    missionNamespace setVariable ["lambs_danger_retBacakLogN", (missionNamespace getVariable ["lambs_danger_retBacakLogN", 0]) + 1];
                                    diag_log format ["[RET-BACAK-KISALT] %1 | %2 | hedef %3 m -> %4 m (ara nokta; adim boyu %5 m)", groupId _grup, name _x, _eskiM, round _kap, round _adimBoy];
                                };
                            };
                        };
                    };
                    _varis pushBack [_x, _p, getPosATL _x, time, 0];
                    _x setVariable [QGVAR(retEmirT), time];   // v8.713: ters donus kaynak atfi (durumLog)
                    _x doMove _p;
                    [_x, 14] call FUNC(kosuFsm);   // v8.811: kosu suresince motor FSM'i kapali (MOVE + hiz 0 durgunlugu; lider haric; sicrama sonu / varista geri acilir)
                };
            } forEach _cift;
        } forEach _ciftler;
        // v8.677 EMIR EZME TANISI (RPT aa324317 Altis: 21 takilmanin 14'u 'ready:true + DoNotPlanFormation' = koşu emri IPTAL olmus, asker formasyon yerinde bos; Lythium'da ise ready:false + LEADER PLANNED; kimin ezdigi bilinmiyor):
        //   her sicramada koşucular 12 sn boyunca 0.5 sn aralikla izlenir; emir MOVE'dan cikinca / unitReady true / hedef modu 'Formation' olunca (ilk 1.5 sn sonrasi) BIR KEZ loglanir:
        //   birimin ve grubun lambs_danger_* degiskenlerinden SON 4 SN icinde dokunulmus (zaman damgasi) olanlar = suclu adaylar. Log: [GERI-CEKILME-EZME-TANI] (ilk 40).
        [_varis, _grup, _no] spawn {
            params ["_v", "_g", "_n"];
            private _t0 = time;
            private _gor = [];
            while {(time - _t0) < 12 && {!isNull _g}} do {
                sleep 0.5;
                {
                    private _b = _x select 0;
                    if (alive _b && {!(_b in _gor)} && {(lifeState _b) in ["HEALTHY", "INJURED"]} && {(time - _t0) > 1.5} && {(_b distance2D (_x select 1)) > 12}) then {
                        private _cmd = currentCommand _b;
                        private _rd = unitReady _b;
                        private _dm = (expectedDestination _b) select 1;
                        if (_cmd isNotEqualTo "MOVE" || {_rd} || {(_dm find "Formation") >= 0}) then {   // v8.787: 'LEADER PLANNED' artik 'ezilmis' SAYILMAZ (asagida aciklama)   // v8.680: lider icin 'LEADER PLANNED' NORMAL (kendi doMove emri bile boyle gorunur) -> yalniz lider olmayanda; v8.679: 'LEADER PLANNED' (doFollow / formasyon) de ezme sayilir (kendi doMove emri 'DoNotPlan' gosterir)
                            _gor pushBack _b;
                            if ((missionNamespace getVariable ["lambs_danger_retEzmeTaniN", 0]) < 40) then {
                                missionNamespace setVariable ["lambs_danger_retEzmeTaniN", (missionNamespace getVariable ["lambs_danger_retEzmeTaniN", 0]) + 1];
                                private _taze = {
                                    params ["_o"];
                                    ((allVariables _o) select { (_x find "lambs_danger_") == 0 }) apply { [_x, _o getVariable _x] } select { (_x select 1) isEqualType 0 && {abs ((_x select 1) - time) < 4} } apply { format ["%1=%2", (_x select 0) select [13], ((_x select 1) - time) toFixed 1] }
                                };
                                diag_log format [
                                    "[GERI-CEKILME-EZME-TANI] %1 | sicrama %2 | %3%4 | emir %5 sn sonra bozuldu: komut %6, ready %7, hedef modu %8, hiz %9 | hedefe %10 m | gorev %11 | AI PATH:%12 MOVE:%13 | birim taze degiskenler (zaman farki sn): %14 | grup taze degiskenler: %15 | lider hiz %16 km/sa",
                                    groupId _g, _n, name _b, ["", " (K)"] select (_b isEqualTo (leader _g)), (time - _t0) toFixed 1, _cmd, _rd, _dm, round (speed _b), round (_b distance2D (_x select 1)),
                                    _b getVariable [QEGVAR(main,currentTask), "-"], _b checkAIFeature "PATH", _b checkAIFeature "MOVE", [_b] call _taze, [_g] call _taze, round (speed (leader _g))
                                ];
                            };
                        };
                    };
                } forEach _v;
            };
        };
        // v8.545: sicrama ONCESI ortalama tehdit mesafesi (ilerleme olcusu: varis yerine GERCEK mesafe kazanci)
        private _dOnce = 0;
        { _dOnce = _dOnce + ((_x select 0) distance2D _targetPos); } forEach _varis;
        _dOnce = _dOnce / ((count _varis) max 1);

        // 3) Varisa kadar bekle (en fazla 16 sn, %75 vardiysa erken cik); sadece TAKILANA (3.5 sn ilerleyemeyen) emri tazele —
        //    her 3 sn'de doMove tekrari yol hesabini sifirlayip askeri yerinde tutuyordu
        private _t0 = time;
        // Pencere MESAFEYE gore: en uzaktaki hareket eden / ~3.5 m/s + 4 sn kalkis (yatis/comelmeden kalkma), 12..26 sn
        // (RPT 12:07: BRAVO 43-62 m uzaktan basladi, 12 sn yetmedi -> vardi 0/3 gorunuyordu)
        private _uzak = 0;
        { _uzak = _uzak max ((_x select 0) distance2D (_x select 1)); } forEach _varis;
        private _bitis = time + ((12 max ((_uzak / 3.5) + 4)) min 26);
        private _pinned = [];
        private _erken = [];
        private _maxHiz = 0;   // v8.685: sicrama boyunca kosucularin en yuksek hizi (km/sa) - 'hic kalkmadi' (durgun) sicramayi 'kalkti ama varamadi' sicramadan ayirir
        while {time < _bitis && {!isNull _grup}} do {
            { if (alive (_x select 0)) then { _maxHiz = _maxHiz max (abs (speed (_x select 0))); }; } forEach _varis;
            // v8.686 ILK SANIYELER IZI (kullanici: 'sonraki rpt'den sonra fixlediginde saglikli olur mu'; kok neden kanitsiz: kosucular ilk 10-25 sn komut MOVE / hiz 0 ile durdu): sicramanin ilk 20 sn'sinde her kosucu icin 1 sn'de bir
            //   hiz / animasyon / komut / hedef modu / durus / baski / unitReady / hedef (saldiri hedefi) / son ates / aktif tutucu degiskenler; en cok 160 satir. YALNIZ OLCUM.
            if ((time - _t0) <= 20 && {(missionNamespace getVariable ["lambs_danger_retIzN", 0]) < 160}) then {
                {
                    private _bI = _x select 0;
                    if (alive _bI && {!(_bI in _pinned)}) then {
                        missionNamespace setVariable ["lambs_danger_retIzN", (missionNamespace getVariable ["lambs_danger_retIzN", 0]) + 1];
                        private _atk = getAttackTarget _bI;
                        diag_log format ["[GERI-CEKILME-IZ] %1 sicrama %2 t+%3 | %4%5 | hiz %6 | anim %7 | komut %8 | hedef modu %9 | durus %10 / unitPos %11 | baski %12 | ready %13 | saldiri hedefi %14 | son ates %15 sn | tutucu: tk %16 hug %17 acikSiper %18 | hedefe %19 m",
                            groupId _grup, _no, round (time - _t0), name _bI, ["", " (K)"] select (_bI isEqualTo (leader _grup)), round (speed _bI), animationState _bI, currentCommand _bI, ((expectedDestination _bI) select 1), stance _bI, unitPos _bI,
                            (getSuppression _bI) toFixed 2, unitReady _bI, (if (isNull _atk) then {"-"} else {str (round (_bI distance2D _atk)) + " m"}), round (time - (_bI getVariable [QGVAR(sonAtisT), -999])),
                            (if (time < (_bI getVariable [QGVAR(taktikKilit), 0])) then {"1"} else {"0"}), (if ((time - (_bI getVariable [QGVAR(hugAt), -999])) < 8) then {"1"} else {"0"}), (if (!isNil {_bI getVariable QGVAR(acikSiperHedef)}) then {"1"} else {"0"}), round (_bI distance2D (_x select 1))];
                    };
                } forEach _varis;
            };
            // Baski >= 0.85: ezilen kosmaya devam etmez, forceMove birakilir -> FSM siper alir
            {
                private _b = _x select 0;
                if (alive _b && {!(_b in _pinned)} && {([_b] call FUNC(baskiSeviye)) >= 4}) then {
                    _pinned pushBack _b;
                    _b setVariable [QGVAR(forceMove), nil];
                    _b enableAI "AUTOCOMBAT";
                    _b enableAI "COVER";
                    _b setBehaviour "COMBAT";
                    _b setUnitPos "AUTO"; _b setUnitPosWeak "DOWN";
                };
            } forEach _varis;

            // Ezilen asker baski dusunce (< 0.5) kosuya geri doner
            {
                private _b = _x select 0;
                if (alive _b && {_b in _pinned} && {([_b] call FUNC(baskiSeviye)) < 4}) then {
                    _pinned = _pinned - [_b];
                    _b enableAI "TARGET";
                    _b enableAI "AUTOTARGET";
                    _b disableAI "AUTOCOMBAT";
                    _b disableAI "COVER";
                    _b setBehaviour "COMBAT";
                    _b setVariable [QGVAR(forceMove), true];
                    _b setUnitPos "UP";
                    _b setVariable [QGVAR(retEmirT), time];   // v8.713: ters donus kaynak atfi (durumLog)
                    _b doMove (_x select 1);
                    _x set [2, getPosATL _b];
                    _x set [3, time];
                };
            } forEach _varis;

            // v8.10 ERKEN VARIS: varan asker pencerenin sonunu AWARE / ayakta BEKLEMEZ (RPT 13:08: awarede beklerken oldu) -> hemen COMBAT, comelme, ortu atesi
            {
                private _b = _x select 0;
                if (alive _b && {!(_b in _erken)} && {!(_b in _pinned)} && {(_b distance2D (_x select 1)) <= 12}) then {
                    _erken pushBack _b;
                    _b setVariable [QGVAR(forceMove), nil];
                    _b enableAI "TARGET";
                    _b enableAI "AUTOTARGET";
                    _b enableAI "AUTOCOMBAT";
                    _b enableAI "COVER";
                    _b setBehaviour "COMBAT";
                    _b setUnitPos "AUTO"; _b setUnitPosWeak "MIDDLE";
                    doStop _b;
                    [_b, _hedefASL] call _bastir;
                };
            } forEach _varis;

            // v8.72 KOMUT EZME TESPITI (RPT bc841e2d: 40 TAKILI satirinin 32'sinde komut ATTACK + beh COMBAT, hedefe medyan 141 m -> baska bir sistem doMove'u ezip askeri
            //   ayakta durdurup ates ettiriyor; vardi 1/10, 3 dk'da dusman mesafesi 155 -> 96 -> 125 m = retreat mesafe kazanmiyordu). Kosan (varamamis, ezilmemis) askerde komut MOVE degilse
            //   ya da davranis COMBAT'a donduyse: AI bayraklari yeniden kapatilir, doStop + doMove (birim basina en fazla 2.5 sn'de bir, grup logu ilk 30 olay).
            {
                private _b = _x select 0;
                if (alive _b && {(lifeState _b) in ["HEALTHY", "INJURED"]} && {!(_b in _pinned)} && {(_b distance2D (_x select 1)) > 12} && {(time - (_b getVariable [QGVAR(retEzmeT), -999])) > 2.5} && {(time - _t0) > 1.5}) then {
                    private _kmt = currentCommand _b;
                    // v8.386: COMBAT artik bizim kendi davranisimiz (ezme sayilmaz); TARGET acikken motor ates ederken komutu ATTACK gosterebilir -> yalniz DURUYORSA (< 1 m/sn) ezme say
                    if (_kmt isNotEqualTo "MOVE" && {(_kmt isNotEqualTo "ATTACK") || {(speed _b) < 1}}) then {
                        _b setVariable [QGVAR(retEzmeT), time];
                        if (isNil "lambs_danger_retEzmeN") then { lambs_danger_retEzmeN = 0; };
                        if (lambs_danger_retEzmeN < 30) then {
                            lambs_danger_retEzmeN = lambs_danger_retEzmeN + 1;
                            diag_log format ["[GERI-CEKILME-EZME] %1 | %2 | komut:%3 beh:%4 | hedefe %5 m | TARGET:%6 AUTOTARGET:%7 -> yeniden MOVE", groupId _grup, name _b, _kmt, behaviour _b, round (_b distance2D (_x select 1)), _b checkAIFeature "TARGET", _b checkAIFeature "AUTOTARGET"];
                        };
                        // v8.807 KOSU PATLAMASI (RPT d03615e7: retreat kosucularinin %67'si duruyor, duranlarin 14 / 16'si ATTACK; lider 25 sn 'ATTACK -> yeniden MOVE' dongusunde aciktta kaldi: bu isleyici TARGET / AUTOTARGET'i her seferinde yeniden aciyordu):
        //   motor ATTACK ile durdurduysa hedef alma kisa sure (6 sn, art arda durmada +2 sn) kapatilir + hedef birakilir, tufek yukarda kalir (COMBAT); sure sonunda geri gelir. CBA lambs_danger_kosuPatlama kapaliysa eski davranis.
                        if ((_kmt isEqualTo "ATTACK") && {[_b, 6 + (2 * ((_b getVariable [QGVAR(retAtkN), 0]) min 3)), "retreat"] call FUNC(kosuPatlamasi)}) then {
                            _b setVariable [QGVAR(retAtkN), (_b getVariable [QGVAR(retAtkN), 0]) + 1];
                        } else {
                            _b enableAI "TARGET";
                            _b enableAI "AUTOTARGET";
                        };
                        _b disableAI "AUTOCOMBAT";
                        _b enableAI "PATH";
                        _b enableAI "MOVE";
                        _b setBehaviour "COMBAT";
                        _b setUnitPos "UP";
                        _b forceSpeed -1;
                        // v8.743 GITGEL (kullanici RPT b7ca8e16 14:26:57: 'eleman gitgel yapti'; [GERI-CEKILME-EZME-TANI] Blackburn / Jones 'emir 1.5 sn sonra bozuldu: komut ATTACK, hiz 16 / 7' = KOSARKEN motor ATTACK koydu; eskiden burada KOSULSUZ doStop -> kosan asker durup yeniden basliyor (MOVE -> STOP -> MOVE 1 sn, [EMIR-TERS-DONUS] kaynak:retEmir 18 / 90 dk)):
                        //   doStop yalniz asker gercekten DURUYORSA (< 3 km/sa); hareket halindeyse dogrudan doMove (komutu degistirir, yol hesabi + ayak ritmi kesilmez).
                        if ((speed _b) < 3) then { doStop _b; };
                        _b setVariable [QGVAR(retEmirT), time];   // v8.713: ters donus kaynak atfi (durumLog)
                        if (([_b, _x select 1, "retreat-ezme"] call FUNC(hareketKurtar)) < 0) then { _b doMove (_x select 1); };   // v8.818: ortak hareket kurtarma merdiveni (doMove'u kendisi verir)
                        [_b, _x select 1, _kmt] spawn FUNC(retDomoveTani);   // v8.809: motor doMove'u kabul etti mi? (0.7 sn sonra AI durumu + beklenen hedef)
                    };
                };
            } forEach _varis;

            // v8.818 MOVE-BOSTA (RPT 7ba225b8 + a8638e70: 59 doMove testinin %81'i < 2 km/sa; 25 KABUL'un 22'si duruyor; komut MOVE olunca yukaridaki ezme dali calismiyordu): komut MOVE ama asker duruyorsa (baslama gecikmesi 4 sn sonra)
            //   ortak hareket kurtarma merdiveni (en az 3.5 sn arayla adim artar; kosucu yurumeye baslarsa cagri kesilir).
            if (missionNamespace getVariable ["lambs_danger_hareketKurtar", true]) then {
                {
                    private _b = _x select 0;
                    if (alive _b && {(lifeState _b) in ["HEALTHY", "INJURED"]} && {!(_b in _pinned)} && {(time - _t0) > 3} && {(speed _b) < 1} && {(currentCommand _b) isEqualTo "MOVE"} && {(_b distance2D (_x select 1)) > 12}
                        && {(time - (_b getVariable [QGVAR(hkT), -999])) > 3.5} && {(time - (_b getVariable [QGVAR(retEzmeT), -999])) > 2.5}) then {
                        [_b, _x select 1, "retreat-idle", 4, 4] call FUNC(hareketKurtar);   // v8.825: adim 4'ten basla; sonraki cagri script kosu (RPT 62e4a6ff: adim 3 %25, adim 4 %43)   // adim 3'ten basla (RPT a049faa1: adim 1 yurudu 7 / 19, adim 3 7 / 12, adim 4 9 / 13)
                    };
                } forEach _varis;
            };

            // v8.680 EMIR KORUMASI (RPT 0e8cb384: haltKur / roleStation / noktaEleman vb. 10+ yerde gecikmeli 'doFollow' serbest birakmasi koşu emrini formasyon planina ('LEADER PLANNED' / 'Formation') ezebiliyor): LIDER OLMAYAN
            //   kosucunun hedef modu formasyona donduyse (ve yavassa) 1.5 sn'den once degil, birim basina 1.5 sn arayla emir doStop OLMADAN yeniden verilir (yol hesabini sifirlayan doStop yok). Log: [GERI-CEKILME-KORUMA] (ilk 20).
            {
                private _bR = _x select 0;
                if (alive _bR && {(lifeState _bR) in ["HEALTHY", "INJURED"]} && {!(_bR in _pinned)} && {_bR isNotEqualTo (leader _grup)} && {(time - _t0) > 1} && {(_bR distance2D (_x select 1)) > 12}
                    && {(time - (_bR getVariable [QGVAR(retReasT), -999])) > 4} && {(speed _bR) < 3}) then {
                    private _dmR = (expectedDestination _bR) select 1;
                    // v8.787 (RPT 1f3a00f8: Alpha 1-2 ilk sicramada 24 sn 'vardi 0/4', 4 kosucu da 'komut MOVE / hedef modu LEADER PLANNED / hiz 0 / ready false', baski 0; koruma 20 kez yeniden emir verdi):
                    //   doMove'dan 1 sn sonra mod 'DoNotPlan' -> 'LEADER PLANNED' olur = yol planlandi (emrin NORMAL gorunumu; v8.680 notu lider icin de ayni). 'LEADER' kosulu HER yavas kosucuyu 'ezilmis' sayip 1.5 sn'de bir doMove tekrarliyor,
                    //   her doMove yol hesabini SIFIRLIYOR (v8.674 notu) -> kosucu hic yola cikamiyor (geri cekilme varisi 14 RPT'de %0-50). Simdi yalniz GERCEK formasyon modu ('Formation') + en az 4 sn arayla.
                    if ((_dmR find "Formation") >= 0) then {
                        _bR setVariable [QGVAR(retReasT), time];
                        _bR enableAI "PATH";
                        _bR enableAI "MOVE";
                        _bR forceSpeed -1;
                        _bR setVariable [QGVAR(retEmirT), time];   // v8.713: ters donus kaynak atfi (durumLog)
                        _bR doMove (_x select 1);
                        if ((missionNamespace getVariable ["lambs_danger_retKorumaN", 0]) < 20) then {
                            missionNamespace setVariable ["lambs_danger_retKorumaN", (missionNamespace getVariable ["lambs_danger_retKorumaN", 0]) + 1];
                            diag_log format ["[GERI-CEKILME-KORUMA] %1 | %2 | hedef modu %3 (GERCEK formasyon modu) -> koşu emri yeniden | hedefe %4 m | hiz %5 km/sa", groupId _grup, name _bR, _dmR, round (_bR distance2D (_x select 1)), round (speed _bR)];
                        };
                    };
                };
            } forEach _varis;

            // Takilma tespiti: 3.5 sn'de < 1.5 m ilerleyen, hedefe uzak asker -> emri tazele; 2. takilmada dusmandan uzaga yeni nokta
            {
                private _b = _x select 0;
                if (alive _b && {(lifeState _b) in ["HEALTHY", "INJURED"]} && {!(_b in _pinned)} && {(_b distance2D (_x select 1)) > 12}) then {
                    if ((_b distance2D (_x select 2)) > 1.5) then {
                        _x set [2, getPosATL _b];
                        _x set [3, time];
                    } else {
                        // v8.679: hedef modu 'LEADER PLANNED' / 'Formation' = asker kendi doMove emrini degil lider / formasyon planini izliyor (emir ezilmis; yol hesabi gecikmesi DEGIL) -> 2.5 sn'de yeniden emir (yol hesabi sifirlama riski yok); diger durumlarda 7 sn
                        private _ezMod = (((expectedDestination _b) select 1) find "Formation") >= 0;   // v8.787: 'LEADER PLANNED' = normal planli doMove (ezilme DEGIL)
                        if ((time - (_x select 3)) > ([[7, 5] select (missionNamespace getVariable ["lambs_danger_hareketKurtar", true]), 2.5] select _ezMod)) then {   // v8.818: kurtarma merdiveni aciksa 7 -> 5 sn   // v8.674: 3.5 -> 7 sn (RPT 8f8a8871: ~5 sn baslama gecikmesi takilma sayiliyor, her 3.5 sn'de doMove tekrari yol hesabini sifirliyordu)
                            _x set [4, (_x select 4) + 1];
                            // v8.24 TAKILMA TANISI + KADEMELI MUDAHALE (RPT 17:52: lider STAND / MOVE / baski 0.00 ile 70 sn ayni yerde, gorev Retreat/Bound)
                            if (isNil "lambs_danger_retTakiliN") then { lambs_danger_retTakiliN = 0; };
                            if (lambs_danger_retTakiliN < 90) then {
                                lambs_danger_retTakiliN = lambs_danger_retTakiliN + 1;
                                private _enT = _b findNearestEnemy _b;
                                private _enMes = if (isNull _enT) then {"-"} else {str (round (_b distance2D _enT))};
                                private _enGor = if (isNull _enT) then {"-"} else {([_b, "VIEW", _enT] checkVisibility [eyePos _b, eyePos _enT]) toFixed 2};
                                diag_log format ["[GERI-CEKILME-TAKILI] %1 | %2%3 | hedefe %4 m | komut:%5 | hiz:%6 | stance:%7 | beh:%8 | ready:%9 | beklenen hedef:%10 | takilma:%11 | binada:%12 | yakin nesne:%13 | AI PATH:%14 MOVE:%15 ANIM:%16 FSM:%17 | v8.560 TANI: moveToFailed:%18 moveToCompleted:%19 anim:%20 baski:%21 en yakin dusman:%22 m gorunurluk:%23 | v8.670 TANI: silah:%24 (birincil %25) unitPos:%26 speedMode:%27 kacisTok:%28 forceMove:%29", groupId _grup, name _b, ["", " (K)"] select (_b isEqualTo (leader _grup)), round (_b distance2D (_x select 1)), currentCommand _b, round (speed _b), stance _b, behaviour _b, unitReady _b, expectedDestination _b, (_x select 4), round (insideBuilding _b * 100), count (nearestTerrainObjects [_b, ["BUILDING", "HOUSE", "WALL", "FENCE", "ROCK", "TREE"], 3, false, true]), _b checkAIFeature "PATH", _b checkAIFeature "MOVE", _b checkAIFeature "ANIM", _b checkAIFeature "FSM", moveToFailed _b, moveToCompleted _b, animationState _b, (getSuppression _b) toFixed 2,
                                    _enMes, _enGor, currentWeapon _b, primaryWeapon _b, unitPos _b, speedMode _b, !isNil {_b getVariable QGVAR(kacisTok)}, _b getVariable [QGVAR(forceMove), false]];
                            };
                            // v8.560: yol bulma BASARISIZ (moveToFailed) ise ayni noktayi tekrar tekrar emretmek anlamsiz: ilk takilmada hemen dusmandan uzaga yeni nokta (doStop YOK, komut sifirlanmaz)
                            if (moveToFailed _b && {(_x select 4) < 2}) then {
                                private _npF = (getPosATL _b) getPos [15 + random 10, (_hedefASL getDir (getPosATL _b)) + ((random 60) - 30)];
                                if (!surfaceIsWater _npF) then { _x set [1, _npF]; };
                                if (isNil "lambs_danger_retYolHataN") then { lambs_danger_retYolHataN = 0; };
                                lambs_danger_retYolHataN = lambs_danger_retYolHataN + 1;
                                if (lambs_danger_retYolHataN <= 20) then { diag_log format ["[GERI-CEKILME-YOLHATA] %1 | %2 | moveToFailed -> yeni nokta %3 m | toplam %4", groupId _grup, name _b, round (_b distance2D (_x select 1)), lambs_danger_retYolHataN]; };
                            };
                            // v8.670: takilmada elde durbun / baska silah varsa birincile don (silah degisimi animasyonu yurumeyi bekletiyordu)
                            if (!(missionNamespace getVariable ["lambs_danger_silahDegisimOff", false]) && {(primaryWeapon _b) isNotEqualTo ""} && {(currentWeapon _b) isNotEqualTo (primaryWeapon _b)}) then { _b selectWeapon (primaryWeapon _b); };
                            // v8.671 KOSU MODU (RPT 04a53ab5: 5 asker COMBAT + hedef alma acik iken 17-25 sn MOVE komutuyla STAND / hiz 0 kaldi, baski 0, dusman gorunurlugu 0, doStop + yeni doMove bile islemedi; bu sirada 3 asker vuruldu):
                            //   ilk takilmada (baski < 0.3) o asker eski kosu moduna alinir: AWARE + TARGET / AUTOTARGET kapali (motorun 'hedefe dur / nisan al' alt durumu devre disi); sicrama sonunda (4) COMBAT + hedef alma geri verilir.
                            //   v8.674: VARSAYILAN KAPALI (RPT 8f8a8871: takilma tespiti her sicramanin ~5. sn'sinde TUM kosucularda tetiklendi = normal baslama gecikmesi; 5 askeri AWARE + hedef alma kapali yapti -> 'nisan alip karsilik vermiyorlar'). Acmak: lambs_danger_cekilKosuModu = true.
                            if ((_x select 4) >= 1 && {([_b] call FUNC(baskiSeviye)) < 2} && {missionNamespace getVariable ["lambs_danger_cekilKosuModu", false]} && {!(_b getVariable [QGVAR(retKosuModu), false])}) then {
                                _b setVariable [QGVAR(retKosuModu), true];
                                _b disableAI "TARGET";
                                _b disableAI "AUTOTARGET";
                                _b setBehaviour "AWARE";
                                if (isNil "lambs_danger_retKosuN") then { lambs_danger_retKosuN = 0; };
                                lambs_danger_retKosuN = lambs_danger_retKosuN + 1;
                                if (lambs_danger_retKosuN <= 20) then { diag_log format ["[GERI-CEKILME-KOSU-MODU] %1 | %2 | takilma %3 -> AWARE + hedef alma kapali (kosu modu) | hedefe %4 m", groupId _grup, name _b, _x select 4, round (_b distance2D (_x select 1))]; };
                            };
                            // her takilmada hareket bayraklari yeniden acilir
                            _b enableAI "PATH";
                            _b enableAI "MOVE";
                            _b enableAI "ANIM";
                            _b setUnitPos "UP";
                            _b setSpeedMode _hizMod;
                            _b forceSpeed -1;
                            if ((_x select 4) >= 2) then {
                                // 2. takilma: dusmandan uzaga yeni nokta (18-26 m); once DOSTOP ile komut sifirlanir
                                private _np = (getPosATL _b) getPos [18 + random 8, (_hedefASL getDir (getPosATL _b)) + ((random 50) - 25)];
                                if (!surfaceIsWater _np) then { _x set [1, _np]; };
                                _x set [4, 0];
                                doStop _b;
                                sleep 0.3;
                            };
                            _b setVariable [QGVAR(retEmirT), time];   // v8.713: ters donus kaynak atfi (durumLog)
                            private _kmtT = currentCommand _b;
                            if (([_b, _x select 1, "retreat-takili"] call FUNC(hareketKurtar)) < 0) then { _b doMove (_x select 1); };   // v8.818: ortak hareket kurtarma merdiveni
                            [_b, _x select 1, "TAKILI-" + _kmtT] spawn FUNC(retDomoveTani);   // v8.810: MOVE + hiz 0 durgunlugu (RPT 1366df8e: duranlarin %84'u MOVE / idle) icin de motor doMove'u kabul etti mi?
                            _x set [3, time];
                        };
                    };
                };
            } forEach _varis;

            private _vardi = _varis select {((alive (_x select 0)) && {(lifeState (_x select 0)) in ["HEALTHY", "INJURED"]}) && {((_x select 0) distance2D (_x select 1)) <= 12}};
            private _canli = _varis select {(alive (_x select 0)) && {(lifeState (_x select 0)) in ["HEALTHY", "INJURED"]}};
            private _gelmeyen = _canli select {
                !((_x select 0) in _pinned)
                && {((_x select 0) distance2D (_x select 1)) > 12}
            };
            // v8.8: kalan herkes baski altinda yere yapistiysa (ezilen) pencerenin sonunu BEKLEME (RPT 12:53: 22-26 sn bosa gidiyordu); sonraki sicrama baslar
            if (_gelmeyen isEqualTo [] && {(time - _t0) >= 6 || {(_pinned select {alive _x}) isEqualTo []}}) exitWith {};
            if ((time - _t0) >= 3 && {_canli isNotEqualTo []} && {(count _vardi) >= ((count _canli) * 0.6)}) exitWith {};
            sleep 1;
        };

        // v8.380 ILERLEME TAKIBI (RPT 05:02: Alpha 1-1 PEEL ile 4 dk / 8 sicrama, her sicramada vardi 0/6; dusman 300 m'de, grup yerinde -> 'engage atmiyorlar'): art arda 2 sicramada varan < %20 ise cekilme birakilir
        private _vardiSay = count (_varis select {((alive (_x select 0)) && {(lifeState (_x select 0)) in ["HEALTHY", "INJURED"]}) && {((_x select 0) distance2D (_x select 1)) <= 12}});
        // v8.568: sicrama sirasinda BAYGIN dusen (INCAPACITATED) askerler varis / mesafe / takilma olcumunden CIKARILDI (RPT a3a55579: TAKILI satirlarinin %43'u baygin askerdi -> '0 varis' ile cekilme erken bitiyordu)
        // v8.545 ILERLEME = varis VEYA gercek mesafe kazanci (RPT 14:21-15:07: 4 testte 'ilerleme yok (2 sicrama 0 varis)' ile cekilme 54 sn'de bitti; ormanda 12 m varis yaricapi tutmuyor, asker siperde durup mesafe kazaniyor)
        private _dSonra = 0;
        private _canliN = 0;
        { if ((alive (_x select 0)) && {(lifeState (_x select 0)) in ["HEALTHY", "INJURED"]}) then { _dSonra = _dSonra + ((_x select 0) distance2D _targetPos); _canliN = _canliN + 1; }; } forEach _varis;
        private _kazanc = if (_canliN > 0) then {(_dSonra / _canliN) - _dOnce} else {0};
        // v8.685 DURGUN SICRAMA (RPT aab64830: 3 kisilik cekilme, tum kosucular iki sicramanin ilk 10-25 sn'sinde komut MOVE / hiz 0 ile durdu, KORUMA 11 kez yeniden emir verdi; asker ~16:29:20'de (cekilme baslayali 23 sn) kosmaya basladi
        //   ama '2 sicrama 0 varis' kurali 16:29:29'da (27 sn) cekilmeyi BITIRDI = askerler kalkarken). Sicrama boyunca kimse 4 km/sa'i gecmediyse (durgun) 'ilerleme yok' sayilmaz: ayri sayac; 3 durgun sicramada yine biter (sonsuz bekleme yok).
        private _durgun = _maxHiz < 4;
        if (_canliN > 0 && {(_vardiSay * 5) < (count _varis)} && {_kazanc < 8} && {_durgun}) then {
            _grup setVariable [QGVAR(retDurgunArd), (_grup getVariable [QGVAR(retDurgunArd), 0]) + 1];
            if ((_grup getVariable [QGVAR(retDurgunArd), 0]) >= 3) then { _grup setVariable [QGVAR(retSifirArd), 2]; };
            diag_log format ["[GERI-CEKILME-DURGUN] %1 sicrama %2 | kosucular sicrama boyunca 4 km/sa'i gecmedi (en yuksek %3 km/sa) | durgun sicrama %4 / 3 | sayilmadi: ilerleme yok kurali", groupId _grup, _no, round _maxHiz, _grup getVariable [QGVAR(retDurgunArd), 0]];
        } else { if (_canliN > 0 && {(_vardiSay * 5) < (count _varis)} && {_kazanc < 8}) then {   // v8.670: kosucularin hepsi baygin / olduyse (_canliN 0) ilerleme yok DEGIL (RPT c6c1f3e6: tek kalan lider vuruldu, 2 sicrama 0/1, erken bitis)
            _grup setVariable [QGVAR(retSifirArd), (_grup getVariable [QGVAR(retSifirArd), 0]) + 1];
            _grup setVariable [QGVAR(retDurgunArd), 0];
        } else {
            _grup setVariable [QGVAR(retSifirArd), 0];
            _grup setVariable [QGVAR(retDurgunArd), 0];
        }; };

        // Sicrama sonucu (diagnostik): kac asker gercekten vardi
        diag_log format [
            "[GERI-CEKILME] %1 sicrama %2 sonuc | vardi:%3/%4 | ezilen:%5 | mesafe kazanci:%6 m",
            groupId _grup, _no,
            count (_varis select {((alive (_x select 0)) && {(lifeState (_x select 0)) in ["HEALTHY", "INJURED"]}) && {((_x select 0) distance2D (_x select 1)) <= 12}}),
            count _varis, count _pinned, round _kazanc
        ];

        // 4) Vardilar: siperde alcal, artik ortu atesi veren takima katilirlar
        {
            private _b = _x select 0;
            if (alive _b) then {
                _b setVariable [QGVAR(forceMove), nil];
                _b setVariable [QGVAR(retKosuModu), nil];   // v8.671: kosu modu sicrama sonunda biter
                [_b] call FUNC(kosuFsmBirak);   // v8.811: sicrama bitti: FSM geri
                _b enableAI "TARGET";
                _b enableAI "AUTOTARGET";
                _b enableAI "AUTOCOMBAT";
                _b enableAI "COVER";
                _b setBehaviour "COMBAT";   // vardi: siper al, AWARE'de ayakta durma
                _b setUnitPos "AUTO"; _b setUnitPosWeak "MIDDLE";
                // DOSTOP: varan asker kendi sicrama noktasinda KALIR (aksi halde formasyon slotuna, yani liderin eski konumuna,
                // geri yuruyordu = "geri git ileri git, ayni yolu tekrar gidiyorlar")
                if ((_b distance2D (_x select 1)) <= 12) then { [_b] call FUNC(kosuFsmBirak); doStop _b; };   // SADECE varanlar: varamayan durdurulursa hic ilerlemez (RPT: vardi 0/N, 40 sn'de lider kipirdamadi)
                [_b, _hedefASL] call _bastir;
            };
        } forEach _varis;
    };

    // SIS PERDESI (AYRI thread + fonksiyon yoksa sessizce atla: sis hatasi geri cekilmeyi durdurmasin)
    [_group, _targetPos] spawn {
        params ["_g", "_tp"];
        private _sisFn = missionNamespace getVariable ["lambs_danger_fnc_tacticalSmoke", {false}];
        [_g, _tp, "BREAK_CONTACT"] call _sisFn;
    };

    // -----------------------------------------------------------------------
    // BASKI KIRMA FAZI (v8.9): ates altinda (ort. baski >= esik) ve dusman >= 80 m ise ONCE siper al + karsi ates + sis,
    // baski dusunce (< 0.4) ya da sure dolunca (en fazla baskiKirmaMaxS) sicramalar baslar. Acikta kosmak olum (RPT 12:53: 7 -> 2 kisi).
    // -----------------------------------------------------------------------
    private _baskiEsik = [_group, "baskiKirmaEsik", 0.5] call FUNC(dk);
    private _baskiMaxS = [_group, "baskiKirmaMaxS", 14] call FUNC(dk);
    private _baskiOrt = {
        private _u = (units _group) select {alive _x && {isNull objectParent _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {!(_x getVariable ["ACE_isUnconscious", false])}};   // v8.383: baygin asker geri cekilme takiminda sayilmaz
        if (_u isEqualTo []) exitWith {0};
        private _t = 0;
        { _t = _t + (getSuppression _x); } forEach _u;
        _t / (count _u)
    };
    if ((call _baskiOrt) >= _baskiEsik && {((leader _group) distance2D _targetPos) >= 80}) then {
        diag_log format ["[GERI-CEKILME-SIPER] %1 | baski:%2 | esik:%3 | dusman:%4 m | once siper, sonra cekil", groupId _group, (call _baskiOrt) toFixed 2, _baskiEsik, round ((leader _group) distance2D _targetPos)];
        {
            if (alive _x && {isNull objectParent _x}) then {
                _x enableAI "TARGET";
                _x enableAI "AUTOTARGET";
                _x enableAI "AUTOCOMBAT";
                _x enableAI "COVER";
                [_x] call FUNC(kosuFsmBirak);   // v8.811: kosu FSM kapamasini geri ac
                _x enableAI "FSM";
                _x setBehaviour "COMBAT";
                _x setUnitPosWeak "DOWN";
                private _cv = [_x, _targetPos, 25, "ASCEND", 1, "OVERWATCH"] call EFUNC(main,findCover);
                if (_cv isNotEqualTo [] && {(_cv select 0) isNotEqualTo []}) then {
                    private _cp = (_cv select 0) select 0;
                    if (([_x] call FUNC(baskiSeviye)) < 4 && {(_x distance2D _cp) > 3}) then {
                        _x setVariable [QGVAR(forceMove), true];
                        _x setVariable [QGVAR(retEmirT), time];   // v8.713: ters donus kaynak atfi (durumLog)
                        _x doMove _cp;
                    };
                };
                [_x, _targetASL] call _bastir;
            };
        } forEach _tumBirimler;
        private _bk0 = time;
        waitUntil {
            sleep 0.5;
            ((time - _bk0) >= 4 && {(call _baskiOrt) < 0.4}) || {(time - _bk0) >= _baskiMaxS} || {isNull _group}
        };
        diag_log format ["[GERI-CEKILME-SIPER] %1 | baski kirma bitti: %2 sn, baski:%3", groupId _group, round (time - _bk0), (call _baskiOrt) toFixed 2];
        { _x setVariable [QGVAR(forceMove), nil]; } forEach _tumBirimler;
    };

    private _sira = if (_bravo isEqualTo []) then {
        [
            [_alpha, [], 0],
            [_alpha, [], 1],
            [_alpha, [], 2]
        ]
    } else {
        [
            [_alpha, _bravo, 0],
            [_bravo, _alpha, 1],
            [_alpha, _bravo, 2],
            [_bravo, _alpha, 3]
        ]
    };

    {
        _x params ["_hareket", "_kapsama", "_wpIdx"];
        if (isNull _group) exitWith {};
        if ((_hareket select {alive _x}) isEqualTo []) then { continue };
        if ((_group getVariable [QGVAR(retSifirArd), 0]) >= 2) exitWith {};   // v8.380: ilerleme yok -> kalan sicramalar atlanir
        // v8.669 BACAK YENILEME (yol haritasi madde 4 / 6): ilk bacak disindakiler eskiden BASLANGICTA bir kez planlaniyordu (dusman yon degistirse / yaklassa ya da ekip planlanan yere varamasa da ayni nokta).
        //   Simdi her bacak o andaki GERCEK durumdan yeniden secilir: baslangic = grubun (hareket + kapsama) dusmandan EN UZAK askeri (sicrama ekibi digerini GECER: leapfrog), yon = guncel dusmanin tersi,
        //   aday puani ayni _wpSec (siper / gorus kesilmesi / bina / yaklasma) + yeni 'bacak ortasi dusman gozunden gizli' (+15). Dusman bilinmiyorsa planlanan nokta kullanilir. CBA lambs_danger_cekilBacakYenile.
        private _wpL = _wps select _wpIdx;
        if (_wpIdx >= 1 && {missionNamespace getVariable ["lambs_danger_cekilBacakYenile", true]}) then {
            private _hmY = _hareket select {alive _x};
            private _tumY = (_hmY + (_kapsama select {alive _x}));
            private _d0u = _hmY select 0;
            private _dusY = _d0u findNearestEnemy _d0u;
            if (!isNull _dusY && {alive _dusY} && {(_d0u knowsAbout _dusY) >= (["SEZILDI"] call FUNC(bilgiEsik))}) then {
                private _tpY = getPosATL _dusY;
                private _arkaY = _d0u;
                { if ((_x distance2D _tpY) > (_arkaY distance2D _tpY)) then { _arkaY = _x; }; } forEach _tumY;
                _targetPos = _tpY;
                _targetASL = AGLToASL _tpY;
                private _oY = getPosATL _arkaY;
                private _wpY = [_oY, if (_yer isNotEqualTo [] && {(_oY distance2D (_yer select 0)) > 25}) then { _oY getDir (_yer select 0) } else { _tpY getDir _oY }] call _wpSec;   // v8.674: avantajli yere dogru
                _wpY = [_wpY, _oY] call _suKontrol;
                if (_wpY isNotEqualTo [] && {!(surfaceIsWater _wpY)}) then {
                    diag_log format ["[GERI-CEKILME-BACAK] %1 | bacak %2 YENILENDI | dusman %3 m yon %4 | planlanan noktadan %5 m farkli", groupId _group, _wpIdx + 1, round (_oY distance2D _tpY), round (_tpY getDir _oY), round (_wpL distance2D _wpY)];
                    _wpL = _wpY;
                };
            };
        };
        [
            _group,
            _hareket select {alive _x},
            _kapsama select {alive _x},
            _wpL,
            _targetASL,
            _wpIdx + 1
        ] call _sicra;
    } forEach _sira;

    // -----------------------------------------------------------------------
    // EK SICRAMALAR (v8.6): sabit 4 sicrama ~90 m'de bitiyordu, dusman hala 120-160 m'deydi (RPT 12:39: 'tam olacakken duruyor').
    // Dusman guvenli mesafeye (cekilGuvenM) ulasana, temas kesilene, sure dolana ya da ek sicrama siniri bitene kadar surer.
    // -----------------------------------------------------------------------
    private _ekGuvenM = [_group, "cekilGuvenM", 450] call FUNC(dk);
    private _ekMax = [_group, "cekilEkSicrama", 9] call FUNC(dk);
    // v8.47: "retreat cok kisa" — sure siniri / gozlem-yok alt siniri doktrin anahtari (TASARIM)
    private _ekMaxS = [_group, "cekilMaxS", 300] call FUNC(dk);
    private _ekGozM = [_group, "cekilGozlemM", 280] call FUNC(dk);
    private _ekNo = 0;
    private _ekNeden = "";
    while {!isNull _group && {_ekNo < _ekMax} && {time < (_baslangic + _ekMaxS)}} do {
        private _canli = (units _group) select {alive _x && {isNull objectParent _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {!(_x getVariable ["ACE_isUnconscious", false])}};   // v8.383: baygin asker geri cekilme takiminda sayilmaz
        if (_canli isEqualTo []) exitWith {};
        private _ld = [leader _group, _canli select 0] select (isNull (leader _group) || {!alive (leader _group)});
        private _dus = _ld findNearestEnemy _ld;
        private _tp = [getPosATL _dus, _targetPos] select (isNull _dus);
        private _d = (getPosATL _ld) distance2D _tp;
        if (_d >= _ekGuvenM) exitWith { _ekNeden = "guvenli mesafe"; };
        if ((_group getVariable [QGVAR(retSifirArd), 0]) >= 2) then { _ekNeden = "ilerleme yok (2 sicrama 0 varis)"; };
        if ((_group getVariable [QGVAR(contact), 0]) <= time && {_d >= (_ekGozM * 0.7)}) then { if (_ekNeden isEqualTo "") then { _ekNeden = "temas kesildi"; }; };
        // v8.34 DOKTRIN (TC 3-21.76 Break Contact standardi, s. 8-11: "continues to move until the enemy cannot observe or place fire on them"):
        //   bitis kriteri GORUS: dusman biliniyor, >= 100 m (TASARIM: tufek etkili atis alt siniri) ve askerlerin >= %80'i dusmandan siperli (arazi / nesne) ise dur.
        //   Maliyet: ek sicrama basina asker sayisi kadar 2 isin sorgusu (~12-20), ihmal edilebilir.
        if (_ekNeden isEqualTo "" && {!isNull _dus} && {_d >= _ekGozM}) then {
            private _eEye = AGLToASL ((getPosATL _dus) vectorAdd [0, 0, 1.6]);
            private _gizliN = {
                private _uEye = AGLToASL ((getPosATL _x) vectorAdd [0, 0, 1.0]);
                terrainIntersectASL [_eEye, _uEye] || {lineIntersects [_eEye, _uEye, _dus, _x]}
            } count _canli;
            if (_gizliN >= (ceil (0.9 * (count _canli)))) then { _ekNeden = "gozlem yok"; };
        };
        if (_ekNeden isNotEqualTo "") exitWith {};
        _targetPos = _tp;
        _targetASL = AGLToASL _tp;
        // v8.14: ek sicrama GRUBUN ARKASINDAN olculur (en uzak asker) ve adim >= 35 m (RPT 13:09: lider onde oldugu icin nokta zaten askerlerin 12 m icindeydi,
        //   sicrama 1 sn'de "vardi 4/4" bitiyor, mesafe 101-103 m'de kaliyordu = retreat mesafe kazanmiyordu)
        private _arka = _ld;
        { if ((_x distance2D _tp) > (_arka distance2D _tp)) then { _arka = _x; }; } forEach _canli;
        _adimBoy = _adimBoy max 50;
        private _o = getPosATL _arka;
        private _wpE = [_o, if (_yer isNotEqualTo [] && {(_o distance2D (_yer select 0)) > 25}) then { _o getDir (_yer select 0) } else { _tp getDir _o }] call _wpSec;   // v8.674: avantajli yere dogru
        _wpE = [_wpE, _o] call _suKontrol;
        private _ciftMi = (_ekNo % 2) isEqualTo 0;
        private _hr = if (_bravo isEqualTo []) then {_alpha} else {[_bravo, _alpha] select _ciftMi};
        private _kp = if (_bravo isEqualTo []) then {[]} else {[_alpha, _bravo] select _ciftMi};
        _hr = _hr select {alive _x};
        if (_hr isEqualTo []) then { _hr = _canli; _kp = []; };
        _ekNo = _ekNo + 1;
        diag_log format ["[GERI-CEKILME-EK] %1 | ek sicrama %2/%3 | dusman:%4 m (guvenli:%5)", groupId _group, _ekNo, _ekMax, round _d, _ekGuvenM];
        [_group, _hr, _kp select {alive _x}, _wpE, _targetASL, (count _sira) + _ekNo] call _sicra;
    };

    // v8.34 DOKTRIN (TC 3-21.76 s. 8-14, adim 10: "consider changing the unit's direction of movement once contact is broken"; dusmanin izi surmesini / etkili dolayli ates getirmesini zorlastirir):
    //   temas koptu / dusman gozlem yapamiyor ise TEK BIR toplu ek sicrama, geri eksenden +-55 derece (TASARIM) sapma ile (en gizli aday _wpSec ile secilir).
    if (!isNull _group && {_ekNeden in ["temas kesildi", "gozlem yok"]} && {time < (_baslangic + _ekMaxS - 10)}) then {
        private _canliY = (units _group) select {alive _x && {isNull objectParent _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {!(_x getVariable ["ACE_isUnconscious", false])}};   // v8.383: baygin asker geri cekilme takiminda sayilmaz
        if ((count _canliY) >= 3) then {
            private _arkaY = _canliY select 0;
            { if ((_x distance2D _targetPos) > (_arkaY distance2D _targetPos)) then { _arkaY = _x; }; } forEach _canliY;
            private _oY = getPosATL _arkaY;
            private _yon = (_targetPos getDir _oY) + ([[55, -55], "cekilYan", [_group] call FUNC(birimId), true] call FUNC(rastgeleSec));
            private _wpY = [_oY, _yon] call _wpSec;
            _wpY = [_wpY, _oY] call _suKontrol;
            diag_log format ["[GERI-CEKILME-YON] %1 | neden:%2 | yon degistirme sicramasi (eksen %3 derece) | dusman son bilinen %4 m", groupId _group, _ekNeden, round (_yon - (_targetPos getDir _oY)), round (_oY distance2D _targetPos)];
            [_group, _canliY, [], _wpY, _targetASL, (count _sira) + _ekNo + 1] call _sicra;
        };
    };
    if (_ekNeden isNotEqualTo "") then {
        diag_log format ["[GERI-CEKILME-BITIS] %1 | neden:%2 | ek sicrama:%3 | sure:%4 sn", groupId _group, _ekNeden, _ekNo, round (time - _baslangic)];
    };

    // -----------------------------------------------------------------------
    // TEMIZLIK
    // -----------------------------------------------------------------------
    if (!isNull _group && {((_group getVariable [QGVAR(retreatStartTime), -1]) isEqualTo _baslangic)}) then {
        { _x setVariable [QGVAR(taktikKilit), nil]; } forEach (units _group);
        _group setVariable [QGVAR(isRetreating), nil];
        // v8.30 TOPLANMA (RPT 18:37: retreat biter bitmez LAMBS "TACTICS FLANK" ile hemen geri dondu): konsolidasyonS (45 sn) boyunca grup LAMBS grup taktigi KAPALI kalir,
        //   sonra eski degere doner (gercekte temas kesildikten sonra toparlanma: yeniden duzen, kayip / cephane sayimi)
        private _eskiDGAk = _group getVariable [QGVAR(retreatEskiDGA), false];
        private _konsS = [_group, "konsolidasyonS", 90] call FUNC(dk);
        if ((_ekNeden select [0, 9]) isEqualTo "ilerleme ") then { _konsS = _konsS min 15; };   // v8.380: cekilme ilerlemedi -> 90 sn hucumsuz bekleme yerine 15 sn
        if (_konsS > 0 && {({alive _x} count (units _group)) >= 2}) then {
            _group setVariable [QGVAR(disableGroupAI), true];
            _group setVariable [QGVAR(toparlanBitisT), time + _konsS + 10];   // v8.670: bilincli 'disableGroupAI' penceresi (fnc_saglik AI-KAPALI-SIZINTI yanlis alarmi vermesin)
            diag_log format ["[GERI-CEKILME-TOPLAN] %1 | %2 sn toparlanma: LAMBS grup taktigi kapali (hemen geri hucum yok)", groupId _group, _konsS];
            [_group, _eskiDGAk, _konsS] spawn {
                params ["_g", "_e", "_s"];
                sleep _s;
                // v8.34: toparlanma modulu (fnc_toparlan) calisiyorsa eski degeri O geri verir
                if (!isNull _g && {!(_g getVariable [QGVAR(isRetreating), false])} && {!(_g getVariable [QGVAR(isToparlan), false])}) then {
                    _g setVariable [QGVAR(disableGroupAI), [nil, true] select _e];
                    diag_log format ["[GERI-CEKILME-TOPLAN] %1 | toparlanma bitti, LAMBS grup taktigi geri acildi", groupId _g];
                };
            };
        } else {
            _group setVariable [QGVAR(disableGroupAI), [nil, true] select _eskiDGAk];
        };
        _group setVariable [QGVAR(retreatEskiDGA), nil];
        {
            _x setVariable [QGVAR(disableAI), [nil, true] select (_x getVariable [QGVAR(retreatEskiDAI), false])];
            _x setVariable [QGVAR(retreatEskiDAI), nil];
        } forEach (units _group);
        _group setVariable [QGVAR(isExecutingTactic), nil];
        _group setVariable [QGVAR(retreatEndTime), time];
        _group setSpeedMode "NORMAL";
        _group enableAttack true;
        [_group, _origCombat, "geri-cekilme-bitti"] call FUNC(cmSet);

        {
            if (alive _x) then {
                _x enableAI "PATH";
                _x enableAI "MOVE";
                _x enableAI "TARGET";
                _x enableAI "AUTOTARGET";
                _x enableAI "AUTOCOMBAT";
                _x enableAI "COVER";
                [_x] call FUNC(kosuFsmBirak);   // v8.811: kosu FSM kapamasini geri ac
                _x enableAI "FSM";
                _x setVariable [QGVAR(forceMove), nil];
                _x setVariable [QEGVAR(main,currentTask), nil, EGVAR(main,debug_functions)];
                // temas suruyorsa COMBAT (siper arar / yatar), degilse cekilme oncesi davranis
                _x setBehaviour ([_origBeh, "COMBAT"] select ((_group getVariable [QGVAR(contact), 0]) > time));
                _x allowFleeing 0;
                _x setAnimSpeedCoef 1.0;
                _x setUnitPos "AUTO";
                _x doWatch objNull;
                _x doFollow (leader _x);
            };
        } forEach (units _group);

        [_group, "RetreatBitti", ""] call FUNC(olayGonder);
        diag_log format ["[GERI-CEKILME-TAMAM] %1", groupId _group];
        // v8.34 DOKTRIN: toparlanma = consolidate and reorganize (TC 3-21.76 s. 8-9 / 8-10; fnc_toparlan). Baslarsa LAMBS grup taktigi eski degeri toparlanma bitince geri gelir.
        [_group, _targetPos, _eskiDGAk] call FUNC(toparlan);
    };
};

true
