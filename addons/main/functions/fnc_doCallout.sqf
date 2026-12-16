#include "script_component.hpp"
/*
 * Author: joko // Jonas
 *
 *
 * Arguments:
 * 0: Unit that does the Callout <OBJECT>
 * 1: Current Unit Behavior <STRING>
 * 2: Call out <STRING>
 * 3: Distance the callout is heard <NUMBER> (default: 10)
 *
 * Return Value:
 * Nothing
 *
 * Example:
 * [bob, "Normal", "ManDown", 100] call lambs_main_fnc_doCallout;
 *
 * Public: Yes
*/

if (GVAR(disableAICallouts)) exitWith {};

params [
    ["_unit", objNull, [objNull]],
    ["_behavior", "", [""]],
    ["_callout", "micout", [""]],
    ["_distance", 100, [0]]
];

if (isPlayer _unit || {!(_unit call FUNC(isAlive))} || {captive _unit} || {_unit getVariable ["lambs_danger_teslim", false]}) exitWith {};   // v8.581: teslim olan / etkisiz asker callout yapmaz (bilgi kaynagi degil)

// check timing
private _time = _unit getVariable [QGVAR(calloutTime), 0];
if (_time >= time) exitWith {
    if (GVAR(debug_functions)) then {
        ["%1 callout too early (%2 in %3s)", side _unit, name _unit, time - _time] call FUNC(debugLog);
    };
};

// ELITE: grup bazli konusma kisitlamasi (komutan / grup surekli ayni seyi bagirmasin)
//   - grupta herhangi biri 16 sn icinde konustuysa sus
//   - ayni cagri ayni grupta 40 sn icinde tekrar edilmez (olum / panik / yaralanma haric)
private _grp = group _unit;
private _acil = (toLowerANSI _callout) in ["mandown", "panic", "eject", "grenadeout"];
if (!_acil && {((_grp getVariable ["lambs_main_calloutGrupZaman", 0]) > time) || {(_grp getVariable [format ["lambs_main_callout_%1", toLowerANSI _callout], 0]) > time}}) exitWith {};

// v8.633 CQB SESSIZ (kullanici: 'cqb menzili icinde konusmalarini kapatabilecegimiz bir ayar ekle, konusmasinlar el hareketleri ile iletisim kursunlar'): CBA cqbSessiz acikken bilinen dusman cqbSessizM (m) icindeyse sesli callout YOK; yerine el isareti (jest) oynatilir, 'konusuyor' bayragi (dusmana bilgi) yazilmaz
private _sessiz = false;
if (missionNamespace getVariable ["lambs_danger_cqbSessiz", true]) then {
    private _enS = _unit findNearestEnemy _unit;
    private _cM = missionNamespace getVariable ["lambs_danger_cqbSessizM", 50];
    _sessiz = !isNull _enS && {alive _enS} && {(_unit distance _enS) <= _cM};
    // v8.720 (kullanici: 'adamlarin sesini cqbde duyuyoruz'; RPT 25f1fef7: bot konusmalarinin 11 / 17'si en yakin GERCEK dusman 1-85 m'deyken yapildi, cqbSessizM 100): findNearestEnemy yalniz birimin BILDIGI dusmani dondurur (BI wiki: grup hic dusman bilmiyorsa null; en yakin gercek dusman olmayabilir) -> CQB'de seni henuz bilmeyen bot konusuyordu.
    //   Artik bilinen dusman yoksa / uzaktaysa bile, cqbSessizM icinde GERCEK konumda canli dusman piyade (sivil / esir / baygin haric) varsa sessiz kalinir.
    if (!_sessiz) then {
        private _sd = side group _unit;
        // v8.935 (RPT 63469e09: dusman 7 m'deyken 1 konusma): nearEntities ["CAManBase"] arac icindeki muretebati dondurmez -> arac + muretebati da tara
        private _cmAday = [];
        {
            if (_x isKindOf "CAManBase") then { _cmAday pushBack _x } else { _cmAday append (crew _x) };
        } forEach (_unit nearEntities [["CAManBase", "LandVehicle", "Air", "Ship"], _cM]);
        _sessiz = (_cmAday findIf {
            alive _x && {!captive _x || {isPlayer _x}} && {(side group _x) isNotEqualTo civilian} && {(_sd getFriend (side group _x)) < 0.6} && {(lifeState _x) in ["HEALTHY", "INJURED"]}
        }) >= 0;
    };
};
if (_sessiz) exitWith {
    private _jest = switch (toLowerANSI _callout) do {
        case "contact": {"gesturePoint"};
        case "grenadeout": {"gestureFreeze"};
        case "mandown": {"gestureCover"};
        case "suppress": {"gestureCeaseFire"};
        default {["gestureGo", "gestureAdvance", "gestureFollow"]};
    };
    [_unit, _jest] call FUNC(doGesture);
    _unit setVariable [QGVAR(calloutTime), time + 4, true];
    _grp setVariable ["lambs_main_calloutGrupZaman", time + 16];
};

private _speaker = speaker _unit;
if (toUpperANSI(_speaker) in ["", "ACE_NOVOICE"]) exitWith {}; // Early Exit if Unit is "Mute"

