#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * Komutan Beyni v2 — rol agirlikli guc orani + zirh / MG / baski farkindaligi
 * + 6 faktorlu tehdit skoru (artik karara DAHIL) + NATO karar tablosu
 *
 * v2 degisiklikleri:
 *   - Dusman sayisi: grubun BILDIGI dusmanlar (knowsAbout) + 70m icindekiler
 *     (eski: 300m icindeki herkes = hile bilgisi)
 *   - Guc orani rol agirlikli: MG 2.0, nisanci 1.5, AT 1.4, tufekli 1.0, saglikci 0.6
 *   - Zirh farkindaligi: dusman Tank/APC varsa kendi AT sayisina gore karar
 *   - Dusman MG sayisi: 2+ MG acik arazide cepheden saldirmaz (FLANK)
 *   - Baski (getSuppression) ortalamasi: ezilen grup hareket etmez (HOLD)
 *   - Bina savunma avantaji
 *   - Tehdit skoru karar esiği olarak kullanilir
 *
 * Arguments:
 * 0: group <GROUP> or group leader <OBJECT>
 * 1: known enemy target <OBJECT> or position <ARRAY>
 *
 * Return Value:
 * Decision string <STRING>:
 *   "WITHDRAW" | "HOLD" | "DELAY" | "SUPPRESS_ASSAULT"
 *   | "FLANK" | "ASSAULT" | "BOUNDING" | "PEEL" | "EVADE_ARMOR" | "AT_ENGAGE"
 *
 * Debug HUD legend (systemChat):
 *   [CMD] <leader> [<own>v<enemy> P:<oran>] Cnt:Fir:Cas:Amm:Pos:Sup | THR:<score> | <decision> (<reason>)
 *
 * Example:
 * [bob, angryJoe] call lambs_danger_fnc_commanderAssess;
 *
 * Public: No
*/

params [
    ["_group", grpNull, [grpNull, objNull]],
    ["_target", objNull, [objNull, []]]
];

// ---------------------------------------------------------------------------
// Normalize ONCE — spam korumasi gruba yazmali, unite degil
// ---------------------------------------------------------------------------
if (_group isEqualType objNull) then {_group = group _group;};
if (isNull _group) exitWith {"BOUNDING"};
if ((units _group) isEqualTo []) exitWith {"BOUNDING"};

private _unit = leader _group;
// DOKTRIN PROFILI (fraksiyona gore ordu degerleri; GENEL = eski sabitler)
private _dkAssault = [_group, "assaultM", 45] call FUNC(dk);
private _dkCekilKayip = [_group, "cekilKayip", 0.4] call FUNC(dk);
private _dkPeelOran = [_group, "peelOran", 1.6] call FUNC(dk);
private _dkPeelKayip = [_group, "peelKayip", 0.1] call FUNC(dk);
private _dkKucuk = [_group, "kucukEkip", 3] call FUNC(dk);
private _dkYakin = [_group, "yakinM", 60] call FUNC(dk);
if (isNull _unit) exitWith {"BOUNDING"};

// Fonksiyon kayitli degilse (XEH_PREP eksik) hata vermeden her asker TUFEKLI sayilir
private _rolFn = missionNamespace getVariable ["lambs_danger_fnc_getUnitRole", {"RIFLE"}];
// AT: LAMBS bayraklariyla GERCEK anti-tank (AA / flare / AP launcher sayilmaz)
private _atFn = missionNamespace getVariable ["lambs_danger_fnc_isATUnit", {params ["_u"]; (secondaryWeapon _u) isNotEqualTo "" && {(_u ammo (secondaryWeapon _u)) > 0}}];

// ---------------------------------------------------------------------------
// HEDEF NORMALIZE
// ---------------------------------------------------------------------------
private _targetPos = _target call CBA_fnc_getPos;
if ((_targetPos select 2) > 6) then {_targetPos set [2, 0.5];};

// ---------------------------------------------------------------------------
// SPAM KORUMASI — ayni grup icin 3 sn icinde 2. kez karar verme
// ---------------------------------------------------------------------------
private _sonZaman = _group getVariable [QGVAR(cmdLastEval), 0];
if (time - _sonZaman < 3) exitWith {
    _group getVariable [QGVAR(cmdLastDecision), "BOUNDING"]
};
_group setVariable [QGVAR(cmdLastEval), time];

// ---------------------------------------------------------------------------
// Temel veriler
// ---------------------------------------------------------------------------
// v8.91 ETKIN GUC: bayilan / etkisiz (ACE) asker KAYIP sayilir (RPT e020cec6: IS ~23 kisinin ~%91'i etkisizdi ama komutan yalniz olenleri sayiyor -> kayip orani ~%26, cekilme esigi (%30) dolmuyordu).
//   _aliveUnits = canli (taban / silinen mantigi icin degismez); _etkin = canli VE bayilmamis (guc / kayip / baski hesabi).
private _aliveUnits = (units _group) select {alive _x};
private _etkin = _aliveUnits select {!((lifeState _x) in ["INCAPACITATED", "UNCONSCIOUS"]) && {!(_x getVariable ["ACE_isUnconscious", false])}};
private _ownCount = count _etkin;
if (_ownCount <= 0) exitWith {"WITHDRAW"};

private _mySide = side _unit;
private _distance = _unit distance2D _targetPos;

// ---------------------------------------------------------------------------
// DUSMAN TESPITI — grubun BILDIGI (knowsAbout) + 70m icindeki dusmanlar
// ---------------------------------------------------------------------------
private _nearAll = _unit nearEntities ["CAManBase", 350];
private _enemies = _nearAll select {
    alive _x
    && {((side _x) != civilian)}
    && {(_mySide getFriend (side _x)) < 0.6}
    && {(lifeState _x) isNotEqualTo "INCAPACITATED"}
    && {(lifeState _x) isNotEqualTo "UNCONSCIOUS"}
    && {!(_x getVariable ["ACE_isUnconscious", false])}   // v8.380: baygin dusman 'dusman sayisi'na girmez (RPT 05:04: 9 dusman sayiliyor, cogu yerde yatiyordu -> PEEL)
    // 70 m icindeki dusman da ancak az da olsa BILINIYORSA sayilir (eskiden duvar arkasini / gormedigi dusmani da sayiyordu = hile)
    && {((_group knowsAbout _x) >= (["KESIN"] call FUNC(bilgiEsik))) || {((_x distance2D _unit) < 70) && {(_group knowsAbout _x) >= (["SUPHE"] call FUNC(bilgiEsik))}}}
};

// Hedef objeyse ve listede yoksa ekle
if (_enemies isEqualTo [] && {_target isEqualType objNull} && {!isNull _target} && {alive _target} && {_target isKindOf "CAManBase"}) then {
    _enemies = [_target];
};

private _enemyCount = count _enemies;

// En yakin dusman mesafesi (hedef pozisyondan daha gercekci)
private _closest = _distance;
{
    private _d = _unit distance2D _x;
    if (_d < _closest) then {_closest = _d;};
} forEach _enemies;

// ---------------------------------------------------------------------------
// KENDI GUCU — rol agirlikli
// ---------------------------------------------------------------------------
private _ownPower = 0;
private _ownMg = 0;
private _ownAT = 0;
private _ownQT = 0;
{
    private _r = [_x] call _rolFn;
    _ownQT = _ownQT + ([_x] call FUNC(silahGucu));   // v8.552: silah kalitesi ortalamasi (savunma tercihi)
    // v8.541 SILAH GUCU: rol agirligi x silah carpani (otomatik / sarjor; fnc_silahGucu; CBA silahGucu)
    _ownPower = _ownPower + ((switch (_r) do {
        case "MG":       {2.0};
        case "MARKSMAN": {1.5};
        case "AT":       {1.4};
        case "MEDIC":    {0.6};
        default          {1.0};
    }) * ([_x] call FUNC(silahGucu)));
    if (_r isEqualTo "MG") then {_ownMg = _ownMg + 1;};
    if ([_x] call _atFn) then {_ownAT = _ownAT + 1;};
} forEach _etkin;

