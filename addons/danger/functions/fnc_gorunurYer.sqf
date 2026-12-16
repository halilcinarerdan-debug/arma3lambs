#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * GORUNUR YER DEGISTIRME (v8.860; kullanici: 'araziyi de bak' + 'siperi gercekten kusursuz kullanmiyorlar'; RPT 8434b299: hareketsiz 590 ornegin %32'si KENDI duruşunda dusmana gorunur; bunlarin 162'si yatsa bile gizli degil, yalniz 24'u yatinca gizli olur = durus degil YER degistirmek gerekir):
 * Temasta, hareketsiz, bilinen dusman 25 m - CBA gorunurYerMaxM arasinda iken asker hem GOZ yuksekliginden hem YATIK (0.4 m) yuksekliginden dusmana gorunuyorsa (VIEW LOD hatti acik + arazi kesmiyor) ve bu durum CBA gorunurYerS sn boyunca surerse
 * acikSiper (normal yol: tekrar araligi, 'kendi siperinde kal', yoldayken kilit, es zamanli hareket siniri GECERLI; arazi kivrimi + cok acili + cok tehdit testleri) ile YENI yer aranir. Yer degistirdikten sonra asker icin 20 sn (x sakinlik) yeniden denenmez.
 * ATLANIR: oyuncu / oyuncu komutasi, arac, bina ici, forceMove, taktikKilit, kose temkini, sarjor / bomba / tedavi, panik, teslim, retreat / kacis / temas kesme / pusu / sniper / mevzi gruplari.
 * CBA: lambs_danger_gorunurYer (varsayilan KAPALI), gorunurYerS (gorunme suresi), gorunurYerMaxM (en uzak dusman). Log: [GORUNUR-YER] (ilk 20) + [GORUNUR-YER-OZET] 60 sn.
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_gorunurYerStarted") exitWith {false};
lambs_danger_gorunurYerStarted = true;

diag_log "[GORUNUR-YER] gorunur yer degistirme (yatsa bile gorunen asker yeni yer arar) baslatildi (v8.860)";

