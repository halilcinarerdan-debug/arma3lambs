#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * MODUL OLAY KAPISI (sade-waypoint v8.503): Zeus / 3DEN modulleri CURATOR'UN makinesinde calisir, gruplar SUNUCUDA yereldir; moduller CBA sunucu olayi yollar, bu kapi dinler.
 *   lambs_danger_gorevAta / ihaGorev / topcuTestIstegi (+ Yanit) / garnizonYanit (3DEN ortak bildirim). Plan / objektif / karakol / garnizon / HQ katmani KALDIRILDI.
 * Log: [PLAN-KAPI]
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_planKapiStarted") exitWith {false};
lambs_danger_planKapiStarted = true;

// v8.127: Zeus 'ELITE Gorev Ata' -> sunucu degiskeni yazar (grup + varsa arac)
["lambs_danger_gorevAta", {
    params ["_hedef", "_kod"];
    if (!isServer || {isNull _hedef}) exitWith {};
    private _g = if (_hedef isEqualType grpNull) then {_hedef} else {group (effectiveCommander _hedef)};
    private _nesneler = [];
    if (!(_hedef isEqualType grpNull) && {!(_hedef isKindOf "CAManBase")}) then { _nesneler pushBack _hedef; };
    if (!(_hedef isEqualType grpNull) && {_hedef isKindOf "CAManBase"} && {!isNull objectParent _hedef}) then { _nesneler pushBack (vehicle _hedef); };   // v8.407: grup nesnesinde isKindOf hata veriyordu (RPT b95a6bae: Type Group, expected String,Object)
    if (!isNull _g) then { _nesneler pushBack _g; };
    // v8.151: oyuncu komutasi bayragi (gorev degiskenine yazilmaz): OYUNCU = true, ELITE_TAM = false, Otomatik = silinir (oyunculu grup otomatik)
    if (_kod in ["OYUNCU", "ELITE_TAM"]) exitWith {
        if (!isNull _g) then { _g setVariable ["lambs_danger_oyuncuKomuta", _kod isEqualTo "OYUNCU", true]; };
        diag_log format ["[OYUNCU-KOMUTA] %1 -> %2", [groupId _g, "-"] select (isNull _g), ["ELITE TAM ACIK (zorla)", "OYUNCU KOMUTASI (ELITE taktik kapali)"] select (_kod isEqualTo "OYUNCU")];
    };
    if (_kod isEqualTo "" && {!isNull _g}) then { _g setVariable ["lambs_danger_oyuncuKomuta", nil, true]; };
    { _x setVariable ["lambs_danger_gorev", _kod, true]; } forEach _nesneler;
    // v8.141: arac atamasinda ekip grubu kaydi (surucu araci terk ederse yeniden binmesi icin)
    if (!(_hedef isEqualType grpNull) && {!(_hedef isKindOf "CAManBase")} && {!isNull _g}) then { _hedef setVariable ["lambs_danger_ekipGrup", _g, true]; };
    diag_log format ["[GOREV-ATAMA] %1 -> %2 (nesne: %3)", [groupId _g, "-"] select (isNull _g), ["TEMIZLENDI", _kod] select (_kod isNotEqualTo ""), count _nesneler];
}] call CBA_fnc_addEventHandler;



["lambs_danger_garnizonYanit", {
    params ["_m"];
    if (!hasInterface) exitWith {};
    diag_log format ["[KARAKOL-YANIT] %1", _m];
    if (!isNull (getAssignedCuratorLogic player)) then { systemChat format ["[ELITE] %1", _m]; };
}] call CBA_fnc_addEventHandler;

diag_log "[PLAN-KAPI] Zeus / 3DEN modul olay kapisi baslatildi (sade surum)";
true
