#include "script_component.hpp"
/*
 * Author: nkenny
 * Group leadership handler -- leads to profiles, assessments, contact state and other responses
 *
 * Arguments:
 * 0: group leader <OBJECT>
 * 1: known enemy <OBJECT>
 *
 * Return Value:
 * bool
 *
 * Example:
 * [bob, angryJoe] call lambs_danger_fnc_tactics;
 *
 * Public: No
 *
 * ===========================================================================
 * NE BULACAKSIN — BOUNDING DEVRALMA KONTROLU
 * ===========================================================================
 *
 * Bu dosya artik bounding icin "kapi bekcisi" gorevi gorur.
 * Asagidaki kosullar SAGLANDIGINDA bounding tetiklenir:
 *
 *   [1] _target null degil
 *   [2] Grupta >= 4 birlik var
 *   [3] Hedef 25m'den uzak
 *   [4] Hedef 200m'den yakin
 *   [5] %85 sans (random)  <- %50'den yukseltildi
 *   [6] isBounding == false
 *
 * NOT: isExecutingTactic kontrolu KALDIRILDI. Bounding oncelikli taktiktir.
 *      Eski taktik flag'leri bounding baslarken temizlenir.
 *
 * ===========================================================================
*/
params [["_unit", objNull, [objNull]], ["_target", objNull, [objNull]]];

private _group = group _unit;

// Keskin nisanci takimi (fnc_sniperTeam): komutan beyni / temas kes / tum bu taktikler uygulanmaz
if (_group getVariable [QGVAR(sniperTeam), false]) exitWith {false};

// ARAC EKIBI: lider (ya da surucu / nisanci / komutan) aracin icindeyse komutan beyni / piyade taktikleri
// uygulanmaz (allowGetIn false / doMove / cekilme araci terk ettiriyordu); arac davranisi LAMBS'a kalir
if (!isNull objectParent (leader _group)) exitWith {false};
if (((units _group) findIf {
    alive _x && {!isNull objectParent _x}
    && {((assignedVehicleRole _x) param [0, ""]) in ["driver", "gunner", "commander", "Turret"]}
}) > -1) exitWith {false};

// Gecersiz tehdit (olu / dost / sivil / bos): komutan beyni calismaz
private _tehditGecerli = _target isEqualType objNull
    && {!isNull _target}
    && {alive _target}
    && {((side _group) getFriend (side _target)) < 0.6};

// Dagilma bilinci watchdog'u (yigilma = tek el bombasi / RPG hepsini oldurur) — ilk cagrida bir kez baslar
if (isNil "lambs_danger_dispersionStarted") then {
    [] call (missionNamespace getVariable ["lambs_danger_fnc_dispersion", {false}]);
};

// Buddy bagi (kalici es + "tek basina uzaklarda dolasma" kontrolu) — ilk cagrida bir kez baslar
if (isNil "lambs_danger_buddyBondStarted") then {
    [] call (missionNamespace getVariable ["lambs_danger_fnc_buddyBond", {false}]);
};

// Rol istasyonu (formasyon sirasi + MG / nisanci / UGL / AT / saglikci gorev yeri) — ilk cagrida bir kez baslar
if (isNil "lambs_danger_roleStationStarted") then {
    [] call (missionNamespace getVariable ["lambs_danger_fnc_roleStation", {false}]);
};

// El bombasi farkindaligi (yere at -> yaricaptan uzaklas) — ilk cagrida bir kez baslar
if (isNil "lambs_danger_grenadeAwareStarted") then {
    [] call (missionNamespace getVariable ["lambs_danger_fnc_grenadeAwareness", {false}]);
};

// Sarjor korumasi (once siper / buddy korur / peek-reload-peek) — ilk cagrida bir kez baslar
if (isNil "lambs_danger_reloadCoverStarted") then {
    [] call (missionNamespace getVariable ["lambs_danger_fnc_reloadCover", {false}]);
};

// v7.5 katmanlari (acilista baslamadiysa ilk cagrida)
{
    if (isNil format ["lambs_danger_%1Started", _x]) then {
        [] call (missionNamespace getVariable [format ["lambs_danger_fnc_%1", _x], {false}]);
    };
} forEach ["leaderSync", "cqbReflex", "sniperTeam", "firedHub", "buddyDebug"];

