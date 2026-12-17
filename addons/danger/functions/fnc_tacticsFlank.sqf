#include "script_component.hpp"
/*
 * Author: nkenny
 * Group conducts probing flanking manoeuvre
 *
 * Arguments:
 * 0: group executing tactics <GROUP> or group leader <UNIT>
 * 1: group target <OBJECT> or position <ARRAY>
 * 2: units in group, default all <ARRAY>
 * 3: default overwatch destination <ARRAY>
 * 4: delay until unit is ready again <NUMBER>
 *
 * Return Value:
 * Bool
 *
 * Example:
 * [bob, angryBob] call lambs_danger_fnc_tacticsFlank;
 *
 * Public: No
*/
params ["_group", "_target", ["_units", []], ["_overwatch", []], ["_delay", 120]];

// group is missing
if (isNull _group) exitWith {false};

// get leader
if (_group isEqualType objNull) then {_group = group _group;};
// v8.257: hendekte / mevzideki grup bu taktigi uygulamaz (fnc_mevziTutMu)
if ([_group] call FUNC(mevziTutMu)) exitWith {false};
if ((units _group) isEqualTo []) exitWith {false};
private _unit = leader _group;

// find target
_target = _target call CBA_fnc_getPos;
if ((_target select 2) > 6) then {
    _target set [2, 0.5];
};

// check CQB ~ exit if in close combat other functions will do the work - nkenny
if (_unit distance2D _target < GVAR(cqbRange)) exitWith {
    [_group, _target] call FUNC(tacticsAssault);
    false
};

// reset tactics
_group setVariable [QGVAR(isExecutingTactic), true];
// v8.945 TAKILI KANAT BAYRAGI (RPT 189900e1 / 1c7a81ed: [ANOMALI] BAYRAK-TAKILI 200 sn 'karar HOLD | gorev Group Flank' + KILIT-UZUN 120-150 sn + LIDER-YALNIZ 100 m 4+ dk): asagidaki zamanlayici taktik cagrildiktan
//   _delay (120) sn sonra grup BOUNDING / geri cekilme / temas kesme / kacis icindeyse HICBIR sey yapmayip ASLA tekrar denemiyordu; o taktik 'kendi temizligini yapar' varsayimi flank bayragi icin dogru degildi
//   (bounding bitince isExecutingTactic / currentTactic / forceMove / DOWN durusu temizlenmiyordu, bayrak LAMBS ve ELITE katmanlarini sonsuza dek kilitliyordu). Artik engel varsa 8 sn'de bir YENIDEN DENENIR (en cok 480 sn);
//   daha yeni bir flank cagrisi gelirse (flankTok degisir) eski zamanlayici birakilir.
private _tok = time + (random 0.001);
_group setVariable [QGVAR(flankTok), _tok];
private _kontrol = {
    params [["_group", grpNull], ["_speedMode", "NORMAL"], ["_formation", "WEDGE"], ["_tok", 0], ["_t0", 0], ["_self", {}]];
    if (isNull _group) exitWith {};
    // v8.679 GECIKEN TAKTIK ZAMANLAYICISI KORUMASI (RPT 657502f7: koşucular MOVE komutunda ama hedef modu 'LEADER PLANNED' = liderin / formasyonun planini izliyor (doFollow), lider durunca yerinde bekliyor; 5 / 20 varis):
    //   geri cekilme / bounding / kacis / kacma sirasinda zamanlayici HICBIR sey yapmaz (kendi temizligini ilgili taktik yapar) - v8.945: ama ENGEL kalkana kadar tekrar dener.
    if (!(_group getVariable [QGVAR(isRetreating), false]) && {!(_group getVariable [QGVAR(isBounding), false])} && {!(_group getVariable [QGVAR(isBreakingContact), false])} && {!(_group getVariable [QGVAR(isEvading), false])}) then {
        _group setVariable [QGVAR(isExecutingTactic), nil];
        _group setVariable [QEGVAR(main,currentTactic), nil];
        _group setSpeedMode _speedMode;
        // v8.61 FORMASYON FELCI KOK NEDENI: geri yazma YOK; taktik bitince formasyonu fnc_commanderFormation / selectFormation belirler (tacticsHold ile ayni cozum).
        {
            _x setVariable [QEGVAR(main,currentTask), nil, EGVAR(main,debug_functions)];
            _x setVariable [QGVAR(forceMove), nil];
            _x setUnitPos "AUTO";
            _x doFollow (leader _x);
        } forEach (units _group);
    } else {
        if ((_group getVariable [QGVAR(flankTok), 0]) isEqualTo _tok && {time < (_t0 + 480)}) then {
            [_self, [_group, _speedMode, _formation, _tok, _t0, _self], 8] call CBA_fnc_waitAndExecute;
        };
    };
};
[
    {
        params [["_group", grpNull], ["_delay", 0]];
        time > _delay || {isNull _group} || { !(_group getVariable [QGVAR(isExecutingTactic), false]) }
    },
    {
        params [["_group", grpNull], "", ["_speedMode", "NORMAL"], ["_formation", "WEDGE"], ["_tok", 0], ["_t0", 0], ["_kontrol", {}]];
        [_group, _speedMode, _formation, _tok, _t0, _kontrol] call _kontrol;
    },
    [_group, time + _delay, speedMode _unit, formation _unit, _tok, time, _kontrol]
] call CBA_fnc_waitUntilAndExecute;

