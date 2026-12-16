#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * FLANK TEMAS IZLEYICISI (v8.886; kullanici: '1 2 3 yap'; RPT a5f2f8f3: EAST Alpha 1-2 'karar FLANK' ile (hiz 5 m/s) 50 m'de bilinen dusmana girdi, 8 kisiden 6'si ~100 sn'de gitti; tek ornek, kural degistirmeden once tekrar edip etmedigi olculur).
 * Komutan karari FLANK olan yerel AI grubu icin: flank basinda etkin sayi, ILK TEMAS (bilinen dusman <= 150 m: lider hizi, formasyon, davranis, mesafe), temastan 60 sn sonra kayip.
 * Log: [FLANK-TEMAS] (grup basina flank basina bir satir, ilk 40). CBA: lambs_danger_flankIzle (varsayilan acik). Yalniz olcum, davranisa dokunmaz.
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_flankIzleStarted") exitWith {false};
lambs_danger_flankIzleStarted = true;
diag_log "[FLANK-TEMAS] flank temas izleyici baslatildi (v8.886)";

[] spawn {
    private _logN = 0;
    while {true} do {
        sleep 2;
        if !(missionNamespace getVariable ["lambs_danger_flankIzle", true]) then { continue };
        {
            private _g = _x;
            if (!local _g || {isNull leader _g} || {isPlayer leader _g}) then { continue };
            private _sayi = {alive _x} count (units _g);
            private _flank = (_g getVariable [QGVAR(cmdSonKarar), ""]) isEqualTo "FLANK";
            private _iz = _g getVariable [QGVAR(flankIz), []];
            if (_iz isEqualTo []) then {
                if (_flank && {_sayi >= 2} && {time > (_g getVariable [QGVAR(flankIzBit), 0])}) then {
                    _g setVariable [QGVAR(flankIz), [time, _sayi, -1, -1, 0, 0, 9999, "", ""]];
                };
                continue
            };
            _iz params ["_t0", "_n0", "_tt", "_dt", "_ht", "_nt", "_dmin", "_form", "_beh"];
            private _l = leader _g;
            private _e = _l findNearestEnemy _l;
            private _de = if (isNull _e) then {9999} else {_l distance2D _e};
            if (_tt < 0) then {
                if (_de <= 150 && {(_l knowsAbout _e) >= (["SUPHE"] call FUNC(bilgiEsik))}) then {
                    _iz set [2, time];
                    _iz set [3, round _de];
                    _iz set [4, round (speed _l)];
                    _iz set [5, _sayi];
                    _iz set [7, formation _g];
                    _iz set [8, behaviour _l];
                    _tt = time;
                };
            };
            if (_tt >= 0) then { _iz set [6, (_dmin min _de)]; };
            private _bit = false;
            if (_tt >= 0 && {(time - _tt) >= 60}) then { _bit = true; };
            if (_sayi isEqualTo 0) then { _bit = true; };
            if (_tt < 0 && {!_flank} && {(time - _t0) > 20}) then { _bit = true; };
            if (!_bit) then { continue };
            _g setVariable [QGVAR(flankIz), []];
            _g setVariable [QGVAR(flankIzBit), time + 90];
            if (_tt < 0) then { continue };   // temas olmadan biten flank loglanmaz
            if (_logN < 40) then {
                _logN = _logN + 1;
                diag_log format ["[FLANK-TEMAS] %1 | %2 | flank basindan ilk temasa %3 sn | ilk temas %4 m (lider hizi %5 km/s, formasyon %6, davranis %7) | etkin %8 -> temasta %9 -> 60 sn sonra %10 (temastan sonra kayip %11) | 60 sn icinde en yakin dusman %12 m", groupId _g, side _g, round (_tt - _t0), _iz select 3, _iz select 4, _iz select 7, _iz select 8, _n0, _iz select 5, _sayi, ((_iz select 5) - _sayi) max 0, round (_iz select 6)];
            };
        } forEach (call FUNC(aktifGruplar));
    };
};
true
