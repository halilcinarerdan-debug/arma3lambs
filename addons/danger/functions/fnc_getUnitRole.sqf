#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * Askerin taktik rolunu doner.
 *
 * NOT: CfgWeapons >> type tum birincil silahlarda 1'dir (MG dahil), 4 = launcher.
 *      Eski kodlardaki `_wpnType in [4, 5]` MG'yi hic yakalamiyordu.
 *      Burada MG, takili sarjor kapasitesi (>= 75: kayis/kutu/davul) veya
 *      bilinen MG ad kaliplariyla tespit edilir. Sonuc silah basina onbelleklenir.
 *
 * Arguments:
 * 0: unit <OBJECT>
 * 1: gercek rol <BOOL> (true: v8.64 'baski tufekcisi' atamasi YOK SAYILIR; dusman gucu hesabi icin) default false
 *
 * Return Value:
 * "MG" | "AT" | "MARKSMAN" | "MEDIC" | "RIFLE"   (oncelik: MG > AT > MARKSMAN > MEDIC)
 *
 * Example:
 * [bob] call lambs_danger_fnc_getUnitRole;
 *
 * Public: No
*/

params [["_unit", objNull, [objNull]], ["_gercek", false, [false]]];
if (isNull _unit) exitWith {"RIFLE"};

private _primary = primaryWeapon _unit;
private _launcher = secondaryWeapon _unit;

// ---------------------------------------------------------------------------
// Silah bazli rol (config okumasi pahali -> birim uzerinde onbellek)
// ---------------------------------------------------------------------------
private _onbellek = _unit getVariable [QGVAR(roleCache), ["", "RIFLE"]];
private _silahRol = "RIFLE";

if ((_onbellek select 0) isEqualTo _primary) then {
    _silahRol = _onbellek select 1;
} else {
    if (_primary isNotEqualTo "") then {
        private _ad = toUpper _primary;

        private _mag = (primaryWeaponMagazine _unit) param [0, ""];
        if (_mag isEqualTo "") then {
            _mag = (getArray (configFile >> "CfgWeapons" >> _primary >> "magazines")) param [0, ""];
        };
        private _kapasite = getNumber (configFile >> "CfgMagazines" >> _mag >> "count");

        private _mgAd = (["LMG", "MG3", "MG4", "M249", "M60", "PKM", "PKP", "MK200", "ZAFIR", "NEGEV", "SPMG", "RPK", "MG42", "_MG_", "MINIMI"] findIf {
            (_ad find _x) >= 0
        }) > -1;

        private _nisanciAd = (["SRIFLE", "DMR", "EBR", "MK14", "SVD", "MAR10", "_LRR", "GM6", "M200", "AS50"] findIf {
            (_ad find _x) >= 0
        }) > -1;

        _silahRol = if (_kapasite >= 75 || _mgAd) then {
            "MG"
        } else {
            ["RIFLE", "MARKSMAN"] select (_nisanciAd)
        };
    };
    _unit setVariable [QGVAR(roleCache), [_primary, _silahRol]];
};

// ---------------------------------------------------------------------------
// v8.894 AD / ROL ACIKLAMASI TARAMASI (kullanici: 'bazi factionlarda hepsi Rifleman ama AT / MG gibi ekipman var; isme de baksin akilli taransin'): silah rolu RIFLE ise
//   sinif adi (typeOf) ve roleDescription belirteclerine (_ ya da bosluk / @ ile ayrilmis TAM sozcuk) bakilir: MG (ar, lmg, mmg, autorifleman, machinegunner, saw), MARKSMAN (marksman, sniper, dmr, sharpshooter),
//   MEDIC (medic, corpsman, cls, paramedic, doctor). Sonuc birim basina onbellekte (sinif + aciklama degismedikce yeniden taranmaz). AT icin sinif adi YETMEZ (gercek launcher + mermi sarti sürer).
//   CBA rolAdTara (varsayilan acik).
// ---------------------------------------------------------------------------
private _adRol = "";
if (missionNamespace getVariable ["lambs_danger_rolAdTara", true]) then {
    private _tip = typeOf _unit;
    private _ac = _unit getVariable [QGVAR(roleAdCache), ["", ""]];
    if ((_ac select 0) isEqualTo _tip) then { _adRol = _ac select 1; } else {
        private _belirtec = ((toLower _tip) splitString "_") + ((toLower (roleDescription _unit)) splitString " @_-");
        _adRol = if (_belirtec findIf {_x in ["ar", "lmg", "mmg", "autorifleman", "machinegunner", "saw", "mg"]} >= 0) then {"MG"} else {
            if (_belirtec findIf {_x in ["marksman", "sniper", "dmr", "sharpshooter"]} >= 0) then {"MARKSMAN"} else {
                if (_belirtec findIf {_x in ["medic", "corpsman", "cls", "paramedic", "doctor"]} >= 0) then {"MEDIC"} else {""}
            }
        };
        _unit setVariable [QGVAR(roleAdCache), [_tip, _adRol]];
    };
};
if (_silahRol isEqualTo "RIFLE" && {_adRol in ["MG", "MARKSMAN"]}) then { _silahRol = _adRol; };

// ---------------------------------------------------------------------------
// Dinamik katman: AT (mermisi VAR mi?) / MEDIC
// ---------------------------------------------------------------------------
private _rol = _silahRol;
if (_silahRol isNotEqualTo "MG") then {
    // AT = LAMBS bayraklariyla GERCEK anti-tank (AA / flare / AP launcher AT sayilmaz)
    private _atFn = missionNamespace getVariable ["lambs_danger_fnc_isATUnit", {params ["_u"]; (secondaryWeapon _u) isNotEqualTo "" && {(_u ammo (secondaryWeapon _u)) > 0}}];
    if (_launcher isNotEqualTo "" && {[_unit] call _atFn}) then {
        _rol = "AT";
    } else {
        if (_silahRol isEqualTo "RIFLE" && {(_unit getUnitTrait "medic") || {_adRol isEqualTo "MEDIC"}}) then {
            _rol = "MEDIC";
        };
    };
};

// v8.64: BASKI TUFEKCISI — squad'da gercek MG yoksa fnc_baskiTufekci bir tufekliyi (QGVAR(baskiTuf) = true) otomatik tufekci / MG rolune atar; kendi birimler MG sayilir.
//   Dusman gucu hesabinda (gercek = true) bu atama yok sayilir (dusmanin tufeklisini MG sanmayalim).
if (!_gercek && {_rol isEqualTo "RIFLE"} && {_unit getVariable [QGVAR(baskiTuf), false]}) then { _rol = "MG"; };

_rol