// ---------------------------------------------------------------------------
// DUSMAN GUCU — ilk 12 dusmanin rolu, fazlasi orantilanir
// ---------------------------------------------------------------------------
private _enemyPower = 0;
private _enemyMg = 0;
private _enemyAT = 0;
private _enemyQT = 0;
private _enemySample = if (_enemyCount > 12) then {_enemies select [0, 12]} else {_enemies};
{
    private _r = [_x, true] call _rolFn;
    _enemyQT = _enemyQT + ([_x] call FUNC(silahGucu));   // v8.552
    _enemyPower = _enemyPower + ((switch (_r) do {
        case "MG":       {2.0};
        case "MARKSMAN": {1.5};
        case "AT":       {1.4};
        case "MEDIC":    {0.6};
        default          {1.0};
    }) * ([_x] call FUNC(silahGucu)));
    if (_r isEqualTo "MG") then {_enemyMg = _enemyMg + 1;};
    if ([_x] call _atFn) then {_enemyAT = _enemyAT + 1;};
} forEach _enemySample;
if (_enemyCount > 12) then {
    _enemyPower = _enemyPower * (_enemyCount / 12);
};

// ---------------------------------------------------------------------------
// ZIRH — 450m icinde murettebatli dusman Tank / APC
// ---------------------------------------------------------------------------
private _armor = (_unit nearEntities [["Tank", "Wheeled_APC_F"], 450]) select {
    alive _x
    && {(_mySide getFriend (side _x)) < 0.6}
    && {((side _x) != civilian)}
    && {((_group knowsAbout _x) >= (["KESIN"] call FUNC(bilgiEsik))) || {(_x distance2D _unit) < 150}}
};
private _armorCount = count _armor;
private _armorDist = 9999;
{
    private _d = _unit distance2D _x;
    if (_d < _armorDist) then {_armorDist = _d;};
} forEach _armor;

// AT varsa zirh 3, yoksa 6 guc puani (AT'siz piyade zirha karsi cok zayif)
_enemyPower = _enemyPower + (_armorCount * ([6, 3] select (_ownAT > 0)));

private _pwrRatio = _enemyPower / (_ownPower max 0.5);

// ---------------------------------------------------------------------------
// FAKTOR 1 — GUC ORANI  (agirlik %22)
// ---------------------------------------------------------------------------
private _factorCount = linearConversion [0.5, 2.0, _pwrRatio, 0.2, 1.0, true];

// ---------------------------------------------------------------------------
// FAKTOR 2 — DUSMAN ATES GUCU  (agirlik %18)
// MG (kapasiteyle tespit) / launcher / zirh
// ---------------------------------------------------------------------------
private _firepower = _enemyMg + (_enemyAT * 1.5) + (_armorCount * 2);
private _factorFirepower = linearConversion [0, 3, _firepower, 0.2, 1.0, true];

// ---------------------------------------------------------------------------
// FAKTOR 3 — KENDI KAYIP  (agirlik %18)
// ---------------------------------------------------------------------------
private _initialCount = _group getVariable [QGVAR(cmdInitialCount), -1];
if (isNil "_initialCount") then { _initialCount = -1; };
if !(_initialCount isEqualType 0) then { _initialCount = -1; };

// Baslangic sayisi taban cizgisi: grup buyudu (takviye / birlesme) ya da temas bitti ve uzun suredir
// degerlendirme yok -> yeni taban (eski kayip sonsuza kadar WITHDRAW uretmesin)
if (_initialCount >= 0 && {(_ownCount > _initialCount) || {((time - _sonZaman) > 300) && {time > (_group getVariable [QGVAR(contact), 0])}}}) then {
    _initialCount = _ownCount;
    _group setVariable [QGVAR(cmdInitialCount), _initialCount];
};

if (_initialCount < 0) then {
    _initialCount = _ownCount;
    _group setVariable [QGVAR(cmdInitialCount), _initialCount];
};

// ZEUS / SILINEN / GRUPTAN AYRILAN birimler KAYIP SAYILMAZ (sadece OLEN birim kayiptir): taban sayiyi dusur
private _bilinenEski = _group getVariable [QGVAR(cmdKnown), []];
if !(_bilinenEski isEqualType []) then { _bilinenEski = []; };
private _silinen = 0;
{
    if (!(_x in _aliveUnits) && {isNull _x || {alive _x}}) then { _silinen = _silinen + 1; };
} forEach _bilinenEski;
if (_silinen > 0) then {
    _initialCount = (_initialCount - _silinen) max _ownCount;
    _group setVariable [QGVAR(cmdInitialCount), _initialCount];
    diag_log format ["[KAYIP-DUZELT] %1 | %2 birim silindi/ayrildi (olu degil): taban %3", groupId _group, _silinen, _initialCount];
};
_group setVariable [QGVAR(cmdKnown), +_aliveUnits];

private _lossRatio = 0;
if (_initialCount > 0) then {
    _lossRatio = (_initialCount - _ownCount) / _initialCount;
};
private _factorCasualty = linearConversion [0, 0.5, _lossRatio, 0, 1, true];

// ---------------------------------------------------------------------------
// FAKTOR 4 — KENDI MUHIMMAT  (agirlik %12)
// magazinesAmmo: TUM sarjorler (>1: el bombasi/roket/fume sayilmaz)
// ---------------------------------------------------------------------------
private _toplamMermi = 0;
{
    private _asker = _x;
    {
        _x params ["_magClass", "_ammoCount"];
        if (_ammoCount > 1) then {
            _toplamMermi = _toplamMermi + _ammoCount;
        };
    } forEach (magazinesAmmo _asker);
} forEach _etkin;

private _mermiPerKisi = _toplamMermi / (_ownCount max 1);

private _factorAmmo = switch (true) do {
    case (_mermiPerKisi < 10):  { 1.00 };
    case (_mermiPerKisi < 30):  { 0.85 };
    case (_mermiPerKisi < 60):  { 0.60 };
    case (_mermiPerKisi < 90):  { 0.40 };
    default                     { 0.20 };
};

// 0.0 = bitti, 1.0 = dolu
private _ammoOran = switch (true) do {
    case (_mermiPerKisi < 10):  { 0.05 };
    case (_mermiPerKisi < 30):  { 0.20 };
    case (_mermiPerKisi < 60):  { 0.50 };
    case (_mermiPerKisi < 90):  { 0.75 };
    default                     { 1.00 };
};

// ---------------------------------------------------------------------------
// FAKTOR 5 — POZISYON  (agirlik %15)
// ---------------------------------------------------------------------------
private _leaderPos = getPosATL _unit;
private _buildings = nearestTerrainObjects [
    _leaderPos,
    ["BUILDING", "HOUSE", "CHURCH", "FUELSTATION", "HOSPITAL"],
    50, false, true
];
private _trees = nearestTerrainObjects [
    _leaderPos, ["TREE", "SMALL TREE", "BUSH"], 30, false, true
];
private _isUrban  = (count _buildings) >= 8;
private _isForest = (count _trees) >= 12 && {!_isUrban};
private _isOpen   = !_isUrban && {!_isForest};
private _inBuilding = (insideBuilding _unit) > 0.5;

private _factorPosition = if (_isUrban) then {0.2} else {
    [0.8, 0.5] select (_isForest)
};

// ---------------------------------------------------------------------------
// FAKTOR 6 — BASKI  (agirlik %15)
// Grubun ortalama getSuppression degeri (0..1)
// ---------------------------------------------------------------------------
private _suppAvg = 0;
{ _suppAvg = _suppAvg + (getSuppression _x); } forEach _etkin;
_suppAvg = _suppAvg / _ownCount;
private _factorSupp = linearConversion [0, 0.8, _suppAvg, 0, 1, true];

