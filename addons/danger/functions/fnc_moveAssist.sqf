#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * HAREKET YARDIMCISI — yerel AI piyadeler icin (0.3 sn'de bir, tek watchdog):
 *
 *   0) v8.283: YAT / KALK / COMEL (stance gecis animasyonu, "amov..._amov...") x lambs_danger_postureCoef (1.25) - yurume / sürunme / kosu degismez. Diger makinelere gonderim yalniz degisimde (+6 sn nabiz, tick basina <= 20 birim).
 *   0b) v8.587: GENEL ANIMASYON HIZI ARTISI (CBA animHizAktif / animHiz, %0-30, varsayilan 20): taban animasyon katsayisi 1 + yuzde/100 (yurume / kosu / durus gecisi); geri cekilme / zirhtan kacis 1.15, donus 1.2 bunun altina inmez. Duvar korumasi tetiklenen asker 3 sn artissiz (1.0). Senkron: asagidaki mevcut yol (deger degisince + 6 sn nabiz, remoteExec) aynen kullanilir.
 *   1) SAGA / SOLA DONUS HIZI +%20 (lambs_danger_turnCoef = 1.2): sadece DONUS animasyonu ("turn")
 *      oynarken animasyon hizi 1.2, digerlerinde 1.0 (yurume / kosu hizi degismez -> duvara gomulme azalir).
 *      Geri cekilme / zirhtan kacista yurume 1.15 (o taktikler kendisi koyar), donus yine 1.2.
 *   2) DUVAR KORUMASI: iki tick arasinda bir askerin yolu bina / duvar / cit geometrisini kesiyorsa
 *      (duvardan gecme) onceki konuma geri alinir; o asker 3 sn boyunca animasyon 1.0 ile yurur.
 *      Tirmanma / atlama / merdiven animasyonlari muaf; 3 ust uste duzeltmeden sonra 6 sn vazgecer
 *      (sonsuz salinim yok).
 *   3) SIKISMA (ONUNU BLOKLAMA): hareket emri olan asker yerinde (hiz < 1 km/s) ve onunde 1.8 m icinde
 *      bir dost varsa, kendi emri bitmeden SAGA / SOLA 3.5 m adim atar (engelsiz, bos, su olmayan yan),
 *      2.2 sn sonra eski hedefine doner. Geride olan (hedefe daha uzak) yol verir; duran dosta karsi yuruyen yol verir.
 *
 * Arguments:
 * None
 *
 * Return Value:
 * Baslatildi mi <BOOL>
 *
 * Public: No
*/

if (!isNil "lambs_danger_moveAssistStarted") exitWith {false};
lambs_danger_moveAssistStarted = true;
if (isNil "lambs_danger_turnCoef") then { lambs_danger_turnCoef = 1.2; };   // v8.283: 1.15 -> 1.2
// v8.283 DURUS GECISI (yat / kalk / comel) HIZI: yalniz iki-parcali stance gecis animasyonlari ("amov..._amov...") hizlanir; yurume / sürunme / kosu animasyonu (tek parca) DEGISMEZ.
if (isNil "lambs_danger_postureCoef") then { lambs_danger_postureCoef = 1.25; };
lambs_danger_mvLogN = 0;

diag_log "[HAREKET] hareket yardimcisi baslatildi (v8.283: donus x1.2 + yat/kalk gecisi x1.25, ag gonderimi yalniz degisimde; eski: donus hizi x1.15 [v8.125: sunucuda 165 FPS ile cok hizli gorundu, 1.38 -> 1.15] + duvar korumasi + sikisma adimi)";