// find units
if (_units isEqualTo []) then {
    _units = _unit call EFUNC(main,findReadyUnits);
};

// add loaded units
_units append ((units _unit) select {((assignedVehicleRole _x) select 0) isEqualTo "cargo"});
_units = [_units] call FUNC(rolManevra);   // v8.661 ROL DISIPLINI: MG / saglikci / nisanci kanatta KOSMAZ
if (_units isEqualTo []) exitWith {false};

// v8.669 ZAMANLI KANAT (yol haritasi madde 3): BASKI EKIBI = manevra disinda kalan canli, hazir piyadeler (MG / AT / saglikci / nisanci); yoksa ve >= 4 manevra askeri varsa dusmana en yakin 1/3'u
//   (lider haric) baski ekibi olur. Manevra ekibi baski kurulana kadar BEKLER (fnc_kanatBaski). CBA lambs_danger_kanatZamanli (kapali = eski: 2-10 sn sonra dogrudan doGroupFlank).
private _kanatDestek = [];
if (missionNamespace getVariable ["lambs_danger_kanatZamanli", true]) then {
    _kanatDestek = (units _group) select {
        alive _x && {isNull objectParent _x} && {!(_x in _units)} && {_x isNotEqualTo _unit} && {!isPlayer _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]}
        && {!captive _x} && {time >= (_x getVariable [QGVAR(tcccBusy), 0])} && {(_x getVariable [QGVAR(reloadState), []]) isEqualTo []} && {(_x getVariable [QGVAR(grState), []]) isEqualTo []}
    };
    if (_kanatDestek isEqualTo [] && {(count _units) >= 4}) then {
        private _havuz = (_units select {_x isNotEqualTo _unit}) apply {[_x distance2D _target, _x]};
        _havuz sort true;
        _kanatDestek = (_havuz select [0, ceil ((count _units) / 3)]) apply {_x select 1};
        _units = _units - _kanatDestek;
    };
};

// find vehicles
private _vehicles = [_unit] call EFUNC(main,findReadyVehicles);

// sort building locations
private _posList = [_target, 12, true, false] call EFUNC(main,findBuildings);
_posList append ((nearestTerrainObjects [ _target, ["HIDE", "TREE", "BUSH", "SMALL TREE"], 8, false, true]) apply { (getPosATL _x) vectorAdd [0, 0, random 2] });
_posList pushBack _target;

