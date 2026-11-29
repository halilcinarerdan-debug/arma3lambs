#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * SIPERE ZORLA (v8.510; kullanici: 'botlar ates etmekten cover alamiyor, catisma bitince kazanan taraf yeni cover aliyor; FSM cover istediginde onu sipere forceleyecek bir sistem, raycast destegiyle').
 * Neden: AI hedefi gorup ates ederken doMove / moveTo emrini ertelenir (ates 'dur' gibi davranir): fnc_doCover (LAMBS FSM 'cover') yalniz moveTo + yuruyus animasyonu veriyordu, asker catisma bitene kadar yerinde
 * ates edip siperi sonra aliyordu. Bu fonksiyon kisa (1.2 - 3.5 sn, RISK CARPANI ile) bir SIPERE ATILIS uygular:
 *   1) RAYCAST DOGRULAMA: (a) siper noktasi dusman gozunden GIZLI olmali (FIRE LOD hatti ya da arazi keser; durus yuksekligi 1.5 / 1.0 / 0.4), (b) askerden siper noktasina 0.6 m yukseklikte hat (GEOM) engelsiz
 *      (duvar / cit icinden gecilmez), (c) siper dusmana ilk konumdan >= 4 m daha yaklasmamali.
 *   2) ATILIS: hedef secimi (AUTOTARGET + TARGET) kapatilir (asker nisan alip durmaz); v8.512: zor durumda / oranla KOSARKEN BASTIRMA ATESI (hedef secimi acik, atis hatti acik sartiyla), forceSpeed -1, FULL hiz, ayakta (UP), doMove; varinca ya da 3.5 sn sonra HER DURUMDA geri acilir,
 *      varista durus (MIDDLE / DOWN) + dusmana bakis; ates serbest.
 *   RISK (v8.511): tehdit (bilinen dusman sayisi + agir silah / arac) x baski x mesafe -> 0-1; esik altinda (tek hafif dusman, yakin mesafe) atilis yok; sure 1.2 + 2.3 x risk. Mesafe 8 m 0, 25 m 0.6, 50 m+ 1.
 *   3) KORUMA: dusman <= 8 m (yakin dovus: fnc_yakinAtes ates etsin), asker forceMove / teslim / baygin, LAMBS gorevi / kal-bekle waypoint (fnc_senaryoKapi 'sabit'), 5 sn tekrar siniri.
 * Cagiranlar: fnc_doCover (FSM cover istegi; main), fnc_acikSiper (acikta kalan). Kapatma: lambs_danger_siperZorla = false.  Log: [SIPER-ZORLA] (ilk 40).
 *
 * Arguments:
 * 0: Asker <OBJECT>
 * 1: Siper noktasi (AGL) <ARRAY>
 * 2: Dusman <OBJECT> (opsiyonel; yoksa en yakin bilinen)
 * 3: Varis durusu "UP" / "MIDDLE" / "DOWN" <STRING> (opsiyonel, varsayilan MIDDLE)
 * 4: Risk esigini atla <BOOL> (v8.522; sarjor degistirme siperi icin true)
 *
 * Return Value: Atilis baslatildi mi <BOOL>
 * Public: No
*/

params [["_u", objNull, [objNull]], ["_pos", [], [[]]], ["_e", objNull, [objNull]], ["_ds", "MIDDLE", [""]], ["_riskAtla", false, [false]], ["_uzakIzin", false, [false]]];   // v8.649: 5. _uzakIzin (fnc_acikSiper: uzak siper 40 m'ye kadar atilisli)
if (!(missionNamespace getVariable ["lambs_danger_siperZorla", false])) exitWith {false};   // v8.852: varsayilan KAPALI (kullanici: sipere zorla atilis oldurtuyor / kotu gorunuyor)
if (isNull _u || {!alive _u} || {_pos isEqualTo []} || {!local _u} || {isPlayer _u} || {!isNull objectParent _u}) exitWith {false};
if ((lifeState _u) in ["INCAPACITATED", "UNCONSCIOUS"] || {captive _u} || {_u getVariable [QGVAR(teslim), false]} || {_u getVariable [QGVAR(forceMove), false]}) exitWith {false};
if (time < (_u getVariable [QGVAR(zorlaT), 0])) exitWith {false};
if ((_u getVariable [QGVAR(zorlaBitis), 0]) > time) exitWith {false};   // atilis suruyor
if ([group _u, "siperZorla", true] call FUNC(senaryoKapi)) exitWith {false};
if (isNull _e || {!alive _e}) then { _e = _u findNearestEnemy _u; };
if (isNull _e || {!alive _e}) exitWith {false};

