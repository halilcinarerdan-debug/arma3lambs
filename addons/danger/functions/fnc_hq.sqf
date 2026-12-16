#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * KUMANDA (HQ) CEKIRDEGI v1 — "tek catı altında karar beyni" (LAMBS'in eksigi) + GRUPLAR ARASI KOORDINASYON.
 * Fikir: Rydygier'in HETMAN Artificial Leader (NR6 HAL) mimarisi — tek CORE + takilabilir moduller + emir / rapor kanali (kaynak kodu okunmadi; yalniz kavram: kilavuz ozeti).
 *
 * KATMANLAR:
 *   GRUP BEYNI (var)   fnc_commanderAssess  : tek grubun taktik karari (BOUNDING / PEEL / WITHDRAW / PUSH ...)
 *   KUMANDA (bu dosya) fnc_hq               : taraf (west / east / independent) basina DURUM TAHTASI + moduller; gruplar arasi kararlar
 *   MODULLER           lambs_danger_fnc_hqIstihbarat (v8.936 geri geldi: TEMKINLI bilgi paylasimi), hqKanat (kanat manevrasi), hqDestek (destek atesi). v8.930: takviye / feint / medevac / istihbarat moduller kaldirildi (senaryo yapimcisinin isi).
 *                      fnc_hq<Ad>           : lambs_danger_hqModuller listesi; her biri [taraf, tahta] alir; kapatma: lambs_danger_hq<Ad>V1 = false
 *   EMIR KANALI        fnc_hqEmir           : [grup, ad, veri] -> grup degiskeni hqEmir + olay "HQEmir" + yurutucu (ornek: TAKVIYE -> LAMBS tacticsReinforce)
 *   RAPOR KANALI       olay veriyolu (fnc_olayGonder): gruplar RetreatBitti / SonDirenis / InContact / AllClear gonderir; kumanda [HQ-RAPOR] olarak kaydeder
 *
 * DURUM TAHTASI girdisi (HashMap, YEREL gruplar icin; AI baska makinede yerelse o grubu bu makine goremez):
 *   g grup | poz lider konumu | n canli | kayip (cmdInitialCount'a gore) | temasta (bool) | temasSure (sn, temas bitti) | sit (commanderAssess cmdSit:
 *   [zaman, enYakin, dusmanN, MG, zirh, guc orani, kayip, dusman pozisyonu]) | mesgul (taktik bayragi) | musait (destek verebilir)
 * MODUL TASLAGI: lambs_danger_fnc_hqKanat gibi [taraf, tahta] call; donus degeri yok; emirleri hqEmir ile verir.
 *
 * ACILIS (v8.33): kumanda YALNIZCA Zeus'ta "LAMBS Danger" kategorisindeki "ELITE Kumanda (HQ)" modulu yerlestirilince calisir (lambs_danger_hqAktif = true, herkese yayinlanir).
 *   Modul secenekleri: modul bazli anahtarlar lambs_danger_hq<Ad>V1 ve "LAMBS dynamic reinforcement'i kapat" (lambs_danger_hqUpstreamKapat: grup bayragi enableGroupReinforce her turda false'a cekilir,
 *   yoksa upstream telsiz olayi tum bayrakli gruplari kumandayi atlayip kosturur).  Acik degilken cekirdek hicbir sey yapmaz (grup bayragina bile dokunmaz).
 * Kapatma: lambs_danger_hqAktif = false ya da lambs_danger_hqV1 = false.   Log: [HQ] [HQ-TAHTA] [HQ-RAPOR] [HQ-ISTIHBARAT] [HQ-KANAT] [HQ-EMIR] [HQ-MODUL]
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_hqStarted") exitWith {false};
lambs_danger_hqStarted = true;

// MODUL LISTESI: [ad, aralik sn] — yeni modul eklemek = fnc_hq<Ad>.sqf + buraya satir
if (isNil "lambs_danger_hqModuller") then {
    lambs_danger_hqModuller = [["istihbarat", 5], ["kanat", 7], ["destek", 6]];
};

diag_log format ["[HQ] kumanda cekirdegi baslatildi | moduller: %1", lambs_danger_hqModuller apply {_x select 0}];

