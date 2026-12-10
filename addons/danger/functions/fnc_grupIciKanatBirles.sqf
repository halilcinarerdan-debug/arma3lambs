#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * GRUP ICI KANAT BIRLESME (v8.896): fnc_grupIciKanat ile ayrilan manevra timi, kanat bitince (fnc_hqKanat kaydi silinir) ebeveyn gruba geri katilir.
 * Ebeveyn yok / olmusse tim bagimsiz grup olarak kalir (yetimKatil gerekirse baska gruba alir).
 *
 * Arguments:
 * 0: Manevra grubu <GROUP>
 *
 * Return Value: Birlesti mi <BOOL>
 *
 * Public: No
*/

params [["_yG", grpNull, [grpNull]]];
if (isNull _yG) exitWith {false};
private _p = _yG getVariable [QGVAR(altTimEbeveyn), grpNull];
if (isNull _p) exitWith {false};
private _u = (units _yG) select {alive _x};
if (_u isEqualTo [] || {((units _p) findIf {alive _x}) < 0}) exitWith { _yG setVariable [QGVAR(altTimEbeveyn), nil]; false };
_u joinSilent _p;
_yG setVariable [QGVAR(altTimEbeveyn), nil];
diag_log format ["[GRUP-IC-KANAT] BIRLESTI | %1 kisi -> %2 (grup boyu %3)", count _u, groupId _p, count ((units _p) select {alive _x})];
true
