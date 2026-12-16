#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * MEVZI OTURT (v8.936; kullanici: 'botlar kompozisyon tahkimatlarina, siperlere ve catisma pozisyonlarina oncelik gosterip icinde dursunlar; waypointle cakismadan, guard / hold gibi'):
 * KAL-BEKLE (HOLD / GUARD / SENTRY) waypoint'li bir grup waypoint noktasina varinca askerleri YAKINDAKI BASIT MEVZILERE oturtur ve temas oncesi de, temasta da orada tutar.
 *
 * NEDEN AYRI KATMAN: kal-bekle waypoint'li grup 'TUTAN' sayilir (fnc_wpSahip) -> siperTut / acikSiper / hendekBilinc ona dokunmaz (senaryo yapimcisinin yeri). Motorun HOLD / GUARD'i de askeri
 *   formasyonda liderin cevresinde birakir; siper aramasi temastan SONRA baslar. Bu katman yalniz bu boslugu doldurur: waypoint'e DOKUNMAZ, waypoint olusturmaz / silmez / degistirmez;
 *   yalniz asker basina doMove + doStop (mevziKilit / siperTut ile ayni yontem). Waypoint ilerleyince / degisince / grup TUTAN olmaktan cikinca / geri cekilme-teslim-oyuncu durumunda tum kilitler
 *   birakilir (doFollow). Kilit sureleri taktikKilit (12 sn, 3 sn'de yenilenir) ile diger ELITE katmanlarina bildirilir; grup 'mevzide' sayilir (fnc_mevziDeMi).
 *
 * KURAL (4 sn'de bir, yerel AI grubu):
 *   - lambs_danger_mevziOturt acik; grup oyuncusuz; >= 2 canli asker; aktif waypoint HOLD / SENTRY / GUARD ve fnc_wpSahip = TUTAN ('Gorev Ata HARIC' grubu ve LAMBS gorevi ATLANIR);
 *   - lider waypoint noktasina <= 35 m; grup su an temasta degil (temas bayragi); hendek alaninda degil (hendek sistemi kendi isini yapar); aracta / yaralida / TCCC'de olmayan asker.
 *   - MEVZI KAYNAKLARI (onceliksiz birlestirilir, en yakin once): (1) elle konan 'elite_post*' isaretleri (yon = isaretin yonu; yon 0 ise grup yonu), (2) BASIT nesneler: yuksekligi 0.7-1.8 m, en uzun kenari 0.8-10 m,
 *     ev / arac / insan / statik silah DEGIL (cuval duvar, H-bariyer, beton blok, alcak duvar...). Mevzi noktasi nesnenin DUSMAN YONUNUN TERSINDEKI yuzunden 0.9 m geride; uzun duvarda 2.5 m arayla en cok 3 nokta.
 *   - TAKILMA (v8.943; RPT 604522b6: asker 75 sn git-gel, sandbag'ler uzaklastirilinca duzeldi): 8 yonden >= 7'si engelli KAPALI CEP mevzi sayilmaz (girisi yok); 20 sn'de >= 1 m yaklasmayan / 60 sn'de varamayan asker TAKILDI sayilir -> noktasi kara listeye, yedek ulasilabilir mevziye atanir, yedek yoksa serbest. Tek askerlik yerlestirme de gecerli (2 kisilik gruptaki bunker adami disarida kalmasin).
 *   - ERISILEBILIRLIK (v8.942): askerden mevzi noktasina duz hat (0.9 m, GEOM) nesneyle engelliyse o nokta o asker icin atlanir; nesnenin iki yuzu da aday, oncelik sirasindaki ilk ULASILABILIR olan secilir (cuval duvarin arkasina yuruyup takilma sorunu; RPT ae6f7e78).
 *   - 360 DERECE (v8.940): dusman yonu mevzi SECMEZ ve asker belirli bir yone BAKMAYA zorlanmaz (doWatch yok). Nesne mevzisinde iki yuz de denenir; noktadan 8 yone 3 m'lik isinla kac yonun nesneyle engelli oldugu (0-8) olculur, en korunakli nokta secilir.
 *   - ONCELIK (v8.939): isaret > BUNKER ic pozisyonu (herkes once bunkerin icine) > korunakli nesne (yakininda baska nesne olan = arkali onlu). Ic ice nesneler elenmez; yalniz noktanin tam ustundeki (<= 0.35 m) nesne elenir. Alcak nesne alt siniri 0.5 m.
 *   - BUNKER (v8.938): sinif adinda 'bunker' olan (kule haric), en uzun kenari <= 14 m, 1-10 ic pozisyonlu kucuk / orta bunkerin ic pozisyonlari (buildingPos; Z korunur) mevzi olur (ornek Land_BagBunker_01_large_green_F). Buyuk / HQ bunker ve normal bina ALINMAZ.
 *   - Normal bina (ev sinifi, bunker haric) hic alinmaz; mevzi noktalari birbirinden >= 1.2 m uzakta olur.
 *   - Dusman yonu: lider en yakin bilinen dusmani (< 600 m) goruyorsa ona, yoksa liderin baktigi yone. Mevzi yetmezse (< 2 nokta) hicbir sey yapilmaz, 90 sn sonra tekrar bakilir.
 *   - Asker mevzi noktasina varinca (<= 2.5 m) doStop + comelme; 75 sn icinde varamayan asker serbest birakilir (yol kapali).
 * STATIK BOTLAR (v8.937; kullanici: 'hareketi kapatilmis statik botlar icin de uyumlu olsun'): disableAI "PATH" / "MOVE" olan asker (checkAIFeature) mevzi almaz, mevzi noktasi harcanmaz, AI ozelligi ACILMAZ,
 *   doStop / durus / doWatch verilmez; kilitlendikten sonra hareketi kapatilirsa kilit sessizce birakilir. KURTARMA sistemleri (TCCC, hekim, medevac, yetim toplama) DEGISMEDI: mesgul asker mevziye cagrilmaz (tcccBusy / forceMove / statik gorev).
 * Kapatma: CBA lambs_danger_mevziOturt = false (v8.943: varsayilan ACIK = zorunlu; yalniz acil kapatma anahtari). Yaricap: lambs_danger_mevziOturtM (10-60 m, varsayilan 30). Log: [MEVZI-OTURT] (ilk 40) + [MEVZI-OTURT-OZET] 60 sn.
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_mevziOturtStarted") exitWith {false};
lambs_danger_mevziOturtStarted = true;

diag_log "[MEVZI-OTURT] mevzi yerlestirme bekcisi baslatildi (v8.936): kal-bekle (HOLD / GUARD / SENTRY) waypoint'li grup varinca askerleri yakindaki basit mevzilere oturtur; waypoint'e dokunmaz";

private _calis = {
    private _logN = 0;
    private _say = createHashMap;
    private _ozetT = time + 60;

    // --- statik bot: tasarimci hareketi kapatmis (disableAI PATH / MOVE) -> bu katman ASLA dokunmaz, AI ozelligini ACMAZ (v8.937)
    private _statikMi = {
        params ["_u"];
        !(_u checkAIFeature "PATH") || {!(_u checkAIFeature "MOVE")}
    };

    // --- ERISILEBILIRLIK (v8.942; RPT ae6f7e78: askerler 'MOVE komutu ama 15 sn duruyor' + [DUVAR-KORUMA] 'icinden gecmeye calisti -> geri alindi': mevzi nesnenin ARKA yuzundeydi, asker
    //     duz yuruyup cuval duvara takildi): askerden noktaya 0.9 m yukseklikte GEOM isini nesneyle engelliyse nokta o asker icin 'ulasilamaz' sayilir; baska yuz / mevzi secilir.
    private _erisim = {
        params ["_u", "_pp"];
        private _pu = getPosATL _u;
        private _a = AGLToASL [_pu select 0, _pu select 1, 0.9];
        private _b = AGLToASL [_pp select 0, _pp select 1, 0.9];
        (count (lineIntersectsSurfaces [_a, _b, _u, objNull, true, 1, "GEOM", "NONE"])) isEqualTo 0
    };

    // --- tek asker serbest birak
    private _birakU = {
        params ["_u"];
        _u setVariable [QGVAR(mevziOturtNokta), []];
        _u setVariable [QGVAR(mevziOturtDur), false];
        _u setVariable [QGVAR(taktikKilit), 0];
        if (alive _u) then {
            _u setUnitPos "AUTO";
            private _ldr = leader (group _u);
            if (!isNull _ldr && {_u isNotEqualTo _ldr}) then { [_u, _ldr] call FUNC(doFollowGuvenli); };
        };
    };

    // --- grubu serbest birak
    private _birak = {
        params ["_g", "_neden"];
        {
            if ((_x getVariable [QGVAR(mevziOturtNokta), []]) isNotEqualTo []) then { [_x] call _birakU; };
        } forEach (units _g);
        _g setVariable [QGVAR(mevziOturtB), []];
        _g setVariable [QGVAR(mevziOturtY), []];
        if ((_neden find "waypoint") == 0) then { _g setVariable [QGVAR(mevziOturtKara), []]; };
        _g setVariable [QGVAR(mevziOturtCd), time + 20];
        _say set ["birakildi: " + _neden, (_say getOrDefault ["birakildi: " + _neden, 0]) + 1];
    };

    // --- 360 DERECE KORUNAKLILIK (v8.940; kullanici: 'nereye baktiklari onemli degil, 360 derece en guvenli konumu secsinler'):
    //     noktadan 8 yone (45 derece arayla) 3 m'lik gogus yuksekligi isini (FIRE LOD); kac yon nesneyle ENGELLI = puan 0-8 (arkali onlu / koselik / ic ice kompozisyon yuksek puan alir)
    private _kor360 = {
        params ["_pp"];
        private _n = 0;
        private _a0 = AGLToASL [_pp select 0, _pp select 1, 1.0];
        for "_a" from 0 to 315 step 45 do {
            private _b = AGLToASL [(_pp select 0) + (3 * (sin _a)), (_pp select 1) + (3 * (cos _a)), 1.0];
            if ((count (lineIntersectsSurfaces [_a0, _b, objNull, objNull, true, 1, "FIRE", "VIEW"])) > 0) then { _n = _n + 1; };
        };
        _n
    };

    // --- mevzi noktalari: [[konum, yon, kaynak(0 isaret / 1 nesne)], ...] en yakin once
    private _postBul = {
        params ["_c", "_yon", "_R", ["_kara", []]];
        private _out = [];
        private _tehdit = _c getPos [100, _yon];

        // 1) elle konan isaretler
        {
            if ((toLowerANSI _x) find "elite_post" == 0) then {
                private _mp = getMarkerPos _x;
                if ((_mp distance2D _c) <= (_R * 1.5)) then {
                    private _md = markerDir _x;
                    _out pushBack [[_mp select 0, _mp select 1, 0], [_yon, _md] select (_md != 0), 0, 0];
                };
            };
        } forEach allMapMarkers;

        // 2) basit nesneler
        private _nes = (nearestObjects [_c, [], _R]) select {
            !(_x isKindOf "Man") && {!(_x isKindOf "AllVehicles")} && {!(_x isKindOf "House")} && {!(_x isKindOf "Logic")} && {!isObjectHidden _x}
            && {((typeOf _x) select [0, 1]) isNotEqualTo "#"} && {((getModelInfo _x) select 0) isNotEqualTo ""}
        };
        private _dg = [count _nes, 0, 0];   // v8.941 tani: [yakindaki nesne, olcu filtresini gecen, bunker adayi]
        {
            if (count _out >= 60) exitWith {};
            private _o = _x;
            private _bb = boundingBoxReal _o;
            private _mn = _bb select 0;
            private _mx = _bb select 1;
            private _w = (_mx select 0) - (_mn select 0);
            private _dp = (_mx select 1) - (_mn select 1);
            private _h = (_mx select 2) - (_mn select 2);
            private _uzun = _w max _dp;
            if (_h < 0.5 || {_h > 1.8} || {_uzun > 10} || {_uzun < 0.8}) then { continue };
            _dg set [1, (_dg select 1) + 1];
            private _uzunX = _w >= _dp;
            private _len = [_dp, _w] select _uzunX;
            private _kal = [_w, _dp] select _uzunX;
            private _cx = ((_mn select 0) + (_mx select 0)) / 2;
            private _cy = ((_mn select 1) + (_mx select 1)) / 2;
            private _n = ((floor (_len / 2.5)) max 1) min 3;
            private _ofs = (_kal / 2) + 0.9;
            for "_i" from 0 to (_n - 1) do {
                private _along = (((_i + 0.5) / _n) - 0.5) * _len;
                private _l1 = [];
                private _l2 = [];
                if (_uzunX) then {
                    _l1 = [_cx + _along, _cy + _ofs, 0];
                    _l2 = [_cx + _along, _cy - _ofs, 0];
                } else {
                    _l1 = [_cx + _ofs, _cy + _along, 0];
                    _l2 = [_cx - _ofs, _cy + _along, 0];
                };
                private _p1 = _o modelToWorld _l1;
                private _p2 = _o modelToWorld _l2;
                // v8.939: ic ice kompozisyon ELENMEZ (yalniz noktanin TAM USTUNDEKI <= 0.35 m nesne elenir). v8.940: dusman yonu SECMEZ; nesnenin iki yuzu da denenir, 360 derece korunaklilik
                //   puani (8 yonden kaci nesneyle engelli) yuksek olan secilir; esitlikte dusmandan uzak olan.
                {
                    private _pc = [_x select 0, _x select 1, 0];
                    if ((_pc distance2D _c) > _R || {surfaceIsWater _pc}) then { continue };
                    private _yan = (_pc nearObjects 1.5) select {
                        _x isNotEqualTo _o && {!(_x isKindOf "Man")} && {!(_x isKindOf "Logic")} && {((getModelInfo _x) select 0) isNotEqualTo ""}
                    };
                    if ((_yan findIf {(_x distance2D _pc) <= 0.35}) >= 0) then { continue };
                    if ((_out findIf {((_x select 0) distance2D _pc) < 1.2}) >= 0) then { continue };
                    private _sc = [_pc] call _kor360;
                    // v8.943 (RPT 604522b6: asker 75 sn git-gel; sandbag'ler uzaklastirilinca duzeldi): 8 yonden >= 7'si engelli = KAPALI CEP, girisi yok -> ulasilamaz; elenir
                    if (_sc >= 7) then { continue };
                    _out pushBack [_pc, _yon, 1, _sc];   // v8.942: iki yuz de aday (hangisi ulasilabilirse o secilir)
                } forEach [_p1, _p2];
            };
        } forEach _nes;

        // 2b) BUNKER (v8.938; kullanici: 'bunkerlarda neden calismiyor' + Land_BagBunker_01_large_green_F): bunker 'House' sinifidir -> ic pozisyonlari (buildingPos) mevzi olur.
        //     Yalniz kucuk / orta bunker: sinif adinda 'bunker' (kule haric), en uzun kenar <= 14 m, 1-10 ic pozisyon. Pozisyon Z'si korunur (catida / katta durmak icin).
        {
            if (count _out >= 60) exitWith {};
            private _b = _x;
            private _tn = toLowerANSI (typeOf _b);
            if ((_tn find "bunker") < 0 || {(_tn find "tower") >= 0} || {isObjectHidden _b}) then { continue };
            private _bbB = boundingBoxReal _b;
            private _mnB = _bbB select 0;
            private _mxB = _bbB select 1;
            if ((((_mxB select 0) - (_mnB select 0)) max ((_mxB select 1) - (_mnB select 1))) > 14) then { continue };
            private _bp = _b buildingPos -1;
            if (_bp isEqualTo [] || {(count _bp) > 10}) then { continue };
            _dg set [2, (_dg select 2) + 1];
            {
                private _pp = _x;
                if ((_pp distance2D _c) > (_R * 1.2)) then { continue };
                if ((_out findIf {((_x select 0) distance _pp) < 1.0}) >= 0) then { continue };
                _out pushBack [_pp, _yon, 2, 0];
            } forEach _bp;
        } forEach (nearestObjects [_c, ["House"], _R + 8]);

        // v8.943: onceden TAKILMIS noktalar (kara liste, 2 m) tekrar aday olmaz
        if (_kara isNotEqualTo []) then { _out = _out select { private _pk = _x select 0; (_kara findIf {(_x distance2D _pk) < 2}) < 0 }; };
        // ONCELIK (kucuk sayi once): isaret -1000, BUNKER ic pozisyonu -500, nesne: waypoint'e mesafe - 3 x 360 derece korunaklilik puani (0-8)
        // v8.939: BIS_fnc_sortBy kaldirildi (v8.938 RPT 186b41dc: '_this' dizi geldi -> 'Type Array, expected Number', mevzi bulunamadi); anahtar + indeks ile sort
        missionNamespace setVariable ["lambs_danger_mevziOturtDiag", _dg];
        private _keyed = [];
        {
            private _k = (_x select 0) distance2D _c;
            private _kay = _x select 2;
            if (_kay isEqualTo 0) then {
                _k = _k - 1000;
            } else {
                if (_kay isEqualTo 2) then {
                    _k = _k - 500;
                } else {
                    _k = _k - (3 * ((_x select 3) min 6));
                };
            };
            _keyed pushBack [_k, _forEachIndex];
        } forEach _out;
        _keyed sort true;
        private _src = +_out;
        _out = _keyed apply { _src select (_x select 1) };
        _out
    };

    // v8.941 TANI (kullanici: 'hala boyle', 8.940): katman neden mevziye almiyor? Grup basina neden DEGISTIGINDE bir kez yazar ([MEVZI-OTURT-ADAY]); en cok 60 satir
    private _dur = {
        params ["_g", "_neden"];
        if ((_g getVariable [QGVAR(mevziOturtSN), ""]) isNotEqualTo _neden && {(missionNamespace getVariable ["lambs_danger_mevziOturtDLog", 0]) < 60}) then {
            _g setVariable [QGVAR(mevziOturtSN), _neden];
            missionNamespace setVariable ["lambs_danger_mevziOturtDLog", (missionNamespace getVariable ["lambs_danger_mevziOturtDLog", 0]) + 1];
            diag_log format ["[MEVZI-OTURT-ADAY] %1 | %2", groupId _g, _neden];
        };
    };

    // v8.943 TAKILDI: asker mevziye ilerleyemiyorsa noktasi kara listeye alinir, yedek (ulasilabilir) mevziye atanir; yedek yoksa asker serbest birakilir
    private _takildi = {
        params ["_g", "_u", "_np", "_neden"];
        private _kara = _g getVariable [QGVAR(mevziOturtKara), []];
        if (count _kara < 30) then { _kara pushBack _np; _g setVariable [QGVAR(mevziOturtKara), _kara]; };
        private _yed = _g getVariable [QGVAR(mevziOturtY), []];
        private _yi = -1;
        {
            private _cnd = _x;
            if ((((_cnd select 2) isNotEqualTo 1) || {[_u, _cnd select 0] call _erisim}) && {(_kara findIf {(_x distance2D (_cnd select 0)) < 2}) < 0}) exitWith { _yi = _forEachIndex; };
        } forEach _yed;
        if ((missionNamespace getVariable ["lambs_danger_mevziOturtVLog", 0]) < 30) then {
            missionNamespace setVariable ["lambs_danger_mevziOturtVLog", (missionNamespace getVariable ["lambs_danger_mevziOturtVLog", 0]) + 1];
            diag_log format ["[MEVZI-OTURT-TAKILDI] %1 | %2 | %3 | mevzi %4 m uzakta | komut %5 | -> %6", groupId _g, name _u, _neden, round (_u distance2D _np), currentCommand _u,
                ["yedek mevzi YOK: serbest", "YEDEK MEVZIYE atandi"] select (_yi >= 0)];
        };
        if (_yi >= 0) then {
            private _yp = _yed deleteAt _yi;
            _g setVariable [QGVAR(mevziOturtY), _yed];
            _u setVariable [QGVAR(mevziOturtNokta), _yp select 0];
            _u setVariable [QGVAR(mevziOturtT), time];
            _u setVariable [QGVAR(mevziOturtDur), false];
            _u setVariable [QGVAR(mevziOturtKomT), time + 8];
            _u setVariable [QGVAR(mevziOturtIp), [1e9, time]];
            _u doMove (_yp select 0);
            _say set ["yedek mevziye atandi", (_say getOrDefault ["yedek mevziye atandi", 0]) + 1];
        } else {
            [_u] call _birakU;
            _say set ["takildi: serbest", (_say getOrDefault ["takildi: serbest", 0]) + 1];
        };
    };

    while {true} do {
        sleep 4;
        if (!(missionNamespace getVariable ["lambs_danger_mevziOturt", true])) then {
            // kapaliyken kalan kilit varsa birak
            {
                if (local _x && {(_x getVariable [QGVAR(mevziOturtB), []]) isNotEqualTo []}) then { [_x, "kapatildi"] call _birak; };
            } forEach (call FUNC(aktifGruplar));
            continue
        };
        private _R = ((missionNamespace getVariable ["lambs_danger_mevziOturtM", 30]) max 10) min 60;
        {
            private _g = _x;
            if (!local _g) then { continue };
            private _st = _g getVariable [QGVAR(mevziOturtB), []];
            private _bu = (units _g) select {alive _x};
            private _ld = leader _g;
            if (_bu isEqualTo [] || {isNull _ld}) then {
                if (_st isNotEqualTo []) then { _g setVariable [QGVAR(mevziOturtB), []]; };
                continue
            };
            if (!(side _g in [west, east, independent])) then { continue };
            if (isPlayer _ld || {(_bu findIf {isPlayer _x}) >= 0} || {[_ld] call FUNC(oyuncuKomutaMi)}) then {
                if (_st isNotEqualTo []) then { [_g, "oyuncu"] call _birak; };
                continue
            };

            // aktif waypoint (fnc_wpSahip ile ayni kural: indeks >= 1 ve >= currentWaypoint)
            private _wps = waypoints _g;
            private _wi = (currentWaypoint _g) max 1;
            private _wp = if (_wi < count _wps) then { _wps select _wi } else { [] };
            private _tip = if (_wp isEqualTo []) then { "" } else { toUpperANSI (waypointType _wp) };
            private _uygun = (_tip in ["HOLD", "SENTRY", "GUARD"])
                && {([_g] call FUNC(wpSahip)) isEqualTo "TUTAN"}
                && {(_g getVariable ["lambs_danger_gorev", ""]) isNotEqualTo "HARIC"}
                && {(_g getVariable [QGVAR(hendekB), []]) isEqualTo []};
            if (!_uygun) then {
                if (_st isNotEqualTo []) then { [_g, "waypoint / TUTAN degil"] call _birak; };
                if ((count _wps) > 1) then {
                    [_g, format ["ADAY DEGIL | aktif waypoint %1 (HOLD / SENTRY / GUARD olmali) | wpSahip %2 (TUTAN olmali) | HARIC %3 | hendekte %4",
                        _tip, [_g] call FUNC(wpSahip), (_g getVariable ["lambs_danger_gorev", ""]) isEqualTo "HARIC", (_g getVariable [QGVAR(hendekB), []]) isNotEqualTo []]] call _dur;
                };
                continue
            };
            private _wpPos = waypointPosition _wp;

            // grup durum bayraklari: geri cekilme / temas kesme / kacis / teslim -> birak
            if ((_g getVariable [QGVAR(isRetreating), false]) || {_g getVariable [QGVAR(isBreakingContact), false]} || {_g getVariable [QGVAR(isEvading), false]}
                || {_g getVariable [QGVAR(isSweeping), false]} || {_g getVariable [QGVAR(teslimOldu), false]} || {[_ld] call FUNC(teslimMi)}) then {
                if (_st isNotEqualTo []) then { [_g, "geri cekilme / teslim"] call _birak; };
                continue
            };

            if (_st isNotEqualTo []) then {
                // --- BAKIM: waypoint degistiyse birak, yoksa askerleri noktada tut
                if ((_wpPos distance2D (_st select 0)) > 8 || {count _bu < 2}) then { [_g, "waypoint degisti / grup kucuk"] call _birak; continue };
                {
                    private _u = _x;
                    private _np = _u getVariable [QGVAR(mevziOturtNokta), []];
                    if (_np isEqualTo []) then { continue };
                    if (!isNull objectParent _u || {!((lifeState _u) in ["HEALTHY", "INJURED"])} || {_u getVariable ["ACE_isUnconscious", false]}) then {
                        [_u] call _birakU;
                        continue
                    };
                    if ([_u] call _statikMi) then {
                        // hareketi sonradan kapatildi: kilidi sessizce birak (doFollow / durus degisimi yok)
                        _u setVariable [QGVAR(mevziOturtNokta), []];
                        _u setVariable [QGVAR(mevziOturtDur), false];
                        _u setVariable [QGVAR(taktikKilit), 0];
                        continue
                    };
                    // KURTARMA SISTEMLERI (TCCC / hekim / medevac / yetim toplama) oncelikli: mesgul asker mevziye CAGRILMAZ, isi bitince noktasina doner
                    if (time < (_u getVariable [QGVAR(tcccBusy), 0]) || {_u getVariable [QGVAR(forceMove), false]} || {_u getVariable [QGVAR(mevziStatikGorev), false]}) then { continue };
                    _u setVariable [QGVAR(taktikKilit), time + 12];
                    if ((_u distance2D _np) <= 2.5 && {(abs (((getPosATL _u) select 2) - (_np select 2))) <= 1.5}) then {
                        if (!(_u getVariable [QGVAR(mevziOturtDur), false])) then {
                            _u setVariable [QGVAR(mevziOturtDur), true];
                            doStop _u;
                            _u setUnitPos "MIDDLE";
                            _say set ["oturdu", (_say getOrDefault ["oturdu", 0]) + 1];
                        };
                    } else {
                        // v8.943: ILERLEME takibi: 20 sn'de >= 1 m yaklasmadiysa ya da 60 sn'de varamadiysa TAKILDI (kara liste + yedek mevzi / serbest)
                        private _dNow = _u distance2D _np;
                        private _ip = _u getVariable [QGVAR(mevziOturtIp), [1e9, time]];
                        if (_dNow < ((_ip select 0) - 1)) then {
                            _u setVariable [QGVAR(mevziOturtIp), [_dNow, time]];
                        } else {
                            if ((time - (_ip select 1)) > 20) then {
                                [_g, _u, _np, "20 sn ilerleme yok"] call _takildi;
                                continue
                            };
                        };
                        if ((time - (_u getVariable [QGVAR(mevziOturtT), time])) > 60) then {
                            [_g, _u, _np, "60 sn icinde varamadi"] call _takildi;
                            continue
                        };
                        if (time > (_u getVariable [QGVAR(mevziOturtKomT), 0])) then {
                            _u setVariable [QGVAR(mevziOturtKomT), time + 8];
                            _u setVariable [QGVAR(mevziOturtDur), false];
                            _u doMove _np;
                        };
                    };
                } forEach _bu;
                // herkes serbest kaldiysa grup durumunu da temizle
                if ((_bu findIf {(_x getVariable [QGVAR(mevziOturtNokta), []]) isNotEqualTo []}) < 0) then { [_g, "askerlerin hepsi serbest"] call _birak; };
                continue
            };

            // --- YERLESTIRME: sogume suresi, temas, mesafe, arac
            if (time < (_g getVariable [QGVAR(mevziOturtCd), 0])) then { continue };
            if ((_g getVariable [QGVAR(contact), 0]) > time) then { _g setVariable [QGVAR(mevziOturtCd), time + 8]; [_g, format ["ADAY | waypoint %1 | grup TEMASTA: yerlestirme bekliyor (temas bayragi bitince)", _tip]] call _dur; continue };
            if (count _bu < 2 || {(_ld distance2D _wpPos) > 35} || {!isNull objectParent _ld}) then {
                [_g, format ["ADAY | waypoint %1 | lider waypoint'e uzak (> 35 m) / aracta / grup < 2: varis bekleniyor", _tip]] call _dur;
                continue
            };

            private _yon = getDir _ld;
            private _en = _ld findNearestEnemy _ld;
            if (!isNull _en && {(_ld distance2D _en) < 600}) then { _yon = _ld getDir _en; };
            private _c = [_wpPos select 0, _wpPos select 1, 0];
            private _postlar = [_c, _yon, _R, _g getVariable [QGVAR(mevziOturtKara), []]] call _postBul;
            if (count _postlar < 1) then {
                _g setVariable [QGVAR(mevziOturtCd), time + 90];
                _say set ["mevzi yok", (_say getOrDefault ["mevzi yok", 0]) + 1];
                private _dgG = missionNamespace getVariable ["lambs_danger_mevziOturtDiag", [0, 0, 0]];
                [_g, format ["ADAY | waypoint %1 | MEVZI YOK: yaricap %2 m | yakindaki nesne %3 | olcu filtresini gecen %4 (yukseklik 0.5-1.8 m, en uzun kenar 0.8-10 m) | bunker adayi %5 | bulunan mevzi %6", _tip, round _R, _dgG select 0, _dgG select 1, _dgG select 2, count _postlar]] call _dur;
                continue
            };

            // askerleri en yakin bos mevziye ata (lider once)
            private _sira = [_ld] + (_bu - [_ld]);
            // v8.939 (kullanici: 'herkes bunkerin icine girsin'): oncelik sirasindaki ILK N mevzi secilir (isaret > bunker ic pozisyonu > korunakli nesne), askerler bunlardan en yakinina atanir
            // v8.942: her asker icin oncelik sirasindaki ILK ULASILABILIR mevzi (nesne mevzisinde duz hat engelli degilse; isaret ve bunker ic pozisyonu kontrolsuz: kapidan / elle yerlestirilmis)
            private _kalan = _postlar select [0, 30];
            private _atama = [];
            private _ulasilamaz = 0;
            {
                if (_kalan isEqualTo [] || {count _atama >= 12}) exitWith {};
                private _u = _x;
                if (!isNull objectParent _u || {isPlayer _u} || {!((lifeState _u) in ["HEALTHY", "INJURED"])} || {[_u] call _statikMi}) then { continue };
                private _pi = -1;
                {
                    if (((_x select 2) isNotEqualTo 1) || {[_u, _x select 0] call _erisim}) exitWith { _pi = _forEachIndex; };
                } forEach _kalan;
                if (_pi < 0) then { _ulasilamaz = _ulasilamaz + 1; continue };
                _atama pushBack [_u, _kalan deleteAt _pi];
            } forEach _sira;
            if (count _atama < 1) then {
                _g setVariable [QGVAR(mevziOturtCd), time + 90];
                [_g, format ["ADAY | waypoint %1 | ULASILABILIR MEVZI YOK: aday %2 (isaret %4, nesne %5, bunker %6) | ulasilamayan asker %3 (duz hat nesneyle engelli)", _tip, count _postlar, _ulasilamaz, {(_x select 2) isEqualTo 0} count _postlar, {(_x select 2) isEqualTo 1} count _postlar, {(_x select 2) isEqualTo 2} count _postlar]] call _dur;
                continue
            };

            _g setVariable [QGVAR(mevziOturtB), [_c, _yon, time]];
            _g setVariable [QGVAR(mevziOturtSN), ""];
            _g setVariable [QGVAR(mevziOturtY), +_kalan];   // v8.943: kullanilmayan adaylar = yedek mevzi
            {
                _x params ["_u", "_post"];
                _u setVariable [QGVAR(mevziOturtNokta), _post select 0];
                _u setVariable [QGVAR(mevziOturtT), time];
                _u setVariable [QGVAR(mevziOturtDur), false];
                _u setVariable [QGVAR(mevziOturtKomT), time + 8];
                _u setVariable [QGVAR(mevziOturtIp), [1e9, time]];
                _u setVariable [QGVAR(taktikKilit), time + 12];
                _u doMove (_post select 0);
            } forEach _atama;
            private _nIsaret = {(_x select 1 select 2) isEqualTo 0} count _atama;
            private _nBunker = {(_x select 1 select 2) isEqualTo 2} count _atama;
            _say set ["yerlestirildi (grup)", (_say getOrDefault ["yerlestirildi (grup)", 0]) + 1];
            if (_logN < 40) then {
                _logN = _logN + 1;
                diag_log format ["[MEVZI-OTURT] %1 | waypoint %2 | %3 asker -> %4 mevzi (isaret %5, nesne %6, bunker %11) | adaylar %7 | yaricap %8 m | yon %9 | lider waypoint'e %10 m | ulasilamayan asker %12",
                    groupId _g, _tip, count _atama, count _atama, _nIsaret, (count _atama) - _nIsaret - _nBunker, count _postlar, round _R, round _yon, round (_ld distance2D _wpPos), _nBunker, _ulasilamaz];
            };
        } forEach (call FUNC(aktifGruplar));

        if (time > _ozetT) then {
            _ozetT = time + 60;
            if (count _say > 0) then {
                diag_log format ["[MEVZI-OTURT-OZET] son 60 sn: %1", _say toArray false];
                _say = createHashMap;
            };
        };
    };
};

[_calis] spawn {
    params ["_fn"];
    while {true} do {
        private _h = [] spawn _fn;
        waitUntil { sleep 5; scriptDone _h };
        diag_log "[WATCHDOG-YENIDEN] mevziOturt betigi sonlandi (hata?)";
        sleep 5;
    };
};

true