// find overwatch position
if (_overwatch isEqualTo []) then {
    private _distance2D = ((_unit distance2D _target) * 0.66) min 250;
    _overwatch = selectBestPlaces [_target, _distance2D, "(2 * hills) + (2 * (forest + trees + houses)) - (2 * meadow) - (2 * windy) - (2 * sea) - (10 * deadBody)", 20 , 4] apply {[(_x select 0) distance2D _unit, _x select 0]};
    _overwatch = _overwatch select {!(surfaceIsWater (_x select 1))};
    _overwatch sort true;
    _overwatch = _overwatch apply {_x select 1};
    if (_overwatch isEqualTo []) then {_overwatch pushBack ([ASLToAGL (getPosASL _unit), _distance2D, 100, 8, _target] call EFUNC(main,findOverwatch));};
    _overwatch = _overwatch select 0;
};

// set tasks
_unit setVariable [QEGVAR(main,currentTarget), _target, EGVAR(main,debug_functions)];
_unit setVariable [QEGVAR(main,currentTask), "Tactics Flank", EGVAR(main,debug_functions)];

// set group task
_group setVariable [QEGVAR(main,currentTactic), "Flanking", EGVAR(main,debug_functions)];

// gesture
[_unit, ["gestureGo"]] call EFUNC(main,doGesture);
[_units select -1, "gestureGoB"] call EFUNC(main,doGesture);

// leader callout
[_unit, "combat", "flank", 125] call EFUNC(main,doCallout);

// set speedmode
_unit setSpeedMode "FULL";

// prevent units from being mounted!
_units allowGetIn false;

// ready group
_group setFormDir (_unit getDir _target);
_group setVariable [QGVAR(taktikFormT), time];
// v8.270: kanat hareketi ortulu / dar rota = manga kolonu (K: MCWP 3-11.2 3102b(1)(c)); dosya yalniz olaganustu durumda (TC 3-21.76 6-13)
if ((formation _group) isNotEqualTo "COLUMN") then { [_group, "COLUMN", "flank", 1] call FUNC(formSet); };
{
    _x setUnitPos "DOWN";
    _x forceSpeed -1;
    _x setVariable [QGVAR(forceMove), true];
} forEach (_units select {isNull objectParent _x});

// leader smoke ~ deploy concealment to enable movement
if (!GVAR(disableAutonomousSmokeGrenades) && {[_group, "DIGER"] call (missionNamespace getVariable ["lambs_danger_fnc_sisButce", {true}])}) then {_unit setVariable [QGVAR(sisIzin), time + 15]; [_unit, _overwatch] call EFUNC(main,doSmoke);};   // v8.330: ortak sis butcesi

// function
if (_kanatDestek isEqualTo []) then {
    [{_this call EFUNC(main,doGroupFlank)}, [_group, _units, _vehicles, _posList, _overwatch], 2 + random 8] call CBA_fnc_waitAndExecute;
} else {
    // v8.669: baski ekibi ates kurar, sonra manevra baslar; baski manevra boyunca tazelenir
    [_group, _target, _kanatDestek, [_group, _units, _vehicles, _posList, _overwatch]] call FUNC(kanatBaski);
};

// debug
if (EGVAR(main,debug_functions)) then {
    ["%1 TACTICS FLANK (%2 with %3 units and %6 vehicles @ %4m with %5 positions)", side _unit, name _unit, count _units, round (_unit distance2D _overwatch), count _posList, count _vehicles] call EFUNC(main,debugLog);
    private _m = [_unit, "tactics flank", _unit call EFUNC(main,debugMarkerColor), "hd_arrow"] call EFUNC(main,dotMarker);
    private _mt = [_overwatch, "", _unit call EFUNC(main,debugMarkerColor), "hd_objective"] call EFUNC(main,dotMarker);
    {_x setMarkerSizeLocal [0.6, 0.6];} forEach [_m, _mt];
    _m setMarkerDirLocal (_unit getDir _overwatch);
    [{{deleteMarker _x;true} count _this;}, [_m, _mt], _delay + 30] call CBA_fnc_waitAndExecute;
};

// end
true