// --- RAPOR KANALI (gruplar -> kumanda) ---
if (!isNil "CBA_fnc_addEventHandler") then {
    ["lambs_danger_grupOlayi", {
        params ["_g", "_ad", "_veri"];
        if !(missionNamespace getVariable ["lambs_danger_hqAktif", false]) exitWith {};
        if !(_ad in ["RetreatBitti", "SonDirenis", "InContact", "AllClear"]) exitWith {};
        _g setVariable ["lambs_danger_hqSonRapor", [_ad, time, _veri]];
        if (_ad in ["RetreatBitti", "SonDirenis"]) then {
            if (isNil "lambs_danger_hqRaporN") then { lambs_danger_hqRaporN = 0; };
            if (lambs_danger_hqRaporN < 150) then {
                lambs_danger_hqRaporN = lambs_danger_hqRaporN + 1;
                diag_log format ["[HQ-RAPOR] %1 | %2 | %3 | kalan:%4", groupId _g, _ad, _veri, {alive _x} count (units _g)];
            };
        };
    }] call CBA_fnc_addEventHandler;
};

// --- DURUM TAHTASI ---
private _tahtaKur = {
    params ["_taraf"];
    private _tahta = [];
    {
        private _g = _x;
        private _l = leader _g;
        if (isNull _l || {!alive _l} || {isPlayer _l} || {!local _g}) then { continue };
        if ((side _g) isNotEqualTo _taraf) then { continue };
        if (_g getVariable ["lambs_danger_tarafKapali", false]) then { continue };   // v8.86: dislanan taraf
        if ((units _g) findIf {isPlayer _x} > -1) then { continue };
        private _n = (({alive _x && {!((lifeState _x) in ["INCAPACITATED", "UNCONSCIOUS"])} && {!(_x getVariable ["ACE_isUnconscious", false])}} count (units _g)));   // v8.91: bayilanlar etkin guc degil
        if (_n < 1) then { continue };

        private _init = _g getVariable ["lambs_danger_cmdInitialCount", _n];
        if (!(_init isEqualType 0) || {_init < _n}) then { _init = _n; };
        private _kayip = if (_init > 0) then {(_init - _n) / _init} else {0};
        private _contact = _g getVariable ["lambs_danger_contact", 0];
        private _temasta = _contact > time;

        private _mesgul = false;
        {
            if (_g getVariable [_x, false]) exitWith { _mesgul = true; };
        } forEach [
            "lambs_danger_isRetreating", "lambs_danger_isEvading", "lambs_danger_isBreakingContact", "lambs_danger_isSonDirenis",
            "lambs_danger_isAmbushing", "lambs_danger_isExecutingTactic", "lambs_danger_isBounding", "lambs_danger_sniperTeam",
            "lambs_danger_disableGroupAI", "lambs_danger_planAktif"
        ];

        // bounding'deki ve dusman uzak (>=250 m) grup da destek verebilir (v8.67: ikinci takim bounding'de bekleyip hic yardim etmiyordu)
        private _sit = _g getVariable ["lambs_danger_cmdSit", []];
        private _enYakin = if (_sit isEqualType [] && {count _sit > 1} && {(_sit select 1) isEqualType 0}) then {_sit select 1} else {-1};
        private _sadeceBnd = _mesgul && {_g getVariable ["lambs_danger_isBounding", false]} && {
            ({_g getVariable [_x, false]} count [
                "lambs_danger_isRetreating", "lambs_danger_isEvading", "lambs_danger_isBreakingContact", "lambs_danger_isSonDirenis",
                "lambs_danger_isAmbushing", "lambs_danger_isExecutingTactic", "lambs_danger_sniperTeam", "lambs_danger_disableGroupAI", "lambs_danger_planAktif"
            ]) == 0};
        private _uzakTemas = _enYakin >= 250 && {(time - _contact) > 8};
        private _musait = (!_mesgul || {_sadeceBnd && _uzakTemas})
            && {!_temasta || {_uzakTemas}}
            && {(time - _contact) > 8}
            && {_n >= 3}
            && {isNull objectParent _l}
            && {(time - (_g getVariable ["lambs_danger_hqGorevT", -999])) > 180}
            && {_g getVariable ["lambs_danger_hqTakviyeKatilim", true]};

        // v8.711 DESTEK UYGUN (RPT 87f87da8 / 1e81987e / 80874d73: yogun coklu manga carpismasinda butun mangalar ayni anda temasta ve meskul -> 'musait destek grubu yok' 12 / 12 / 23, HQ-DESTEK 3 RPT'de 0 emir):
        //   TEMASTA ama taktik bayragi / karari OLMAYAN (mesgul degil), dusman >= 120 m, kayip < %30, baski altinda degil, LAMBS gorevi / kal-bekle waypoint'li degil grup destek-ateşi unsuru (B) olabilir. Normal 'musait' (kanat / takviye) tanimi DEGISMEDI. CBA hqDestekTemasli.
        private _destekUygun = _musait || {
            (missionNamespace getVariable ["lambs_danger_hqDestekTemasli", true]) && {!_mesgul} && {_temasta} && {_n >= 3} && {isNull objectParent _l}
            && {_enYakin >= 120} && {_kayip < 0.3} && {(({([_x] call FUNC(baskiSeviye)) >= 2} count (units _g)) < 2)}
            && {(time - (_g getVariable ["lambs_danger_hqGorevT", -999])) > 180} && {_g getVariable ["lambs_danger_hqTakviyeKatilim", true]}
            && {!(([_g] call FUNC(wpSahip)) in ["LAMBS", "TUTAN"])}
        };
        _tahta pushBack (createHashMapFromArray [
            ["g", _g], ["poz", getPosATL _l], ["n", _n], ["kayip", _kayip],
            ["temasta", _temasta], ["temasSure", time - _contact],
            ["sit", _g getVariable ["lambs_danger_cmdSit", []]],
            ["mesgul", _mesgul], ["musait", _musait], ["destekUygun", _destekUygun]
        ]);
    } forEach (call FUNC(aktifGruplar));
    _tahta
};