// ---------------------------------------------------------------------------
// AGIRLIKLI TEHDIT SKORU — artik karara dahil (DELAY esigi)
// ---------------------------------------------------------------------------
private _threatScore =
    (_factorCount     * 0.22) +
    (_factorFirepower * 0.18) +
    (_factorCasualty  * 0.18) +
    (_factorAmmo      * 0.12) +
    (_factorPosition  * 0.15) +
    (_factorSupp      * 0.15);

// ---------------------------------------------------------------------------
// KONTROL: Dusman binada mi?
// ---------------------------------------------------------------------------
private _enemyInBuilding = false;
{
    if ((_x distance2D _targetPos) < 30) then {
        private _b = nearestTerrainObjects [getPosATL _x, ["BUILDING", "HOUSE"], 5, false, true];
        if (_b isNotEqualTo []) exitWith { _enemyInBuilding = true; };
    };
} forEach _enemies;

// ---------------------------------------------------------------------------
// KARAR TABLOSU — oncelik sirali (en tepeden asagi)
// call {} + exitWith: duz (ic ice `if then` YOK) — ic ice exitWith sadece
// ic blogu bitirir, call'u degil.
// ---------------------------------------------------------------------------
// v8.550 ZIRHTAN KACIS DUZELTMESI (kullanici: 'evade armor dongusunu duzelt; vietnam junglesiydi, ic ice ciktilar'): RPT 04:31 (M113 + AT'siz EAST): EVADE_ARMOR 50 kez, ~9 dk; piyade ic ice (55-130 m) iken kacis combatMode GREEN
//   ile piyadeye de ates etmedi (grup 1-2: 12 -> 4). Iki duzeltme:
//   (1) KAPALI ARAZI (orman / sehir) + dusman PIYADE ic ice (>= 2 bilinen, en yakin <= 130 m) + zirh >= 60 m: zirhtan kacmak yerine normal karar akisi (piyadeyle dovus; zirh < 60 m = ezilme riski: kacis).
//   (2) ZAMAN SINIRI: ayni zirh icin kesintisiz kacis 90 sn'den uzun surerse 60 sn MOLA (normal karar), sonra yeniden. CBA zirhKacisSinir (kapali: eski sinirsiz kacis).
private _evadeIzin = _armorCount > 0 && {_ownAT <= 0} && {missionNamespace getVariable ["lambs_danger_zirhKacis", true]};   // v8.759: CBA zirhKacis (kapali: AT'siz grup da zirhtan kacmaz, normal piyade akisi)
private _evadeOrmanIcIce = !_isOpen && {_enemyCount >= 2} && {_closest <= 160} && {_armorDist >= 60};   // v8.551: 130 -> 160 m (RPT 04:58: piyade 99-185 m, EVADE_ARMOR 7 dk)
private _evadeMola = false;
if (_evadeIzin && {missionNamespace getVariable ["lambs_danger_zirhKacisSinir", true]}) then {
    private _evBas = _group getVariable [QGVAR(evadeBas), -999];
    if ((time - (_group getVariable [QGVAR(evadeSon), -999])) > 60 || {(time - _evBas) >= 150}) then {
        _group setVariable [QGVAR(evadeBas), time];
        _evBas = time;
    };
    _evadeMola = ((time - _evBas) > 90) && {(time - _evBas) < 150};
};
// v8.553 ERKEN CEKILME hesaplari (kurallar karar tablosunda '1c'; call {} icinde ic ice if-then + exitWith olmaz, bu yuzden degiskenler burada)
private _kayipGecmis = (_group getVariable [QGVAR(kayipGecmis), []]) select {(time - (_x select 0)) < 90};
_kayipGecmis pushBack [time, _ownCount];
if ((count _kayipGecmis) > 24) then { _kayipGecmis deleteAt 0; };
_group setVariable [QGVAR(kayipGecmis), _kayipGecmis];
private _erkenKayip60 = (selectMax ([_ownCount] + ((_kayipGecmis select {(time - (_x select 0)) <= 60}) apply { _x select 1 }))) - _ownCount;
private _erkenOn = (missionNamespace getVariable ["lambs_danger_erkenCekilme", true]) && {_enemyCount > 0} && {_ownCount >= 2};
// v8.555 DONEM: Ikinci Dunya Savasi'nda birlikler kayba daha dayanikli (modern kayip-kacinimi yok): kayip hizi esigi +1, kayip orani esigi x1.4
private _erkenWW2 = (["cag"] call FUNC(cag)) >= 2;
// v8.812 GORUNMEYEN ATICI (kullanici: 'retreat coz'; RPT beabaf64 v8.811: EAST Alpha 1-2 (8 kisi) 80 sn'de TAMAMEN oldu (3 kayip 15:29:49-15:30:08, %50 kayip 15:30:42, 5 kayip / 60 sn 15:30:48), dusman 177-254 m ACIK arazi, karar BOUNDING -> SUPPRESS_ASSAULT, HIC WITHDRAW YOK):
//   guc orani = (gorulen dusman gucu x sayi / 12) / bizim guc; gorunen dusman az (<= 3) iken eriyen grup 'ustunuz' sanip (oran < 0.7 / 0.8) erken cekilmeyi hic tetiklemiyordu. Agir kayip + az gorunen dusman = gorunmeyen / uzak nisanci (kayip hizi gercek gucu gosterir):
//   guc orani kosulu yerine (oran >= esik VEYA gorunen dusman <= 3). CBA erkenCekilme / erkenKayipHiz / erkenKayipOran degerleri DEGISMEZ. Reddedilen tetikler [ERKEN-CEKILME-RED] ile loglanir.
private _erkenGorunmeyen = _enemyCount <= 3;
// v8.883 ASINMA / ATTRITION (kullanici: 'olmemek icin ellerinden gelenleri yapsinlar'; RPT a0bafebd: EAST Alpha 1-2 dakikada ~1 kayipla 8 -> 2 (5:23-5:29), grup hizi 0 m/s, dusman 190-325 m): kayip HIZI (60 sn'de >= erkenKayipHiz) yavas erimeyi yakalamiyordu.
//   Uzun pencere (CBA erkenAsinmaS, varsayilan 180 sn): pencerede baslangicin erkenAsinmaOran'i (en az 2 asker) kaybedildiyse, dusman >= 100 m ve guc orani >= 0.6 (ya da gorunen dusman <= 3) ise WITHDRAW. Tani: [ASINMA] (grup basina 20 sn'de bir, ilk 40).
private _asinS = ((missionNamespace getVariable ["lambs_danger_erkenAsinmaS", 180]) max 0) min 300;
private _asinGecmis = (_group getVariable [QGVAR(kayipGecmis2), []]) select {(time - (_x select 0)) < 310};
if (((count _asinGecmis) isEqualTo 0) || {(time - ((_asinGecmis select ((count _asinGecmis) - 1)) select 0)) >= 4}) then { _asinGecmis pushBack [time, _ownCount]; };
if ((count _asinGecmis) > 90) then { _asinGecmis deleteAt 0; };
_group setVariable [QGVAR(kayipGecmis2), _asinGecmis];
private _asinKayip = (selectMax ([_ownCount] + ((_asinGecmis select {(time - (_x select 0)) <= _asinS}) apply { _x select 1 }))) - _ownCount;
private _asinEsik = 2 max (ceil ((((missionNamespace getVariable ["lambs_danger_erkenAsinmaOran", 0.25]) max 0.05) min 0.9) * (_initialCount max _ownCount)));
private _erkenC = _erkenOn && {_asinS > 0} && {_asinKayip >= _asinEsik} && {_closest >= 120} && {(_pwrRatio >= 0.6) || _erkenGorunmeyen};
private _erkenA = _erkenOn && {_erkenKayip60 >= (([_group, "erkenKayipHiz", 3] call FUNC(ayarTaraf)) + ([0, 1] select _erkenWW2))} && {_closest >= 120} && {(_pwrRatio >= 0.7) || _erkenGorunmeyen};
private _erkenB = _erkenOn && {_lossRatio >= (([_group, "erkenKayipOran", 0.25] call FUNC(ayarTaraf)) * ([1, 1.4] select _erkenWW2))} && {_closest >= 150} && {(_pwrRatio >= 0.8) || _erkenGorunmeyen};
// v8.812 TANI: esik asildi ama erken cekilme TETIKLENMEDI ise nedeni (grup basina 20 sn'de bir, ilk 25)
if (_erkenOn && {!_erkenA} && {!_erkenB} && {!_erkenC}) then {
    private _hizE = ([_group, "erkenKayipHiz", 3] call FUNC(ayarTaraf)) + ([0, 1] select _erkenWW2);
    private _oranE = ([_group, "erkenKayipOran", 0.25] call FUNC(ayarTaraf)) * ([1, 1.4] select _erkenWW2);
    if ((_erkenKayip60 >= _hizE || {_lossRatio >= _oranE}) && {time >= (_group getVariable [QGVAR(erkenRedT), 0])} && {(missionNamespace getVariable ["lambs_danger_erkenRedN", 0]) < 25}) then {
        _group setVariable [QGVAR(erkenRedT), time + 20];
        missionNamespace setVariable ["lambs_danger_erkenRedN", (missionNamespace getVariable ["lambs_danger_erkenRedN", 0]) + 1];
        diag_log format ["[ERKEN-CEKILME-RED] %1 | kayip60 %2 (esik %3) | kayip orani %4 (esik %5) | dusman %6 m (A >= 120, B >= 150) | guc orani %7 (A >= 0.7, B >= 0.8) | gorulen dusman %8 | etkin %9 -> A:%10 B:%11", groupId _group, _erkenKayip60, _hizE, _lossRatio toFixed 2, _oranE toFixed 2, round _closest, _pwrRatio toFixed 2, _enemyCount, _ownCount, _erkenA, _erkenB];
    };
};
private _result = call {

    // =======================================================================
    // 0) ZIRH + AT YOK -> KACIS (en yuksek oncelik): AT'siz piyade tank/APC'ye karsi
    //    acikta savasmaz; SERT siper + gorus hatti kirma (tacticsEvadeArmor)
    // =======================================================================
    if (_evadeIzin && {!_evadeOrmanIcIce} && {!_evadeMola}) exitWith {
        _group setVariable [QGVAR(evadeSon), time];
        ["EVADE_ARMOR", format ["zirh %1m, AT yok - sert siperden kac", round _armorDist]]
    };

    // =======================================================================
    // 1) CEPHANE — doktrin: mermisi olmayan asker cekilir
    // =======================================================================
    if (_ammoOran <= 0.1) exitWith {
        ["WITHDRAW", format ["cephane bitti (mermi/kisi: %1)", round _mermiPerKisi]]
    };
    if (_ammoOran <= 0.25 && {_closest > 40}) exitWith {
        ["HOLD", format ["cephane kritik (mermi/kisi: %1)", round _mermiPerKisi]]
    };

    // =======================================================================
    // 1b) PUSH — sayica / gucce USTUNUZ, kayip agir ama yeterli kisi var -> CEKILME, BASKI + HUCUM
    //     "cok az degilsek": >= 4 kisi, kayip < %80, cephane yeterli (yukarida), zirh yok.
    //     (WITHDRAW / PEEL kurallarindan ONCE: ustunken kayip verince kacmak yerine bitir.)
    // =======================================================================
    // cekilme sonrasi temas kopunca gorunen dusman sayisi DUSER (6v10 -> 6v4): "ustunuz" yanilgisi -> son cekilme sebebi olan sayi 180 sn hatirlanir
    private _cekilDusman = if ((time - (_group getVariable [QGVAR(cmdCekilZaman), -999])) < 180) then {_group getVariable [QGVAR(cmdCekilDusman), 0]} else {0};
    if (_enemyCount > 0
        && {_ownCount >= 4}
        && {_ownCount > (_enemyCount max _cekilDusman)}
        && {_pwrRatio <= 1.0}
        && {_lossRatio >= 0.15}
        && {_lossRatio < 0.8}
        && {_armorCount isEqualTo 0}
        && {!(_erkenA || _erkenB || _erkenC)}) exitWith {   // v8.812: agir kayip uzaktan geliyorsa (erken cekilme esigi asildi, dusman >= 120 / 150 m) PUSH degil WITHDRAW (RPT beabaf64: 4-5 kisi / <= 3 gorulen dusman = PUSH, 80 sn'de grup yok oldu)
        [
            ["SUPPRESS_ASSAULT", "ASSAULT"] select (_closest < 120),
            format ["PUSH: ustun guc (%1v%2, oran %3) kayip %4%% - cekilme, bastir + hucum", _ownCount, _enemyCount, _pwrRatio toFixed 2, round (_lossRatio * 100)]
        ]
    };

    // =======================================================================
    // 1c) ERKEN CEKILME (v8.553; kullanici: 'geri cekilme cok gec oluyor'): RPT 08:08 (GM Weferlingen, acik arazi, 200-360 m): WEST etkin 12 -> 7 (%42) SUPPRESS_ASSAULT'ta kaldi, WITHDRAW %42'de ve ~40 sn gec;
    //   ikinci turda PEEL 8:31:53'te baslayip etkin 9 -> 3 dusman 216-231 m'de SABIT kaldi (mesafe kazanilmadi), WITHDRAW etkin 3'te. Iki tetik (CBA erkenCekilme):
    //   (a) KAYIP HIZI: son 60 sn'de >= CBA erkenKayipHiz (3) etkin asker kaybi, dusman >= 120 m (yaklasma / duz dovus degil, uzaktan ates altinda eriyoruz), >= 2 etkin kaldi, guc orani >= 0.7 (ustun degiliz);
    //   (b) KAYIP ORANI: kayip >= CBA erkenKayipOran (0.25), dusman >= 150 m, guc orani >= 0.8.
    //   Kacis kilidi (v8.544) bu WITHDRAW ile de kurulur (kayip >= kacisKayip).
    // =======================================================================
    if (_erkenA) exitWith {
        ["WITHDRAW", format ["erken cekilme: son 60 sn'de %1 etkin kayip, dusman %2 m (uzaktan eriyoruz)", _erkenKayip60, round _closest]]
    };
    if (_erkenB) exitWith {
        ["WITHDRAW", format ["erken cekilme: kayip %1%%, dusman %2 m (>= 150), oran %3", round (_lossRatio * 100), round _closest, _pwrRatio toFixed 2]]
    };
    if (_erkenC) exitWith {   // v8.883
        ["WITHDRAW", format ["asinma: son %1 sn'de %2 kayip (esik %3, baslangic %4), dusman %5 m (yavas eriyoruz)", _asinS, _asinKayip, _asinEsik, _initialCount, round _closest]]
    };

    // =======================================================================
    // 2) AGIR KAYIP / BASKIN GUC
    // =======================================================================
    if (_lossRatio >= _dkCekilKayip) exitWith {
        ["WITHDRAW", format ["agir kayip %1%%", round (_lossRatio * 100)]]
    };
    if (_pwrRatio >= 2.5 && {_lossRatio >= 0.2}) exitWith {
        ["WITHDRAW", format ["%1x guc dezavantaji + kayip %2%%", _pwrRatio toFixed 1, round (_lossRatio * 100)]]
    };

    // =======================================================================
    // 3) ZIRH TEHDIDI
    // =======================================================================
    // v8.551: AT'si olmayan grup icin 'AT taarruz' / 'zirh uzak kanat' anlamsiz (RPT 04:58: EVADE_ARMOR molasinda AT_ENGAGE'e dusuyor, piyadeyle dovus yok): yalniz AT'li grup; AT'siz gruplar normal piyade akisina duser
    if (_armorCount > 0 && {_ownAT > 0} && {_armorDist > 70} && {_armorDist <= 400}) exitWith {
        ["AT_ENGAGE", format ["zirh %1m, AT taarruz + piyade korumasi", round _armorDist]]
    };
    if (_armorCount > 0 && {_ownAT > 0} && {_armorDist > 70}) exitWith {
        ["FLANK", format ["zirh %1m, uzak - kanat", round _armorDist]]
    };
    if (_armorCount > 0) exitWith {
        ["HOLD", "zirh yakin, AT siperde"]
    };

    // =======================================================================
    // 4) PEEL — 1.6x guc dezavantaji + %10 kayip + yakin temas (NATO doktrini)
    // =======================================================================
    if (_pwrRatio >= _dkPeelOran
        && {_lossRatio >= _dkPeelKayip}
        && {_closest <= 250}
        && {_closest >= 25}) exitWith {
        ["PEEL", format ["%1x guc dezavantaji + kayip %2%%", _pwrRatio toFixed 1, round (_lossRatio * 100)]]
    };
    // v8.380: tek kayip (%25 / 8 kisi) ve hafif ustunluk PEEL sebebi degil (RPT 05:07: oran 1.25 + kayip %25 -> PEEL -> 'engage atmiyorlar, geri donuyorlar'): >= 2 kayip VE belirgin guc dezavantaji (>= 1.4x) sart
    if (_lossRatio >= 0.15 && {_lossRatio < 0.4}
        && {(_initialCount - _ownCount) >= 2}
        && {_pwrRatio >= 1.4}
        && {_closest >= 25} && {_closest <= 200}
        && {_enemyCount > 0}) exitWith {
        ["PEEL", format ["kayip %1%% temas %2m", round (_lossRatio * 100), round _closest]]
    };

    // =======================================================================
    // 5) TEHDIT SKORU + BASKI
    // =======================================================================
    if (_threatScore >= 0.62 && {_closest > 40}) exitWith {
        ["DELAY", format ["tehdit skoru yuksek (%1)", _threatScore toFixed 2]]
    };
    if (_suppAvg >= 0.6) exitWith {
        // ACIKTA (15 m'de siper / agac / bina / duvar yok) ve dusman > 60 m: HOLD = acikta durup olmek (RPT: 8 -> 3 kisi).
        // Siper al + sis (DELAY: tacticsHide + BREAK_CONTACT sisi); siper varsa HOLD kalir.
        private _acikta = (nearestTerrainObjects [getPosATL _unit, ["TREE", "ROCK", "WALL", "BUILDING", "HOUSE", "BUSH", "FENCE"], 15, false, true]) isEqualTo [];
        if (_acikta && {_closest > 60}) then {
            ["DELAY", format ["baski altinda (%1), ACIKTA: durmak yerine siper al + sis", _suppAvg toFixed 2]]
        } else {
            ["HOLD", format ["baski altinda (%1) - hareket yok", _suppAvg toFixed 2]]
        }
    };

    // =======================================================================
    // 6) SAVUNMA AVANTAJI — binadayiz, esit/ustun guc, dusman yakin ama kapida degil
    // =======================================================================
    if (_inBuilding && {_isUrban} && {_pwrRatio >= 0.9} && {_closest > 45} && {_closest < 200}) exitWith {
        ["HOLD", "binada savunma avantaji"]
    };

    // =======================================================================
    // 7) HAREKET / TAARRUZ
    // =======================================================================
    // 250-500 m: acik arazide hizli FLANK yuruyusu yerine BOUNDING (RPT: iki grup 391 m'de FLANK + LINE ile acikta yurudu, biri 60 sn'de 8 -> 1'e dustu);
    // 500 m ustu: FLANK (yaklasma / kanat)
    if (_distance > 250) exitWith {
        if (_distance <= 500) then {
            ["BOUNDING", format ["uzak mesafe %1m: ates-manevra ile yaklas (acikta duz yuruyus yok)", round _distance]]
        } else {
            ["FLANK", format ["cok uzak mesafe %1m", round _distance]]
        }
    };
    // v8.539 YAKIN ARAZI BOUNDING (kullanici: 'catismalar 100 metre icinde geciyor, vietnam dogasi, gercekci sureler'): kapali arazide (orman / sehir) dusman 30-130 m, binada degil, dusman ustun degil:
    //   dogrudan SUPPRESS_ASSAULT / ASSAULT / FLANK yerine KISA sicramali ates-manevra (BOUNDING; sicrama / bekleme sureleri fnc_tacticsBounding'de yakin arazi moduna cekilir). CBA yakinBounding.
    // v8.552 100 m ICI SAVUNMA TERCIHI (kullanici: '100 m ici savunma tercihi yap'): kapali arazide (orman / sehir), dusman <= CBA savunmaMesafe (100 m) ama >= 25 m, binada degil, guc orani < 2.2 (umutsuz degil) ve
    //   KENDI ortalama silah gucumuz dusmaninkinin >= CBA savunmaSilahOran (1.15) kati ise: ilerlemek / yaklasmak yerine MEVZIDE KAL (HOLD: siperde ates, yaklasani vur). Silah ustunlugu yakindan dovuste (dusmanin 'sarilma' taktigini) onler.
    //   Silah ustunlugu yoksa (zayif silahli taraf) normal akis (bounding / kanat / hucum: yaklasarak ustunlugu kapatir). Dusman < 25 m = CQB / hucum. CBA savunmaTercihi.
    if ((missionNamespace getVariable ["lambs_danger_savunmaTercihi", true]) && {(time - (_group getVariable [QGVAR(cikmazSon), -999])) > 60} && {!_isOpen} && {!_enemyInBuilding} && {_enemyCount > 0} && {_closest <= (missionNamespace getVariable ["lambs_danger_savunmaMesafe", 100])} && {_closest >= 25}
        && {_pwrRatio < 2.2} && {(_ownQT / (_ownCount max 1)) >= (((_enemyQT / ((count _enemySample) max 1)) max 0.3) * (missionNamespace getVariable ["lambs_danger_savunmaSilahOran", 1.15]))}) exitWith {
        ["HOLD", format ["savunma tercihi: dusman %1 m (<= 100), silah ustunlugu (biz %2 / dusman %3): mevzide kal, yaklasma", round _closest, (_ownQT / (_ownCount max 1)) toFixed 2, (_enemyQT / ((count _enemySample) max 1)) toFixed 2]]
    };
    if ((missionNamespace getVariable ["lambs_danger_yakinBounding", true]) && {!_isOpen} && {!_enemyInBuilding} && {_pwrRatio < (missionNamespace getVariable ["lambs_danger_yakinBndOran", 1.1])} && {_closest >= (_dkAssault max 30)} && {_closest <= 130}
        && {!([_group, "yakinBnd", true] call FUNC(senaryoKapi))}) exitWith {   // v8.543: kal-bekle (HOLD / SENTRY / GUARD) waypoint'li ya da LAMBS gorevli grup yakin bounding ile mevziden ILERLEMEZ
        ["BOUNDING", format ["yakin arazi %1m: kisa sicramalarla ates-manevra (orman / sehir)", round _closest]]
    };
    if (_enemyMg >= 2 && {_isOpen}) exitWith {
        ["FLANK", format ["%1 MG acik arazide - cepheden saldirma", _enemyMg]]
    };
    if (_enemyMg >= 1 && {_ownMg > 0} && {_closest > 60}) exitWith {
        ["SUPPRESS_ASSAULT", "MG ustunlugu: bizim MG baski + hucum"]
    };
    if (_enemyInBuilding) exitWith {
        ["SUPPRESS_ASSAULT", "dusman binada"]
    };
    if (_enemyMg >= 1 || {_enemyAT >= 2}) exitWith {
        ["FLANK", "dusman MG/AT"]
    };
    // DOKTRIN: ustun olsak bile 60 m'den UZAKTA duz hucum yok (ates-manevra: BOUNDING ile yaklas); ASSAULT yalniz son 60 m
    if (_enemyCount > 0 && {_pwrRatio <= 0.67}) exitWith {
        if (_closest < _dkAssault) then {
            ["ASSAULT", format ["biz ustun (guc orani %1), mesafe %2m", _pwrRatio toFixed 2, round _closest]]
        } else {
            ["BOUNDING", format ["biz ustun (guc orani %1), mesafe %2m: ates-manevra ile yaklas", _pwrRatio toFixed 2, round _closest]]
        }
    };
    if (_closest < _dkAssault && {_pwrRatio < 1.4}) exitWith {
        ["ASSAULT", format ["yakin mesafe %1m", round _closest]]
    };
    if (_pwrRatio >= 1.4) exitWith {
        ["DELAY", format ["dusman ustun (guc orani %1)", _pwrRatio toFixed 2]]
    };
    ["BOUNDING", "standart"]
};