private _uPos = getPosATL _u;
private _mes = _uPos distance2D _pos;
// v8.649 UZAK SIPER ATILISI (kullanici: 'altisteki gibi almiyorlar'; RPT aff9b168: [SIPER-OTUR] 'oturtulamadi: kalan 7.5-13.9 m, hiz 0' - siperUzaklik 3-4 iken atilis siniri 20 / siperUzaklik = 5-6.7 m: daha uzak siper secilince siperZorla HIC calismiyor, asker duz doMove'da dusmani gorup duruyordu): acikSiper'in sectigi siper (_uzakIzin) 40 m'ye kadar atilisla gidilir
private _lim = 20 / ((([_u, "siperUzaklik", 3] call FUNC(ayarTaraf)) max 1) min 4);
if (_uzakIzin) then { _lim = _lim max 40; };
// v8.849 (kullanici: 'sipere zorlama animasyonu adamlari oldurduyor, ya akici yap ya kapat'): atilis mesafe tavani CBA siperZorlaMaxM (0 = eski sinirlar)
private _maxZ = missionNamespace getVariable ["lambs_danger_siperZorlaMaxM", 10];
if (_maxZ > 0) then { _lim = _lim min _maxZ; };
if (_mes < 1.2 || {_mes > _lim}) exitWith {false};   // v8.513: 20 m / siperUzaklik (2) = 10 m
private _ed = _u distance2D _e;
if (_ed <= 8) exitWith {false};   // yakin dovus: kacma, ates et (fnc_yakinAtes)
if ((_pos distance2D _e) < (_ed - 4)) exitWith {false};   // dusmana 4 m'den fazla yaklastirmaz
if ((_pos distance2D _e) > (_ed + ([3, 10] select (([_u] call FUNC(baskiSeviye)) >= 3)))) exitWith {false};   // v8.521: geri siniri (git-gel): siper en fazla 3 m (ciddi baskida 10 m) daha uzak