[_tahtaKur] spawn {
    params ["_tahtaKur"];
    private _modSon = createHashMap;
    while {true} do {
        sleep 4;
        // v8.60: lambs_danger_hqOtomatik = true -> Zeus modulu gerekmeden kumanda (istihbarat paylasimi, takviye, kanat, feint) otomatik acilir
        if ((missionNamespace getVariable ["lambs_danger_hqOtomatik", false]) && {!(missionNamespace getVariable ["lambs_danger_hqAktif", false])}) then {
            missionNamespace setVariable ["lambs_danger_hqAktif", true];
            diag_log "[HQ-MODUL] kumanda OTOMATIK acildi (lambs_danger_hqOtomatik = true)";
        };
        if (!(missionNamespace getVariable ["lambs_danger_hqV1", true]) || {!(missionNamespace getVariable ["lambs_danger_hqAktif", false])}) then { continue };
        {
            private _taraf = _x;
            private _tahta = [_taraf] call _tahtaKur;
            if (_tahta isEqualTo []) then { continue };

            // upstream (LAMBS) dynamic reinforcement ile cakisma: bayrak kapali tutulur (secenek: modul)
            if (missionNamespace getVariable ["lambs_danger_hqUpstreamKapat", true]) then {
                {
                    private _gg = _x get "g";
                    if (_gg getVariable ["lambs_danger_enableGroupReinforce", false]) then {
                        _gg setVariable ["lambs_danger_enableGroupReinforce", false, true];
                    };
                } forEach _tahta;
            };

            // moduller
            {
                _x params ["_ad", "_aralik"];
                if !(missionNamespace getVariable [format ["lambs_danger_hq%1V1", _ad], true]) then { continue };
                private _anahtar = format ["%1_%2", _taraf, _ad];
                if ((time - (_modSon getOrDefault [_anahtar, -999])) < _aralik) then { continue };
                _modSon set [_anahtar, time];
                private _fn = missionNamespace getVariable [format ["lambs_danger_fnc_hq%1", toUpper (_ad select [0, 1]) + (_ad select [1])], {}];
                [_taraf, _tahta] call _fn;
            } forEach lambs_danger_hqModuller;

            // tahta ozeti (90 sn'de bir, ilk 40 satir)
            if ((time - (missionNamespace getVariable [format ["lambs_danger_hqTahtaLogT_%1", _taraf], -999])) > 90 && {(missionNamespace getVariable ["lambs_danger_hqTahtaN", 0]) < 80}) then {   // v8.89: taraf basina zamanlayici (EAST logu WEST tarafindan yutuluyordu)
                missionNamespace setVariable [format ["lambs_danger_hqTahtaLogT_%1", _taraf], time];
                missionNamespace setVariable ["lambs_danger_hqTahtaN", (missionNamespace getVariable ["lambs_danger_hqTahtaN", 0]) + 1];
                private _toplamN = 0;
                { _toplamN = _toplamN + (_x get "n"); } forEach _tahta;
                diag_log format [
                    "[HQ-TAHTA] %1 | grup:%2 | temasta:%3 | mesgul:%4 | musait:%5 | toplam asker:%6",
                    _taraf, count _tahta,
                    {_x get "temasta"} count _tahta, {_x get "mesgul"} count _tahta, {_x get "musait"} count _tahta,
                    _toplamN
                ];
            };
        } forEach [west, east, independent];
    };
};

true