private _decision = _result select 0;
private _reason   = _result select 1;
// v8.812 TANI: agir uzak kayip esigi asildi ama karar WITHDRAW degil -> HANGI kural hangi gerekceyle (grup basina 20 sn'de bir, ilk 25): [ERKEN-CEKILME-KARAR]
if (_erkenOn && {_decision isNotEqualTo "WITHDRAW"} && {_erkenKayip60 >= ([_group, "erkenKayipHiz", 3] call FUNC(ayarTaraf)) || {_lossRatio >= ([_group, "erkenKayipOran", 0.25] call FUNC(ayarTaraf))}} && {time >= (_group getVariable [QGVAR(erkenKarT), 0])} && {(missionNamespace getVariable ["lambs_danger_erkenKarN", 0]) < 25}) then {
    _group setVariable [QGVAR(erkenKarT), time + 20];
    missionNamespace setVariable ["lambs_danger_erkenKarN", (missionNamespace getVariable ["lambs_danger_erkenKarN", 0]) + 1];
    diag_log format ["[ERKEN-CEKILME-KARAR] %1 | karar %2 | gerekce: %3 | kayip60 %4 | kayip orani %5 | dusman %6 m | gorulen dusman %7 | etkin %8 | guc orani %9", groupId _group, _decision, _reason, _erkenKayip60, _lossRatio toFixed 2, round _closest, _enemyCount, _ownCount, _pwrRatio toFixed 2];
};

