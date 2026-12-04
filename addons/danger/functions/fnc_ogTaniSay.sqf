#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * ONGORU OLCUM TANI SAYACI (v8.882; kullanici: 'yap'; RPT 0525ce4d: 69 nesne siperi secimi, 0 ongoru olcum kaydi; dedicated server RPT'lerinde secim ve kayit 1'e 1 idi): kayit hattinin neresinde kayit dustugunu sayar.
 * Sayaclar lambs_danger_ogTani (HashMap) icinde; fnc_ongoruOlcum 120 sn'de bir [ONGORU-TANI] satirina yazar.
 *
 * Arguments:
 * 0: Sayac adi <STRING>
 *
 * Return Value: Yok
 * Public: No
*/

params [["_k", "", [""]]];
if (_k isEqualTo "") exitWith {};
private _h = missionNamespace getVariable ["lambs_danger_ogTani", createHashMap];
missionNamespace setVariable ["lambs_danger_ogTani", _h];
_h set [_k, (_h getOrDefault [_k, 0]) + 1];