if (EGVAR(main,debug_functions) && {(time - (_group getVariable [QGVAR(cagriLogT), -99])) > 10}) then {
    _group setVariable [QGVAR(cagriLogT), time];
    diag_log format ["[TACTICS-CAGRI] unit: %1 | target: %2 | contact: %3", _unit, _target, _group getVariable ["lambs_danger_contact", 0]];
};

// check if group AI disabled
if (_group getVariable [QGVAR(disableGroupAI), false]) exitWith {false};

// ELITE HOTFIX: geri cekilme / temas kesme / evade sirasinda taban LAMBS taktikleri (ASSAULT/FLANK/sempatik) birimleri yeniden gorevlendirmesin
if (_group getVariable [QGVAR(isRetreating), false] || {_group getVariable [QGVAR(isEvading), false]} || {_group getVariable [QGVAR(isBreakingContact), false]}) exitWith {false};

// v8.502 SENARYO MODU: tasarimci waypoint'i olan grupta ELITE taktik / hareket kararlari yok sayilir (geri cekilme / peel / zirhtan kacis / temas kesme haric)
private _senaryo = [_group, "tactics"] call FUNC(senaryoKapi);

// Initated contact?
private _contactState = _group getVariable [QGVAR(contact), 0];
if (_contactState < time) exitWith {[_unit, _target] call FUNC(contact)};

// KILIT KURTARMA: isBounding 200 sn'den eskiyse sifirla (cycle'lar siper omru + cift yakinlasma ile uzadi)
private _bndTime = _group getVariable [QGVAR(boundingStartTime), 0];
if (_group getVariable [QGVAR(isBounding), false] && {time - _bndTime > 200}) then {
    if (EGVAR(main,debug_functions)) then {
        diag_log format ["[BND] KILIT KURTARMA: %1 (200 sn asildi)", _group];
    };
    _group setVariable [QGVAR(isBounding), nil];
    _group setVariable [QGVAR(isExecutingTactic), nil];
};

// ---------------------------------------------------------------------------
// ELITE: Basit+ Bounding Overwatch devralma
// Kosullar: >= 4 birlik, hedef 25-200m arasinda, %85 sans
// isExecutingTactic kontrolu KALDIRILDI (bounding oncelikli)
// ---------------------------------------------------------------------------
// ---------------------------------------------------------------------------
// v8.243 MEVZI TUT (RPT c7592408, kullanici: "trenchden cok ayriliyorlar bu gercekci mi"): HENDEKTE / mevzideki grup LAMBS komutan beynine (DELAY -> hide, HOLD -> 'Hide (holding)',
//   FLANK, ASSAULT, bounding) gore hendekten CIKARILMAZ: hazirlanmis mevzideki piyade yerinde durup ates eder (FM 3-90 / ATP 3-21.8 savunma: mevzi tutulur, karsi saldiri YEDEKTIR, cekilme emirle).
//   Istisna: grup kaybi >= %60 (mevziIlk'e gore; TASARIM degeri) ise normal komutan beynine duser (cekilme / siper degistirme serbest). Kapatma: lambs_danger_mevziTutOff = true.
// ---------------------------------------------------------------------------
private _mevziTut = false;
// v8.256: _tehditGecerli sarti kaldirildi (RPT e31bd8bd: hedef gecersiz gorunen cagrilarda komutan beyni atlanip LAMBS tacticsAssess 'Hide (holding)' / 'Group Suppress (Move)' ile hendegi bosaltiyordu)
if ([_group] call FUNC(mevziDeMi)) then {
    private _ilkM = _group getVariable [QGVAR(mevziIlk), 0];
    private _canM = {alive _x} count (units _group);
    if (_ilkM <= 0 || {_canM > (_ilkM * 0.4)}) then {
        _mevziTut = true;
        if ((time - (_group getVariable [QGVAR(mevziTutLogT), -999])) > 60) then {
            _group setVariable [QGVAR(mevziTutLogT), time];
            diag_log format ["[MEVZI-TUT] %1 | hendekte: komutan beyni / taktik atlandi, mevzi tutuluyor | asker %2 / %3 | dusman %4 m | tehdit_gecerli %5", groupId _group, _canM, _ilkM, if (_target isEqualType objNull && {!isNull _target}) then {round ((leader _group) distance2D _target)} else {-1}, _tehditGecerli];
        };
    };
};
if (_mevziTut) exitWith {true};