// PUSH kararlari hafiza / koordinasyon ile alternatife CEVRILMEZ (israrla bastir + hucum)
private _push = (_reason select [0, 5]) isEqualTo "PUSH:";
// v8.733 UZAK HUCUM YOK (kullanici: 'botlarin hepsi aciga cikti, makro duzeyde'; RPT 871b54c9: 5 grup x 7 asker SUPPRESS_ASSAULT ile 80-260 m'de acik arazide COLUMN / WEDGE / LINE yurudu, bounding bayragi yok): doktrin 'duz hucum yalniz son 60 m' ama
//   'MG ustunlugu' ve 'dusman binada' kurallari bunu deliyordu. Dusman CBA uzakHucumM (100 m) ustundeyse (PUSH haric) SUPPRESS_ASSAULT / ASSAULT -> BOUNDING (siperden siper ates-manevra; kapsama ekibi atesle). 0 = kapali (eski). Log [UZAK-HUCUM].
private _uzakH = [leader _group, "uzakHucumM", 100] call FUNC(profilDeger);   // v8.738: lider cevre profiline gore
if (_uzakH > 0 && {!_push} && {_decision in ["SUPPRESS_ASSAULT", "ASSAULT"]} && {_enemyCount > 0} && {_closest > _uzakH}) then {
    if ((missionNamespace getVariable ["lambs_danger_uzakHucumLogN", 0]) < 15) then {
        missionNamespace setVariable ["lambs_danger_uzakHucumLogN", (missionNamespace getVariable ["lambs_danger_uzakHucumLogN", 0]) + 1];
        diag_log format ["[UZAK-HUCUM] %1 | %2 (%3) -> BOUNDING | dusman %4 m > %5 m: acik arazide duz hucum yok, siperden siper ates-manevra", groupId _group, _decision, _reason, round _closest, _uzakH];
    };
    _reason = format ["%1 -> BOUNDING (dusman %2 m > %3 m: duz hucum yok, ates-manevra)", _decision, round _closest, _uzakH];
    _decision = "BOUNDING";
};
// Mesafe / zirh kaynakli kararlar da hafiza-koordinasyon ile degistirilmez (sebebi bu kararin kendisi)
// KARAR ISTIKRARI: "alternatif / farkli grup" degisimi KAPALI (ayni durumda taktik surekli degisiyordu) -> _noSwap hep true
private _noSwap = true;

