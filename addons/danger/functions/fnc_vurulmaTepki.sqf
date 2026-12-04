#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * VURULUNCA SIPERI YENIDEN DEGERLENDIR (v8.737; kullanici: 'sus niyetine gizlenmesin, bir yerden yemesin'): siper SECIMI bilinen dusmana gore yapilir; ama asker 'gizli / korunakli' bir yerde durup BASKA bir yonden / yumusak siperden vurulabilir.
 * Yerel AI, temasli grup, hareketsiz (hiz < 2) asker hasar alirsa (damage artisi >= 0.03, 8 sn'de bir): vurulduT yazilir (acikSiper: 'kendi siperinde kal' hafizasi 20 sn atlanir, cok yonlu kapalilik cezasi x3),
 * acikSiper / siperOnTarama beklemeleri sifirlanir ve fnc_acikSiper hemen cagrilir (en yakin bilinen dusman). Log: [VURULDU-TEPKI] (ilk 20) + 60 sn OZET. CBA vurulmaTepki (varsayilan ACIK).
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_vurulmaTepkiStarted") exitWith {false};
lambs_danger_vurulmaTepkiStarted = true;
diag_log "[VURULDU-TEPKI] vurulunca siperi yeniden degerlendirme (hareketsiz asker hasar alirsa) baslatildi (v8.737)";
// v8.883 ACE UYUMU (kullanici: 'olmemek icin ellerinden gelenleri yapsinlar'; RPT a0bafebd: 28 isabet, 'hareketsizken vurulan' 0, onceki iki RPT'de de 0): ACE Medical altinda vanilla damage degeri yukselmez -> asagidaki hasar yoklamasi kordu.
//   'ace_medical_woundReceived' olayi (unit, hasarlar, atici, mermi; birim yerel makinede) her yarada: ace zamani isaretlenir, asker yasiyorsa KORKU sistemine 'isabet' olarak bildirilir (korku + grup uyarisi + yon + refleks siper), hareketsizse yoklama dongusu siperi yeniden degerlendirir.
//   Tani: lambs_danger_vurulTani (ace_olay / hit_eh / tespit_hasar / tespit_ace), 60 sn'de bir [VURULDU-TANI]. CBA vurulmaAce (varsayilan acik).
if (isNil "lambs_danger_vurulTani") then { lambs_danger_vurulTani = createHashMap; };
if (isNil "lambs_danger_aceVurulEH") then {
    lambs_danger_aceVurulEH = true;
    ["ace_medical_woundReceived", {
        params ["_unit", "", "_shooter"];
        if (!local _unit || {isPlayer _unit} || {!alive _unit}) exitWith {};
        private _t = lambs_danger_vurulTani;
        _t set ["ace_olay", (_t getOrDefault ["ace_olay", 0]) + 1];
        _unit setVariable [QGVAR(aceYaraT), time];   // v8.884: ongoru olcumu 'secimden sonra 12 sn icinde yara' sonucu icin (vurulmaAce kapali olsa da isaretlenir)
        if !(missionNamespace getVariable ["lambs_danger_vurulmaAce", true]) exitWith {};
        _unit setVariable [QGVAR(aceVurulduT), time];
        private _f = if (_shooter isEqualType objNull && {!isNull _shooter}) then { if (_shooter isKindOf "CAManBase") then {_shooter} else {effectiveCommander _shooter} } else {objNull};
        if (isNull _f || {!alive _f}) exitWith {};
        _unit setVariable [QGVAR(vuranKaynak), [_f, time]];
        if (!isNil "lambs_danger_korkuIsle" && {(lifeState _unit) in ["HEALTHY", "INJURED"]}) then { [_unit, _f, _unit distance _f, 0.35, "isabet"] call lambs_danger_korkuIsle; };
    }] call CBA_fnc_addEventHandler;
};

[] spawn {
    private _logR = 0;   // v8.750: basarisiz yeniden degerlendirme logu
    private _logN = 0;
    private _say = createHashMapFromArray [["vurulan", 0], ["siperBulundu", 0]];
    private _ozetT = time + 60;
    while {true} do {
        sleep ([1, true, false, "vurulmaTepki"] call FUNC(dusunSure));
        if !(missionNamespace getVariable ["lambs_danger_vurulmaTepki", true]) then { continue };
        {
            private _u = _x;
            if (!local _u || {isPlayer _u} || {!alive _u} || {!isNull objectParent _u}) then { continue };
            private _d0 = _u getVariable [QGVAR(hasar0), -1];
            private _d1 = damage _u;
            _u setVariable [QGVAR(hasar0), _d1];
            private _aceVurulan = (time - (_u getVariable [QGVAR(aceVurulduT), -999])) < 3;   // v8.883: ACE yarasi (hasar degeri yukselmese de)
            private _hasarVurulan = _d0 >= 0 && {(_d1 - _d0) >= 0.03};
            if (!_hasarVurulan && {!_aceVurulan}) then { continue };
            // v8.884 KAPI TANISI (RPT 33319190: 53 ACE yarasi, yalniz 2 tepki): hangi kapi tepkiyi engelledi (yara bir kez sayilir)
            private _vtK = lambs_danger_vurulTani;
            private _kapi = "";
            if (((group _u) getVariable [QGVAR(contact), 0]) <= time) then { _kapi = "kapi_temas_yok"; } else {
                if ((speed _u) >= 2) then { _kapi = "kapi_hareketli"; } else {
                    if (time < (_u getVariable [QGVAR(vurulTepkiT), 0])) then { _kapi = "kapi_bekleme_8sn"; } else {
                        if (!((lifeState _u) in ["HEALTHY", "INJURED"]) || {captive _u} || {_u getVariable ["ACE_isUnconscious", false]}) then { _kapi = "kapi_yasam_durumu"; };
                    };
                };
            };
            if (_kapi isNotEqualTo "") then {
                _vtK set [_kapi, (_vtK getOrDefault [_kapi, 0]) + 1];
                _u setVariable [QGVAR(aceVurulduT), -999];
                continue
            };
            _u setVariable [QGVAR(vurulTepkiT), time + 8];
            _u setVariable [QGVAR(vurulduT), time];
            _u setVariable [QGVAR(aceVurulduT), -999];
            private _vt = lambs_danger_vurulTani;
            private _vk2 = ["tespit_ace", "tespit_hasar"] select _hasarVurulan;
            _vt set [_vk2, (_vt getOrDefault [_vk2, 0]) + 1];
            _u setVariable [QGVAR(acikSiperT), 0];
            _u setVariable [QGVAR(onTaramaT), 0];
            _u setVariable [QGVAR(acikSiperHedef), nil];   // v8.742: [] DEGIL nil (okuyucular [] ise 'select' hatasi veriyordu: RPT 5289ea85 acikSiper:451 / mevziHafiza:52)
            _say set ["vurulan", (_say get "vurulan") + 1];
            // v8.751 GERCEK VURUS YONU (kullanici: '2 yap'): son 4 sn icinde bizi vuran dusman (Hit EH kaynagi) varsa siper o yone gore aranir (eskiden en yakin dusman); CBA vurulmaGercekYon
            private _vk = _u getVariable [QGVAR(vuranKaynak), []];
            private _en = if ((missionNamespace getVariable ["lambs_danger_vurulmaGercekYon", true]) && {_vk isNotEqualTo []} && {(time - (_vk select 1)) < 4} && {alive (_vk select 0)}) then { _vk select 0 } else { _u findNearestEnemy _u };
            if (isNull _en || {!alive _en}) then { _vt set ["kapi_dusman_yok", (_vt getOrDefault ["kapi_dusman_yok", 0]) + 1]; continue };
            // v8.750 TESHIS: acikSiper'in hangi sayaclarinin degistigi (neden yeni siper yok) - kayit oncesi / sonrasi fark
            private _s0 = +(missionNamespace getVariable ["lambs_danger_acikSiperSay", createHashMap]);
            // v8.753: hareketsiz (forceMove degil) asker taktik kilidindeyken vurulduysa kilit bu arama icin asilir (RPT 635b383c: 'YENI SIPER YOK' 35 / 35'te sayac 'kilitli' / 'kosucu'); siper bulunamazsa kilit geri
            private _kil0 = _u getVariable [QGVAR(taktikKilit), 0];
            if (_kil0 > time && {(_u getVariable [QGVAR(forceMove), false]) isNotEqualTo true} && {missionNamespace getVariable ["lambs_danger_vurulmaKilitAs", true]}) then { _u setVariable [QGVAR(taktikKilit), 0]; };
            private _bulundu = [_u, _en] call FUNC(acikSiper);
            if (!_bulundu && {_kil0 > time}) then { _u setVariable [QGVAR(taktikKilit), _kil0]; };
            if (!_bulundu && {_logR < 25}) then {
                _logR = _logR + 1;
                private _s1 = missionNamespace getVariable ["lambs_danger_acikSiperSay", createHashMap];
                private _fark = ((keys _s1) select {(_s1 get _x) isNotEqualTo (_s0 getOrDefault [_x, 0])}) apply {format ["%1:+%2", _x, (_s1 get _x) - (_s0 getOrDefault [_x, 0])]};
                diag_log format ["[VURULDU-TEPKI] YENI SIPER YOK | %1 | %2 | dusman %3 m | durus %4 | baski %5 | acikSiperT +%6 sn | taktikKilit %7 | forceMove %8 | sayac degisimi: %9", groupId group _u, name _u, round (_u distance2D _en), stance _u, (getSuppression _u) toFixed 2, ((_u getVariable [QGVAR(acikSiperT), 0]) - time) toFixed 1, (_u getVariable [QGVAR(taktikKilit), 0]) > time, _u getVariable [QGVAR(forceMove), false], _fark];
            };
            if (_bulundu) then {
                _say set ["siperBulundu", (_say get "siperBulundu") + 1];
                if (_logN < 20) then {
                    _logN = _logN + 1;
                    diag_log format ["[VURULDU-TEPKI] %1 | %2 | korunakliyken hasar aldi (+%3) -> siper yeniden degerlendirildi (dusman %4 m)", groupId group _u, name _u, (_d1 - _d0) toFixed 2, round (_u distance2D _en)];
                };
            };
        } forEach allUnits;
        if (time > _ozetT) then {
            _ozetT = time + 60;
            private _vt2 = lambs_danger_vurulTani;
            if ((count _vt2) > 0) then {
                diag_log format ["[VURULDU-TANI] 60 sn (kumulatif): ACE yara olayi %1 | Hit olayi %2 | tepki tetikleyen: hasar yoklamasi %3, ACE yarasi %4 | CBA vurulmaAce %5 | engelleyen kapi: temas yok %6, hareketli %7, 8 sn bekleme %8, yasam durumu %9, dusman yok %10", _vt2 getOrDefault ["ace_olay", 0], _vt2 getOrDefault ["hit_eh", 0], _vt2 getOrDefault ["tespit_hasar", 0], _vt2 getOrDefault ["tespit_ace", 0], missionNamespace getVariable ["lambs_danger_vurulmaAce", true], _vt2 getOrDefault ["kapi_temas_yok", 0], _vt2 getOrDefault ["kapi_hareketli", 0], _vt2 getOrDefault ["kapi_bekleme_8sn", 0], _vt2 getOrDefault ["kapi_yasam_durumu", 0], _vt2 getOrDefault ["kapi_dusman_yok", 0]];
            };
            if ((_say get "vurulan") > 0) then {
                diag_log format ["[VURULDU-TEPKI-OZET] 60 sn: hareketsizken vurulan %1 | yeni siper bulunup gonderilen %2", _say get "vurulan", _say get "siperBulundu"];
            };
            { _say set [_x, 0]; } forEach ["vurulan", "siperBulundu"];
        };
    };
};
true
