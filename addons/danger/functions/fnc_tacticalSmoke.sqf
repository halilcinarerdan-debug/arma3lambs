#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * Taktik sis kullanimi. Eskiden sis dogrudan DUSMANIN uzerine / rastgele atiliyordu.
 *
 *   COVER_MOVE     : hucum/bounding — sis dusmana dogru, hareket eden birligin onune
 *                    (dusman gorusunu keser). Sorumlu: MG olmayan, sisi olan en yakin asker.
 *   BREAK_CONTACT  : geri cekilme/temas kesme — sis grup ile dusman ARASINA, daha yakina;
 *                    2 atici varsa 5 sn arayla 2 sis (derin perde).
 *
 * Kurallar:
 *   - grup basina 45 sn cooldown (v8.330: ortak SIS BUTCESI fnc_sisButce - taraf 120 sn'de en cok 2 olay, grup 90 / 60 sn, gercek tehdit sart; ekonomi 45 m / 100 sn)
 *   - tehdit 30m'den yakinsa (CQB) veya 400m'den uzaksa atilmaz
 *   - ruzgar telafisi (sis ruzgar yonune kayar -> 3 sn "ruzgar ustu" nisan)
 *   - sadece beyaz/standart sis (kirmizi/yesil/mavi sinyal sisleri atilmaz)
 *   - GVAR(disableAutonomousSmokeGrenades) ayari saygi gorur
 *   - v8.110 SIS EKONOMISI: ayni acida (<= 10 derece) 75 sn icinde atilmis / yasayan sis varsa tekrar atilmaz [SIS-EKONOMI]
 *
 * Arguments:
 * 0: group <GROUP> or leader <OBJECT>
 * 1: tehdit <OBJECT> or position <ARRAY>
 * 2: mod <STRING> "COVER_MOVE" | "BREAK_CONTACT" (default "COVER_MOVE")
 *
 * Return Value:
 * Sis atildi mi <BOOL>
 *
 * Public: No
*/

params [
    ["_group", grpNull, [grpNull, objNull]],
    ["_target", objNull, [objNull, []]],
    ["_mode", "COVER_MOVE", [""]]
];

if (_group isEqualType objNull) then {_group = group _group;};
if (isNull _group) exitWith {false};
private _rolFn = missionNamespace getVariable ["lambs_danger_fnc_getUnitRole", {"RIFLE"}];
if (GVAR(disableAutonomousSmokeGrenades)) exitWith {false};
// v8.703 GAFIL AVLAMA: oyuncu farkinda degilken (savas baslamadan) sis YOK (fnc_gafilAvla bayragi)
if ((_group getVariable [QGVAR(gafilAktif), false]) isEqualTo true) exitWith {false};

// cooldown
// v8.10: temas kesmede perde daha sik tazelenir (30 sn), diger modlarda 45 sn
if ((time - (_group getVariable [QGVAR(smokeLast), -999])) < ([45, 30] select (_mode isEqualTo "BREAK_CONTACT"))) exitWith {false};

private _targetPos = _target call CBA_fnc_getPos;
if ((_targetPos select 2) > 6) then {_targetPos set [2, 0];};

private _leader = leader _group;
if (isNull _leader) exitWith {false};

private _mesafe = _leader distance2D _targetPos;
// v8.859 PROFESYONEL SIS (kullanici: 'sis ve bomba kullanimini ele al, daha profesyonel kullansinlar'; RPT 8434b299: COVER_MOVE sisi 215-302 m tehditte atildi, grup araligini tuketti, temas kesmede (BREAK_CONTACT) 30 sis 'grup araligi < 50 sn' diye reddedildi; perde 7 sn sonra tehdit hattini 9 / 31 kesti): hareket ortusu (COVER_MOVE) yalniz CBA sisCoverMaxM icinde (varsayilan 400 = eski; preset 180), temas kesme eskisi gibi 400 m
private _mesMaks = if (_mode isEqualTo "COVER_MOVE") then { ((missionNamespace getVariable ["lambs_danger_sisCoverMaxM", 400]) max 100) min 400 } else { 400 };
if (_mesafe < 30 || {_mesafe > _mesMaks}) exitWith {false};
// v8.871 RUZGAR (ATP 3-11.50 Ek E-2, Tablo E-1: < 5 knot elverisli, 5-10 orta, > 10 knot elverissiz; sis hizla dagilir / kayar): CBA sisRuzgarMaxKnot (0 = kapali) ustunde el sisi atilmaz (sayac: sis_ruzgar_red)
private _ruzgarMaxKn = ((missionNamespace getVariable ["lambs_danger_sisRuzgarMaxKnot", 0]) max 0) min 30;
if (_ruzgarMaxKn > 0 && {((vectorMagnitude wind) * 1.944) > _ruzgarMaxKn}) exitWith {
    private _ss0 = missionNamespace getVariable ["lambs_danger_sisPerdeSay", createHashMap];
    missionNamespace setVariable ["lambs_danger_sisPerdeSay", _ss0];
    _ss0 set ["sis_ruzgar_red", (_ss0 getOrDefault ["sis_ruzgar_red", 0]) + 1];
    false
};

// ---------------------------------------------------------------------------
// SIS TASIYANLAR — standart sis, ayakta, MG degil
// ---------------------------------------------------------------------------
// v8.870 EL SISI KAYNAGI (kullanici: 'sisi duzelt'; RPT ae90ca80 [SIS-PERDE-YER]: 12 perdenin 10'unda 'James Hall:10', 'Henry Moore:11', 'Terrence White:10-11' = bombaatar (GL) ve komutan: sis mermisi sayisi 10-11 ama ATILMADI (yeniden denendi); elinde 4 sis olan tufekli atti. Kok: 'sis tasiyan' tanimi AMMO sinifi SmokeShell olan HER sarjoru sayiyordu: 40 mm sis fisegi (G_40mm_Smoke : SmokeShell) dahil -> bombaatar 10 fisek 40 mm sisle 'sisli' sayilip secildi, ama doSmoke ELDEN ATILAN sis (Throw / SmokeShellMuzzle) ister; hic el sisi yok -> atis HICBIR ZAMAN olmaz; ayrica ek el sisi verme kosulu ('en az 2') da fisekle dolu sayildigi icin hic tetiklenmedi): yalniz 'Throw' silahinin SmokeShellMuzzle'i ile atilabilen sarjorler sayilir
if (isNil "lambs_danger_elSisMag") then {
    lambs_danger_elSisMag = (getArray (configFile >> "CfgWeapons" >> "Throw" >> "SmokeShellMuzzle" >> "magazines")) apply { toLower _x };
    if (lambs_danger_elSisMag isEqualTo []) then { lambs_danger_elSisMag = ["smokeshell"]; };
};
private _sisliMi = {
    params ["_u"];
    ((magazines _u) findIf {
        private _mn = toLower _x;
        private _ammo = getText (configFile >> "CfgMagazines" >> _x >> "ammo");
        (_mn in lambs_danger_elSisMag)
        && {_ammo isNotEqualTo ""}
        && {_ammo isKindOf ["SmokeShell", configFile >> "CfgAmmo"]}
        && {private _a = toLower _ammo; ((_a find "red") < 0) && {(_a find "green") < 0} && {(_a find "blue") < 0}
            && {(_a find "yellow") < 0} && {(_a find "purple") < 0} && {(_a find "orange") < 0}}
    }) > -1
};

private _aticilar = (units _group) select {
    alive _x
    && {isNull objectParent _x}
    && {!isPlayer _x}
    && {([_x] call _rolFn) isNotEqualTo "MG"}
    && {(_mode isNotEqualTo "COVER_MOVE") || {([_x] call _rolFn) isNotEqualTo "AT"}}   // AT yaklasirken sis atmaz
    && {[_x] call _sisliMi}
};
if (_aticilar isEqualTo []) exitWith {false};

// tehdide en yakin (en onde) olandan basla
_aticilar = [_aticilar, [], {_x distance2D _targetPos}, "ASCEND"] call BIS_fnc_sortBy;
// v8.868 ATICI HAZIRLIGI (RPT caafe161 [SIS-PERDE-YER] teshisi: yuzustu (PRONE) atici 'sis mermisi 2 -> 2' = atis GERCEKLESMEDI; kosan (11 km/sa) atici 9 -> 9; ayakta / comelen atici atti): once ayakta / comelen ve yavas (< 8 km/sa) aticilar
private _hazirA = _aticilar select {((stance _x) isNotEqualTo "PRONE") && {(speed _x) < 8}};
if (_hazirA isNotEqualTo []) then { _aticilar = _hazirA; };   // v8.874: RPT 7c1df605: yuzustu atici 2 / 2 ATILMADI (yeniden denemeyle de) -> hazir (ayakta / comelen, yavas) atici varsa yuzustu / kosan atici HIC secilmez (ayni atici art arda atar; dogrulama atislari ayirir)

// v8.330 SIS BUTCESI: ortak taraf / grup butcesi + gercek tehdit kapisi (fnc_sisButce); olay basina tek kayit
if !([_group, _mode] call (missionNamespace getVariable ["lambs_danger_fnc_sisButce", {true}])) exitWith {false};
_group setVariable [QGVAR(smokeLast), time];
// v8.755 OKKALI PERDE: atici en az 2 duman tasisin (envanterde yer varsa 1 standart SmokeShell eklenir; CBA sisPerdeTasi)
private _sisSay = missionNamespace getVariable ["lambs_danger_sisPerdeSay", createHashMap];
missionNamespace setVariable ["lambs_danger_sisPerdeSay", _sisSay];
if (missionNamespace getVariable ["lambs_danger_sisPerdeTasi", true]) then {
    {
        private _u = _x;
        private _n = {(toLower _x) in lambs_danger_elSisMag} count (magazines _u);   // v8.870: yalniz EL sisi (40 mm sis fisegi sayilmaz)
        if (_n < 2 && {_u canAdd "SmokeShell"}) then { _u addMagazine "SmokeShell"; _sisSay set ["ek_duman_verildi", (_sisSay getOrDefault ["ek_duman_verildi", 0]) + 1]; };
    } forEach (_aticilar select [0, 3]);
};

private _mod = _mode;
[_aticilar, _targetPos, _mod, _sisliMi] spawn {
    params ["_aticilar", "_targetPos", "_mod", "_sisliMi"];
    // v8.755 OKKALI PERDE (kullanici: 'smoke daha okkali atilsin'): CBA sisPerde ACIKKEN olay basina sisPerdeAdet (3; hareket onunde 2) duman, hareket eksenine DIK hatta sisPerdeAralik (9 m) arayla, 1.5 sn aralikla;
    //   ruzgar telafisi 4 sn; ayni olayin dumanlari ekonomi kapilarina takilmaz (tek butce olayi). Eski: temas kesmede 2, hareket onunde 1 duman.
    private _perde = missionNamespace getVariable ["lambs_danger_sisPerde", true];
    private _perdeN = ((missionNamespace getVariable ["lambs_danger_sisPerdeAdet", 3]) max 1) min 4;
    private _aralik = ((missionNamespace getVariable ["lambs_danger_sisPerdeAralik", 9]) max 3) min 20;
    private _atilan = 0;
    private _pozlar = [];
    private _pozAtici = [];   // v8.876: planlanan noktanin atici konumu (isaretli sapma teshisi)
    private _atisKayit = [];   // v8.867 TESHIS: atis aninda [atici, sis mermisi sayisi, durus, hiz] (RPT 4d1dfc6b: 9 perdenin 5'inde 14 sn sonra lider cevresinde (140 m) HIC duman nesnesi yok = doSmoke cagrildi ama atis gerceklesmedi mi?)

    // v8.10: temas kesmede 3 atici (derin + GENIS perde: yanlara +-14 derece), 2.5 sn arayla (eskiden 2 atici, 5 sn: sis yetmiyordu)
    private _atisSayisi = if (_perde) then { if (_mod isEqualTo "BREAK_CONTACT") then {_perdeN} else {(_perdeN - 1) max 1} } else { if (_mod isEqualTo "BREAK_CONTACT") then { 2 min (count _aticilar) } else { 1 } };   // v8.330: derin perde 3 -> 2 atis (tek butce olayi); v8.755: perde modunda sisPerdeAdet

    for "_i" from 0 to (_atisSayisi - 1) do {
        private _atici = _aticilar select (_i mod (count _aticilar));   // v8.755: az atici varsa ayni atici art arda (>= 2 duman tasir)
        if (!alive _atici || {!isNull objectParent _atici}) then { continue };
        if (_perde && {!([_atici] call _sisliMi)}) then { continue };
        private _ekoAtla = _perde && {_i > 0};   // ayni olayin 2. / 3. dumani ekonomi kapilarina takilmaz

        private _aticiPos = getPosATL _atici;
        private _hedefMesafe = _atici distance2D _targetPos;
        private _yon = (_aticiPos getDir _targetPos) + ([[0, -14, 14] select (_i min 2), 0] select _perde);

        // El bombasi menzili ~38m
        private _atisMesafe = if (_mod isEqualTo "BREAK_CONTACT") then {
            ((_hedefMesafe * 0.4) max 20) min 32
        } else {
            ((_hedefMesafe * 0.65) max 22) min 38
        };
        // 2. sis biraz daha yakin = derin perde
        if (_i > 0 && {!_perde}) then { _atisMesafe = (_atisMesafe - (6 * _i)) max 15; };

        // v8.110 SIS EKONOMISI (kullanici: 'ayni acida 1 sis varsa 3 tane atilmasina gerek yok'): bu acida (<= 10 derece) 12 sn onceden planlanmis / atilmis (75 sn) sis veya yasayan sis nesnesi
        //   (8-60 m, standart sis) varsa bu atis yapilmaz. Temas kesmedeki +-14 derecelik genis perde ayri aci sayilir.
        if (isNil "lambs_danger_sisListe") then { lambs_danger_sisListe = []; };
        lambs_danger_sisListe = lambs_danger_sisListe select {(time - (_x select 1)) < 100};
        private _acikFn = { params ["_a1", "_a2"]; abs ((((_a1 - _a2) + 540) mod 360) - 180) };
        private _kayit = lambs_danger_sisListe findIf {
            ([_aticiPos getDir (_x select 0), _yon] call _acikFn) <= 10 && {(_aticiPos distance2D (_x select 0)) >= 8} && {(_aticiPos distance2D (_x select 0)) <= 60}
        };
        private _canliNesne = objNull;
        if (_kayit < 0) then {
            {
                private _tn = toLower (typeOf _x);
                if (isNull _canliNesne && {(_tn find "red") < 0} && {(_tn find "green") < 0} && {(_tn find "blue") < 0} && {(_tn find "yellow") < 0} && {(_tn find "purple") < 0} && {(_tn find "orange") < 0}
                    && {([_aticiPos getDir _x, _yon] call _acikFn) <= 10} && {(_aticiPos distance2D _x) >= 8}) then { _canliNesne = _x; };
            } forEach (nearestObjects [_aticiPos, ["SmokeShell"], 60]);
        };
        if (!_ekoAtla && {_kayit >= 0 || {!isNull _canliNesne}}) then {
            if (isNil "lambs_danger_sisEkoN") then { lambs_danger_sisEkoN = 0; };
            lambs_danger_sisEkoSay = (missionNamespace getVariable ["lambs_danger_sisEkoSay", 0]) + 1;
            if (lambs_danger_sisEkoN < 40) then {
                lambs_danger_sisEkoN = lambs_danger_sisEkoN + 1;
                diag_log format ["[SIS-EKONOMI] %1 | mod:%2 | atis %3 ATILMADI: %4 derecede zaten sis var (%5) | toplam atlanan %6", name _atici, _mod, _i + 1, round _yon, ["planlanmis / atilmis kayit", "yasayan sis nesnesi"] select (_kayit < 0), lambs_danger_sisEkoSay];
            };
            continue
        };
        private _sisPos = _aticiPos getPos [_atisMesafe, _yon];
        if (_perde) then {   // hareket eksenine DIK hat: ortada 0, yanlara +-aralik
            private _lat = (_i - ((_atisSayisi - 1) / 2)) * _aralik;
            // v8.863 PERDE MERKEZI (kullanici: 'sis kullanimini incele'; RPT 66e7fd4b: perde 7 sn sonra lider -> tehdit hattini 2 / 10 kesti; sis ATICININ konumundan tehdide atiliyordu, atici liderin hattindan > 14 m yandaysa duman hatta dusmuyordu): CBA sisPerdeMerkez (varsayilan ACIK) ile perde GRUP MERKEZI -> tehdit hattinin ortasina kurulur, atici o noktaya atar (<= 38 m degilse eski formul)
            private _pMerkez = [];
            if (missionNamespace getVariable ["lambs_danger_sisPerdeMerkez", true]) then {
                private _gu = (units (group _atici)) select {alive _x && {isNull objectParent _x} && {(_x distance2D _atici) < 80}};
                if (_gu isNotEqualTo []) then {
                    private _cx = 0; private _cy = 0;
                    { private _pp = getPosATL _x; _cx = _cx + (_pp select 0); _cy = _cy + (_pp select 1); } forEach _gu;
                    private _c = [_cx / (count _gu), _cy / (count _gu), 0];
                    private _dT = _c distance2D _targetPos;
                    if (_dT > 30) then {
                        private _dirC = _c getDir _targetPos;
                        private _dd = if (_mod isEqualTo "BREAK_CONTACT") then { ((_dT * 0.4) max 20) min 32 } else { ((_dT * 0.65) max 22) min 38 };
                        private _bp = (_c getPos [_dd, _dirC]) getPos [abs _lat, _dirC + ([90, -90] select (_lat < 0))];
                        if ((_aticiPos distance2D _bp) <= 38) then { _pMerkez = _bp; };
                    };
                };
            };
            if (_pMerkez isNotEqualTo []) then { _sisPos = _pMerkez; } else { _sisPos = _sisPos getPos [abs _lat, _yon + ([90, -90] select (_lat < 0))]; };
        };

        // ruzgar telafisi: sis ruzgar yonune kayar -> ruzgar ustune nisan al
        private _ruzgar = wind;
        private _rk = [3, (((missionNamespace getVariable ["lambs_danger_sisRuzgarTelafiSn", 4]) max 2) min 12)] select (_perde && {missionNamespace getVariable ["lambs_danger_sisPerdeRuzgar", true]});   // v8.755: perde modunda 4 sn'lik ruzgar kaymasi; v8.874: CBA sisRuzgarTelafiSn (RPT 7c1df605: ruzgar 4.7-4.9 m/sn, bulut planlanandan 18-41 m kaymis = telafi 10 m ile sinirliydi)
        private _ofs = [-(_ruzgar select 0) * _rk, -(_ruzgar select 1) * _rk, 0];
        private _ofsMax = (2 * _rk + 2) max (4 * _rk);   // v8.874: sinir 4 x _rk (4 sn: 16 m, 8 sn: 32 m); eski 2 x _rk + 2
if ((vectorMagnitude _ofs) > _ofsMax) then { _ofs = (vectorNormalized _ofs) vectorMultiply _ofsMax; };
        _sisPos = _sisPos vectorAdd _ofs;
        // sis atici ile hedef arasinda kalsin (ruzgar dostun ustune de, menzil disina da tasimasin)
        _sisPos = _aticiPos getPos [(((_aticiPos distance2D _sisPos) max 12) min 38), _aticiPos getDir _sisPos];
        // v8.876 YUVARLANMA (kullanici: 'sis yerde yuvarlaniyor, fizigi var, baya yuvarlaniyor'; RPT adc73629: bulut planlanan noktadan 16-44 m, lider-tehdit hattindan 24-83 m uzakta): el sisi yere dusunce ATIS YONUNDE yuvarlanir -> hedef nokta CBA sisYuvarlanmaM kadar atici tarafina cekilir (en az 10 m atis mesafesi)
        private _yuvM = ((missionNamespace getVariable ["lambs_danger_sisYuvarlanmaM", 0]) max 0) min 40;
        if (_yuvM > 0) then { _sisPos = _aticiPos getPos [(((_aticiPos distance2D _sisPos) - _yuvM) max 10), _aticiPos getDir _sisPos]; };
        _sisPos set [2, 0];

        // v8.112: AYNI NOKTA kontrolu (RPT 6cdc8fa0: bir bolgede 3 farkli sis). Aci kontrolu atici konumuna gore oldugu icin FARKLI grup / askerlerin ayni noktaya attigi sisleri yakalamiyordu:
        //   inis noktasinin 22 m'sinde son 75 sn'de planlanan / atilan sis ya da yasayan standart sis nesnesi varsa atis yapilmaz.
        private _noktaKayit = lambs_danger_sisListe findIf {((_x select 0) distance2D _sisPos) <= 45};
        private _noktaNesne = (nearestObjects [_sisPos, ["SmokeShell"], 45]) findIf {
            private _tn = toLower (typeOf _x);
            ((_tn find "red") < 0) && {(_tn find "green") < 0} && {(_tn find "blue") < 0} && {(_tn find "yellow") < 0} && {(_tn find "purple") < 0} && {(_tn find "orange") < 0}
        };
        if (!_ekoAtla && {_noktaKayit >= 0 || {_noktaNesne >= 0}}) then {
            lambs_danger_sisEkoSay = (missionNamespace getVariable ["lambs_danger_sisEkoSay", 0]) + 1;
            if ((missionNamespace getVariable ["lambs_danger_sisEkoN", 0]) < 40) then {
                lambs_danger_sisEkoN = (missionNamespace getVariable ["lambs_danger_sisEkoN", 0]) + 1;
                diag_log format ["[SIS-EKONOMI] %1 | mod:%2 | atis %3 ATILMADI: inis noktasinin 22 m'sinde zaten sis var (%4) | toplam atlanan %5", name _atici, _mod, _i + 1, ["planlanmis / atilmis kayit", "yasayan sis nesnesi"] select (_noktaKayit < 0), lambs_danger_sisEkoSay];
            };
            continue
        };
        if (!surfaceIsWater _sisPos) then {
            lambs_danger_sisListe pushBack [_sisPos, time];
            _atici setVariable [QGVAR(sisIzin), time + 15];   // v8.383: firedHub motor sisi kapisi bu atisi tanir
            // v8.868 ATIS DOGRULAMA (RPT caafe161: ayni atici art arda 3 kez cagrilinca yalniz ILK atis gerceklesti ('2 -> 1', '1 -> 1', '1 -> 1'): doSmoke atis animasyonu bitmeden gelen cagri yutuluyor; yuzustu aticida hic atilmadi): atistan sonra sis mermisi sayisi azaldi mi bekle (3.5 sn); azalmadiysa BIR KEZ yeniden dene (4 sn); log: atildi / yeniden
            private _sisSayF = { params ["_a"]; {(toLower _x) in lambs_danger_elSisMag} count (magazines _a) };
            private _n0 = [_atici] call _sisSayF;
            private _durus0 = stance _atici;
            // v8.876: yuzustu atici (RPT adc73629: 'Mohamed El Meliani PRONE' 3 / 3 ATILMADI) once comelir (atis sonrasi serbest birakilir)
            private _yatikti = (stance _atici) isEqualTo "PRONE";
            private _up0 = toUpper (unitPos _atici);   // v8.878: RPT 8031b8fb: yuzustu atici (Derevenko / Kuznetsov / Volk) setUnitPosWeak ile comelmedi (siper / duruş katmanlari SERT setUnitPos DOWN verir; Weak yetmez) -> SERT MIDDLE, atistan sonra eski deger
            if (_yatikti) then { _atici setUnitPos "MIDDLE"; private _t1 = time; waitUntil { sleep 0.3; !alive _atici || {(stance _atici) isNotEqualTo "PRONE"} || {time > (_t1 + 3)} }; sleep 0.4; };   // v8.879: duruş degisene dek bekle (en cok 3 sn) + teshis
            private _durus1 = stance _atici;
            private _hiz0 = round (speed _atici);
            [_atici, _sisPos] call EFUNC(main,doSmoke);
            private _t0 = time;
            waitUntil { sleep 0.5; !alive _atici || {([_atici] call _sisSayF) < _n0} || {time > (_t0 + 3.5)} };
            private _atildi = alive _atici && {([_atici] call _sisSayF) < _n0};
            private _yenid = false;
            if (!_atildi && {alive _atici} && {_perde}) then {
                _yenid = true;
                [_atici, _sisPos] call EFUNC(main,doSmoke);
                _t0 = time;
                waitUntil { sleep 0.5; !alive _atici || {([_atici] call _sisSayF) < _n0} || {time > (_t0 + 4)} };
                _atildi = alive _atici && {([_atici] call _sisSayF) < _n0};
            };
            if (_yatikti && {alive _atici}) then { _atici setUnitPos _up0; };
            _atisKayit pushBack [_atici, _n0, _durus0, _hiz0, _atildi, _yenid, _durus1, if (alive _atici) then { animationState _atici } else { "" }];
            if (_atildi) then { _atilan = _atilan + 1; _pozlar pushBack _sisPos; _pozAtici pushBack (getPosATL _atici); };

            if (EGVAR(main,debug_functions)) then {
                diag_log format [
                    "[SIS] %1 | mod:%2 | atis:%3 | tehdit:%4m | sis:%5m",
                    name _atici, _mod, _i + 1, round _hedefMesafe, round _atisMesafe
                ];
            };
        };

        if (_i < (_atisSayisi - 1)) then { sleep ([2.5, 1.5] select _perde); };
    };
    // v8.755 OLCUM: olay logu + 7 sn sonra liderin gozunden tehdit noktasina hatti kesen duman bulutu sayisi (fnc_dumanPerde)
    if (_perde && {(_atilan > 0) || {_atisKayit isNotEqualTo []}}) then {   // v8.868: hic atis dogrulanmasa da (atici hazir degil) teshis logu yazilir
        private _sy = missionNamespace getVariable ["lambs_danger_sisPerdeSay", createHashMap];
        _sy set ["olay", (_sy getOrDefault ["olay", 0]) + 1];
        _sy set ["atis", (_sy getOrDefault ["atis", 0]) + _atilan];
        private _ln = missionNamespace getVariable ["lambs_danger_sisPerdeLogN", 0];
        if (_ln < 40) then {
            missionNamespace setVariable ["lambs_danger_sisPerdeLogN", _ln + 1];
            diag_log format ["[SIS-PERDE] %1 | mod:%2 | %3 duman (plan %4) | aralik %5 m | tehdit %6 m | ruzgar %7 m/sn | atici %8", groupId group (_aticilar select 0), _mod, _atilan, _atisSayisi, _aralik, round ((_aticilar select 0) distance2D _targetPos), (vectorMagnitude wind) toFixed 1, count _aticilar];
        };
        [{
            params ["_l", "_tp", "_mod2", "_poz2", ["_atisK", []], ["_pozA2", []]];
            if (!alive _l) exitWith {};
            private _k = [eyePos _l, (AGLToASL _tp) vectorAdd [0, 0, 1.5], 14] call FUNC(dumanPerde);
            // v8.864 TESHIS (RPT a8d44c3a: perde 0 / 7 hattini kesti): planlanan nokta ile gercek bulut arasindaki sapma + bulutlarin lider -> tehdit hattina yatay uzakligi
            private _lp = getPosATL _l;
            private _ab = [(_tp select 0) - (_lp select 0), (_tp select 1) - (_lp select 1)];
            private _abL = ((_ab select 0) ^ 2 + (_ab select 1) ^ 2) max 1;
            private _bulutlar = nearestObjects [_lp, ["SmokeShell"], 140];
            private _hatU = _bulutlar apply {
                private _pp = getPosATL _x;
                private _t = ((((_pp select 0) - (_lp select 0)) * (_ab select 0)) + (((_pp select 1) - (_lp select 1)) * (_ab select 1))) / _abL;
                private _t2 = (_t max 0) min 1;
                private _nx = (_lp select 0) + ((_ab select 0) * _t2);
                private _ny = (_lp select 1) + ((_ab select 1) * _t2);
                round (sqrt ((((_pp select 0) - _nx) ^ 2) + (((_pp select 1) - _ny) ^ 2)))
            };
            private _sapma = _poz2 apply { private _sp = _x; private _nb = _bulutlar select {(_x distance2D _sp) < 60}; if (_nb isEqualTo []) then {-1} else { round (selectMin (_nb apply {_x distance2D _sp})) } };
            // v8.876 ISARETLI SAPMA: planlanan noktaya en yakin bulutun atis dogrultusuna gore konumu: + = atis yonunde ileride (yuvarlanma), - = kisa; yanal + = sag
            private _isaretli = [];
            {
                private _sp = _x;
                private _ap = _pozA2 param [_forEachIndex, _sp];
                private _nb = (_bulutlar select {(_x distance2D _sp) < 80}) apply { [(_x distance2D _sp), _x] };
                if (_nb isNotEqualTo []) then {
                    _nb sort true;
                    private _cp = getPosATL ((_nb select 0) select 1);
                    private _yon = _ap getDir _sp;
                    private _ileri = ((_cp select 0) - (_sp select 0)) * (sin _yon) + ((_cp select 1) - (_sp select 1)) * (cos _yon);
                    private _yan = ((_cp select 0) - (_sp select 0)) * (cos _yon) - ((_cp select 1) - (_sp select 1)) * (sin _yon);
                    _isaretli pushBack [round _ileri, round _yan, round (_ap distance2D _sp)];
                };
            } forEach _poz2;
            // v8.867 TESHIS: atici basina sis mermisi (atistan once -> 14 sn sonra), durus, hiz, canli mi: azalmadiysa atis GERCEKLESMEDI
            private _atisOzet = _atisK apply { _x params ["_a", "_once", "_dur", "_hz", "_ok", "_yn", ["_d1", ""], ["_an", ""]]; format ["%1:%2 %3%7 %4km/s %5%6%8", name _a, _once, _dur, _hz, ["ATILMADI", "atildi"] select _ok, ["", " (yeniden denendi)"] select _yn, ["", format [" -> %1", _d1]] select (_d1 isNotEqualTo _dur && {_d1 isNotEqualTo ""}), ["", format [" [anim %1]", _an]] select (!_ok)] };
            if ((missionNamespace getVariable ["lambs_danger_sisPerdeYerLogN", 0]) < 20) then {
                missionNamespace setVariable ["lambs_danger_sisPerdeYerLogN", (missionNamespace getVariable ["lambs_danger_sisPerdeYerLogN", 0]) + 1];
                diag_log format ["[SIS-PERDE-YER] %1 | mod:%2 | planlanan nokta ile gercek bulut sapmasi (m, -1 = bulut yok) %3 | lider -> tehdit hattina yatay uzaklik (bulut basina m; perde yaricapi 14) %4 | tehdit %5 m | atici (sis mermisi, durus, hiz, sonuc) %6 | ruzgar %7 m/sn | isaretli sapma [ileri, yan, atis mesafesi] (m; ileri + = yuvarlanma) %8", groupId group _l, _mod2, _sapma, _hatU, round (_lp distance2D _tp), _atisOzet, (vectorMagnitude wind) toFixed 1, _isaretli];
            };
            private _s2 = missionNamespace getVariable ["lambs_danger_sisPerdeSay", createHashMap];
            _s2 set ["olcum", (_s2 getOrDefault ["olcum", 0]) + 1];
            if (_k > 0) then { _s2 set ["olcum_kesen", (_s2 getOrDefault ["olcum_kesen", 0]) + 1]; };
            private _n2 = missionNamespace getVariable ["lambs_danger_sisPerdeOlcLogN", 0];
            if (_n2 < 30) then {
                missionNamespace setVariable ["lambs_danger_sisPerdeOlcLogN", _n2 + 1];
                diag_log format ["[SIS-PERDE-OLCUM] %1 | mod:%2 | 14 sn sonra lider -> tehdit hattini kesen duman bulutu: %3 (0 = perde ise yaramadi)", groupId group _l, _mod2, _k];
            };
        }, [leader group (_aticilar select 0), _targetPos, _mod, +_pozlar, +_atisKayit, +_pozAtici], 14] call CBA_fnc_waitAndExecute;   // v8.865: olcum 7 -> 14 sn (RPT 1552c5ed: 7 sn'de 5 perdenin 3'unde lider cevresinde (140 m) hic duman nesnesi yok = AI atis animasyonu + 1.5 sn aralik henuz bitmemis; olcum erken)
    };
};

true