// ---------------------------------------------------------------------------
// ELITE: KOMUTAN BEYNI — 5 faktor tehdit analizi + NATO karar tablosu
// Eski "random 1 < 0.85" zar atma KALDIRILDI.
// Karar fnc_commanderAssess.sqf'te verilir, burada sadece dispatch.
// ---------------------------------------------------------------------------
// v8.813 AGIR KAYIP KESINTISI (kullanici: 'retreat coz'; RPT ff4b77fc v8.812: EAST Alpha 1-2 FLANK karari 15:44:33'ten sonra 89 sn YENIDEN DEGERLENDIRILMEDI (telemetri 'FLANK (8 -> 89 sn once)'), 7 kisi -> 3, lider hiz 0, dusman 134-149 m; sebep: fnc_tacticsFlank
//   isExecutingTactic'i 120 sn'e kadar tutuyor ve komutan beyni (asagidaki dispatch) isExecutingTactic / isBounding iken HIC calismiyor -> kayip ne olursa olsun komutan WITHDRAW / PEEL / DELAY dusunemiyor):
//   bounding / taktik yurutulurken son 60 sn'de >= 2 kayip ya da grup kaybi >= %25 (cmdInitialCount) ise komutan beyni (8 sn'de bir) YENIDEN calistirilir; karar WITHDRAW / PEEL / DELAY ise taktik kilidi temizlenir ve karar dispatch'e onbellek ile verilir.
//   Ayni aile (FLANK / ASSAULT / BOUNDING / SUPPRESS_ASSAULT) kararlari yok sayilir (taktik tekrar kurulup titresmez). Geri cekilen / temas kesen / kacan gruba dokunmaz. CBA lambs_danger_agirKesinti (varsayilan acik). Log: [AGIR-KESINTI].
if (
    (missionNamespace getVariable ["lambs_danger_agirKesinti", true])
    && {_tehditGecerli}
    && {count (units _group) >= 4}
    && {(_group getVariable [QGVAR(isBounding), false]) || {_group getVariable [QGVAR(isExecutingTactic), false]}}
    && {time >= (_group getVariable [QGVAR(agirKesT), 0])}
) then {
    private _canK = {alive _x} count (units _group);
    private _gecK = ((_group getVariable [QGVAR(kesGecmis), []]) select {(time - (_x select 0)) < 60}) + [[time, _canK]];
    _group setVariable [QGVAR(kesGecmis), _gecK];
    private _k60K = (selectMax (_gecK apply { _x select 1 })) - _canK;
    private _ilkK = _group getVariable [QGVAR(cmdInitialCount), -1];
    if !(_ilkK isEqualType 0) then { _ilkK = -1; };
    private _oranK = if (_ilkK > 0) then { (_ilkK - _canK) / _ilkK } else { 0 };
    // v8.923 HQ KANAT KOMUTAN KILIDI (CBA hqKanatKomutanKilit, varsayilan KAPALI): HQ kanat emri suresince (hqKanatET) agir kesinti kilidi kirmaz; istisna: grup kaybi >= %50
    private _hqKilitK = (_group getVariable ["lambs_danger_hqKanatET", false]) && {missionNamespace getVariable ["lambs_danger_hqKanatKomutanKilit", false]} && {_oranK < 0.5};
    if ((_k60K >= 2 || {_oranK >= 0.25}) && {!_hqKilitK}) then {
        _group setVariable [QGVAR(agirKesT), time + 8];
        private _kK = [_group, _target] call FUNC(commanderAssess);
        if (_kK in ["WITHDRAW", "PEEL", "DELAY"]) then {
            private _hangiK = ["taktik", "bounding"] select (_group getVariable [QGVAR(isBounding), false]);
            _group setVariable [QGVAR(isExecutingTactic), nil];
            _group setVariable [QGVAR(isBounding), nil];
            _group setVariable [QGVAR(cmdOnbellek), [time, _kK]];
            if ((missionNamespace getVariable ["lambs_danger_agirKesN", 0]) < 20) then {
                missionNamespace setVariable ["lambs_danger_agirKesN", (missionNamespace getVariable ["lambs_danger_agirKesN", 0]) + 1];
                diag_log format ["[AGIR-KESINTI] %1 | yurutulen %2 kilidi kirildi | kayip60 %3 | grup kaybi %%%4 | etkin %5 | yeni karar %6", groupId _group, _hangiK, _k60K, round (_oranK * 100), _canK, _kK];
            };
        };
    };
};
// v8.926 HQ KANAT KOMUTAN KILIDI (CBA hqKanatKomutanKilit; RPT cc85d36b: HQ kanat emri alan gruplar t+90 sn'de 'bounding true', karar BOUNDING = kendi taktigi kanat yuruyusunu ezdi, 6 ornegin 6'si): HQ kanat emri suresince (hqKanatET) komutan yeni taktik baslatmaz; istisna: grup >= %50 eridiyse
private _hqKilitT = (_group getVariable ["lambs_danger_hqKanatET", false]) && {missionNamespace getVariable ["lambs_danger_hqKanatKomutanKilit", false]}
    && {({alive _x} count (units _group)) >= (0.5 * ((_group getVariable [QGVAR(cmdInitialCount), 0]) max 1))};