[] spawn {
    private _birakAnim = ["aovr", "ladder", "climb", "vault", "ainv", "adth", "acts", "apanp", "amov_pro", "abdl"];
    // v8.500u AGIRLIGA GORE DONUS (kullanici: 'sag sola donme hizi ACE agirligina gore yavaslasin, abartisiz'): agirlik kg = loadAbs x 0.1 / 2.2046 (ACE ile ayni formul; ACE yoksa da vanilla loadAbs).
    //   12 kg'a kadar etki yok; 40 kg ve uzeri en fazla lambs_danger_turnAgirlikMax (varsayilan %15) yavaslama, aradaki dogrusal. 10 sn onbellek. CBA: lambs_danger_turnAgirlik (acik / kapali).
    private _agirCarpan = {
        params ["_u"];
        if !(missionNamespace getVariable ["lambs_danger_turnAgirlik", true]) exitWith {1};
        private _onb = _u getVariable [QGVAR(mvAgirT), [0, 1]];
        if (time < (_onb select 0)) exitWith { _onb select 1 };
        private _kg = (loadAbs _u) * 0.1 / 2.2046226;
        private _mx = ((missionNamespace getVariable ["lambs_danger_turnAgirlikMax", 0.15]) max 0) min 0.3;
        // v8.500v: esik 20 -> 12 kg, tam etki 40 kg (RPT: tipik tufekci 20-27 kg tasiyor, 20 kg esigiyle fark gorunmuyordu)
        private _c = 1 - ((((_kg - 12) / 28) max 0) min 1) * _mx;
        _u setVariable [QGVAR(mvAgirT), [time + 10, _c]];
        if ((missionNamespace getVariable ["lambs_danger_mvAgirLogN", 0]) < 12) then {
            missionNamespace setVariable ["lambs_danger_mvAgirLogN", (missionNamespace getVariable ["lambs_danger_mvAgirLogN", 0]) + 1];
            diag_log format ["[DONUS-AGIRLIK] %1 | yuk %2 kg (loadAbs %3) | donus carpani %4 -> donus katsayisi %5 (taban %6)", name _u, _kg toFixed 1, round (loadAbs _u), _c toFixed 3, ((missionNamespace getVariable ["lambs_danger_turnCoef", 1.2]) * _c) toFixed 3, missionNamespace getVariable ["lambs_danger_turnCoef", 1.2]];
        };
        _c
    };

    private _tick = 0;
    private _listeT = 0;
    private _listeC = [];
    while {true} do {
        sleep 0.15;
        if (missionNamespace getVariable ["lambs_danger_moveAssistOff", false]) then { continue };   // v8.304 (perfBisect)
        _tick = _tick + 1;
        private _agir = (_tick % 2) isEqualTo 0;   // duvar korumasi / sikisma: 0.3 sn'de bir

        private _uzakN = 0;   // v8.283: bu tick'te diger makinelere gonderilen birim sayisi (ag patlamasi siniri)
        // v8.587 GENEL ANIMASYON HIZI (kullanici: 'animasyon hizini yuzde 30a kadar slider ile arttir, acilip kapansin, default yuzde 20, senkronizasyon bozmasin'): tick basina bir kez okunur
        private _oyG = allPlayers apply {group _x};   // v8.589: oyuncu gruplari: animasyon artisi / sikisma adimi yok (oyuncu emirlerine uyum)
        private _oyEsit = missionNamespace getVariable ["lambs_danger_oyuncuGrubuBot", false];   // v8.745 (kullanici: 'oyuncu grubu dusman grubu ile ayni skillere ve hiza sahip olsun'): ACIKKEN oyuncu grubundaki botlar da genel animasyon hizi + ev ici ek hizi alir (sikisma adimi yine yok)
        private _hizT = if (missionNamespace getVariable ["lambs_danger_animHizAktif", true]) then { 1 + (((missionNamespace getVariable ["lambs_danger_animHiz", 20]) max 0) min 60) / 100 } else {1};
        // v8.580 PERFORMANS (Parca 2): birim LISTESI 0.6 sn'de bir yenilenir (eskiden her 0.15 sn'de allUnits taramasi); her tick'te yalniz canli / aracta degil / saglikli kontrolu (ucuz) yeniden yapilir
        if (time > _listeT) then {
            _listeT = time + 0.6;
            _listeC = (call FUNC(aktifBirimler)) select { local _x && {!isPlayer _x} };
        };
        private _birimler = _listeC select {
            alive _x && {isNull objectParent _x} && {(lifeState _x) in ["HEALTHY", "INJURED"]}
        };

        {
            private _u = _x;
            private _now = getPosASL _u;

            // ---------------------------------------------------------
            // 1) DONUS HIZI (+%20 sadece donus animasyonunda)
            // ---------------------------------------------------------
            private _anAd = toLower (animationState _u);
            // v8.299 TITREME (kullanici: 'bir kisi saga sola donerek stutter, Krasko cok feci'): nisan alan bot donus / durus animasyonu arasinda 0.15-0.3 sn'de bir gidip gelince katsayi 1.2 <-> 1.0 her seferinde
            //   diger makinelere gonderiliyordu -> istemcide animasyon hizi titriyordu. Donus algilaninca 0.7 sn tutulur (histerezis), arada kisa kesintiler katsayiyi dusurmez.
            if ((_anAd find "turn") >= 0) then { _u setVariable [QGVAR(mvDonusT), time + 0.7]; };
            private _donuyor = ((_anAd find "turn") >= 0) || {time < (_u getVariable [QGVAR(mvDonusT), 0])};
            private _parca = _anAd splitString "_";
            private _durusGecis = !_donuyor && {(count _parca) >= 2} && {((_parca select 0) find "amov") isEqualTo 0} && {((_parca select 1) find "amov") isEqualTo 0};
            private _g = group _u;
            private _oyGrup = _g in _oyG;
            private _hizU = if ((_oyGrup && {!_oyEsit}) || {time < (_u getVariable [QGVAR(mvSlowUntil), 0])}) then {1} else { if (missionNamespace getVariable ["lambs_danger_animHizAktif", true]) then { 1 + ((([_u, "animHiz", 20] call FUNC(ayarTaraf)) max 0) min 60) / 100 } else {1} };   // v8.803: taraf bazli animHiz   // duvar korumasi: 3 sn artissiz
            // v8.628 EV ICI EK HIZ + AYAKTA YURUME (kullanici: 'animasyonlari cok yavas'; RPT 035e0def [HIZ-TANI]: supurme sirasinda bina icinde durus CROUCH / unitPos Middle, anim amovpknlmtacs / wlks = 4-6 km/sa, ort. 1-8 km/sa, sik donme duraklari):
            //   (a) bina supurmesinde (isSweeping) bina ICINDE CBA cqbAnimEk (%) carpan; (b) v8.629: comelme (unitPos Middle) LAMBS taskCQB'nin isi; ELITE onu UP'a ZORLAMAZ (LAMBS her turda geri yazarsa ayakta / comelme gecisi titreme yapar)
            if ((!_oyGrup || {_oyEsit}) && {_hizU > 1} && {(insideBuilding _u) > 0.5}) then {   // v8.631: yalniz bina ICINDE (supurme sarti kaldirildi: kullanici 'sadece ev icinde de animasyon ayari, ekstra hizlandirabilelim')
                _hizU = _hizU * (1 + (([_u, "cqbAnimEk", 30] call FUNC(ayarTaraf)) max 0) / 100);
            };
            private _tabanAnim = [_hizU, _hizU max 1.15] select ((_g getVariable [QGVAR(isRetreating), false]) || {_g getVariable [QGVAR(isEvading), false]});
            // v8.719 DONUS HIZI CBA (kullanici: 'sadece saga sola donme hizlarini ayarlayabilelim, nisan degil, arkaya falan'): CBA donusHizi > 0 ise donus animasyonu ("turn": saga / sola / arkaya) MUTLAK bu katsayida oynar (agirlik yavaslamasi turnAgirlik acikse uygulanir);
            //   0 (varsayilan) = eski davranis: max(turnCoef 1.2 x agirlik, genel animasyon hizi). NOT: eski formul genel animHiz'in (ornek 60 = 1.6) altina inemiyordu, bu yuzden donus hizi tek basina yavaslatilamiyordu.
            private _dK = [_u, "donusHizi", 0] call FUNC(ayarTaraf);
            private _istenen = if (_donuyor) then { if (_dK > 0) then {_dK * ([_u] call _agirCarpan)} else {((missionNamespace getVariable ["lambs_danger_turnCoef", 1.2]) * ([_u] call _agirCarpan)) max _hizU} } else {
                if (_durusGecis) then {_tabanAnim max (missionNamespace getVariable ["lambs_danger_postureCoef", 1.25])} else {_tabanAnim}
            };
            // v8.944 DOST BOT (kullanici: 'animasyonlari ortalama oyuncuya esitle, biraz daha kis'): oyuncu grubundaki botun animasyon / hareket / donus katsayisi CBA dostAnimHiz'i (varsayilan 0.90) ASAMAZ
            if (_oyGrup && {missionNamespace getVariable ["lambs_danger_dostBotAktif", false]}) then {
                _istenen = _istenen min (((missionNamespace getVariable ["lambs_danger_dostAnimHiz", 0.9]) max 0.5) min 1.2);
            };
            // SENKRON: retreat / evade / baska kod setAnimSpeedCoef'i dogrudan yazinca onbellek bayat kaliyor, donus hizi bir daha
            // uygulanmiyordu. Artik deger degisince VEYA en geç 1.5 sn'de bir yeniden uygulanir; remoteExec ile TUM makinelerde
            // (setAnimSpeedCoef etkisi yerel: oyuncu istemcisi bot animasyonunu hizlanmis gormezdi).
            if (
                ((_u getVariable [QGVAR(mvAnim), -1]) isNotEqualTo _istenen)
                || {time > (_u getVariable [QGVAR(mvAnimT), 0])}
            ) then {
                _u setVariable [QGVAR(mvAnim), _istenen];
                _u setVariable [QGVAR(mvAnimT), time + 1.5];
                // YEREL dogrudan uygula (remoteExec CfgRemoteExec ile engellenmis olabilir; v7.22'de sadece remoteExec vardi -> donus hizi hic uygulanmamis olabilir),
                // sonra diger makinelere (oyuncu istemcisi) gonder
                _u setAnimSpeedCoef _istenen;
                // v8.283 SENKRON (kullanici: 'senkron sorunu olmasin'): setAnimSpeedCoef etkisi YEREL; diger makinelere yalniz deger DEGISINCE (gecis basladi / bitti) ya da 6 sn'de bir nabiz olarak
                //   gonderilir (eskiden her 1.5 sn'de HER birime -> ag trafigi); tick basina en cok 20 birim, kalani sonraki tick'e kalir. Gecis bitince 1.0'a donus da hemen gonderilir (asili kalmaz).
                if (isMultiplayer) then {
                    private _gonder = ((_u getVariable [QGVAR(mvAnimR), -1]) isNotEqualTo _istenen) || {time > (_u getVariable [QGVAR(mvAnimRT), 0])};
                    if (_gonder && {_uzakN < 20}) then {
                        _uzakN = _uzakN + 1;
                        _u setVariable [QGVAR(mvAnimR), _istenen];
                        _u setVariable [QGVAR(mvAnimRT), time + 6];
                        [_u, _istenen] remoteExecCall ["setAnimSpeedCoef", -clientOwner];
                    };
                };
            };

            if (_agir) then {
            // ---------------------------------------------------------
            // 2) DUVAR KORUMASI
            // ---------------------------------------------------------
            private _prev = _u getVariable [QGVAR(mvPos), []];
            _u setVariable [QGVAR(mvPos), _now];
            if (_prev isNotEqualTo [] && {time > (_u getVariable [QGVAR(mvGrace), 0])}) then {
                private _mv = _prev distance _now;
                if (_mv > 0.35 && {_mv < 5}) then {
                    private _an = toLower (animationState _u);
                    private _muaf = (_birakAnim findIf {(_an find _x) >= 0}) > -1;
                    if (!_muaf) then {
                        private _hit = lineIntersectsSurfaces [
                            _prev vectorAdd [0, 0, 1.1], _now vectorAdd [0, 0, 1.1],
                            _u, objNull, true, 1, "GEOM", "NONE"
                        ];
                        // v8.375 TITREME / GERI-SARMA (RPT 04:04-05: Land_House_L_7_EP1 / L_3_EP1 yaninda ayni asker saniyede birkac kez geri alindi = gorunur stutter + 'YURUMUYOR'): tek yukseklikteki isin kapi cercevesi / pencere / mobilyaya da carpar.
                        //   Gercek duvar her yukseklikte keser: ayak (0.5 m) ya da bas (1.7 m) isini da engele carpmali; ayni asker 1 sn'de en cok bir kez geri alinir.
                        if (_hit isNotEqualTo []) then {
                            private _ek = [0.5, 1.7] findIf {
                                (lineIntersectsSurfaces [_prev vectorAdd [0, 0, _x], _now vectorAdd [0, 0, _x], _u, objNull, true, 1, "GEOM", "NONE"]) isNotEqualTo []
                            };
                            if (_ek < 0 || {(time - (_u getVariable [QGVAR(mvFixT), -99])) < 1}) then { _hit = []; };
                        };
                        if (_hit isNotEqualTo []) then {
                            private _o = (_hit select 0) select 2;
                            if (!isNull _o && {!(_o isKindOf "AllVehicles")} && {!(_o isKindOf "Man")}) then {
                                // v8.506: nesne kapali kapi / cit kapisi ise ac (asker kapidan gecmeye calisiyordu; fnc_kapiAc)
                                [_o, _u, 3.5] call FUNC(kapiAc);
                                _u setPosASL _prev;
                                _u setVariable [QGVAR(mvSlowUntil), time + 3];
                                private _n = (_u getVariable [QGVAR(mvFix), 0]) + 1;
                                if ((time - (_u getVariable [QGVAR(mvFixT), -99])) > 4) then { _n = 1; };
                                _u setVariable [QGVAR(mvFix), _n];
                                _u setVariable [QGVAR(mvFixT), time];
                                // 3 duzeltmeden sonra 15 sn dokunma: bina kapisi / sorunlu navmesh'te asker surekli geri alinip takiliyordu (RPT: retreat lideri bina yaninda 40 sn kipirdamadi)
                                if (_n >= 2) then { _u setVariable [QGVAR(mvGrace), time + 8]; _u setVariable [QGVAR(mvFix), 0]; };   // v8.375: 3 -> 2 duzeltme, 15 -> 20 sn (ev kenarinda salinim bitsin); v8.841: 20 -> 8 sn (RPT 7f6f0494: 17 duvar korumasi, 2 duzeltmeden sonra 20 sn korumasiz = 'botlar duvar arkasindan geciyor'; ayni evde (L_7 / L_3) ayni asker 15-25 sn arayla tekrar kesti)
                                if (lambs_danger_mvLogN < 25) then {
                                    lambs_danger_mvLogN = lambs_danger_mvLogN + 1;
                                    diag_log format ["[DUVAR-KORUMA] %1 | %2 | %3 icinden gecmeye calisti -> geri alindi (%4)", groupId (group _u), name _u, typeOf _o, round (_mv * 100) / 100];
                                };
                            };
                        };
                    };
                };
            };

            // ---------------------------------------------------------
            // 3) SIKISMA — onundeki dosta takilma: saga / sola adim
            // ---------------------------------------------------------
            private _sideUntil = _u getVariable [QGVAR(sideUntil), 0];
            if (_sideUntil > 0) then {
                if (time > _sideUntil) then {
                    _u setVariable [QGVAR(sideUntil), 0];
                    private _sd = _u getVariable [QGVAR(sideDest), []];
                    if (_sd isNotEqualTo [] && {alive _u}) then {
                        // v8.806 RETREAT CAKISMASI: yan adim retreat / temas kesme / kosucu oncesi baslamissa eski varisa doMove retreat emrini ezmesin
                        if ((_g getVariable [QGVAR(isRetreating), false]) || {_g getVariable [QGVAR(isBreakingContact), false]} || {!isNil {_u getVariable QGVAR(forceMove)}}) then {
                            [_u, "moveAssist"] call FUNC(retCakismaSay);
                        } else {
                            if (_u isEqualTo (leader _u)) then { _u doMove _sd; } else { _u doMove _sd; };
                        };
                    };
                };
            } else {
                // TEMAS / TAKTIK / KOMUTAN: sikisma adimi SADECE sakin intikalde (temasta siperde bekleyen cift, bound bekleyen, komutan "dur-kalk" yapmasin)
if (
    (speed _u) < 1 && {(stance _u) in ["STAND", "CROUCH"]} && {time > (_u getVariable [QGVAR(sideLast), 0])}
    && {_u isNotEqualTo (leader _u)} && {!_oyGrup}
    && {((_g getVariable [QGVAR(contact), 0]) < time)}
    && {!(_g getVariable [QGVAR(isBounding), false])} && {!(_g getVariable [QGVAR(isExecutingTactic), false])}
    && {!(_g getVariable [QGVAR(isRetreating), false])} && {!(_g getVariable [QGVAR(isBreakingContact), false])}
    && {isNil {_u getVariable QGVAR(forceMove)}}
    && {(_u getVariable [QGVAR(taktikKilit), 0]) <= time}
) then {
                    private _ed = expectedDestination _u;
                    private _d = _ed select 0;
                    private _mode = toLower (_ed select 1);
                    if (
                        _d isNotEqualTo [0, 0, 0] && {(_u distance2D _d) > 4}
                        && {!(_mode in ["donotplan", "do not plan"])}
                        && {(_u getVariable [QGVAR(grState), []]) isEqualTo []}
                    ) then {
                        private _t0 = _u getVariable [QGVAR(blkT), 0];
                        if (_t0 isEqualTo 0) then {
                            _u setVariable [QGVAR(blkT), time];
                        } else {
                            if ((time - _t0) > 1.6) then {
                                _u setVariable [QGVAR(blkT), 0];
                                private _bdir = _u getDir _d;
                                private _blk = (_u nearEntities ["CAManBase", 1.8]) select {
                                    (_x isNotEqualTo _u) && {alive _x} && {isNull objectParent _x}
                                    && {((side group _u) getFriend (side group _x)) >= 0.6}
                                    && {(abs ((((_u getDir _x) - _bdir) + 540) mod 360 - 180)) < 70}
                                    && {((speed _x) < 1) || {(_u distance2D _d) > (_x distance2D _d)}}
                                };
                                if (_blk isNotEqualTo []) then {
                                    private _b = _blk select 0;
                                    private _yonler = ([[[90, -90], [-90, 90]], "moveAssistYon", [_u] call FUNC(birimId), true] call FUNC(rastgeleSec));
                                    private _secildi = [];
                                    {
                                        private _c = _u getPos [3.5, _bdir + _x];
                                        if (
                                            !surfaceIsWater _c
                                            && {((_c nearEntities ["CAManBase", 1.3]) select {(_x isNotEqualTo _u)}) isEqualTo []}
                                            && {!(lineIntersects [_now vectorAdd [0, 0, 0.9], AGLToASL (_c vectorAdd [0, 0, 0.9]), _u, _b])}
                                            && {(nearestTerrainObjects [_c, ["TREE", "WALL", "FENCE", "BUILDING", "HOUSE", "ROCK"], 0.9, false, true]) isEqualTo []}
                                        ) exitWith { _secildi = _c; };
                                    } forEach _yonler;
                                    if (_secildi isNotEqualTo []) then {
                                        _u setVariable [QGVAR(sideDest), _d];
                                        _u setVariable [QGVAR(sideUntil), time + 2.2];
                                        _u setVariable [QGVAR(sideLast), time + 25];
                                        _u doMove _secildi;
                                        if (lambs_danger_mvLogN < 25) then {
                                            lambs_danger_mvLogN = lambs_danger_mvLogN + 1;
                                            diag_log format ["[SIKISMA] %1 | %2 | %3 onunde -> yana adim", groupId (group _u), name _u, name _b];
                                        };
                                    };
                                };
                            };
                        };
                    } else {
                        _u setVariable [QGVAR(blkT), 0];
                    };
                } else {
                    _u setVariable [QGVAR(blkT), 0];
                };
            };
            };   // _agir
        } forEach _birimler;
    };
};

true