// v8.511 RISK CARPANI (kullanici: 'risk carpani ekle, yakin mesafede bu sure kissin, tehdite gore; karsida 1 kisi varsa gerek yok'):
//   tehdit = bilinen (nearTargets 200 m) dusman sayisi + agir silah (arac x2, roketatar / MG x1.5) ; baz: 1 kisi 0 / 2 kisi 0.4 / 3 kisi 0.6 / 4+ 0.8; + baski x 0.4 (asker) ; x mesafe carpani
//   (8 m 0, 25 m 0.6, 50 m+ 1.0). risk < esik (CBA lambs_danger_zorlaRisk, 0.25) ise atilis YOK (dovus et); atilis suresi = 1.2 + 2.3 x risk (1.2 - 3.5 sn).
//   Tek dusman: yalniz ates ustunlugu kuruyorsa (asker baskisi >= 0.3 ya da grup >= 0.4) ya da dusman zirhli / agir silahliysa.
private _sideU = side group _u;
private _rolFn = missionNamespace getVariable ["lambs_danger_fnc_getUnitRole", {"RIFLE"}];
private _tehdit = 0;
private _agir = false;
{
    private _o = _x select 4;
    if (!isNull _o && {alive _o} && {((_x select 2) isNotEqualTo civilian)} && {(_sideU getFriend (_x select 2)) < 0.6}) then {
        if (_o isKindOf "CAManBase") then {
            private _r = [_o] call _rolFn;
            if (_r in ["MG", "AT", "MARKSMAN"] || {(secondaryWeapon _o) isNotEqualTo ""}) then { _tehdit = _tehdit + 1.5; _agir = true; } else { _tehdit = _tehdit + 1; };
        } else {
            if (!(_o isKindOf "StaticWeapon") || {true}) then { _tehdit = _tehdit + 2; _agir = true; };
        };
    };
} forEach (_u nearTargets 200);
private _bask = getSuppression _u;
// ATES USTUNLUGU: dusman bizi (asker ya da grubundan biri) bastiriyorsa = ates ustunlugu kuruyor (asker >= 0.3 / grup >= 0.4)
private _grupBask = selectMax ((units group _u) apply {if (alive _x) then {getSuppression _x} else {0}});
private _atesUst = (_bask >= 0.3) || {_grupBask >= 0.4};
private _baz = [0, 0.4, 0.6, 0.8] select ((round _tehdit) max 0 min 3);
if (_tehdit < 1.5 && {!_agir}) then { _baz = [0, 0.4] select _atesUst; };   // tek (hafif) dusman: ates ustunlugu kurmuyorsa risk yok; kuruyorsa 2 kisi gibi
private _mesF = ((((_ed - 8) / 42) max 0) min 1) * 0.4 + 0.6 * ((((_ed - 8) / 17) max 0) min 1);
_mesF = (_mesF min 1);
private _risk = (((_baz + (_bask * 0.4)) min 1) * _mesF) min 1;
if (_tehdit < 1.5 && {!_agir} && {!_atesUst}) then { _risk = 0; };   // 1 kisi ve ates ustunlugu kurmuyor (bastirmiyor): savas, kacma
if (!_riskAtla && {_risk < (missionNamespace getVariable ["lambs_danger_zorlaRisk", 0.25])}) exitWith {false};   // v8.522: _riskAtla (sarjor degistirme siperi): acikta reload tehlikeli, risk esigi aranmaz
private _sure = ((1.2 + (2.3 * _risk)) max ([0, 1.8] select _riskAtla)) max ([0, (((_mes / 5.5) + 0.8) min 8)] select _uzakIzin);   // v8.649: uzak sipere mesafeye gore sure (~5.5 m/sn + 0.8 sn, en cok 8 sn)

// RAYCAST (a): siper dusman gozunden gizli mi
private _eASL = eyePos _e;
private _pASL = AGLToASL [_pos select 0, _pos select 1, 0];
private _gizli = ([1.5, 1.0, 0.4] findIf {
    (lineIntersectsSurfaces [_eASL, _pASL vectorAdd [0, 0, _x], _e, _u, true, 1, "FIRE", "NONE"]) isNotEqualTo [] || {terrainIntersectASL [_eASL, _pASL vectorAdd [0, 0, _x]]}
}) > -1;
if (!_gizli) exitWith {false};
// RAYCAST (b): yol engelsiz mi (0.6 m yukseklikte GEOM)
private _uASL = (getPosASL _u) vectorAdd [0, 0, 0.6];
private _pATL = _pASL vectorAdd [0, 0, 0.6];
if ((lineIntersectsSurfaces [_uASL, _pATL, _u, objNull, true, 1, "GEOM", "NONE"]) isNotEqualTo []) exitWith {false};