if (
    _tehditGecerli
    && {count (units _group) >= 4}
    && {!(_group getVariable [QGVAR(isBounding), false])}
    && {!(_group getVariable [QGVAR(isExecutingTactic), false])}
    && {!_hqKilitT}
) exitWith {
    // Onceki taktik kilitlerini temizle
    _group setVariable [QGVAR(isExecutingTactic), nil];

    // v8.579 PERFORMANS (Parca 1: taktik cekirdek): komutan karari grup basina 1.0 sn onbelleklenir. Eskiden her birimin her tehlike olayinda tam analiz (350 m nearEntities + zirh taramasi + guc orani) calisiyordu;
    //   5-10 asker ayni anda ayni karari yeniden hesapliyordu. Karar 1 sn icinde degisebilecek kadar hizli degismez; onbellek [zaman, karar]. CBA komutanKararOnbellek (acik); kapaliyken eski davranis.
    private _karar = "";
    private _onb = _group getVariable [QGVAR(cmdOnbellek), []];
    if ((missionNamespace getVariable ["lambs_danger_komutanKararOnbellek", true]) && {_onb isNotEqualTo []} && {(time - (_onb select 0)) < ([1.0, true, false] call FUNC(dusunSure))}) then {
        _karar = _onb select 1;
    } else {
        _karar = [_group, _target] call FUNC(commanderAssess);
        _group setVariable [QGVAR(cmdOnbellek), [time, _karar]];
    };
    if ((missionNamespace getVariable ["lambs_danger_olenKadarSavas", false]) && {_karar in ["WITHDRAW", "PEEL", "EVADE_ARMOR"]}) then { _karar = "BOUNDING"; };   // v8.909 OLEN KADAR SAVAS ana anahtari: cekilme kararlari manevra + ates (BOUNDING) olur
    if (_senaryo && {_karar in ["DELAY", "SUPPRESS_ASSAULT", "FLANK", "ASSAULT", "AT_ENGAGE"]}) then { _karar = "SENARYO-YOK"; };   // bounding (varsayilan dal) + HOLD + geri cekilme SERBEST; rota degistiren / hucum karari yok

        switch (_karar) do {
        case "SENARYO-YOK": {};
        case "WITHDRAW": {
            [_group, _target] call FUNC(tacticsRetreat);
        };
                case "PEEL": {
            // v8.365: PEEL karari fnc_tacticsPeel uzerinden (guvenli tacticsRetreat + isPeeling bayragi + [PEEL] logu); eski LAMBS-ezilen Peel kodu geri gelmedi
            [_group, _target] call FUNC(tacticsPeel);
        };
        case "EVADE_ARMOR": {
            // AT'siz grup zirhtan sert siperlere kacar (fonksiyon kayitli degilse Retreat)
            [_group, _target] call (missionNamespace getVariable ["lambs_danger_fnc_tacticsEvadeArmor", FUNC(tacticsRetreat)]);
        };
        case "AT_ENGAGE": {
            // AT zirha taarruz eder, piyadeler AT'nin yaninda dusman piyadeye karsi ortu verir
            [_group, _target] call (missionNamespace getVariable ["lambs_danger_fnc_tacticsATEngage", FUNC(tacticsFlank)]);
        };
        case "HOLD": {
            // tacticsHold(_group, _delay): 2. parametre SURE (sn); kilidi ve enableAttack'i kendisi geri verir
            _group setVariable [QGVAR(isExecutingTactic), true];
            [_group, _target] call FUNC(savunmaYerlesim);   // v8.675: 'mis gibi' avantajli yer varsa manga oraya yerlesir (fnc_avantajliYer SAVUNMA; CBA avantajBagla)
            [_group, 20] call FUNC(tacticsHold);
        };
        case "DELAY": {
            // tacticsHide(_group, _target, _antiTank, _delay): varsayilan 240 sn combatMode WHITE (ates yok) tutardi ->
            // 25 sn; kilidi, combatMode / formasyon / enableAttack'i sure sonunda kendisi geri verir
            // 30 sn'de BIR KEZ: LAMBS tacticsHide her cagrida "TakeCover!" bagirip herkesi yeniden saklanma noktasina yolluyor;
            // RPT'de 5 sn arayla tekrarlaniyordu (take cover spam'i + hareket felci)
            if ((time - (_group getVariable [QGVAR(delayBasT), -999])) > 30) then {
                _group setVariable [QGVAR(delayBasT), time];
                _group setVariable [QGVAR(isExecutingTactic), true];
                // v8.677 YAKIN TEMAS: dusman 45-120 m ve 35 m icinde 'iyi' bir yer varsa tum grup toplu saklanmak yerine o yere ates-manevra ile gecer (fnc_savunmaYerlesim YAKIN); yoksa eski tacticsHide
                if ([_group, _target] call FUNC(savunmaYerlesim)) then {
                    [{ params ["_g"]; if (!isNull _g) then { _g setVariable [QGVAR(isExecutingTactic), nil]; }; }, [_group], 45] call CBA_fnc_waitAndExecute;
                } else {
                    [_group, _target, false, 25] call FUNC(tacticsHide);
                };
                [_group, _target, "BREAK_CONTACT"] call (missionNamespace getVariable ["lambs_danger_fnc_tacticalSmoke", {false}]);
            };
        };
        case "SUPPRESS_ASSAULT": {
            [_group, _target, "COVER_MOVE"] call (missionNamespace getVariable ["lambs_danger_fnc_tacticalSmoke", {false}]);
            [_group, _target] call FUNC(tacticsSuppress);
            [{
                params ["_g", "_t"];
                if (!isNull _g && {(units _g) isNotEqualTo []}) then {
                    [_g, _t] call FUNC(tacticsAssault);
                };
            }, [_group, _target], 4] call CBA_fnc_waitAndExecute;
        };
        case "FLANK": {
            [_group, _target, "COVER_MOVE"] call (missionNamespace getVariable ["lambs_danger_fnc_tacticalSmoke", {false}]);
            [_group, _target] call FUNC(tacticsFlank);
        };
        case "ASSAULT": {
            [_group, _target, "COVER_MOVE"] call (missionNamespace getVariable ["lambs_danger_fnc_tacticalSmoke", {false}]);
            [_group, _target] call FUNC(tacticsAssault);
        };
        default {
            [_group, _target] call FUNC(tacticsBounding);
        };
    };
    

    true
};