// ---------------------------------------------------------------------------
// TAKTIK HAFIZASI + GRUP KOORDINASYONU
// 1. Ayni grup son 30 sn icinde ayni taktigi tekrarlarsa -> alternatif
// 2. Ayni tarafta baska grup ayni taktigi kullaniyorsa -> alternatif
// WITHDRAW/HOLD/DELAY/SUPPRESS_ASSAULT/PEEL korunur (kritik kararlar)
// ---------------------------------------------------------------------------
private _sonKarar = _group getVariable [QGVAR(cmdSonKarar), ""];
private _sonKararZaman = _group getVariable [QGVAR(cmdSonKararZaman), 0];
private _tekrarMi = (_sonKarar isEqualTo _decision) && {(time - _sonKararZaman) < 30};

private _digerAyni = false;
if (!_tekrarMi && {!_noSwap} && {_decision in ["BOUNDING", "FLANK", "ASSAULT"]}) then {
    {
        if (
            _x isNotEqualTo _group
            && {side _x isEqualTo _mySide}
            && {count units _x >= 4}
            && {!isNull (leader _x)}
            && {(leader _x) distance2D _unit < 400}
        ) then {
            private _k = _x getVariable [QGVAR(cmdSonKarar), ""];
            private _z = _x getVariable [QGVAR(cmdSonKararZaman), 0];
            if ((time - _z) < 25 && {_k isEqualTo _decision}) exitWith {
                _digerAyni = true;
            };
        };
    } forEach (call FUNC(aktifGruplar));
};

if ((_tekrarMi || _digerAyni) && {!_noSwap} && {_decision in ["BOUNDING", "FLANK", "ASSAULT"]}) then {
    _decision = switch (_decision) do {
        case "BOUNDING": { "FLANK" };
        case "FLANK":    { "SUPPRESS_ASSAULT" };
        case "ASSAULT":  { "BOUNDING" };
        default          { _decision };
    };
    _reason = ["koord: farkli grup", "hafiza: alternatif"] select (_tekrarMi);
};

