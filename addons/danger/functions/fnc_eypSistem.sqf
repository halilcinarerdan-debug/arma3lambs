#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * EYP SISTEMI: ZEUS / 3DEN OLAY KAPILARI + TESLIM OLAN + UZERINDE PATLAYICI (v8.775; v8.932 SADELESTIRME: botlarin KENDI KARARIYLA EYP tuzaklamasi ve canli bomba secmesi KALDIRILDI - senaryo yapimcisinin isi).
 * KALAN: 1) ZEUS / 3DEN: istek (sunucu) -> sahip makine (yerel) olaylari; modul / init satiri fnc_eypBombaYap / fnc_eypKomut cagirir (editorde isaretlenen canli bomba / komutla patlayan EYP).
 *   2b) TESLIM OLAN + UZERINDE PATLAYICI (CBA teslimBomba, varsayilan KAPALI; teslim sistemi CBA'dan kapali oldugu surece calismaz): teslim olmus DUSMAN asker, uzerinde patlayici varsa 6-12 m'de son anda kosar (fnc_eypKos).
 *   3) DEFUSE / EMNIYET (CBA eypStandoffCarpan): fnc_iedFarkindalik'in emniyet cemberi bu carpanla olceklenir.
 * Bu modul yalniz OYUN DAVRANISI uretir; cihaz = vanilla mayin / senaryo patlayici nesnesi; gercek yapim / tetik bilgisi YOKTUR.
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_eypSistemStarted") exitWith {false};
lambs_danger_eypSistemStarted = true;
diag_log "[EYP-SISTEM] eyp olay kapilari (Zeus / 3DEN) + teslim bombasi baslatildi (v8.932: bot tuzaklama / canli bomba secimi kaldirildi)";

// v8.777 ZEUS / 3DEN: istek (sunucu) -> sahip makine (yerel) olaylari; modul / init satiri fnc_eypBombaYap / fnc_eypKomut cagirir
["lambs_danger_eypBombaIstegi", {
    params ["_nid", "_a"];
    private _o = objectFromNetId _nid;
    if (!isNull _o) then { ["lambs_danger_eypBombaYerel", [_o, _a], _o] call CBA_fnc_targetEvent; };
}] call CBA_fnc_addEventHandler;
["lambs_danger_eypBombaYerel", { _this call FUNC(eypBombaYap); }] call CBA_fnc_addEventHandler;
["lambs_danger_eypKomutIstegi", {
    params ["_nid", "_ip", "_hide", "_ep", "_tetikM", "_guc"];
    private _o = objectFromNetId _nid;
    if (!isNull _o) then { ["lambs_danger_eypKomutYerel", [_o, _ip, _hide, _ep, _tetikM, _guc], _o] call CBA_fnc_targetEvent; };
}] call CBA_fnc_addEventHandler;
["lambs_danger_eypKomutYerel", { _this spawn FUNC(eypKomut); }] call CBA_fnc_addEventHandler;

