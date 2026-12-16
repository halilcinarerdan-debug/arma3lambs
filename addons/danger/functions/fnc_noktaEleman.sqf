#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * v8.375 ILERI GOZCU / NOKTA ELEMANI GERCEKTEN ONDE (kullanici: 'takim liderleri en onden gidiyor bunu istemiyorum, eskiden ileri gozlemci vardi'): eski kosullar (>= 6 asker + 'temas muhtemel' [son temas < 240 sn / 700 m dusman]
 *   + lider > 4 km/s + her durusta SERBEST + 20 sn bekleme) pratikte hic saglanmiyordu (RPT 04:05 ozet: 'lider durdu / yavas:21, temas:6, KURULDU:0' = 90 sn'de hic nokta elemani kurulmadi, [DOKTRIN] komutan_onde:true).
 *   Yeni: >= 4 asker (4-5 kisi: 1, >= 6 kisi: 2 nokta elemani), temas muhtemel kosulu YOK (kitapta point man her zaman onde gider), 'temas' = son 25 sn gercek ates / baski / 80 m'de bilinen dusman
 *   (grup temas bayragi AllClear'a kadar +600 sn tutuldugu icin kullanilmaz), lider kisa duraklamalarinda (< 10 sn) nokta elemani yerinde kalir, serbest birakma sonrasi bekleme 20 -> 8 sn,
 *   lider hedefine (expectedDestination) < 55 m kaldiysa nokta elemani hedefe gider (asmaz), yerlesim yerinde (>= 3 bina / 25 m) onde mesafe 25 m, ileri gozcu (fnc_gozcuRto, durbunlu) once secilir.
 * NOKTA ELEMANI — TRAVELING OVERWATCH (v8.66): temas muhtemelken hareket halindeki squad'in onunde 2 askerlik gozetleme / nokta elemani.
 *
 * Doktrin ilkesi (genel; sayisal esik kaynakta yok — MCWP 3-11.2 / TC 3-21.76'da ayrintisi alintilanmadi): traveling overwatch = on takim ana govdenin ONUNDE gider, ana govde destek mesafesinde izler;
 * temas olursa on takim temas kurar, ana govde manevra / destek eder.
 * Kosullar (5 sn'de bir, yerel AI grup): >= 6 canli piyade, lider hareket halinde (> 4 km/s), temas YOK, taktik / retreat / evade / bounding / temas kesme / keskin nisanci / IED isi YOK,
 *   TEMAS MUHTEMEL: son temas bitiminden < 240 sn VEYA lider 700 m icinde bilinen dusman (nearTargets), VE serbest birakmadan sonra 20 sn gecmis.
 * Secim: 2 tufekli (gercek rol RIFLE; lider / saglikci / EOD / baski tufekcisi / UGL tasiyici / yan guvenlik disinda), hareket yonunde en onde olanlar.
 * Hareket: ana govdenin 55 m onundeki noktaya (yanal +-7 m) doMove; her 5 sn'de nokta lider hareketiyle ilerler; taktikKilit (8 sn) ile diger sistemler (cohesion, role station, dispersion) karismaz.
 * Serbest: kosullar bozulunca (durma / temas / taktik) -> doFollow. Kapatma: lambs_danger_noktaOff = true.   Log: [ZEKA-NOKTA] (atama, durum 30 sn'de bir, SERBEST + neden)
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_noktaStarted") exitWith {false};
lambs_danger_noktaStarted = true;

diag_log "[ZEKA-NOKTA] nokta elemani (traveling overwatch) watchdog'u baslatildi (v8.66)";

private _calis = {
    missionNamespace setVariable ["lambs_danger_noktaAdim", "basladi"];
    private _logN = 0;
    private _nedenSay = createHashMap;
    private _ozetT = time + 90;
    while {true} do {
        sleep ([3, false, false, "noktaEleman"] call FUNC(dusunSure));
        if (time > _ozetT) then {
            _ozetT = time + 90;
            if (count _nedenSay > 0) then { diag_log format ["[ZEKA-NOKTA] OZET (son 90 sn grup-tur sayaci) %1", (keys _nedenSay) apply {format ["%1:%2", _x, _nedenSay get _x]}]; };
            _nedenSay = createHashMap;
        };
        if (missionNamespace getVariable ["lambs_danger_noktaOff", false]) then { continue };
        private _rolFn = missionNamespace getVariable ["lambs_danger_fnc_getUnitRole", {"RIFLE"}];
        private _uglFn = missionNamespace getVariable ["lambs_danger_fnc_hasUGL", {""}];
        private _sezildi = ["SEZILDI"] call FUNC(bilgiEsik);
        {
            private _g = _x;
            private _l = leader _g;
            if (isNull _l || {isPlayer _l} || {!local _l} || {!alive _l} || {!isNull objectParent _l}) then { continue };
            missionNamespace setVariable ["lambs_danger_noktaAdim", format ["grup %1", groupId _g]];

            private _canli = (units _g) select {alive _x && {isNull objectParent _x} && {!isPlayer _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]}};
            private _hedefN = if ((count _canli) >= 6) then {2} else {if ((count _canli) >= 4) then {1} else {0}};
            if ((speed _l) > 4) then { _g setVariable [QGVAR(noktaHareketT), time]; };
            private _eski = (_g getVariable [QGVAR(noktaListe), []]) select {!isNull _x && {alive _x}};

            // serbest birakma / baslamama nedeni
            private _neden = "";
            if (_hedefN < 1) then { _neden = "asker < 4"; };
            if (_neden isEqualTo "" && {(time - (_g getVariable [QGVAR(noktaHareketT), -999])) > 30}) then { _neden = "lider durdu / yavas"; };   // v8.376: 10 -> 30 sn (nokta elemani kisa duraklamada geri kosmaz, onde bekler)
            if (_neden isEqualTo "") then {
                // GERCEK TEMAS sinyali (grup temas bayragi AllClear'a kadar +600 sn: kullanilmaz)
                private _sonAtis = selectMax ([-999] + (_canli apply {_x getVariable [QGVAR(sonAtisT), -999]}));
                private _enYk = _l findNearestEnemy _l;
                if (
                    (time - _sonAtis) < 25 || {([_l] call FUNC(baskiSeviye)) >= 1}
                    || {!isNull _enYk && {alive _enYk} && {(_l distance2D _enYk) < 80} && {(_l knowsAbout _enYk) >= _sezildi}}
                ) then { _neden = "temas"; };
            };
            if (_neden isEqualTo "" && {
                (_g getVariable [QGVAR(isRetreating), false]) || {_g getVariable [QGVAR(isEvading), false]} || {_g getVariable [QGVAR(isBreakingContact), false]}
                || {_g getVariable [QGVAR(isBounding), false]} || {_g getVariable [QGVAR(isExecutingTactic), false]} || {_g getVariable [QGVAR(sniperTeam), false]}
                || {(_g getVariable [QGVAR(iedIs), []]) isNotEqualTo []}
            }) then { _neden = "taktik / retreat / bounding / IED isi"; };

            // temas muhtemel mi
            private _muhtemel = "";
            if (_neden isEqualTo "") then {
                private _c = _g getVariable [QGVAR(contact), 0];
                if (_c > 0 && {(time - _c) < 240}) then { _muhtemel = format ["son temastan %1 sn", round (time - _c)]; };
                if (_muhtemel isEqualTo "") then {
                    private _nt = (_l nearTargets 700) findIf {(((_x select 2) getFriend (side _g)) < 0.6) && {(_x select 2) isNotEqualTo civilian} && {(_x select 2) isNotEqualTo sideUnknown}};
                    if (_nt >= 0) then { _muhtemel = "700 m icinde bilinen dusman"; };
                };
                if (_muhtemel isEqualTo "") then { _muhtemel = "genel ilerleme (point man)"; };   // v8.375: temas muhtemel kosulu kaldirildi
                if (_neden isEqualTo "" && {(time - (_g getVariable [QGVAR(noktaGecT), -999])) < 8}) then { _neden = "serbest birakma bekleme (8 sn)"; };
            };

            private _nk = [_neden, "KURULDU"] select (_neden isEqualTo "");
            _nedenSay set [_nk, (_nedenSay getOrDefault [_nk, 0]) + 1];
            if (_neden isNotEqualTo "") then {
                if (_eski isNotEqualTo []) then {
                    {
                        _x setVariable [QGVAR(noktaEk), nil];
                        _x setVariable [QGVAR(taktikKilit), nil];
                        [_x, _l] call FUNC(doFollowGuvenli);
                    } forEach _eski;
                    _g setVariable [QGVAR(noktaListe), []];
                    _g setVariable [QGVAR(noktaGecT), time];
                    if (_logN < 100) then { _logN = _logN + 1; diag_log format ["[ZEKA-NOKTA] %1 | SERBEST | neden: %2 | eleman:%3", groupId _g, _neden, _eski apply {name _x}]; };
                };
                continue;
            };

            // v8.376 YERLESIM / BINA ICI: nokta elemani duz hatta bina / duvara gonderilir ('botlar duvara sikiyor') -> yerlesimde ve binadaki liderde nokta elemani YOK (CQB sistemleri yonetir)
            if (_neden isEqualTo "" && {(count (nearestTerrainObjects [getPosATL _l, ["BUILDING", "HOUSE", "WALL"], 30, false, true])) >= 3}) then {
                _neden = "yerlesim / bina yakini";
                if (_eski isNotEqualTo []) then {
                    { _x setVariable [QGVAR(noktaEk), nil]; _x setVariable [QGVAR(taktikKilit), nil]; [_x, _l] call FUNC(doFollowGuvenli); } forEach _eski;
                    _g setVariable [QGVAR(noktaListe), []];
                    _g setVariable [QGVAR(noktaGecT), time];
                };
                _nedenSay set [_neden, (_nedenSay getOrDefault [_neden, 0]) + 1];
                continue;
            };
            // hareket yonu + nokta
            private _v = velocity _l;
            private _dir = if (((_v select 0) ^ 2 + (_v select 1) ^ 2) > 0.5) then { (_v select 0) atan2 (_v select 1) } else { getDir _l };
            private _lp = getPosATL _l;
            private _ileri = ((missionNamespace getVariable ["lambs_danger_noktaOnM", 55]) max 25) min 200;   // v8.689: CBA noktaOnM (varsayilan 55): nokta elemani ana govdenin ne kadar onunde
            if ((count (nearestTerrainObjects [_lp, ["BUILDING", "HOUSE"], 25, false, true])) >= 3) then { _ileri = _ileri min 25; };   // yerlesim: yakin onde
            private _hedefEd = (expectedDestination _l) select 0;
            if (_hedefEd isNotEqualTo [0, 0, 0] && {(_lp distance2D _hedefEd) < _ileri} && {(_lp distance2D _hedefEd) > 8}) then { _ileri = (_lp distance2D _hedefEd); _dir = _lp getDir _hedefEd; };
            private _P = _lp getPos [_ileri, _dir];
            // v8.376: hedef nokta su / bina / duvar / kaya icine ya da yakinina dusmesin: 55 m'den baslayip 15 m'ye kadar geriye dogru uygun nokta aranir
            private _Pok = false;
            for "_dd" from _ileri to 15 step -10 do {
                _P = _lp getPos [_dd, _dir];
                if (!surfaceIsWater _P && {(nearestTerrainObjects [_P, ["BUILDING", "HOUSE", "WALL", "FENCE", "ROCK", "ROCKS"], 6, false, true]) isEqualTo []}) exitWith { _Pok = true; _ileri = _dd; };
            };
            if (!_Pok) then { continue };

            // eleman secimi (yoksa / biri oldu ise tamamla)
            if ((count _eski) > _hedefN) then {
                // grup kuculdu (ornek 6 -> 5): fazla nokta elemani serbest
                private _fazla = _eski select [_hedefN, count _eski];
                { _x setVariable [QGVAR(noktaEk), nil]; _x setVariable [QGVAR(taktikKilit), nil]; [_x, _l] call FUNC(doFollowGuvenli); } forEach _fazla;
                _eski = _eski select [0, _hedefN];
            };
            if ((count _eski) < _hedefN) then {
                private _aday = _canli select {
                    _x isNotEqualTo _l && {([_x, true] call _rolFn) in ["RIFLE", "MARKSMAN"]} && {!(_x getUnitTrait "medic")} && {!(_x getUnitTrait "explosiveSpecialist")}
                    && {!(_x getVariable [QGVAR(baskiTuf), false])} && {([_x] call _uglFn) isEqualTo ""} && {isNil {_x getVariable QGVAR(yanGuv)}}
                    && {!(_x getVariable [QGVAR(iedGuv), false])} && {!(_x getVariable [QGVAR(iedIsci), false])} && {!(_x in _eski)}
                    && {(_g getVariable [QGVAR(rearGuardU), objNull]) isNotEqualTo _x} && {(_x getVariable [QGVAR(stationPos), []]) isEqualTo []}   // v8.376: arka guvenlik / rol istasyonundaki asker nokta elemani olmaz (RPT 04:26: Colin Nelson hem arka hem nokta -> 15 sn YURUMUYOR)
                    && {(_x getVariable [QGVAR(taktikKilit), 0]) <= time} && {!(_x getVariable [QGVAR(forceMove), false])}
                };
                // hareket yonunde en onde olanlar
                private _gozcu = _g getVariable [QGVAR(gozcu), objNull];
                private _sir = _aday apply { [((_lp distance2D _x) * (cos ((_lp getDir _x) - _dir))) + ([0, 200] select (_x isEqualTo _gozcu)), _x] };   // ileri gozcu (durbunlu) once
                _sir sort false;
                private _eksik = _hedefN - (count _eski);
                {
                    if (_forEachIndex < _eksik) then { _eski pushBack (_x select 1); };
                } forEach _sir;
                if (_eski isEqualTo []) then { continue };
            };

            // her eleman kendi noktasina (yanal +-7 m): 10 m'den uzaksa doMove
            private _hareket = 0;
            {
                private _u = _x;
                private _Pi = if ((count _eski) < 2) then { _P } else { _P getPos [7, _dir + ([90, -90] select (_forEachIndex mod 2))] };
                _u setVariable [QGVAR(noktaEk), true];
                _u setVariable [QGVAR(taktikKilit), time + 8];
                // lidere CBA noktaMaxM (varsayilan 95 m; en az noktaOnM + 40) uzaga kacmasin
                if ((_u distance2D _l) > (((missionNamespace getVariable ["lambs_danger_noktaMaxM", 95]) max (_ileri + 40)) min 300)) then { _Pi = _lp getPos [30 min _ileri, _dir]; };
                if ((_u distance2D _Pi) > 10) then { _u doMove _Pi; _hareket = _hareket + 1; };
            } forEach _eski;
            _g setVariable [QGVAR(noktaListe), _eski];

            // log: yeni atama / 30 sn'de bir durum
            private _imza = _eski apply {name _x};
            if ((_imza isNotEqualTo (_g getVariable [QGVAR(noktaImza), []])) || {(time - (_g getVariable [QGVAR(noktaLogT), -999])) > 30}) then {
                _g setVariable [QGVAR(noktaImza), _imza];
                _g setVariable [QGVAR(noktaLogT), time];
                if (_logN < 100) then {
                    _logN = _logN + 1;
                    diag_log format ["[ZEKA-NOKTA] %1 | NOKTA ELEMANI: %2 | temas muhtemel: %3 | ana govdenin %4 m onunde (gercek: %5 m ve %6 m; hedef eleman %10) | hareket yonu:%7 | lider hiz:%8 km/s | yeni emir:%9",
                        groupId _g, _imza joinString ", ", _muhtemel, _ileri, round ((_eski select 0) distance2D _l), round ((_eski param [1, _l]) distance2D _l), round _dir, round (speed _l), _hareket, _hedefN];
                };
            };
        } forEach ((call FUNC(aktifGruplar)) select {local _x && {!isNull leader _x} && {!(_x getVariable ["lambs_danger_tarafKapali", false])} && {!([_x, "noktaEleman", true] call FUNC(senaryoKapi))}});   // v8.502: senaryo modunda SERBEST (lidere gore konumlanir, rota degistirmez)
        missionNamespace setVariable ["lambs_danger_noktaAdim", "tur bitti"];
    };
};

[_calis] spawn {
    params ["_fn"];
    while {true} do {
        private _h = [] spawn _fn;
        waitUntil { sleep 5; scriptDone _h };
        diag_log format ["[WATCHDOG-YENIDEN] nokta elemani betigi sonlandi (hata?), son adim: %1", missionNamespace getVariable ["lambs_danger_noktaAdim", "?"]];
        sleep 5;
    };
};

true