// v8.732 CIKMAZ KIRICI (kullanici: 'eger uzun sure cikmadiysak hareket etsin'): 'savunma tercihi' HOLD'u (dusman <= 100 m + silah ustunlugu: mevzide kal) baski yok + kimse ates etmiyorken (25 sn) cikmazKirS (60 sn) surerse
//   BOUNDING (kisa sicramalarla ates-manevra); sonraki 60 sn bu HOLD kurali atlanir (BOUNDING hemen HOLD'a donmesin). Baski / ates / baska karar gelirse sayac sifirlanir. CBA cikmazKir, cikmazKirS. Log: [CIKMAZ-KIR].
if (_decision isEqualTo "HOLD" && {(_reason select [0, 15]) isEqualTo "savunma tercihi"} && {missionNamespace getVariable ["lambs_danger_cikmazKir", true]}) then {
    private _sessiz = (_suppAvg < 0.2) && {((units _group) findIf {alive _x && {(time - (_x getVariable [QGVAR(sonAtisT), -999])) < 25}}) < 0};
    if (_sessiz) then {
        private _ck0 = _group getVariable [QGVAR(cikmazT0), -1];
        if (_ck0 < 0) then { _group setVariable [QGVAR(cikmazT0), time]; } else {
            if ((time - _ck0) >= (((missionNamespace getVariable ["lambs_danger_cikmazKirS", 60]) max 20) min 300)) then {
                _group setVariable [QGVAR(cikmazT0), -1];
                _group setVariable [QGVAR(cikmazSon), time];
                _reason = format ["cikmaz: %1 sn ates yok, dusman %2 m cikmiyor -> kisa sicramalarla ates-manevra (BOUNDING)", round (time - _ck0), round _closest];
                _decision = "BOUNDING";
                if ((missionNamespace getVariable ["lambs_danger_cikmazLogN", 0]) < 15) then {
                    missionNamespace setVariable ["lambs_danger_cikmazLogN", (missionNamespace getVariable ["lambs_danger_cikmazLogN", 0]) + 1];
                    diag_log format ["[CIKMAZ-KIR] %1 | %2 sn sessiz HOLD (dusman %3 m, %4 asker) -> BOUNDING", groupId _group, round (time - _ck0), round _closest, _ownCount];
                };
            };
        };
    } else { _group setVariable [QGVAR(cikmazT0), -1]; };
} else {
    if (_decision isNotEqualTo "HOLD") then { _group setVariable [QGVAR(cikmazT0), -1]; };
};
// v8.544 KACIS KILIDI (kullanici: 'zaiyat fazlaysa daha da geri cekil, dusmanin sayisi azaldi diye riske atmak olgun degil'): kayip >= CBA kacisKayip iken WITHDRAW / PEEL / DELAY -> kilit (CBA kacisKilitS sn);
//   kilit boyunca: hucum ailesi YOK (dusman sayisi azalsa da), DELAY -> WITHDRAW (daha da geri), ve 'kucuk ekip / yakin: kosarak kacilmaz' kurali dusman >= 25 m iken uygulanmaz. Dusman < 25 m = kacilmaz (dovus).
private _kacisOn = missionNamespace getVariable ["lambs_danger_kacisAktif", true];
if (_kacisOn && {_decision in ["WITHDRAW", "PEEL", "DELAY"]} && {_lossRatio >= (missionNamespace getVariable ["lambs_danger_kacisKayip", 0.3])}) then {
    _group setVariable [QGVAR(kacisKilitBit), time + (missionNamespace getVariable ["lambs_danger_kacisKilitS", 150])];
};
// v8.682 KILIDIN IKI ROLU AYRILDI (kullanici: 'botlar smooth dusunsun, kararsiz kalmasin'; RPT de30958b: EAST Alpha 1-1 kayip %86, guc orani 10, DELAY -> ~50 sn sonra BOUNDING -> DELAY -> BOUNDING gidip geliyor):
//   (a) SALDIRI ENGELI: kilit suresince (kacisKilitS) hucum ailesi HER mesafede / grup buyuklugunde yasak (v8.676 / v8.678 'dusman >= 50 m' ve '> 2 asker' sartlari bu rolu de kapatmisti);
//   (b) 'kosarak GERI CEKIL' (WITHDRAW) donusumu yalniz dusman >= kacisKilitMinM ve > 2 askerde. Dusman yakin / grup kucukse saldiri yerine DELAY (siper al + sis).
private _kilitSure = _kacisOn && {time < (_group getVariable [QGVAR(kacisKilitBit), 0])} && {_ownCount > 0};
private _kacisKilitli = _kilitSure && {_closest >= (missionNamespace getVariable ["lambs_danger_kacisKilitMinM", 50])} && {_ownCount > 2};   // v8.678: <= 2 askerlik grup kilit nedeniyle grup olarak kosmaz (RPT 19e02c4e: tek kalan Sadat Kakar'a retreat + kacis + hekim + yan adim ayni anda emir verdi, emir 3 sn'de bir STOP'a dondu); bu durumda veto (DELAY) + bireysel kacis (fnc_kacis) devrede   // v8.676: 25 -> CBA kacisKilitMinM (50): Altis RPT aa324317'de 4 kisilik gruplar kilit nedeniyle 24-55 m'de kosarak cekildi (vardi 0/2, dusman 24 m)
if (_kacisKilitli && {_decision in ["BOUNDING", "FLANK", "ASSAULT", "SUPPRESS_ASSAULT", "DELAY"]}) then {
    _push = false;
    _reason = format ["kacis kilidi (kayip %1%%): dusman sayisi azaldi diye riske girilmez, daha da geri", round (_lossRatio * 100)];
    _decision = "WITHDRAW";
} else {
    if (_kilitSure && {_decision in ["BOUNDING", "FLANK", "ASSAULT", "SUPPRESS_ASSAULT"]}) then {
        _push = false;
        _reason = format ["kayip kilidi (kayip %1%%): dusman %2 m / %3 asker kosarak kacilmaz -> saldiri yok, siper al (DELAY)", round (_lossRatio * 100), round _closest, _ownCount];
        _decision = "DELAY";
    };
};

// KUCUK EKIP / YAKIN TEMAS: cekilme (koşarak kacma) ONERILMEZ — 60 m'den yakin dusmana sirt cevirmek olum; <= 3 kisi acikta kosamaz.
// Cephane bitmedikce WITHDRAW / PEEL yerine DELAY (siper al + sis + temas kes) uygulanir.
if (_decision in ["WITHDRAW", "PEEL"] && {!_kacisKilitli} && {(_closest < _dkYakin) || {_ownCount <= _dkKucuk}} && {(_reason select [0, 7]) isNotEqualTo "cephane"} && {_ownCount > 0}) then {
    _reason = format ["%1 -> DELAY (%2 kisi, dusman %3m: kosarak kacilmaz, siper al + sis)", _decision, _ownCount, round _closest];
    _decision = "DELAY";
};

// v8.60: KARSI PUSU KURALI (ani temas + zarar): yakin pusuda icinden gec (ASSAULT), uzak + zayifsa siper al (DELAY); aksi halde dokunmaz. Log: [ZEKA-PUSU]
private _pk = [_group, _decision, [_ownCount, _enemyCount, _closest, _pwrRatio, _factorSupp, _lossRatio]] call (missionNamespace getVariable ["lambs_danger_fnc_pusuKarsi", {[]}]);
if (_pk isNotEqualTo []) then {
    _decision = _pk select 0;
    _reason = _pk select 1;
};

// CEKILME SONRASI KILIT: cekilme biteli 90 sn dolmadan hucum ailesine GERI DONME (cekil -> hemen dusmana kos -> olum dongusu);
// guc ustunlugu (PUSH) disinda DELAY (siper al, temas kes) uygulanir
// (v8.31: PUSH da KILITLI — RPT a1852a2f: cekilme biteli 34 sn sonra 6v4 "PUSH" ile hucum, oysa cekilme sebebi 6v10'du)
if (_decision in ["BOUNDING", "FLANK", "ASSAULT", "SUPPRESS_ASSAULT"]
    && {(time - (_group getVariable [QGVAR(retreatEndTime), -999])) < 90}) then {
    _push = false;
    _decision = "DELAY";
    _reason = "cekilme sonrasi: 90 sn hucum yok, siper al";
};