// ---------------------------------------------------------------------------
// KUCUK GRUP / TEK KALAN ASKER (< 4): komutan beyni yok -> TEMAS KES
// (eskiden LAMBS'in duz akisina dusup catismaya devam ediyordu)
// ---------------------------------------------------------------------------
private _temasKes = false;
if (
    _tehditGecerli
    && {((units _group) select {alive _x}) isNotEqualTo []}
    && {count ((units _group) select {alive _x}) < 4}
    && {!(_group getVariable [QGVAR(isExecutingTactic), false]) || {count ((units _group) select {alive _x}) isEqualTo 1}}   // tek kalan: eski taktik kilidi kacisi engellemesin
    && {!isPlayer (leader _group)}
) then {
    _temasKes = [_group, _target] call (missionNamespace getVariable ["lambs_danger_fnc_tacticsBreakContact", {false}]);
};
if (_temasKes) exitWith {true};
// v8.817 IKILI SICRAMA (2-3 kisilik ates timi: temas kesme tetigi yoksa buddy bounding; yol haritasi Asama 15 / 4)
private _ikili = false;
if (_tehditGecerli && {!_senaryo} && {!isPlayer (leader _group)}) then {
    _ikili = [_group, _target] call FUNC(tacticsIkili);
};
if (_ikili) exitWith {true};

// Leader assessment
// v8.256: mevzideki grup LAMBS tacticsAssess'e (Hide / Suppress / Flank / Assault secimi) hic dusmesin
if ([_group] call FUNC(mevziDeMi) && {(({alive _x} count (units _group)) > ((_group getVariable [QGVAR(mevziIlk), 0]) * 0.4)) || {(_group getVariable [QGVAR(mevziIlk), 0]) <= 0}} && {!(missionNamespace getVariable ["lambs_danger_mevziTutOff", false])}) exitWith {true};
if (!isPlayer (leader _unit) && {!_senaryo}) then {_unit call FUNC(tacticsAssess);};

// end
true