_u setVariable [QGVAR(zorlaT), time + 5];
_u setVariable [QGVAR(zorlaBitis), time + _sure];
_u setVariable [QGVAR(taktikKilit), time + _sure];
// v8.512 KOSARKEN ATES ('b' sikki, fnc_atesHareket ile ayni olcu): ZOR DURUM (risk >= 0.6 ya da baski > 0.5) ya da CBA orani (lambs_danger_atesHareketOran) kadar sansla, atis hatti ACIKSA
//   hedef secimi kapatilmaz, hedefe BASTIRMA ATESI (doSuppressiveFire) verilerek kosulur (dusmanin nisanini bozar); aksi halde saf kosu (hedef secimi kapali).
//   Gercek atis sayisi atilisin basinda / sonunda mermi farkindan olculur ([KOSU-ATES] log + [ATES-HAREKET-OZET] 'b' sayaci).
private _ateseKos = false;
if ([_u, _e] call FUNC(atesHatiAcik) && {[_u, _e, "siperZorla"] call FUNC(baskiKapisi)}) then {
    _ateseKos = (_risk >= 0.6) || {_bask > 0.5} || {(["zorlaKosuAtes", [_u] call FUNC(birimId)] call FUNC(rastgele)) < (missionNamespace getVariable ["lambs_danger_atesHareketOran", 0.25])};
};
private _atVar = _u checkAIFeature "AUTOTARGET";
private _tVar = _u checkAIFeature "TARGET";
private _m0 = _u ammo (currentMuzzle _u);
if (_ateseKos && {([_u, _e] call FUNC(dostHatti))}) then { _ateseKos = false; };   // v8.825: hatta dost varsa kosarken bastirma yok
if (_ateseKos) then {
    _u doSuppressiveFire _e;
    // v8.517: RPT 13:36 [KOSU-ATES] kosarken atilan mermi: 0 -> doSuppressiveFire hareket halinde yutuluyor; kosu boyunca 0.45 sn'de bir forceWeaponFire (atis hatti acik, asker gercekten kosuyorsa) kisa seri
    [_u, _e, _sure] spawn {
        params ["_uu", "_ee", "_sr"];
        private _bit = time + _sr;
        while {alive _uu && {time < _bit}} do {
            sleep 0.45;
            if (isNull _ee || {!alive _ee}) exitWith {};
            if ((speed _uu) < 0.5) then { continue };
            if !([_uu, _ee] call FUNC(atesHatiAcik)) then { continue };
            private _mz = currentMuzzle _uu;
            if (_mz isEqualTo "" || {(_uu ammo _mz) <= 0}) then { continue };
            _uu doWatch _ee;
            _uu forceWeaponFire [_mz, currentWeaponMode _uu];
        };
    };
    if (!isNil "lambs_danger_atesHareketSay") then { lambs_danger_atesHareketSay set ["b_mod", (lambs_danger_atesHareketSay getOrDefault ["b_mod", 0]) + 1]; };
} else {
    if (_atVar) then { _u disableAI "AUTOTARGET"; };
    if (_tVar) then { _u disableAI "TARGET"; };
};
_u forceSpeed -1;
_u setSpeedMode "FULL";
// v8.849: ALCAK ATILIS (CBA siperZorlaAlcak, varsayilan acik): ayakta (UP) tam hiz kosu siluet verip olduruyordu; comelik kosu (MIDDLE) siluet kucuk, hiz biraz dusuk
_u setUnitPosWeak (["UP", "MIDDLE"] select (missionNamespace getVariable ["lambs_danger_siperZorlaAlcak", true]));
_u doMove _pos;
if ((missionNamespace getVariable ["lambs_danger_zorlaLogN", 0]) < 40) then {
    missionNamespace setVariable ["lambs_danger_zorlaLogN", (missionNamespace getVariable ["lambs_danger_zorlaLogN", 0]) + 1];
    diag_log format ["[SIPER-ZORLA] %1 | %2 | dusman %3 m | siper %4 m (raycast: gizli + yol acik) | varis durus %5 | RISK %6 (tehdit %7, baski %8) | %10 | sure %9 sn | xy %11 -> %12", groupId (group _u), name _u, round _ed, round _mes, _ds, _risk toFixed 2, _tehdit toFixed 1, _bask toFixed 2, _sure toFixed 1, ["saf kosu (hedef secimi kapali)", "KOSARKEN BASTIRMA ATESI"] select _ateseKos, (getPosATL _u) select [0, 2] apply { round _x }, _pos select [0, 2] apply { round _x }];
};
[{
    params ["_uu", "_pp"];
    !alive _uu || {(_uu distance2D _pp) < 1.2}
}, {
    params ["_uu", "_pp", "_dd", "_ee", "_a1", "_t1", "_ak", "_mm0"];
    if (alive _uu) then {
        if (((group _uu) getVariable [QGVAR(isRetreating), false]) || {(_uu getVariable [QGVAR(forceMove), false]) isEqualTo true}) exitWith { _uu setVariable [QGVAR(zorlaBitis), 0]; [_uu, "siperZorla"] call FUNC(retCakismaSay); };   // v8.806: retreat / kosucu basladiysa eski siper komutu (doMove cover, AI bayragi geri yukleme, siperTut, yumusakKay) retreat emrini ezmesin; retreat sonunda AI bayraklarini kendisi acar
        if (_a1) then { _uu enableAI "AUTOTARGET"; };
        if (_t1) then { _uu enableAI "TARGET"; };
        _uu setVariable [QGVAR(zorlaBitis), 0];
        _uu setUnitPosWeak _dd;
        [_uu] call FUNC(siperTut);   // v8.521: varinca siperde bekle (formasyon slotuna geri yuruyup git-gel yapmasin)
        // v8.638 SIPER NOKTASINA OTUR (kullanici: 'agac kenarlarina hala cok uzaklar'; varis toleransi 1.2 m: doMove bitince asker hedef noktaya (govdenin 0.15 m arkasi) kadar yaklasmadan duruyor): varista 0.15-1.6 m kalan mesafe 8 adimda yumusak kayarak hedef noktaya kapatilir
        [_uu, _pp] spawn FUNC(yumusakKay);
        if (_ak && {(missionNamespace getVariable ["lambs_danger_kosuAtesLogN", 0]) < 30}) then {
            missionNamespace setVariable ["lambs_danger_kosuAtesLogN", (missionNamespace getVariable ["lambs_danger_kosuAtesLogN", 0]) + 1];
            diag_log format ["[KOSU-ATES] %1 | %2 | kosarken atilan mermi: %3 (muzzle %4)", groupId (group _uu), name _uu, (_mm0 - (_uu ammo (currentMuzzle _uu))) max 0, currentMuzzle _uu];
        };
        if (!isNull _ee && {alive _ee}) then { _uu doWatch _ee; };
    };
}, [_u, _pos, _ds, _e, _atVar && {!_ateseKos}, _tVar && {!_ateseKos}, _ateseKos, _m0], _sure, {
    params ["_uu", "_pp", "_dd", "_ee", "_a1", "_t1", "_ak", "_mm0"];
    if (alive _uu) then {
        if (((group _uu) getVariable [QGVAR(isRetreating), false]) || {(_uu getVariable [QGVAR(forceMove), false]) isEqualTo true}) exitWith { _uu setVariable [QGVAR(zorlaBitis), 0]; [_uu, "siperZorla"] call FUNC(retCakismaSay); };   // v8.806: retreat / kosucu basladiysa eski siper komutu (doMove cover, AI bayragi geri yukleme, siperTut, yumusakKay) retreat emrini ezmesin; retreat sonunda AI bayraklarini kendisi acar
        if (_a1) then { _uu enableAI "AUTOTARGET"; };
        if (_t1) then { _uu enableAI "TARGET"; };
        _uu setVariable [QGVAR(zorlaBitis), 0];
        // v8.638 SURE DOLDU AMA SIPERE VARMADI: 9 m icindeyse kosuya 4 sn daha devam, varista noktaya otur (eskiden orada durup acikta kaliyordu)
        if ((_uu distance2D _pp) > 1.2 && {(_uu distance2D _pp) <= 25} && {(lifeState _uu) in ["HEALTHY", "INJURED"]}) then {   // v8.653: baygin asker kosturulmaz
            _uu forceSpeed -1;
            _uu setSpeedMode "FULL";
            _uu doMove _pp;
            [{ params ["_a", "_p"]; !alive _a || {(_a distance2D _p) < 1.2} }, {
                params ["_a", "_p"];
                if (alive _a) then {
                    [_a] call FUNC(siperTut);
                    [_a, _p] spawn FUNC(yumusakKay);
                };
            }, [_uu, _pp], 8, {}] call CBA_fnc_waitUntilAndExecute;
        };
    };
}] call CBA_fnc_waitUntilAndExecute;
true