[] spawn {
    private _logN = 0;
    private _say = createHashMapFromArray [["kontrol", 0], ["gorunur", 0], ["yerDegis", 0], ["yurunmedi", 0]];
    private _ozetT = time + 60;
    while {true} do {
        sleep ([2, true, false, "gorunurYer"] call FUNC(dusunSure));
        if !(missionNamespace getVariable ["lambs_danger_gorunurYer", false]) then { continue };
        private _beklS = ((missionNamespace getVariable ["lambs_danger_gorunurYerS", 5]) max 2) min 30;
        private _maxM = ((missionNamespace getVariable ["lambs_danger_gorunurYerMaxM", 400]) max 60) min 600;
        private _sak = [] call FUNC(sakinlik);
        private _esik = ["SUPHE"] call FUNC(bilgiEsik);
        private _n = 0;
        {
            private _u = _x;
            if (_n >= 8) exitWith {};
            if (
                !local _u || {isPlayer _u} || {!alive _u} || {!isNull objectParent _u} || {!((lifeState _u) in ["HEALTHY", "INJURED"])}
                || {captive _u} || {_u getVariable [QGVAR(teslim), false]} || {(speed _u) > 1.5} || {(insideBuilding _u) > 0.5}
                || {time < (_u getVariable [QGVAR(gorunurBekT), 0])}
                || {(([(group _u)] call FUNC(temasSeviye)) > 2) && {!([group _u] call FUNC(bilinenYakin))}}   // v8.864: bilinen dusman yakinsa temasli gibi
                || {(_u getVariable [QGVAR(forceMove), false]) isEqualTo true} || {(_u getVariable [QGVAR(taktikKilit), 0]) > time} || {!isNil {_u getVariable QGVAR(koseAktif)}} || {!isNil {_u getVariable QGVAR(yanGuv)}}
                || {(_u getVariable [QGVAR(reloadState), []]) isNotEqualTo []} || {(_u getVariable [QGVAR(grState), []]) isNotEqualTo []} || {time < (_u getVariable [QGVAR(tcccBusy), 0])} || {time < (_u getVariable [QGVAR(panikBitis), 0])}
                || {(group _u) getVariable [QGVAR(isRetreating), false]} || {(group _u) getVariable [QGVAR(isEvading), false]} || {(group _u) getVariable [QGVAR(isBreakingContact), false]}
                || {(group _u) getVariable [QGVAR(isAmbushing), false]} || {(group _u) getVariable [QGVAR(sniperTeam), false]} || {[(group _u)] call FUNC(mevziDeMi)}
                || {[_u] call FUNC(oyuncuKomutaMi)}
            ) then { if (!isNil {_u getVariable QGVAR(gorunurT)}) then { _u setVariable [QGVAR(gorunurT), nil]; }; continue };
            private _e = _u findNearestEnemy _u;
            if (isNull _e || {!alive _e} || {!(_e isKindOf "CAManBase")} || {(_u distance2D _e) < 25} || {(_u distance2D _e) > _maxM} || {(_u knowsAbout _e) < _esik}) then { if (!isNil {_u getVariable QGVAR(gorunurT)}) then { _u setVariable [QGVAR(gorunurT), nil]; }; continue };
            _n = _n + 1;
            _say set ["kontrol", (_say get "kontrol") + 1];
            private _tgt = aimPos _e;
            private _gorunur = {
                params ["_h"];
                private _p = (getPosASL _u) vectorAdd [0, 0, _h];
                ((lineIntersectsSurfaces [_p, _tgt, _u, _e, true, 1, "VIEW", "NONE"]) isEqualTo []) && {!(terrainIntersectASL [_p, _tgt]) || {!([eyePos _e, getPosASL _u, _h] call FUNC(arazGuvenli))}}   // v8.862: gorunur YA DA kirilgan arazi (tek isinla gizli, yan aci / derinlik testinden gecmeyen)
            };
            // yatik (0.4 m) yukseklikten bile gorunuyorsa (ya da arazi ortusu kirilgansa) hicbir durusta gizli degil
            private _hep = ([0.4] call _gorunur) && {[((eyePos _u) select 2) - ((getPosASL _u) select 2)] call _gorunur};
            if (!_hep) then { _u setVariable [QGVAR(gorunurT), nil]; continue };
            _say set ["gorunur", (_say get "gorunur") + 1];
            private _gt = _u getVariable [QGVAR(gorunurT), -1];
            if (_gt < 0) then { _u setVariable [QGVAR(gorunurT), time]; continue };
            if ((time - _gt) < _beklS) then { continue };
            _u setVariable [QGVAR(gorunurT), nil];
            _u setVariable [QGVAR(gorunurBekT), time + (20 * (1 + _sak))];
            private _r = [_u, _e] call FUNC(acikSiper);
            if (_r isEqualTo true) then {
                _say set ["yerDegis", (_say get "yerDegis") + 1];
                if (_logN < 20) then { _logN = _logN + 1; diag_log format ["[GORUNUR-YER] %1 | %2 | dusman %3 m | %4 sn boyunca yatsa bile gorunur -> yeni siper arandi (acikSiper kabul)", groupId (group _u), name _u, round (_u distance2D _e), round (time - _gt)]; };
            } else {
                _say set ["yurunmedi", (_say get "yurunmedi") + 1];
                _u setVariable [QGVAR(gorunurBekT), time + (8 * (1 + _sak))];
            };
        } forEach (call FUNC(aktifBirimler));
        if (time > _ozetT) then {
            _ozetT = time + 60;
            if ((_say get "kontrol") > 0) then {
                diag_log format ["[GORUNUR-YER-OZET] 60 sn: kontrol %1 | yatsa bile gorunur %2 | yeni siper arandi (kabul) %3 | acikSiper reddetti / uygun yer yok %4", _say get "kontrol", _say get "gorunur", _say get "yerDegis", _say get "yurunmedi"];
            };
            { _say set [_x, 0]; } forEach (keys _say);
        };
    };
};
true