// ---------------- 2b) TESLIM OLAN + UZERINDE PATLAYICI: son anda kosar ----------------
[] spawn {
    private _logN = 0;
    private _say = missionNamespace getVariable ["lambs_danger_teslimBombaSay", createHashMap];
    missionNamespace setVariable ["lambs_danger_teslimBombaSay", _say];
    while {true} do {
        sleep 0.5;
        if !(missionNamespace getVariable ["lambs_danger_teslimBomba", false]) then { continue };
        {
            private _u = _x;
            if (!local _u || {isPlayer _u} || {!alive _u} || {(_u getVariable [QGVAR(teslim), false]) isNotEqualTo true} || {!isNull objectParent _u}) then { continue };
            private _k = _u getVariable [QGVAR(teslimBombaK), -1];
            if (_k < 0) then {
                private _esya = (magazines _u) findIf { private _a = getText (configFile >> "CfgMagazines" >> _x >> "ammo"); _a isNotEqualTo "" && {_a isKindOf ["TimeBombCore", configFile >> "CfgAmmo"]} };
                private _tasiyor = ([group _u, "canliBomba", true] call FUNC(rpgTarafDeger)) && {(_esya >= 0) || {(random 1) < (((missionNamespace getVariable ["lambs_danger_teslimBombaSans", 0]) max 0) min 1)}};   // v8.808: taraf bazli canliBomba kapaliysa teslim bombasi da yok
                _k = [0, 1] select _tasiyor;
                _u setVariable [QGVAR(teslimBombaK), _k];
                _u setVariable [QGVAR(teslimBombaM), 6 + (random 6)];
                if (_k isEqualTo 1) then {
                    _say set ["isaretli", (_say getOrDefault ["isaretli", 0]) + 1];
                    if (_logN < 20) then { _logN = _logN + 1; diag_log format ["[TESLIM-BOMBA] ISARETLI | %1 (%2) | teslim oldu, uzerinde patlayici: %3 | son an mesafesi %4 m", name _u, groupId group _u, ["gizli cihaz (sans)", "esya var"] select (_esya >= 0), round (_u getVariable QGVAR(teslimBombaM))]; };
                };
            };
            if (_k isNotEqualTo 1) then { continue };
            private _taraf = side group _u;
            private _M = _u getVariable [QGVAR(teslimBombaM), 8];
            private _hedefler = (_u nearEntities ["CAManBase", _M]) select {alive _x && {_x isNotEqualTo _u} && {!captive _x} && {(_taraf getFriend (side group _x)) < 0.6} && {(side group _x) isNotEqualTo civilian} && {(lifeState _x) in ["HEALTHY", "INJURED"]}};
            if (_hedefler isEqualTo []) then { continue };
            private _hedef = ([_hedefler, [], {_x distance _u}, "ASCEND"] call BIS_fnc_sortBy) select 0;
            // SON AN: teslimden cik
            _u setVariable [QGVAR(teslimBombaK), 2];
            _u setVariable [QGVAR(teslim), false, true];
            _u setVariable [QGVAR(disableAI), false];
            _u setCaptive false;
            { _u enableAI _x; } forEach ["MOVE", "PATH", "ANIM", "TARGET", "AUTOTARGET", "FSM", "WEAPONAIM", "AUTOCOMBAT", "COVER", "SUPPRESSION"];
            if (!isNil "ace_captives_fnc_setSurrendered") then { [_u, false] call ace_captives_fnc_setSurrendered; } else { _u playMoveNow "AmovPercMstpSnonWnonDnon"; };
            // v8.777 (kullanici: 'catisarak'): teslimde silahlar silindi; CBA teslimBombaTabanca ACIKSA gizli tabanca (P07 + 3 sarjor) ile catisir
            private _tabanca = false;
            if ((weapons _u) isEqualTo [] && {missionNamespace getVariable ["lambs_danger_teslimBombaTabanca", true]}) then {
                _u addMagazine "16Rnd_9x21_Mag"; _u addMagazine "16Rnd_9x21_Mag"; _u addMagazine "16Rnd_9x21_Mag";
                _u addWeapon "hgun_P07_F";
                _u selectWeapon (handgunWeapon _u);
                _tabanca = (handgunWeapon _u) isNotEqualTo "";
            };
            _say set ["kosu", (_say getOrDefault ["kosu", 0]) + 1];
            diag_log format ["[TESLIM-BOMBA] SON AN KOSU | %1 (%2) | hedef %3 %4 m | gizli tabanca %5", name _u, groupId group _u, typeOf _hedef, round (_u distance _hedef), _tabanca];
            [_u, _hedef, _say] spawn {
                params ["_b", "_h", "_sy"];
                private _t0 = time;
                private _sonuc = [_b, _h, 8] call FUNC(eypKos);
                _sy set [_sonuc, (_sy getOrDefault [_sonuc, 0]) + 1];
                if (alive _b) then {
                    // varamadi: silahlari birak, tekrar teslim (AI kapali)
                    _b setVariable [QGVAR(teslim), true, true];
                    _b setVariable [QGVAR(disableAI), true];
                    _b setCaptive true;
                    { _b disableAI _x; } forEach ["MOVE", "PATH", "TARGET", "AUTOTARGET", "FSM", "WEAPONAIM", "AUTOCOMBAT", "COVER", "SUPPRESSION"];
                    _b forceSpeed -1;
                    doStop _b;
                    removeAllWeapons _b;
                    if (!isNil "ace_captives_fnc_setSurrendered") then { [_b, true] call ace_captives_fnc_setSurrendered; } else { _b action ["Surrender", _b]; };
                };
                diag_log format ["[TESLIM-BOMBA] SONUC | %1 | %2 | %3 sn", name _b, _sonuc, (time - _t0) toFixed 1];
            };
        } forEach (call FUNC(aktifBirimler));
    };
};
true
