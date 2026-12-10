#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * GRUP ICI KANAT: buyuk grubu IKIYE BOLER (v8.896; kullanici: '4-9 kisilik yapilar manevra yapabilir mi... alt gruba bolme, yap').
 * Doktrin ilkesi (genel; kaynak okunmadi): manga = ates timi (base of fire) + manevra timi; bir tim destekler, digeri kanattan manevra eder (FM 3-21.8 / TC 3-21.76 ozet duzeyi).
 * Calisma: fnc_hqKanat, kanat isteyen (sabitleyen) grup icin baska musait manevra grubu YOKSA ve CBA grupIciKanat aciksa bu fonksiyonu cagirir. Sabitleyen grupta >= grupIciKanatMin (6) saglikli asker varsa
 *   lider haric, MG / nisanci / saglikci OLMAYAN (RIFLE / AT) en yakin 3-4 asker (grubun ~%40'i; geride >= 3 kalir) YENI bir gruba (joinSilent) ayrilir; yeni grup hqKanat'in normal kanat emrini (KANAT -> SALDIRI) alir.
 *   Birlesme: fnc_hqKanat kayit silinince (saldiri bitti / iptal / zaman asimi) fnc_grupIciKanatBirles ile askerler ebeveyne geri katilir. Alt tim tekrar bolunmez.
 * Log: [GRUP-IC-KANAT] BOLUNDU / BIRLESTI. Kapatma: CBA grupIciKanat (varsayilan KAPALI).
 *
 * Arguments:
 * 0: Sabitleyen grup <GROUP>
 *
 * Return Value: Yeni (manevra) grup ya da grpNull <GROUP>
 *
 * Public: No
*/

params [["_g", grpNull, [grpNull]]];
if (isNull _g || {!local _g}) exitWith {grpNull};
if (!isNull (_g getVariable [QGVAR(altTimEbeveyn), grpNull])) exitWith {grpNull};   // alt tim tekrar bolunmez
if (_g getVariable [QGVAR(sniperTeam), false]) exitWith {grpNull};

private _minN = ((missionNamespace getVariable ["lambs_danger_grupIciKanatMin", 6]) max 4) min 12;
private _canli = (units _g) select {alive _x && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {!(_x getVariable ["ACE_isUnconscious", false])}};
if ((count _canli) < _minN || {(_canli findIf {isPlayer _x}) >= 0} || {(_canli findIf {!isNull objectParent _x}) >= 0}) exitWith {grpNull};

private _l = leader _g;
if (isNull _l || {!alive _l}) exitWith {grpNull};
private _rolFn = missionNamespace getVariable ["lambs_danger_fnc_getUnitRole", {"RIFLE"}];
private _adaylar = _canli select {
    _x isNotEqualTo _l && {([_x] call _rolFn) in ["RIFLE", "AT"]}
    && {time >= (_x getVariable [QGVAR(tcccBusy), 0])} && {!(_x getVariable [QGVAR(forceMove), false])}
};
private _m = ((floor ((count _canli) * 0.4)) max 3) min 4;
if ((count _adaylar) < _m || {((count _canli) - _m) < 3}) exitWith {grpNull};
_adaylar = [_adaylar, [], {_x distance2D _l}, "ASCEND"] call BIS_fnc_sortBy;
private _tim = _adaylar select [0, _m];

private _ng = createGroup [side _g, true];
_tim joinSilent _ng;
_ng selectLeader (_tim select 0);
_ng setVariable [QGVAR(altTimEbeveyn), _g, true];
_ng setBehaviour (behaviour _l);
_ng setCombatMode (combatMode _g);
_ng setSpeedMode (speedMode _g);
diag_log format ["[GRUP-IC-KANAT] BOLUNDU | %1 (%2 saglikli) -> manevra tim %3 (%4 kisi: %5) | geride %6", groupId _g, count _canli, groupId _ng, count _tim, (_tim apply {name _x}) joinString ", ", (count _canli) - _m];
_ng
