#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * ATESSIZ ASKER TANISI (v8.912; kullanici: 'ates etmeyen asker sayaci ekle, bence motordan o artik'). OLCUM katmani: davranisi DEGISTIRMEZ.
 * AMAC: 'temasta ama ates etmiyor' orani ve NEDENI RPT'de sayiyla gorulsun: mod kapisi mi (hedef alma kapali, taktik kilidi, tedavi, kosucu, ates yasagi, geri cekilme) yoksa motor / gorus mu.
 *
 * ISLEYIS (5 sn'de bir, tick basina en cok 40 asker):
 *   UYGUN ORNEK: yerel, oyuncu olmayan, yaya, saglikli (HEALTHY / INJURED), esir olmayan, silahli asker; grubu temasta (contact damgasi > time);
 *     en yakin bilinen dusman piyade <= 250 m ve knowsAbout >= SEZILDI esigi (canli, bayginsiz, esir olmayan).
 *   ATESSIZ: son 20 sn'de ates etmemis (firedHub sonAtisT).
 *   NEDEN (ilk eslesen): tedavi | geri cekilme / temas kesme / kacis | kosucu (forceMove) | ates yasagi (GREEN / BLUE / WHITE) | hedef alma kapali (disableAI TARGET / AUTOTARGET) |
 *     taktik kilidi | yeniden doldurma / sarjor yok | gorus yok (motor; VIEW gorunurluk < 0.1) | GORUNUR-AMA-ATMIYOR (hicbir kapi yok, dusman gorunur: motor nisan / bilinmeyen kapi).
 * Log: [ATESSIZ] (GORUNUR-AMA-ATMIYOR ilk 25: mesafe, gorunurluk, davranis, combatMode, durus, hiz, komut) + 60 sn [ATESSIZ-OZET]. Karne: ATES ETMEYEN ASKER.
 * CBA: lambs_danger_atessizTani (varsayilan acik; kapali = hic calismaz).
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_atessizTaniStarted") exitWith {false};
lambs_danger_atessizTaniStarted = true;

diag_log "[ATESSIZ] ates etmeyen asker tanisi baslatildi (v8.912; olcum, davranisi degistirmez)";

[] spawn {
    private _sayac = createHashMapFromArray [["uygun", 0], ["atessiz", 0]];
    private _neden = createHashMap;
    private _ozetT = time + 60;
    private _logN = 0;
    while {true} do {
        sleep 5;   // v8.913: sabit 5 sn (dusunSure x18 ile ~0.3 sn'ye dusuyor, olcum katmani izleyici hizina baglanmaz)
        if !(missionNamespace getVariable ["lambs_danger_atessizTani", true]) then { continue };
        private _esik = ["SEZILDI"] call FUNC(bilgiEsik);
        private _adaylar = (call FUNC(aktifBirimler)) select {
            local _x && {alive _x} && {!isPlayer _x} && {isNull objectParent _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {!captive _x}
            && {(side group _x) in [west, east, resistance]} && {(primaryWeapon _x) isNotEqualTo ""}
        };
        private _n = 0;
        {
            if (_n >= 40) exitWith {};
            private _u = _x;
            private _g = group _u;
            if ((_g getVariable [QGVAR(contact), 0]) <= time) then { continue };
            private _e = _u findNearestEnemy _u;
            if (isNull _e || {!alive _e} || {!(_e isKindOf "CAManBase")} || {captive _e} || {(lifeState _e) in ["INCAPACITATED", "UNCONSCIOUS"]}) then { continue };
            private _d = _u distance2D _e;
            if (_d > 250 || {(_u knowsAbout _e) < _esik}) then { continue };
            _n = _n + 1;
            _sayac set ["uygun", (_sayac get "uygun") + 1];
            if ((time - (_u getVariable [QGVAR(sonAtisT), -999])) < 20) then { continue };
            _sayac set ["atessiz", (_sayac get "atessiz") + 1];
            private _vis = [_u, "VIEW", _e] checkVisibility [eyePos _u, eyePos _e];
            private _kn = "";
            if (time < (_u getVariable [QGVAR(tcccBusy), 0])) then { _kn = "tedavi"; } else {
            if ((_g getVariable [QGVAR(isRetreating), false]) || {_g getVariable [QGVAR(isBreakingContact), false]} || {_g getVariable [QGVAR(isEvading), false]}) then { _kn = "geri cekilme / temas kesme / kacis"; } else {
            if ((_u getVariable [QGVAR(forceMove), false]) isEqualTo true) then { _kn = "kosucu (forceMove)"; } else {
            if ((combatMode _g) in ["GREEN", "BLUE", "WHITE"]) then { _kn = "ates yasagi (combatMode)"; } else {
            if (!(_u checkAIFeature "TARGET") || {!(_u checkAIFeature "AUTOTARGET")}) then { _kn = "hedef alma kapali (disableAI)"; } else {
            if (((_u getVariable [QGVAR(reloadState), []]) isNotEqualTo []) || {(_u ammo (primaryWeapon _u)) <= 0}) then { _kn = "yeniden doldurma / sarjor yok"; } else {
            if (_vis < 0.1) then { _kn = "gorus yok (motor)"; } else {
            _kn = ["GORUNUR-AMA-ATMIYOR (serbest)", "GORUNUR + taktik kilidi"] select ((_u getVariable [QGVAR(taktikKilit), 0]) > time);
            }; }; }; }; }; }; };
            _neden set [_kn, (_neden getOrDefault [_kn, 0]) + 1];
            if ((_kn select [0, 7]) isEqualTo "GORUNUR" && {_logN < 25}) then {
                _logN = _logN + 1;
                diag_log format ["[ATESSIZ] %1 | %2 | %3 | dusman %4 m | gorunurluk %5 | knows %6 | davranis %7 combatMode %8 | durus %9 hiz %10 km/sa | komut %11 | son ates %12 sn once",
                    groupId _g, name _u, _kn, round _d, _vis toFixed 2, (_u knowsAbout _e) toFixed 2, behaviour _u, combatMode _g, stance _u, round (speed _u), currentCommand _u, round (time - (_u getVariable [QGVAR(sonAtisT), -999]))];
            };
        } forEach _adaylar;
        if (time >= _ozetT) then {
            _ozetT = time + 60;
            if ((_sayac get "uygun") > 0) then {
                diag_log format ["[ATESSIZ-OZET] 60 sn: uygun %1 | atessiz %2 (%3 %%) | nedenler %4",
                    _sayac get "uygun", _sayac get "atessiz", round (100 * (_sayac get "atessiz") / ((_sayac get "uygun") max 1)),
                    (_neden toArray false) apply { format ["%1=%2", _x select 0, _x select 1] }];
            };
            _sayac set ["uygun", 0];
            _sayac set ["atessiz", 0];
            _neden = createHashMap;
        };
    };
};
true