switch (toLowerANSI(_callout)) do {
    case ("contact"): {
        _callout = selectRandom ["ContactE_1", "ContactE_2", "ContactE_3", "Danger"];
    };
    case ("grenadeout"): {
        _callout = selectRandom ["ThrowingGrenadeE_1", "ThrowingGrenadeE_2", "ThrowingGrenadeE_3"];
    };
    case ("mandown"): {
        _callout = selectRandom ["ManDownE", "WeLostOneE", "WeGotAManDownE"];
    };
    case ("suppress"): {
        _callout = selectRandom ["CombatGenericE", "CheeringE", "SuppressingE", "Suppressing"];
    };
    case ("panic"): {
        _callout = selectRandom ["HealthSomebodyHelpMe", "HealthNeedHelp", "HealthWounded", "HealthMedic", "CombatGenericE"];
    };
    case ("flank"): {
        _callout = selectRandom ["OnYourFeet", "Advance", "FlankLeft", "FlankRight"];
    };
    case ("eject"): {
        _callout = selectRandom ["Eject", "EndangeredE"];
    };
};

private _cacheName = format ["%1_%2_%3_%4", QGVAR(callouts), _speaker, _behavior, _callout];
private _cachedSounds = GVAR(CalloutCacheNamespace) getVariable _cacheName;

if (isNil "_cachedSounds") then {
    private _protocolConfig = configFile >> (getText (configFile >> "CfgVoice" >> _speaker >> "protocol")) >> "Words";
    if (_behavior != "" && {isClass (_protocolConfig >> _behavior)}) then {
        _protocolConfig = _protocolConfig >> _behavior;
    };

    _cachedSounds = getArray (_protocolConfig >> _callout);
    private _deleted = false;
    {
        private _sound = toLowerANSI _x;
        if (_sound == "") then {
            _deleted = true;
            _cachedSounds set [_forEachIndex, objNull];
            continue;
        };

        private _hasFileEnding = _sound regexMatch ".+?\.(?:ogg|wss|wav|mp3)$/io";

        if (_sound select [0, 1] != "\") then {
            _sound = (getArray (configFile >> "CfgVoice" >> _speaker >> "directories") select 0) + _sound;
        };
        if (_sound select [0, 1] == "\") then {
            _sound = _sound select [1];
        };

        if (!_hasFileEnding && {!fileExists _sound}) then {
            {
                if (fileExists (_sound + _x)) exitWith {
                    _sound = _sound + _x;
                };
            } forEach [".ogg", ".wss", ".wav", ".mp3"];
        };

        if (!_hasFileEnding || {!fileExists _sound}) then {
            _deleted = true;
            _cachedSounds set [_forEachIndex, objNull];
            continue;
        };

        _cachedSounds set [_forEachIndex, _sound];
    } forEach _cachedSounds;

    if (_deleted) then {
        _cachedSounds = _cachedSounds - [objNull];
    };

    GVAR(CalloutCacheNamespace) setVariable [_cacheName, _cachedSounds];
};

// no sounds found
if (_cachedSounds isEqualTo []) exitWith {
    if (GVAR(debug_functions)) then {
        private _str = ["WARNING: Callout %1 in behavior %3 for speaker %2 was not found!", "WARNING: Callout %1 for speaker %2 was not found!"] select (_behavior == "");
        private _arr = [_str, _callout, _speaker, _behavior];
        _arr call FUNC(debugLog);
        _arr call BIS_fnc_error;
    };
};

private _sound = selectRandom _cachedSounds;
// tani (ELITE): kim ne soyledi (ilk 300 satir) — "ilerle / dur / take cover" spam'ini RPT'den izlemek icin
if (isNil "lambs_main_cagriLogN") then { lambs_main_cagriLogN = 0; };
if (lambs_main_cagriLogN < 300) then {
    lambs_main_cagriLogN = lambs_main_cagriLogN + 1;
    diag_log format ["[CAGRI] %1 | %2 | cagri:%3 | davranis:%4 | mesafe:%5", groupId _grp, name _unit, _callout, _behavior, _distance];
};
playSound3D [_sound, _unit, isNull (objectParent _unit), eyePos _unit, 5, pitch _unit, _distance];
// v8.535 KONUSMA: callout suresince (~2.2 sn) bu birim 'konusuyor' (STEALTH degilse dusman kisitli mesafede duyar; fnc_adimKonusma)
_unit setVariable ["lambs_danger_konusmaBit", serverTime + 2.2, true];
_unit setVariable ["lambs_danger_konusmaMes", _distance, true];   // v8.573: callout sesinin GERCEK duyulma mesafesi (playSound3D maxDistance) - bilgi aktarimi da ayni menzilde (eskiden sabit 60 m; RPT: konusma duyulma 0)
[_unit, true] remoteExecCall ["setRandomLip", 0];
[{
    _this remoteExecCall ["setRandomLip", 0];
}, [_unit, false], 1] call CBA_fnc_waitAndExecute;
if (GVAR(debug_functions)) then {
    ["%1 callout (%2 called %3!)", side _unit, name _unit, _callout] call FUNC(debugLog);
};

// set time until next callout
_unit setVariable [QGVAR(calloutTime), time + 4, true];
_grp setVariable ["lambs_main_calloutGrupZaman", time + 16];
_grp setVariable [format ["lambs_main_callout_%1", toLowerANSI _callout], time + 40];
