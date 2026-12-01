#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * BILINEN DUSMAN YAKIN (v8.864; kullanici: 'opfor full acikta savasiyor'; RPT a8d44c3a [TELEMETRI-GRUP]: OPFOR gruplari en yakin dusman 355-468 m'de BOUNDING / FLANK yaparken temas damgasi 485-595 sn ESKI: temas penceresine bagli siper katmanlari (coverHug, durusDisiplin, gorunurYer) hic calismiyordu, grup HQ istihbaratiyla dusmani biliyor ama 'temas' olusmadigi icin acikta ilerliyordu):
 * Grubun lideri en yakin bilinen (knowsAbout >= SUPHE) dusmani CBA hugBilinenM (m) icinde goruyorsa 'temasli gibi' davranilir. 0 = kapali (eski). 3 sn onbellekli.
 * Arguments: 0: Grup <GROUP> | Return Value: Bilinen dusman yakin mi <BOOL> | Public: No
*/
params [["_g", grpNull, [grpNull, objNull]]];
if (_g isEqualType objNull) then { _g = group _g; };
private _m = ((missionNamespace getVariable ["lambs_danger_hugBilinenM", 0]) max 0) min 800;
if (_m <= 0 || {isNull _g}) exitWith {false};
private _c = _g getVariable [QGVAR(bilinenYakinC), [-99, false]];
if ((time - (_c select 0)) < 3) exitWith {_c select 1};
private _l = leader _g;
private _r = false;
if (!isNull _l && {alive _l}) then {
    private _e = _l findNearestEnemy _l;
    if (!isNull _e && {alive _e} && {(_l distance2D _e) <= _m} && {(_l knowsAbout _e) >= (["SUPHE"] call FUNC(bilgiEsik))}) then { _r = true; };
};
_g setVariable [QGVAR(bilinenYakinC), [time, _r]];
_r
