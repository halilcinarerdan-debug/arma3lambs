#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * CEPHANE + EL BOMBASI PAYLASIMI (v8.92) — kullanici: "cephane dagitimi, el bombasi paslama, ammo bearer'in mermi paylasmasi, ozellikle buddy'ler arasinda".
 * Doktrin ilkesi (genel, kaynakli degil): catisma arasi / sonrasi 'ammunition cross-leveling' — cephanesi az olana fazla olandan dagitim; tufekci / MG dusuk cephanede oncelik; yedek taşiyici (ammo bearer) en cok cephane tasiyan.
 *
 * ALICI (4 sn'de bir, yerel gruplar, piyade, oyuncu degil, bayilmamis, forceMove / taktik kilitli degil):
 *   TUFEK / MG: ana sarjor stogu (envanter, 40mm HARIC) < 2.5 x sarjor kapasitesi   |   40MM (UGL'li): envanterde 40mm < 3
 *   EL BOMBASI: parcali bomba 0 (tufekci / hekim haric herkes)   |   DUMAN: grup lideri / MG tasiyicisinin dumani 0
 * VERICI: ayni grup, tufek / MG icin >= 5 sarjor (kendinde >= 4 kalir) ve ALICININ silahina uyumlu sarjor (compatibleMagazines); bomba icin >= 3 (en az 2 kalir); 40 mm icin >= CBA cephane40Min (4), kendinde cephane40Kalan (2) kalir (v8.889).
 *   Sira: ESLE (buddy) -> en cok stoku olan (ammo bearer) -> en yakin.
 * HAREKET: <= 6 m ise hemen (1.5 sn yukleme beklemesi); sakin (temas >= 15 sn yok) ise verici alici yanina yurur (<= 40 m, 25 sn sinir), aktarimdan sonra doFollow; temasta YALNIZ <= 6 m ESLER arasi.
 * Aktarim (v8.916): verici kisa bir el isareti (gestureGo) yapar, sarjor / bomba / roket DOGRUDAN alicinin envanterine gecer; sigmayan verene geri doner. YERE HICBIR sey birakilmaz (eskiden GroundWeaponHolder + alici alirdi).
 *
 * v8.354 OYUNCUYA PASLAMA (kullanici: 'oyunculara mermi paslama olsun, envantere gelsin, mermimiz bitince; mermi paslamayi check et'): (1) OYUNCULU GRUPLAR artik atlanmaz (eskiden lider oyuncuysa grup tamamen atlaniyor,
 *   oyuncunun manga arkadaslari birbirine de mermi paslamiyordu); (2) OYUNCU ALICI: grubundaki oyuncunun ana silahina uyan yedek sarjoru azaldiysa (envanterdeki uyumlu sarjor, 40 mm haric, < 3; yuklu sarjor dahil)
 *   ayni gruptan >= 4 uyumlu sarjorlu (oyuncuda 0 yedek kaldiysa >= 3) AI verici bulunur; SAKINSE verici oyuncunun 5 m yakinina yurur (<= 25 sn, <= 40 m), temasta yalniz <= 15 m verici; verici 1-3 sarjoru (oyuncuyu 4'e tamamlar,
 *   kendinde >= 2 birakir) DOGRUDAN OYUNCUNUN ENVANTERINE ekler (fnc_cephaneOyuncuAl; sigmayan ayagina), oyuncuya sohbet satiri gelir. Oyuncu basina 20 sn bekleme. Esik: lambs_danger_cephaneOyuncuEsik (3). Kapatma: lambs_danger_cephaneOyuncuOff = true. Log: [CEPHANE-OYUNCU].
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_cephanePaylasStarted") exitWith {false};
lambs_danger_cephanePaylasStarted = true;

diag_log "[CEPHANE] cephane + el bombasi paylasimi watchdog'u baslatildi (v8.92)";

// ---- aktarim yurutucu (v8.916): VERICI el isareti yapar, sarjor / bomba DOGRUDAN alicinin envanterine gecer (yere birakma yok) ----
private _aktar = {
    params ["_v", "_a", "_tur", "_sinif", "_adet", "_sebep"];
    private _t0 = time;
    private _g = group _a;
    // v8.154: aktarim oncesi teçhizat goruntusu (kiyafet / yelek / canta); sonra karsilastirilir ([CEPHANE-ENV]) -> ciplaklik suphesi kanitlansin
    private _once = [uniform _v, vest _v, backpack _v, uniform _a, vest _a, backpack _a];
    _v setVariable [QGVAR(cephaneT), time];
    _a setVariable [QGVAR(cephaneAliciT), time];
    // v8.107: aktarim bitene kadar grup ve alici kilitli (kullanici: 7 asker yarim kalan aktarimin ustune ust uste 1-2 sarjor verdi)
    _g setVariable [QGVAR(cephaneAktif), true];
    _a setVariable [QGVAR(cephaneAliciBusy), true];
    _v setVariable [QGVAR(taktikKilit), time + 60];
    _a setVariable [QGVAR(taktikKilit), time + 60];
    // 1) verici aliciya yaklasir (en cok 6 m): sakin ise
    if ((_v distance2D _a) > 6) then {
        _v doMove (getPosATL _a);
        waitUntil { sleep 1; !alive _v || {!alive _a} || {(_v distance2D _a) <= 6} || {time > (_t0 + 25)} || {(_g getVariable [QGVAR(contact), 0]) > time && {(_v distance2D _a) > 6}} };
    };
    if (!alive _v || {!alive _a} || {(_v distance2D _a) > 8}) exitWith {
        _g setVariable [QGVAR(cephaneAktif), nil]; _a setVariable [QGVAR(cephaneAliciBusy), nil]; _a setVariable [QGVAR(cephaneAliciT), time];
        _v setVariable [QGVAR(taktikKilit), nil]; _a setVariable [QGVAR(taktikKilit), nil];
        if (alive _v) then { [_v] call FUNC(doFollowGuvenli); };
        diag_log format ["[CEPHANE] %1 | %2 -> %3 | %4 x%5 | IPTAL (ulasilamadi / temas / oldu)", groupId _g, name _v, name _a, _sinif, _adet];
    };
    // 2) verici YERE BIRAKIR (PutDown animasyonu): yer esyasi aliciya dogru 1.5 m onunde; alici GIDIP ALIR
    doStop _v;
    _v doWatch _a;
    // v8.153: PutDown animasyonu varsayilan KAPALI (kullanici: AT / MG asistan / TL spawn aninda ciplak; silah degistiren animasyon suphesi); acmak: lambs_danger_cephaneAnimAcik = true
    if (missionNamespace getVariable ["lambs_danger_cephaneAnimAcik", false]) then { _v playActionNow "PutDown"; };
    sleep 1.2;
    private _yapilan = 0;
    private _liste = [];
    if (alive _v) then {
        if (_tur isEqualTo "SARJOR") then {
            private _l = (magazinesAmmo _v) select {(toLower (_x select 0)) isEqualTo (toLower _sinif)};
            if (_l isNotEqualTo []) then {
                _l = [_l, [], {_x select 1}, "DESCEND"] call BIS_fnc_sortBy;
                for "_i" from 0 to ((_adet min (count _l)) - 1) do { _liste pushBack (_l select _i); };
                private _kalan = _l select [count _liste, count _l];
                _v removeMagazines _sinif;
                { _v addMagazine [_sinif, _x select 1]; } forEach _kalan;
            };
        } else {
            if (((magazines _v) findIf {(toLower _x) isEqualTo (toLower _sinif)}) >= 0) then {
                _v removeMagazine _sinif;
                _liste pushBack [_sinif, 1];
            };
        };
    };
    // v8.916 DOGRUDAN ENVANTER AKTARIMI (kullanici: 'yerde roket basligi var, yere atmasinlar, basit bir animasyonla direk envanterlerine gecsin'): eskiden verici mermiyi / bombayi / roketi YERE (GroundWeaponHolder) birakir, alici gidip alirdi;
    //   alinamazsa yerde kalirdi. Artik verici kisa bir el isareti (gestureGo) ile aliciya yonelir ve sarjor DOGRUDAN alicinin envanterine gecer; sigmayan verene geri doner. Yere HICBIR sey birakilmaz.
    private _yapilan = 0;
    private _liste = [];
    if (alive _v) then { [_v, "gestureGo", true] call (missionNamespace getVariable ["lambs_main_fnc_doGesture", {}]); };
    sleep 1.2;
    if (alive _v) then {
        if (_tur isEqualTo "SARJOR") then {
            private _l = (magazinesAmmo _v) select {(toLower (_x select 0)) isEqualTo (toLower _sinif)};
            if (_l isNotEqualTo []) then {
                _l = [_l, [], {_x select 1}, "DESCEND"] call BIS_fnc_sortBy;
                for "_i" from 0 to ((_adet min (count _l)) - 1) do { _liste pushBack (_l select _i); };
                private _kalan = _l select [count _liste, count _l];
                _v removeMagazines _sinif;
                { _v addMagazine [_sinif, _x select 1]; } forEach _kalan;
            };
        } else {
            if (((magazines _v) findIf {(toLower _x) isEqualTo (toLower _sinif)}) >= 0) then {
                _v removeMagazine _sinif;
                _liste pushBack [_sinif, 1];
            };
        };
    };
    private _sigmayan = [];
    if (_liste isNotEqualTo []) then {
        if (alive _a && {(_a distance2D _v) <= 9}) then {
            // v8.154: envanter dolu ise ALICI sigdirabildigini alir; sigmayan verene geri doner (kaybolmaz / yere dusmez)
            { if (_a canAdd _sinif) then { _a addMagazine [_sinif, _x select 1]; _yapilan = _yapilan + 1; } else { _sigmayan pushBack _x; }; } forEach _liste;
        } else {
            _sigmayan = +_liste;
        };
        if (_sigmayan isNotEqualTo [] && {alive _v}) then { { if (_v canAdd _sinif) then { _v addMagazine [_sinif, _x select 1]; }; } forEach _sigmayan; };
        if (_sigmayan isNotEqualTo []) then { diag_log format ["[CEPHANE] %1 -> %2 | %3: alici envanteri DOLU / uzak, %4 sarjor verene dondu", name _v, name _a, _sinif, count _sigmayan]; };
    };
    sleep 0.5;
    if (alive _v) then { [_v] call FUNC(doFollowGuvenli); _v setVariable [QGVAR(taktikKilit), nil]; };
    _a setVariable [QGVAR(taktikKilit), nil];
    _g setVariable [QGVAR(cephaneAktif), nil];
    _a setVariable [QGVAR(cephaneAliciBusy), nil];
    _a setVariable [QGVAR(cephaneAliciT), time];
    if (alive _a) then { [_a] call FUNC(doFollowGuvenli); };
    diag_log format ["[CEPHANE] %1 | %2 -> %3 | %4 x%5 (%6) | dogrudan envantere gecti: %7 | %8 | %9 sn", groupId _g, name _v, name _a, _sinif, count _liste, _tur, _yapilan > 0, _sebep, round (time - _t0)];
    private _sonra = [uniform _v, vest _v, backpack _v, uniform _a, vest _a, backpack _a];
    if (_sonra isNotEqualTo _once) then {
        diag_log format ["[CEPHANE-ENV] DEGISTI | %1 -> %2 | once [kiyafet, yelek, canta] verici+alici: %3 | sonra: %4", name _v, name _a, _once, _sonra];
    };
};
missionNamespace setVariable ["lambs_danger_cephaneAktarFn", _aktar];

// ---- v8.354 oyuncuya aktarim: verici (AI) sarjoru kendi envanterinden alir, OYUNCUNUN envanterine verir ----
private _oyuncuAktar = {
    params ["_v", "_p", "_sinif", "_adet", "_sebep"];
    private _t0 = time;
    private _g = group _v;
    _v setVariable [QGVAR(cephaneT), time];
    _p setVariable [QGVAR(cephaneAliciT), time];
    _p setVariable [QGVAR(cephaneAliciBusy), true];
    _g setVariable [QGVAR(cephaneAktif), true];
    _v setVariable [QGVAR(taktikKilit), time + 40];
    private _temizle = {
        params ["_vv", "_pp", "_gg"];
        _gg setVariable [QGVAR(cephaneAktif), nil];
        if (!isNull _pp) then { _pp setVariable [QGVAR(cephaneAliciBusy), nil]; _pp setVariable [QGVAR(cephaneAliciT), time]; };
        if (alive _vv) then { _vv setVariable [QGVAR(taktikKilit), nil]; _vv doWatch objNull; [_vv] call FUNC(doFollowGuvenli); };
    };
    // 1) verici oyuncuya yaklasir (<= 5 m): oyuncu hareket ediyorsa hedef 1 sn'de bir tazelenir
    if ((_v distance2D _p) > 5) then {
        waitUntil {
            if (alive _v && {alive _p}) then { _v doMove (getPosATL _p); };
            sleep 1;
            !alive _v || {!alive _p} || {(_v distance2D _p) <= 5} || {time > (_t0 + 25)}
        };
    };
    if (!alive _v || {!alive _p} || {(_v distance2D _p) > 9} || {!isNull objectParent _p}) exitWith {
        [_v, _p, _g] call _temizle;
        diag_log format ["[CEPHANE-OYUNCU] %1 | %2 -> %3 | %4 x%5 | IPTAL (ulasilamadi / oyuncu araca bindi / oldu)", groupId _g, name _v, name _p, _sinif, _adet];
    };
    // 2) verici oyuncuya doner, 1 sn sonra sarjoru verir
    doStop _v;
    _v doWatch _p;
    sleep 1.0;
    private _liste = [];
    if (alive _v && {alive _p}) then {
        private _l = (magazinesAmmo _v) select {(toLower (_x select 0)) isEqualTo (toLower _sinif)};
        if (_l isNotEqualTo []) then {
            _l = [_l, [], {_x select 1}, "DESCEND"] call BIS_fnc_sortBy;
            for "_i" from 0 to ((_adet min (count _l)) - 1) do { _liste pushBack (_l select _i); };
            // v8.916 (kullanici: 'yere atmasinlar'): oyuncunun envanteri sigdirabildigi kadar verilir, fazlasi VERENE geri doner (oyuncunun ayagina birakilmaz)
            private _sigan = 0;
            for "_nn" from (count _liste) to 1 step -1 do { if (_p canAdd [_sinif, _nn]) exitWith { _sigan = _nn; }; };
            _liste = _liste select [0, _sigan];
            private _kalan = (_l select [count _liste, count _l]);
            _v removeMagazines _sinif;
            { _v addMagazine [_sinif, _x select 1]; } forEach _kalan;
        };
    };
    private _eklenen = 0;
    if (_liste isNotEqualTo []) then {
        private _sayilar = _liste apply {_x select 1};
        if (local _p) then {
            _eklenen = [_p, _sinif, _sayilar, name _v] call FUNC(cephaneOyuncuAl);
        } else {
            [_p, _sinif, _sayilar, name _v] remoteExecCall ["lambs_danger_fnc_cephaneOyuncuAl", _p];
            _eklenen = count _sayilar;   // uzak makinede eklenir; sayi bildirimle ayni
        };
    };
    [_v, _p, _g] call _temizle;
    diag_log format ["[CEPHANE-OYUNCU] %1 | %2 -> %3 (OYUNCU) | %4 x%5 verildi | %6 | %7 sn", groupId _g, name _v, name _p, _sinif, _eklenen, _sebep, round (time - _t0)];
};
missionNamespace setVariable ["lambs_danger_cephaneOyuncuAktarFn", _oyuncuAktar];

private _calis = {
    missionNamespace setVariable ["lambs_danger_cephaneAdim", "basladi"];
    private _aktarFn = missionNamespace getVariable "lambs_danger_cephaneAktarFn";
    private _oyuncuAktarFn = missionNamespace getVariable "lambs_danger_cephaneOyuncuAktarFn";
    private _uglFn = missionNamespace getVariable ["lambs_danger_fnc_hasUGL", {""}];
    private _asistFn = missionNamespace getVariable ["lambs_danger_fnc_asistanTur", {""}];
    private _uygunMag = {
        params ["_envL", "_uyumL", "_glL"];
        _envL select {
            private _k = toLower (_x select 0);
            _k in _uyumL && {!(_k in _glL)} && {(getNumber (configFile >> "CfgMagazines" >> (_x select 0) >> "count")) > 3}
        }
    };
    private _mags = missionNamespace getVariable ["lambs_danger_fnc_uglMags", {[]}];
    // v8.96: RHS / mod bombalari Throw muzzle listesinde tek sinif gorunuyordu (RPT bfc418e3: parcali 1) -> sinif mermi simulasyonundan (shotGrenade / shotSmoke)
    private _frag = []; private _dumanA = [];
    {
        private _mz = _x;
        {
            private _mn = toLower _x;
            private _ammo = getText (configFile >> "CfgMagazines" >> _x >> "ammo");
            private _sim = toLower (getText (configFile >> "CfgAmmo" >> _ammo >> "simulation"));
            private _ad = _mn + "|" + (toLower _ammo);
            private _yikim = ["charge", "satchel", "demo", "bundle", "mine", "claymore", "c4", "explosive", "tnt", "sb3kg"] findIf {(_ad find _x) >= 0} >= 0;   // v8.99: patlayici yuk / demolisyon bomba degil (RPT 9ccb4953: satchel / demo / tnt listede)
            private _isik = ["chem", "strobe", "flare", "light", "tracer", "ir_"] findIf {(_ad find _x) >= 0} >= 0;
            if (_sim isEqualTo "shotgrenade" && {!_yikim} && {(getNumber (configFile >> "CfgAmmo" >> _ammo >> "hit")) >= 5}) then { _frag pushBackUnique _mn; };
            if (_sim isEqualTo "shotsmoke" && {!_isik}) then { _dumanA pushBackUnique _mn; };
        } forEach (getArray (configFile >> "CfgWeapons" >> "Throw" >> _mz >> "magazines"));
    } forEach (("isClass _x && {isArray (_x >> 'magazines')}" configClasses (configFile >> "CfgWeapons" >> "Throw")) apply {configName _x});
    // v8.107: RHS M67 vb. config taramasinda bulunamadi (parcali 2: yalniz khattabka) -> sinif ENVANTERDEKI mermiden: ammo simulation shotGrenade (parcali) / shotSmoke (duman), 40 mm (UGL) birimin kendi UGL listesinden elenir
    private _turCache = createHashMap;
    private _turFn = {
        params ["_m", ["_glList", []]];
        private _k = toLower _m;
        if (_k in _glList) exitWith {""};
        private _r = _turCache get _k;
        if (!isNil "_r") exitWith {_r};
        private _ammo = getText (configFile >> "CfgMagazines" >> _m >> "ammo");
        private _sim = toLower (getText (configFile >> "CfgAmmo" >> _ammo >> "simulation"));
        private _ad = _k + "|" + toLower _ammo;
        private _yikim = ["charge", "satchel", "demo", "bundle", "mine", "claymore", "c4", "explosive", "tnt", "sb3kg", "40mm", "g_40", "shell"] findIf {(_ad find _x) >= 0} >= 0;
        private _isik = ["chem", "strobe", "flare", "light", "tracer", "ir_"] findIf {(_ad find _x) >= 0} >= 0;
        private _t = "";
        if (_sim isEqualTo "shotgrenade" && {!_yikim} && {(getNumber (configFile >> "CfgAmmo" >> _ammo >> "hit")) >= 5}) then { _t = "F"; };
        if (_sim isEqualTo "shotsmoke" && {!_isik}) then { _t = "S"; };
        _turCache set [_k, _t];
        _t
    };
    diag_log format ["[CEPHANE] bomba siniflari (mermi simulasyonundan): parcali %1 %2 | duman %3 %4", count _frag, _frag select [0, 14], count _dumanA, _dumanA select [0, 14]];
    private _say = createHashMap;
    private _ozetT = time + 90;
    private _logN = 0;
    while {true} do {
        sleep 4;
        if (missionNamespace getVariable ["lambs_danger_cephanePaylasOff", false]) then { continue };
        {
            private _g = _x;
            private _l = leader _g;
            // v8.354: oyuncu liderli gruplar atlanmaz (oyuncuya paslama + AI'lar arasi); AI lider aracta ise yine atlanir
            if (isNull _l || {!local _g} || {!alive _l} || {!(isPlayer _l) && {!isNull objectParent _l}}) then { continue };
            if ((time - (_g getVariable [QGVAR(cephaneGrupT), -999])) < 5) then { continue };
            if (_g getVariable [QGVAR(cephaneAktif), false]) then {
                if ((time - (_g getVariable [QGVAR(cephaneGrupT), -999])) > 90) then { _g setVariable [QGVAR(cephaneAktif), nil]; };   // yarim kalan betik kilidi 90 sn sonra acilir
                continue
            };
            missionNamespace setVariable ["lambs_danger_cephaneAdim", format ["grup %1", groupId _g]];
            private _us = (units _g) select {
                alive _x && {isNull objectParent _x} && {!isPlayer _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]}
                && {!(_x getVariable ["ACE_isUnconscious", false])} && {!(_x getVariable [QGVAR(forceMove), false])} && {(_x getVariable [QGVAR(taktikKilit), 0]) <= time}
            };
            // v8.354: oyuncu alici (grupta canli, aractan inmis, bayilmamis oyuncular)
            private _oyuncular = (units _g) select {
                isPlayer _x && {alive _x} && {isNull objectParent _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]} && {!(_x getVariable ["ACE_isUnconscious", false])}
            };
            if ((count _us) < ([2, 1] select (_oyuncular isNotEqualTo [])) || {(count _us) < 1}) then { continue };
            // v8.105: 'temas' = GERCEK ates degisimi (son 10 sn atis ya da baski > 0.2 ya da bilinen dusman < 60 m). LAMBS contact bayragi temastan sonra uzun sure (yuzlerce sn) acik kalir;
            //   eski kosul (contact > time) yuzunden grup neredeyse hep 'temasta' sayilip yalniz <= 6 m esler paslasabiliyordu (kullanici: 2 sarjorlu M4'e arkadaslari vermedi).
            private _sit = _g getVariable [QGVAR(cmdSit), []];
            private _yakinDusman = _sit isEqualType [] && {(count _sit) >= 2} && {(time - (_sit select 0)) < 20} && {(_sit select 1) < 60};
            private _aktif = _yakinDusman || {((units _g) findIf {alive _x && {((time - (_x getVariable [QGVAR(sonAtisT), -999])) < 10) || {([_x] call FUNC(baskiSeviye)) >= 1}}}) >= 0};
            if (_aktif) then { _g setVariable [QGVAR(cephaneSonTemasT), time]; };
            private _temas = _aktif;
            private _sakin = (time - (_g getVariable [QGVAR(cephaneSonTemasT), -999])) > 8;

            // stok tablosu: [birim, ana sarjor sinifi, ana sarjor sayisi, kapasite, 40mm sayisi, parcali, duman]
            private _tablo = _us apply {
                private _u = _x;
                private _w = primaryWeapon _u;
                private _gl = [_u] call _uglFn;
                private _glM = if (_gl isEqualTo "") then { [] } else { [_w, _gl] call _mags };
                private _uyum = (compatibleMagazines _w) apply {toLower _x};
                private _env = magazinesAmmo _u;
                private _ana = _env select {private _k = toLower (_x select 0); _k in _uyum && {!(_k in _glM)}};
                private _sinifA = if (_ana isEqualTo []) then { "" } else { toLower ((_ana select 0) select 0) };
                // v8.106: sarjor sayisi = TUM uyumlu (40 mm haric) sarjorler (eskiden yalniz ilk sinif: karisik izli / M855A1 yuklemelerinde verici >= 5 saglanmiyordu)
                private _sayi = count _ana;
                private _anaSn = [];
                { _anaSn pushBackUnique (toLower (_x select 0)); } forEach _ana;
                private _kap = if (_sinifA isEqualTo "") then { 30 } else { (getNumber (configFile >> "CfgMagazines" >> _sinifA >> "count")) max 1 };
                private _gl40 = if (_glM isEqualTo []) then { 99 } else { {(toLower (_x select 0)) in _glM} count _env };
                [_u, _sinifA, _sayi, _kap, _gl40, {([_x, _glM] call _turFn) isEqualTo "F"} count (magazines _u), {([_x, _glM] call _turFn) isEqualTo "S"} count (magazines _u), _w, _uyum, _anaSn, _glM, _env]
            };

            // [CEPHANE-TANI]: dusuk cephaneli asker var ise (30 sn'de bir, ilk 30) durum ozeti: kac asker filtrelendi, sakin mi, verici adaylari
            private _dusukTbl = _tablo select {(_x select 2) < 3 && {(_x select 7) isNotEqualTo ""}};
            if (_dusukTbl isNotEqualTo [] && {(time - (_g getVariable [QGVAR(cephaneTaniT), -999])) > 30} && {(missionNamespace getVariable ["lambs_danger_cephaneTaniN", 0]) < 30}) then {
                _g setVariable [QGVAR(cephaneTaniT), time];
                missionNamespace setVariable ["lambs_danger_cephaneTaniN", (missionNamespace getVariable ["lambs_danger_cephaneTaniN", 0]) + 1];
                diag_log format ["[CEPHANE-TANI] %1 | dusuk cephaneli: %2 | gruptaki asker %3, tabloya girenler %4 (forceMove / taktikKilit / bayilmis elenir) | sakin:%5 aktifAtes:%6 | >= 5 sarjorlu verici adayi: %7",
                    groupId _g, _dusukTbl apply {format ["%1 (%2 sarjor, sinif %3)", name (_x select 0), _x select 2, _x select 1]},
                    count (units _g), count _us, _sakin, _aktif, {(_x select 2) >= (((missionNamespace getVariable ["lambs_danger_cephaneVericiMin", 5]) max 3) min 8)} count _tablo];
            };

            // ---- v8.354 OYUNCU ALICI: oyuncunun ana silah yedegi azaldiysa AI vericiden DOGRUDAN envantere ----
            if (_oyuncular isNotEqualTo [] && {!(missionNamespace getVariable ["lambs_danger_cephaneOyuncuOff", false])}) then {
                private _oyBasladi = false;
                {
                    if (_oyBasladi) exitWith {};
                    private _p = _x;
                    if ((time - (_p getVariable [QGVAR(cephaneAliciT), -999])) < 20 || {_p getVariable [QGVAR(cephaneAliciBusy), false]}) then { continue };
                    private _pw = primaryWeapon _p;
                    if (_pw isEqualTo "") then { continue };
                    private _pgl = [_p] call _uglFn;
                    private _pglM = if (_pgl isEqualTo "") then { [] } else { [_pw, _pgl] call _mags };
                    private _pUyum = (compatibleMagazines _pw) apply {toLower _x};
                    private _pAna = (magazinesAmmo _p) select {private _k = toLower (_x select 0); _k in _pUyum && {!(_k in _pglM)}};
                    private _pSayi = count _pAna;
                    if (_pSayi >= (missionNamespace getVariable ["lambs_danger_cephaneOyuncuEsik", 3])) then { continue };
                    // verici adaylari: ayni grup, AI, oyuncunun silahina uyan >= 4 (oyuncuda yedek kalmadiysa >= 3) sarjor; sakinse <= 40 m, temasta <= 15 m
                    private _esikV = [4, 3] select (_pSayi <= 1);
                    private _vOy = _tablo select {
                        private _vu = _x select 0;
                        (time - (_vu getVariable [QGVAR(cephaneT), -999])) > 10
                        && {(count ([_x select 11, _pUyum, _x select 10] call _uygunMag)) >= _esikV}
                        && {(_vu distance2D _p) <= ([15, 40] select _sakin)}
                    };
                    if (_vOy isEqualTo []) then {
                        _say set ["oyuncuVericiYok", (_say getOrDefault ["oyuncuVericiYok", 0]) + 1];
                        if (_logN < 40 && {(time - (missionNamespace getVariable ["lambs_danger_cephaneNedenT", -999])) > 20}) then {
                            missionNamespace setVariable ["lambs_danger_cephaneNedenT", time];
                            _logN = _logN + 1;
                            diag_log format ["[CEPHANE-NEDEN] %1 | OYUNCU alici %2 (%3 sarjor) | verici yok (esik >= %4 uyumlu sarjor, mesafe <= %5 m) | sakin:%6", groupId _g, name _p, _pSayi, _esikV, [15, 40] select _sakin, _sakin];
                        };
                        continue
                    };
                    _vOy = _vOy apply {
                        private _vu = _x select 0;
                        [(count ([_x select 11, _pUyum, _x select 10] call _uygunMag)) * 10 - ((_vu distance2D _p) / 5), _x]
                    };
                    _vOy = [_vOy, [], {_x select 0}, "DESCEND"] call BIS_fnc_sortBy;
                    private _vTbl = (_vOy select 0) select 1;
                    private _v = _vTbl select 0;
                    private _vmC = ([_vTbl select 11, _pUyum, _vTbl select 10] call _uygunMag) apply {toLower (_x select 0)};
                    private _pSinif = if (_pAna isEqualTo []) then {""} else {toLower ((_pAna select 0) select 0)};
                    private _sinif = if (_pSinif in _vmC) then { _pSinif } else { _vmC param [0, ""] };
                    if (_sinif isEqualTo "") then { continue };
                    private _adet = (((4 - _pSayi) max 1) min 3) min (((count _vmC) - 2) max 1);
                    private _sebep = format ["oyuncu yedek %1 sarjor | verici stok %2 | mesafe %3 m | %4", _pSayi, count _vmC, round (_v distance2D _p), ["temasta", "sakin"] select _sakin];
                    _oyBasladi = true;
                    _g setVariable [QGVAR(cephaneGrupT), time + 10];
                    _say set ["OYUNCU", (_say getOrDefault ["OYUNCU", 0]) + 1];
                    [_v, _p, _sinif, _adet, _sebep] spawn _oyuncuAktarFn;
                } forEach _oyuncular;
                if (_oyBasladi) then { continue };
            };

            private _aliciSec = [];
            // v8.109: parcali / duman alicisi yalniz grupta o bombadan >= 3 tasiyan (verici) varsa (RPT f89f5f17: kimsede yoktu, 90 sn'de 360-460 bosuna alici)
            private _parcaliVerici = (_tablo findIf {(_x select 5) >= 3}) >= 0;
            private _dumanVerici = (_tablo findIf {(_x select 6) >= 3}) >= 0;
            {
                _x params ["_u", "_sa", "_sayi", "_kap", "_gl40", "_fr", "_dm", "_w", "_uy", "_anaSn"];
                if ((time - (_u getVariable [QGVAR(cephaneAliciT), -999])) < 15 || {_u getVariable [QGVAR(cephaneAliciBusy), false]}) then { continue };
                if (_w isNotEqualTo "" && {_sayi < 3} && {(_sayi * _kap) < (2.5 * _kap)}) then { _aliciSec pushBack [_u, "SARJOR", _sa, 1 - (_sayi / 3)]; continue };
                if (_gl40 < 3) then { _aliciSec pushBack [_u, "40MM", "", 0.8]; continue };
                if (_parcaliVerici && {_fr isEqualTo 0} && {!(_u getUnitTrait "medic")}) then { _aliciSec pushBack [_u, "PARCALI", "", 0.4]; continue };
                if (_dumanVerici && {_dm isEqualTo 0} && {_u isEqualTo _l}) then { _aliciSec pushBack [_u, "DUMAN", "", 0.3]; continue };
            } forEach _tablo;
            if (_aliciSec isEqualTo []) then { continue };
            { _say set ["alici_" + (_x select 1), (_say getOrDefault ["alici_" + (_x select 1), 0]) + 1]; } forEach _aliciSec;
            if (_temas) then { _say set ["alici_temasta", (_say getOrDefault ["alici_temasta", 0]) + 1]; };
            _aliciSec = [_aliciSec, [], {_x select 3}, "DESCEND"] call BIS_fnc_sortBy;

            private _basladi = false;
            {
                if (_basladi) exitWith {};
                _x params ["_a", "_tur", "_sa", "_oncelik"];
                private _aTbl = _tablo select (_tablo findIf {(_x select 0) isEqualTo _a});
                private _buddy = _a getVariable [QGVAR(buddy), objNull];
                // verici adaylari
                private _aUyum = _aTbl select 8;
                private _vAd = _tablo select {
                    private _vu = _x select 0;
                    _vu isNotEqualTo _a && {(time - (_vu getVariable [QGVAR(cephaneT), -999])) > 10}
                    && {switch (_tur) do {
                        case "SARJOR": {
                            // v8.108: donor = envanterindeki (40 mm haric) ALICININ silahina uyan sarjorler; MG / AT asistani kendi agir silahcisina 2 sarjorda bile verir (kendinde >= 1 kalir), digerleri >= 5
                            private _asistEsi = ([_vu] call _asistFn) isNotEqualTo "" && {_vu isEqualTo _buddy || {_a isEqualTo (_vu getVariable [QGVAR(buddy), objNull])}};
                            private _vm = [_x select 11, _aUyum, _x select 10] call _uygunMag;
                            (count _vm) >= ([(((missionNamespace getVariable ["lambs_danger_cephaneVericiMin", 5]) max 3) min 8), 2] select _asistEsi)   // v8.872: verici esigi CBA cephaneVericiMin (varsayilan 5 = eski)
                        };
                        // v8.357: 40 mm alicinin ayni tur (compatible) atesleme mermisini >= 6 tasiyan verici (kendinde >= 5 kalir); eskiden 'false' idi -> alici secilip verici bulunamayan bosuna aday (RPT 31-10: 90 sn'de 13 kez)
                        // v8.889 (RPT 8329f5b4: 40MM alicisi 30 kez 'verici yok'; grenadier'lar 4-5 mermi tasiyor, esik koda >= 6 sabitti): CBA cephane40Min (varsayilan 4; eski 6)
        case "40MM": { (({(toLower (_x select 0)) in (_aTbl select 10)} count (_x select 11)) >= (((missionNamespace getVariable ["lambs_danger_cephane40Min", 4]) max 3) min 12)) };
                        case "PARCALI": { (_x select 5) >= 3 };
                        case "DUMAN": { (_x select 6) >= 3 };
                        default { false };
                    }}
                    && {_sakin || {(_vu distance2D _a) <= ([6, 15] select (([_vu] call _asistFn) isNotEqualTo "")) && {_vu isEqualTo _buddy || {_a isEqualTo (_vu getVariable [QGVAR(buddy), objNull])}}}}   // temasta yalniz esler; asistan-agir silahci cifti 15 m
                    && {(_vu distance2D _a) <= 40}
                };
                if (_vAd isEqualTo []) then {
                    _say set ["vericiYok_" + _tur, (_say getOrDefault ["vericiYok_" + _tur, 0]) + 1];
                    if (_logN < 40 && {(time - (missionNamespace getVariable ["lambs_danger_cephaneNedenT", -999])) > 20}) then {
                        missionNamespace setVariable ["lambs_danger_cephaneNedenT", time];
                        _logN = _logN + 1;
                        diag_log format ["[CEPHANE-NEDEN] %1 | alici %2 (%3: %4 sarjor / 40mm %7) | verici yok | sakin:%5 | grupta >= 5 sarjorlu: %6", groupId _g, name _a, _tur, _aTbl select 2, _sakin, {(_x select 2) >= (((missionNamespace getVariable ["lambs_danger_cephaneVericiMin", 5]) max 3) min 8)} count _tablo, _aTbl select 4];
                    };
                    continue
                };
                // sira: esi -> en cok stok -> yakin
                _vAd = _vAd apply {
                    private _vu = _x select 0;
                    [([0, 1000] select (_vu isEqualTo _buddy || {_a isEqualTo (_vu getVariable [QGVAR(buddy), objNull])})) + (_x select 2) * 10 + (_x select 5) + (_x select 6) - ((_vu distance2D _a) / 10), _x]
                };
                _vAd = [_vAd, [], {_x select 0}, "DESCEND"] call BIS_fnc_sortBy;
                private _v = ((_vAd select 0) select 1) select 0;
                private _vTbl = (_vAd select 0) select 1;
                private _sinif = switch (_tur) do {
                    case "SARJOR": {
                        // vericinin envanterindeki, alicinin silahina uyan sinif: alicinin kendi sinifi varsa o, yoksa vericinin ilk uyumlu sinifi
                        private _vmC = ([_vTbl select 11, _aUyum, _vTbl select 10] call _uygunMag) apply {toLower (_x select 0)};
                        if ((_aTbl select 1) in _vmC) then { _aTbl select 1 } else { _vmC param [0, ""] }
                    };
                    case "PARCALI": { ((magazines _v) select {([_x, _vTbl select 10] call _turFn) isEqualTo "F"}) param [0, ""] };
                    case "DUMAN": { ((magazines _v) select {([_x, _vTbl select 10] call _turFn) isEqualTo "S"}) param [0, ""] };
                    case "40MM": {
                        // vericinin envanterinde, alicinin 40 mm silahina uyan en cok bulunan sinif (alicinin kendi sinifi varsa o)
                        private _gM = _aTbl select 10;
                        private _vk = ((_vTbl select 11) apply {toLower (_x select 0)}) select {_x in _gM};
                        private _kv = _vk arrayIntersect _vk;
                        private _sn = "";
                        private _sg = -1;
                        { private _k = _x; private _c = {_x isEqualTo _k} count _vk; if (_c > _sg) then { _sg = _c; _sn = _k; }; } forEach _kv;
                        _sn
                    };
                    default { "" };
                };
                if (_sinif isEqualTo "") then { continue };
                // sarjor: alici 4 sarjora tamamlanir (en fazla 3), verici kendinde >= 4 birakir
                private _adet = 1;
                if (_tur isEqualTo "SARJOR") then {
                    private _vN = count ([_vTbl select 11, _aUyum, _vTbl select 10] call _uygunMag);
                    private _asistV = ([_v] call _asistFn) isNotEqualTo "" && {_v isEqualTo _buddy || {_a isEqualTo (_v getVariable [QGVAR(buddy), objNull])}};
                    private _kalir = [(((missionNamespace getVariable ["lambs_danger_cephaneVericiKalan", 4]) max 2) min 7), 1] select _asistV;   // v8.872: CBA cephaneVericiKalan (varsayilan 4 = eski)   // verici kendinde en az bu kadar birakir
                    _adet = (((4 - (_aTbl select 2)) max 1) min 3) min ((_vN - _kalir) max 1);
                };
                // v8.889: 40MM aktarimi da birden fazla mermi verebilir (alici 3'e tamamlanir, en cok 3); verici kendinde CBA cephane40Kalan (varsayilan 2) birakir
                if (_tur isEqualTo "40MM") then {
                    private _gM40 = _aTbl select 10;
                    private _vN40 = {(toLower (_x select 0)) in _gM40} count (_vTbl select 11);
                    private _kalir40 = ((missionNamespace getVariable ["lambs_danger_cephane40Kalan", 2]) max 1) min 8;
                    _adet = (((4 - (_aTbl select 4)) max 1) min 3) min ((_vN40 - _kalir40) max 1);
                };
                private _sebep = format ["alici %1 (kalan %2 sarjor / %3 parcali / %4 duman) | verici stok %5 | %6", _tur, _aTbl select 2, _aTbl select 5, _aTbl select 6, _vTbl select 2, ["buddy / en cok stok", "esi"] select (_v isEqualTo _buddy)];
                _basladi = true;
                _g setVariable [QGVAR(cephaneGrupT), time + 10];
                _say set [_tur, (_say getOrDefault [_tur, 0]) + 1];
                [_v, _a, ["BOMBA", "SARJOR"] select (_tur isEqualTo "SARJOR"), _sinif, _adet, _sebep] spawn _aktarFn;
            } forEach _aliciSec;
        } forEach ((call FUNC(aktifGruplar)) select {local _x && {!isNull leader _x} && {!(_x getVariable ["lambs_danger_tarafKapali", false]) || {_x getVariable ["lambs_danger_oyuncuKomutaAktif", false]}}});
        if (time > _ozetT) then {
            _ozetT = time + 90;
            if (count _say > 0) then { diag_log format ["[CEPHANE-OZET] son 90 sn aktarim baslatma: %1", (keys _say) apply {format ["%1:%2", _x, _say get _x]}]; };
            _say = createHashMap;
        };
        missionNamespace setVariable ["lambs_danger_cephaneAdim", "tur bitti"];
    };
};

// bekci: betik hata ile olurse yeniden baslat
[_calis] spawn {
    params ["_fn"];
    while {true} do {
        private _h = [] spawn _fn;
        waitUntil { sleep 5; scriptDone _h };
        diag_log format ["[WATCHDOG-YENIDEN] cephane paylasimi betigi sonlandi (hata?), son adim: %1", missionNamespace getVariable ["lambs_danger_cephaneAdim", "?"]];
        sleep 5;
    };
};

true