// KARAR TAAHHUDU: hucum ailesi (BOUNDING / FLANK / ASSAULT / SUPPRESS_ASSAULT) arasinda karar en az 20 sn SABIT kalir;
// kritik kararlar (WITHDRAW / HOLD / DELAY / PEEL / zirh vb.) ve PUSH aninda gecer
private _aile = ["BOUNDING", "FLANK", "ASSAULT", "SUPPRESS_ASSAULT"];
private _karBas = _group getVariable [QGVAR(cmdKarBas), -999];
if (_decision isNotEqualTo _sonKarar) then {
    if (!_push && {_decision in _aile} && {_sonKarar in _aile} && {(time - _karBas) < 20} && {(time - (_group getVariable [QGVAR(zekaPusuT), -999])) > 3}) then {
        _decision = _sonKarar;
        _reason = "taahhut: karar korunuyor";
    } else {
        // v8.682 SAVUNMA TAAHHUDU: DELAY / HOLD (siper al, bekle) kararindan hucum ailesine DONUS en az 30 sn sonra (kararsizlik: DELAY -> BOUNDING -> DELAY ... 40-50 sn'de bir); PUSH (guc ustunlugu) aninda gecer
        if (!_push && {_decision in _aile} && {_sonKarar in ["DELAY", "HOLD"]} && {(time - _karBas) < 30}) then {
            _decision = _sonKarar;
            _reason = format ["taahhut: %1 kararinda en az 30 sn kal (kararsizlik onleme)", _sonKarar];
        } else {
            _group setVariable [QGVAR(cmdKarBas), time];
        };
    };
};

// cekilme sebebi olan dusman sayisini kaydet (PUSH yanilgisini onler)
if (_decision in ["WITHDRAW", "PEEL"] && {_enemyCount > 0}) then {
    _group setVariable [QGVAR(cmdCekilDusman), _enemyCount];
    _group setVariable [QGVAR(cmdCekilZaman), time];
};

// Karari kaydet (hafiza + koordinasyon icin)
_group setVariable [QGVAR(cmdSonKarar), _decision];
// v8.883 TANI [ASINMA]: pencerede esik asildiysa nihai karar + grup durumu (yavas eriyen grup neden yerinde kaliyor?): grup basina 20 sn'de bir, ilk 40
if (_asinS > 0 && {_asinKayip >= _asinEsik} && {time >= (_group getVariable [QGVAR(asinmaLogT), 0])} && {(missionNamespace getVariable ["lambs_danger_asinmaLogN", 0]) < 40}) then {
    _group setVariable [QGVAR(asinmaLogT), time + 20];
    missionNamespace setVariable ["lambs_danger_asinmaLogN", (missionNamespace getVariable ["lambs_danger_asinmaLogN", 0]) + 1];
    private _hizOrt = if (_ownCount > 0) then { ((((units _group) select {alive _x}) apply {speed _x}) call BIS_fnc_arithmeticMean) / 3.6 } else {0};
    diag_log format ["[ASINMA] %1 | karar %2 (%3) | pencere %4 sn'de kayip %5 (esik %6, baslangic %7) | etkin %8 | dusman %9 m, gorulen %10, guc orani %11 | erkenA %12 B %13 C %14 | kacisKilit %15 | retreat %16 temasKes %17 taktik %18 | grup hizi %19 m/s", groupId _group, _decision, _reason select [0, 70], _asinS, _asinKayip, _asinEsik, _initialCount, _ownCount, round _closest, _enemyCount, _pwrRatio toFixed 2, _erkenA, _erkenB, _erkenC, _kilitSure, _group getVariable [QGVAR(isRetreating), false], _group getVariable [QGVAR(isBreakingContact), false], _group getVariable [QGVAR(isExecutingTactic), false], _hizOrt toFixed 1];
    // v8.886 KOORD-ASINMA (kullanici: 'grup koordinasyonunu incele'; RPT: kanat / takviye / feint emri 0, 'musait destek grubu yok' 21-24): asinan grubun en yakin 3 dost grubu o sirada ne yapiyordu (mesafe, karar, etkin, bayraklar, dusmana mesafe)
    private _yk = (((call FUNC(aktifGruplar)) select {(side _x) isEqualTo (side _group) && {_x isNotEqualTo _group} && {!isNull (leader _x)} && {({alive _x} count (units _x)) > 0}}) apply { [(leader _group) distance2D (leader _x), _x] });
    _yk = [_yk, [], {_x select 0}, "ASCEND"] call BIS_fnc_sortBy;
    private _ykTxt = (_yk select [0, 3]) apply {
        _x params ["_dd", "_gg"];
        private _le = (leader _gg) findNearestEnemy (leader _gg);
        private _ykF = [];
        if (_gg getVariable [QGVAR(isRetreating), false]) then { _ykF pushBack "RTR"; };
        if (_gg getVariable [QGVAR(isBounding), false]) then { _ykF pushBack "BND"; };
        if (_gg getVariable [QGVAR(isExecutingTactic), false]) then { _ykF pushBack "TKT"; };
        if (_gg getVariable [QGVAR(isBreakingContact), false]) then { _ykF pushBack "BRK"; };
        private _ykD = if (isNull _le) then {-1} else {round ((leader _gg) distance2D _le)};
        private _ykN = {alive _x} count (units _gg);
        format ["%1 %2 m: karar %3, etkin %4, bayrak [%5], dusman %6 m", groupId _gg, round _dd, _gg getVariable [QGVAR(cmdSonKarar), "-"], _ykN, _ykF joinString "+", _ykD]
    };
    diag_log format ["[KOORD-ASINMA] %1 | etkin %2 | karar %3 | yakin dost gruplar: %4", groupId _group, _ownCount, _decision, if (_ykTxt isEqualTo []) then {"yok"} else {_ykTxt joinString " || "}];
};
_group setVariable [QGVAR(cmdSonKararZaman), time];

// ---------------------------------------------------------------------------
// DEBUG — systemChat + diag_log
// ---------------------------------------------------------------------------
// Ayni karar tekrar ediyorsa 25 sn'de bir yaz (systemChat + RPT spami olmasin)
private _sonLogKarar = _group getVariable [QGVAR(cmdSonLogKarar), ""];
private _sonLogZaman = _group getVariable [QGVAR(cmdSonLogZaman), -999];
private _logYaz = (_decision isNotEqualTo _sonLogKarar) || {(time - _sonLogZaman) > 25};
if (_logYaz) then {
    _group setVariable [QGVAR(cmdSonLogKarar), _decision];
    _group setVariable [QGVAR(cmdSonLogZaman), time];
};
if (EGVAR(main,debug_functions) && {_logYaz}) then {
    private _msg = format [
        "[CMD] %1 [%2v%3 P:%4] Cnt:%5 Fir:%6 Cas:%7 Amm:%8 Pos:%9 Sup:%10 | THR:%11 | %12 (%13)",
        name _unit,
        _ownCount, _enemyCount, _pwrRatio toFixed 2,
        _factorCount     toFixed 2,
        _factorFirepower toFixed 2,
        _factorCasualty  toFixed 2,
        _factorAmmo      toFixed 2,
        _factorPosition  toFixed 2,
        _factorSupp      toFixed 2,
        _threatScore     toFixed 2,
        _decision, _reason
    ];
    systemChat _msg;
    diag_log _msg;
};

// ---------------------------------------------------------------------------
// Grup degiskenleri — diger fonksiyonlar / test icin
// ---------------------------------------------------------------------------
_group setVariable [QGVAR(cmdLastThreat),   _threatScore];
_group setVariable [QGVAR(cmdLastDecision), _decision];
// Durum raporu: formasyon zekasi (selectFormation "COMBAT" / fnc_commanderFormation) bunu okur
_group setVariable [QGVAR(cmdSit), [time, _closest, _enemyCount, _enemyMg, _armorCount, _pwrRatio, _lossRatio, _targetPos]];
_group setVariable [QGVAR(cmdFactors), [
    _factorCount, _factorFirepower, _factorCasualty, _factorAmmo, _factorPosition, _factorSupp
]];

_decision
