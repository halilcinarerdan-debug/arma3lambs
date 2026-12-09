#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * EYP KOSU: CATISARAK (ates ederek) hedefe yaklas, canliBombaTetikM'de patla (v8.777; kullanici: 'araclardada olsun' + 've direk kosmasinlar catisarak girsinler' + 'adam uzerimize kossun catisarak').
 * fnc_eypSistem (canli bomba) ve teslim-bomba dongusu cagirir; BLOKLAR (spawn icinden cagrilmali), sonuc metni doner.
 * PIYADE (v8.785 varsayilan = AGRESIF): durmadan sprint, hedef alma KAPALI, CARELESS (AI ates etmek icin durmaz; 'catisarak' modunda RPT'de ornekleri %50 'hiz 0 / komut ATTACK' idi). Asagidaki 'catisarak' modu (eypTarz 0 / CBA canliBombaCatis ACIK): v8.797: hedef alma (TARGET, AUTOTARGET) KAPALI (acikken AI 'ATTACK' ile duruyordu); v8.799: davranis CARELESS (AWARE -> COMBAT'ta nisan durusunda duruyordu), doWatch YOK; kosarken forceWeaponFire ile 0.15-0.5 sn'de bir atis (doFire / doTarget / doWatch YOK, onlar kosuyu keser); siper / bastirma / FSM / otomatik muharebe KAPALI (siper aramaz, durmaz); davranis AWARE, tam hiz DEGIL kosu hizi
 *   (sprintte AI ates edemez); hedefe DOGRUDAN (zikzak v8.780'de kullanici istegiyle KALDIRILDI).
 * ARAC (araba / kamyon / MRAP; Tank sinifi degil): surucu hedefin ANLIK konumuna tam hizla surer (dogrudan); surucu disi murettebatin ates AI'si ACIK kalir (catisarak); arac hedefe tetik + 3 m kalinca patlar (arac + murettebat olur).
 * Patlama: fnc_eypPatlat (CBA eypPatlamaGucu; piyade / arac). Referans kodlardan (aral_canl_bomba / canl_bomba): SON AN HIZ ARTISI (piyade canliBombaAtilmaM 45 m, arac canliBombaAracAtilmaM 120 m ya da hasar > 0.1 -> sprint / tam hiz + bagirma sesi; oncesi kosu / sivil trafik hizi), allowFleeing 0, aracta allowCrewInImmobile (tekerlek patlasa inmez),
 *   hedefe varamadan VURULURSA canliBombaOlumSans (0.5) ihtimaliyle cihaz olunce patlar (arac: surucu olur / arac yok olursa).
 * Sonuc metni: "PATLADI" / "vuruldu / oldu" / "hedef yok" / "zaman asimi" / "arac durdu".
 * GRUP: piyade kosucu mangayla birlikteyse gecici ayri gruba alinir (grup duzeyi davranis / muharebe modu / hiz mangayi etkilemesin), bitince (hayattaysa) geri katilir.
 * ZEUS / 3DEN: birim ayarlari (eypTetikM, eypMenzil, eypHedefTaraf, eypGizli: referans PBIED / VBIED 'gizli yaklasim' = CARELESS + BLUE + yuruyus / 45 km/s, son anda sprint; eypAtilmaM, eypOlumSans, eypGuc, eypVaril) fnc_eypBombaYap ile yazilir.
 * SINIR: oyunda DENENMEDI; aracta 15 sn'den uzun hiz < 3 km/s olursa 'arac durdu' sayilir.
 *
 * Arguments:
 * 0: Kosucu (piyade ya da arac surucusu) <OBJECT>
 * 1: Hedef <OBJECT>
 * 2: Sure siniri (sn) <NUMBER> (varsayilan 40)
 * 3: Ates ederek mi (CBA canliBombaCatis) <BOOL> (varsayilan CBA)
 *
 * Return Value: Sonuc metni <STRING>
 *
 * Public: No
*/

params [["_b", objNull, [objNull]], ["_h", objNull, [objNull]], ["_sure", 40, [0]], ["_catis", missionNamespace getVariable ["lambs_danger_canliBombaCatis", false], [true]]];
if (isNull _b || {!alive _b}) exitWith {"vuruldu / oldu"};
private _tetik = ((missionNamespace getVariable ["lambs_danger_canliBombaTetikM", 5]) max 3) min 12;
private _arac = !isNull objectParent _b;
private _v = vehicle _b;
private _t0 = time;
private _sonuc = "zaman asimi";
private _surge = false;
private _atilmaM = if (_arac) then { ((missionNamespace getVariable ["lambs_danger_canliBombaAracAtilmaM", 120]) max 30) min 300 } else { ((missionNamespace getVariable ["lambs_danger_canliBombaAtilmaM", 45]) max 10) min 150 };
// v8.777 ZEUS / 3DEN: birim (arac) basina ayar ezmeleri (fnc_eypBombaYap yazar): eypAtilmaM, eypOlumSans, eypGuc, eypGizli (referans PBIED: yurur, ates etmez, son anda sprint), eypVaril (arac ustu gorsel varil)
private _ovA = _v getVariable [QGVAR(eypAtilmaM), -1];
if (_ovA >= 0) then { _atilmaM = _ovA; };
// v8.791 (kullanici: 'bombacilar random tereddut etsin, birkac sn gecikme olsun, olunce patlamalarini koru'): PIYADE bomba tetik menzilinde RASTGELE 0.5 - azami sn TEREDDUT eder (durur), sonra yasiyorsa patlar; tereddutte vurulursa olum patlamasi (canliBombaOlumSans) aynen calisir
private _ovTd = _v getVariable [QGVAR(eypTereddutS), -1];
private _tereddutMax = ((if (_ovTd >= 0) then {_ovTd} else {missionNamespace getVariable ["lambs_danger_canliBombaTereddutS", 3]}) max 0) min 8;
private _tereddutBit = -1;
private _ovT = _v getVariable [QGVAR(eypTetikM), -1];
if (_ovT > 0) then { _tetik = (_ovT max 2) min 25; };
private _gizli = (_v getVariable [QGVAR(eypGizli), false]) isEqualTo true;
if (_gizli) then { _catis = false; };
// v8.785 (RPT b5f24b66; kullanici: 'CANLI BOMBA daha agresif kossun'): tarz 0 catisarak (AI hedef alir) / 1 gizli / 2 AGRESIF (durmadan sprint, ates yok); tarz verilmediyse CBA canliBombaCatis (varsayilan KAPALI = agresif)
private _tarz = _v getVariable [QGVAR(eypTarz), -1];
if (_tarz == 0) then { _catis = true; };
if (_tarz == 2) then { _catis = false; };
private _agresif = !_catis && {!_gizli};
private _gizliKos = _gizli && {missionNamespace getVariable ["lambs_danger_canliBombaGizliKos", true]};   // v8.810: stealth bombaci da kossun
private _gucOv = _v getVariable [QGVAR(eypGuc), -1];
private _bh0 = behaviour _b;
private _cm0 = combatMode _b;
// piyade grubuyla birlikteyse (editor / Zeus ile isaretlenen asker) grup duzeyi ayarlar (davranis / muharebe modu / hiz) tum mangayi etkilemesin diye gecici ayri gruba alinir
private _g0 = group _b;
private _izole = !_arac && {(count (units _g0)) > 1};
if (_izole) then { private _gn = createGroup [side _g0, true]; [_b] joinSilent _gn; };

// v8.783 (RPT 19bff8dc: piyade 40-81 m'de duruyor / yan adim atiyor): fnc_yakinHareket (oyuncu icin 45 x 1.8 = 81 m) ve fnc_acikBekleme emri eziyordu.
//   birim TAKTIK KILIDI (74 ELITE fonksiyonu saygi duyar) + grup HARIC / disableGroupAI (LAMBS cekirdegi + ELITE grup katmani) kosu boyunca; bitince eski deger geri
private _grp = group _b;
private _gDAI0 = _grp getVariable [QGVAR(disableGroupAI), false];
private _gGorev0 = _grp getVariable [QGVAR(gorev), ""];
_grp setVariable [QGVAR(disableGroupAI), true];
_grp setVariable [QGVAR(gorev), "HARIC"];
// v8.784 (RPT 51d09846: [ANOMALI] KILIT-UZUN x11 / AI-KAPALI-SIZINTI / BIRIM-AI-KAPALI yanlis alarmlari): taktik kilidi KISA (her tikte yenilenir), grup 'TAK' (isExecutingTactic) bayragi ile bilincli gorev oldugu belli
private _tak0 = _grp getVariable [QGVAR(isExecutingTactic), false];
_grp setVariable [QGVAR(isExecutingTactic), true];
_b setVariable [QGVAR(taktikKilit), time + 8];
_b setVariable [QGVAR(disableAI), true];
// v8.798: piyade bombaci kosuyor bayragi (fnc_bombaciMi: bastirma atesi bu birimi ne hedef alir ne de atar; arac bombasi HARIC)
if (!_arac) then { _b setVariable [QGVAR(bombaKosuyor), true, true]; };
_b allowFleeing 0;
// v8.826 BOMBACI BACAK (RPT 0c1269e0: bacak hasari 0.63 = motor hiz siniri, 5 km/sa topallama, bomba 47 sn'de varamadi): kosu basinda bacak hasari en cok 0.25'e indirilir (fanatik / adrenalin; yalniz piyade bombaci)
if (!_arac && {(_b getHitPointDamage "HitLegs") > 0.25}) then {
    private _bacakOnce = _b getHitPointDamage "HitLegs";
    _b setHitPointDamage ["HitLegs", 0.25];
    diag_log format ["[EYP-KOS] BACAK | %1 | bacak hasari %2 -> 0.25 (topallama kosuyu kesiyordu)", name _b, _bacakOnce toFixed 2];
};
// v8.790 (RPT f2a62ebb: piyade bomba 79 sn'de varamadi, [EYP-KOS] komut 'GET IN' / bos): atanmis arac (cargo) varsa AI binmeye calisiyordu -> atama kaldirilir
if (!_arac && {!isNull (assignedVehicle _b)}) then { unassignVehicle _b; };
{ _b disableAI _x; } forEach ["AUTOCOMBAT", "COVER", "SUPPRESSION", "FSM"];
{ _b enableAI _x; } forEach ["MOVE", "PATH", "ANIM"];
// v8.797 (RPT 9d04962c: 'catisarak' modunda TARGET / AUTOTARGET acikken AI 76-117 m'de komut 'ATTACK' ile durup ates etti): hedef alma HER modda KAPALI; 'catisarak' ates etmeyi asagida forceWeaponFire ile kosarken yapar
if (!_arac) then {
    { _b disableAI _x; } forEach ["TARGET", "AUTOTARGET"];
    if (_catis) then { _b enableAI "WEAPONAIM"; _b setCombatMode "RED"; };
};
// v8.799 (RPT cc75a129 + 44282768: 'catisarak' bombaci her seferinde AWARE -> COMBAT'a gecince 20-50 sn 'hiz 0 / komut MOVE / amovpercmstpsraswrfldnon' (nisan durusunda ayakta) durdu; AGRESIF (CARELESS) ayni RPT'lerde 56 sn kesintisiz kostu): piyade HER modda CARELESS (motor COMBAT'a cevirip durduramaz); 'catisarak' atesi forceWeaponFire ile
_b setBehaviour (["AWARE", "CARELESS"] select (_gizli || {!_arac}));
if (_arac) then {
    _v allowCrewInImmobile true;
    _v engineOn true;
    if (_gizli) then {
        _v limitSpeed 45;
        _b setSpeedMode "NORMAL";
    } else {
        // v8.781 (kullanici: 'arac hic durmasin direk gitsin'): arac en bastan TAM HIZ (kademeli yaklasma yalniz gizli modda)
        _v limitSpeed 300;
        _b setSpeedMode "FULL";
        (group _b) setSpeedMode "FULL";
        _v forceSpeed -1;
        _surge = true;
    };
} else {
    _b setUnitPos "UP";
    if (_agresif) then {
        // AGRESIF: en bastan sprint (setSpeedMode FULL + forceSpeed FAST), hedef alma kapali (AI ates etmek icin DURMAZ: RPT b5f24b66'da ornekleri %50 'hiz 0 / komut ATTACK')
        _b setSpeedMode "FULL";
        _b forceSpeed (_b getSpeed "FAST");
        _surge = true;
    } else {
        // v8.810 (kullanici: 'bomba kossun stealth'ta da'): gizli (STEALTH) yaklasimda piyade bombaci artik YURUMEZ, KOSAR (NORMAL = kosu; son anda yine sprint); davranis CARELESS + hedef alma kapali kalir (ates etmez). CBA canliBombaGizliKos kapaliysa eski yuruyus (SLOW).
        _b forceSpeed (_b getSpeed (if (_gizli && {!_gizliKos}) then {"SLOW"} else {"NORMAL"}));
        if (_gizli && {_gizliKos}) then { _b setSpeedMode "FULL"; };
    };
};

// v8.779 (RPT a4e1d6c8 / f82218cf; kullanici: 'zikzaki check et', 'araciada coz', 'menzile girdigi gibi patlasin'):
//   (1) ESKI HATA: her 0.4 sn'de doMove + doTarget + doFire. doFire komutu doMove'u iptal eder (asker durur / yavaslar); doMove'u her tikte degisen noktaya yenilemek yol hesabini surekli sifirlar (ARAC 0 km/s'de kaldi: [MEKANIZE-YAVAS] hiz 0).
//   (2) [v8.780: zikzak bacaklari kullanici istegiyle KALDIRILDI] hedefe dogrudan; doMove araliklarla yenilenir (arac 2 sn, piyade 0.6-1 sn).
//   (3) ates: doFire / doTarget YOK; doWatch + reveal ile hedef gosterilir, TARGET / AUTOTARGET acik oldugu icin AI kosarken kendisi ates eder.
//   (4) PATLAMA: hedef YA DA tetik menzilindeki HERHANGI dusman (menzile girdigi gibi); yakinda (<30 m) 0.15 sn'de bir kontrol.
//   (5) arac takilma: 15 sn'den uzun hiz < 3 km/s -> 'arac durdu' (sonuc dongusu serbest kalir). Ilerleme logu: [EYP-KOS] (ilk 25 satir, 5 sn'de bir).
private _sonEmir = [];
private _dmT = 0;
private _tazeT = 0;
private _stallT = -1;
private _stallEmirT = 0;
private _altList = [];
private _altIdx = 0;
private _altBitis = 0;
private _atesT = 0;
private _atesN = 0;
private _mermi0 = if (!_arac && {(primaryWeapon _b) isNotEqualTo ""}) then {_b ammo (primaryWeapon _b)} else {0};
private _isaretli = !isNil {_v getVariable QGVAR(eypBomba)};
private _yokT = -1;
private _durT = -1;
private _yardim = 0;
private _bitti = false;
private _taraf = side group _b;
private _izlenen = objNull;
// v8.793 (RPT 6f679694 / 99188002): VBIED hedefe 20-36 m'de 30 sn takildi (hiz 0) ve patlamadi. Arac patlama yaricapi guce gore: 0 DemoCharge +0, 1 Mk82 +5, 2 GBU-12 +12 m (olum yaricapi bundan cok buyuk) -> tetik = tetik + 3 + guce bagli ek
private _gucEfektif = round (((if (_gucOv >= 0) then {_gucOv} else {missionNamespace getVariable ["lambs_danger_eypPatlamaGucu", 1]}) max 0) min 2);
private _tetikT = _tetik + (if (_arac) then {3 + ([0, 5, 12] select _gucEfektif)} else {0});
private _logT = 0;
private _sonPoz = getPosATL _v;
// v8.891 (RPT 39a431f7: piyade bombaci 82 m'de ACE ile BAYGIN oldu, 'alive' kaldigi icin dongu 32 sn bos bekleyip 'zaman asimi' ile bitti, patlamadi): baygin (INCAPACITATED / UNCONSCIOUS / ACE) bombaci = vuruldu (cihaz olunce patlama sansi canliBombaOlumSans)
while {alive _b && {!_bitti} && {time < (_t0 + _sure)} && {!((lifeState _b) in ["INCAPACITATED", "UNCONSCIOUS"])} && {!(_b getVariable ["ACE_isUnconscious", false])}} do {
    private _dt = 0.4;
    if (!isNull _v) then { _sonPoz = getPosATL _v; };
    _b setVariable [QGVAR(taktikKilit), time + 8];
    if (isNull _h || {!alive _h}) then {
        _h = _b findNearestEnemy _b;
        // v8.781: isaretli (Zeus / 3DEN / init) bomba bilgi aramaz, tespit menzilindeki en yakin dusmani yeniden bulur
        if (isNull _h && {_isaretli}) then { _h = [_v, _v getVariable [QGVAR(eypMenzil), 400], _v getVariable [QGVAR(eypHedefTaraf), 0]] call FUNC(eypHedefBul); };
    };
    if (isNull _h) then {
        // isaretli bomba 8 sn boyunca hedef bekler (cikmaz: AI geri acilip arac durmasin); digerleri hemen cikar
        if (_isaretli && {_yokT < 0}) then { _yokT = time; };
        if (!_isaretli || {(time - _yokT) > 8}) then {
            _sonuc = "hedef yok";
            _bitti = true;
        };
    } else {
        _yokT = -1;
        private _m = _v distance _h;
        _dt = [0.4, 0.15] select (_m < 30);
        // PATLAMA: hedef ya da tetik menzilindeki HERHANGI dusman
        private _yakin = (_v nearEntities [["CAManBase", "LandVehicle"], _tetikT]) select {alive _x && {_x isNotEqualTo _v} && {!(_x in (crew _v))} && {!captive _x} && {(side _x) isNotEqualTo civilian} && {(_taraf getFriend (side _x)) < 0.6}};
        if (_m <= _tetikT || {_yakin isNotEqualTo []}) then {
            // TEREDDUT (yalniz piyade): menzile giren dusman -> 0.5 - azami sn rastgele duraksama, sonra patla
            private _bekle = false;
            if (!_arac && {_tereddutMax > 0}) then {
                if (_tereddutBit < 0) then {
                    _tereddutBit = time + (0.5 + (random ((_tereddutMax - 0.5) max 0)));
                    doStop _b;
                    private _tl = missionNamespace getVariable ["lambs_danger_eypTereddutLogN", 0];
                    if (_tl < 25) then {
                        missionNamespace setVariable ["lambs_danger_eypTereddutLogN", _tl + 1];
                        diag_log format ["[EYP-KOS] TEREDDUT | %1 | %2 sn | hedef %3 m | azami %4 sn", name _b, (_tereddutBit - time) toFixed 1, round _m, _tereddutMax];
                    };
                };
                _bekle = time < _tereddutBit;
                if (_bekle) then { _dt = 0.1; };
            };
            if (!_bekle) then {
                _sonuc = "PATLADI";
                _bitti = true;
                [getPosATL _v, ["piyade", "arac"] select _arac, _gucOv] call FUNC(eypPatlat);
                if (_arac) then { { _x setDamage 1; } forEach (crew _v); _v setDamage 1; } else { _b setDamage 1; };
            };
        } else {
            // tetik menzili disina cikildi: tereddut sifirlanir, hareket emri yeniden
            if (_tereddutBit >= 0) then { _tereddutBit = -1; _dmT = 0; _sonEmir = []; };
            if (_arac) then {
                if (!alive _v) then { _sonuc = "vuruldu / oldu"; _bitti = true; };
                if (!_bitti && {!canMove _v}) then { _sonuc = "arac durdu"; _bitti = true; };
                if (!_bitti) then {
                    if ((speed _v) < 3) then {
                        if (_durT < 0) then {
                            _durT = time;
                            // durma teshisi (ilk 12 olay): neden duruyor?
                            private _dl = missionNamespace getVariable ["lambs_danger_eypDurLogN", 0];
                            if (_dl < 12) then {
                                missionNamespace setVariable ["lambs_danger_eypDurLogN", _dl + 1];
                                diag_log format ["[EYP-KOS] ARAC DURDU TESHIS | %1 | canMove %2 | motor %3 | yakit %4 | komut %5 | hasar %6 | surucu %7 | murettebat %8 | hedef %9 m | senkDurum '%10' | forceSpeed? (surucu hizi %11)", typeOf _v, canMove _v, isEngineOn _v, fuel _v toFixed 2, currentCommand _b, damage _v toFixed 2, name _b, count crew _v, round _m, _b getVariable [QGVAR(senkDurum), ""], round (speed _b)];
                            };
                        };
                        // 4 sn'den uzun duruyorsa emri hemen yenile (takilmis / plan bitmis olabilir)
                        if ((time - _durT) > 4 && {time >= _dmT}) then { _b doMove (getPosATL _h); _sonEmir = getPosATL _h; _dmT = time + 3; };
                        // YARDIMLI SURUS (v8.784): isaretli (Zeus / 3DEN / init) arac 8 sn'den uzun duruyorsa AI yolu bulamiyor / baska betik tutuyor demektir -> hedefe dogru hiz verilir (carpisma motorda; yol bulma yok)
                        // takildi ama hedef yakin (<= 45 m, 3 sn'den uzun duruyor): VBIED yerinde patlar (RPT 6f679694: 20-36 m'de 30 sn durdu)
                        if (_isaretli && {(time - _durT) > 3} && {_m <= 45}) then {
                            _sonuc = "PATLADI";
                            _bitti = true;
                            [getPosATL _v, "arac", _gucOv] call FUNC(eypPatlat);
                            { _x setDamage 1; } forEach (crew _v);
                            _v setDamage 1;
                        };
                        if (!_bitti && {_isaretli} && {(time - _durT) > 3} && {_m > 15}) then {
                            private _yn = _v getDir _h;
                            _v setDir _yn;
                            _v setVelocity [14 * (sin _yn), 14 * (cos _yn), 0.4];
                            _yardim = _yardim + 1;
                        };
                        if ((time - _durT) > ([15, 40] select _isaretli)) then { _sonuc = "arac durdu"; _bitti = true; };
                    } else { _durT = -1; };
                };
            };
            if (!_bitti) then {
                // SON AN: mesafe ya da hasar -> sprint / tam hiz (referans: terminal surge)
                if (!_surge && {_m <= _atilmaM || {(damage _v) > 0.1} || {(damage _b) > 0.1}}) then {
                    _surge = true;
                    if (_arac) then {
                        _v limitSpeed 300;
                        _b setSpeedMode "FULL";
                        (group _b) setSpeedMode "FULL";
                        _v forceSpeed -1;
                    } else {
                        _b forceSpeed (_b getSpeed "FAST");
                        _b setSpeedMode "FULL";
                        if (_gizli) then { _b setBehaviour "AWARE"; };
                    };
                };
                if (_catis && {!_arac}) then {
                    if !(_h isEqualTo _izlenen) then {
                        _b reveal [_h, 4];
                        _izlenen = _h;
                    };
                    // v8.799: doWatch KALDIRILDI (hedefe bakan AI nisan durusunda durdu: RPT cc75a129); kosarken ates = govdenin baktigi yone forceWeaponFire (doFire / doTarget / doWatch YOK). 8 - 300 m, mermi varsa, 0.15 - 0.5 sn aralikla tek atis
                    // v8.800 (RPT d26f0712: v8.798 catisarak bombaci 6:07'de 50 sn 'komut ATTACK / hiz 0 / beh COMBAT' durdu; durma ates (forceWeaponFire) ile ayni anda basliyordu): YALNIZ KOSARKEN (hiz > 5 km/s) ates; duran bombaci ates etmez, boylece AI yeniden yuruyebilir
                    if (time >= _atesT && {(speed _b) > 5} && {_m > 8} && {_m < 300}) then {
                        _atesT = time + 0.15 + (random 0.35);
                        private _kw = currentWeapon _b;
                        if (_kw isNotEqualTo "" && {(_b ammo _kw) > 0}) then {
                            _b forceWeaponFire [currentMuzzle _b, currentWeaponMode _b];
                            _atesN = _atesN + 1;
                        };
                    };
                    if (time >= _tazeT) then {
                        _tazeT = time + 2;
                        if ((behaviour _b) isNotEqualTo "CARELESS") then { _b setBehaviour "CARELESS"; };
                        { _b disableAI _x; } forEach ["TARGET", "AUTOTARGET", "SUPPRESSION", "AUTOCOMBAT", "COVER", "FSM"];
                        { _b enableAI _x; } forEach ["MOVE", "PATH", "ANIM"];
                    };
                };
                // v8.780 (kullanici: 'zikzakta cok bekliyor, zikzaki kaldir'): ZIKZAK YOK, hedefe dogrudan. doMove yalniz hedef 6 m'den fazla kaydiysa ya da araliktan sonra yenilenir (her tikte yenilemek yol hesabini sifirlar)
                // her ~2 sn: agresif piyadede hiz / davranis baska betik tarafindan bozulduysa yeniden kur (RPT 1f3a00f8: beh CARELESS -> AWARE)
                if ((_agresif || {_gizliKos && {!_surge}}) && {!_arac} && {time >= _tazeT}) then {   // v8.810: gizli kosan bombaci da (kamuflaj / baska katman STEALTH'e ceviremesin)
                    _tazeT = time + 2;
                    if ((behaviour _b) isNotEqualTo "CARELESS") then { _b setBehaviour "CARELESS"; };
                    _b forceSpeed (_b getSpeed (["FAST", "NORMAL"] select (!_agresif)));
                    // v8.794: baski / ates altinda bayraklarin baska betikle geri acilmasina karsi her 2 sn'de yeniden kapat / ac
                    { _b disableAI _x; } forEach ["SUPPRESSION", "AUTOCOMBAT", "COVER", "FSM"];
                    { _b enableAI _x; } forEach ["MOVE", "PATH", "ANIM"];
                };
                // ARAC: doMove NADIREN (hedef 60 m / yakinda 25 m kaydiysa, en az 3 sn arayla; hedef sabitse 8 sn'de bir): her yeni emir yol hesabini sifirlar, arac durup yeniden planliyordu (RPT 0689d2a0: hiz 47 -> 0)
                private _hp = getPosATL _h;
                // v8.786 (RPT b5f24b66 / 1f3a00f8: piyade 'hiz 0 / MOVE' dur-kalk: her 0.6-1.6 sn'de yeni doMove yol planini sifirliyordu): piyade de SEYREK emir (uzakta hedef 15 m kaydiysa, en az 2.5 sn; yakinda 4 m / 0.6 sn)
                private _esik = if (_arac) then {[60, 25] select (_m < 80)} else {[15, 8] select (_m < 30)};   // v8.790: yakinda da seyrek (RPT f2a62ebb: 24-29 m'de hiz 0 / MOVE; 0.6 sn emir yol planini sifirliyordu)
                // v8.793 (RPT 99188002: piyade 'hiz 0' orneklerinin hepsi ~10 sn arayla = ZORUNLU periyodik yeniden emir yol planini sifirliyordu): yeniden emir yalniz hedef _esik'ten fazla kaydiysa YA DA komut kayboldu (komut MOVE degil) ise
                private _komutKayip = (currentCommand _b) isNotEqualTo "MOVE";
                if (time >= _dmT && {time >= _altBitis} && {_sonEmir isEqualTo [] || {(_hp distance2D _sonEmir) > _esik} || {_komutKayip && {time >= (_dmT + 1)}}}) then {
                    _b doMove _hp;
                    _sonEmir = _hp;
                    _dmT = time + (if (_arac) then {3} else {[2.5, 1.5] select (_m < 30)});
                };
                // v8.794 (kullanici: 'piyade ates gelince sabit durdu'): PIYADE DURAKLAMA algilayici: hedefe uzakken (tetik + 3 m'den fazla) hiz < 1.5 km/s 1.2 sn'den uzun surerse bayraklar yeniden kurulur, durus UP, hiz FAST, emir yeniden (2 sn'de bir en cok); neden RPT'de [EYP-KOS] DURAKLAMA (ilk 20)
                if (!_arac) then {
                    if ((speed _b) < 1.5 && {_m > (_tetikT + 3)}) then {
                        if (_stallT < 0) then { _stallT = time; };
                        if ((time - _stallT) > 1.2 && {time >= _stallEmirT}) then {
                            _stallEmirT = time + 2;
                            // v8.831 BOMBACI SCRIPT KOSU (kullanici: 'bomba birazcik sabit kaliyor, direk kosmasi lazim degil mi'; RPT 05e62626: hasar 0 / bacak 0 iken bile 'duruyor 1.2-7.3 sn / komut MOVE / anim aidlpercmstp...g01 (bosta)' = motor MOVE'u uygulamiyor; 29 sn'de vuruldu): 1.5 sn'den uzun duruyorsa hedefe (<= 220 m) script kosu (hizli, engel yonlendirmeli)
                            if ((time - _stallT) > 1.5 && {_m <= 220}) then { [_b, _hp, "bomba"] call FUNC(kosuAdim); };
                            { _b enableAI _x; } forEach ["MOVE", "PATH", "ANIM"];
                            { _b disableAI _x; } forEach ["SUPPRESSION", "AUTOCOMBAT", "COVER", "FSM"];
                            if !(_gizli) then { _b setUnitPos "UP"; _b forceSpeed (_b getSpeed "FAST"); };
                            // v8.796 (RPT 45378173: piyade bomba hedefe 122 m'de 57 sn 'hiz 0 / komut MOVE' durdu, sonra oyuncu yaklasinca kosup 28 m'ye geldi = hedef noktaya YOL YOK gibi): yol bulunamadi (moveToFailed) ya da 6 sn'den uzun duruyorsa hedefin cevresindeki
                            //   alternatif noktalara (10 / 25 / 45 m halka, 8 yon) sirayla doMove; hepsi denenince 'ulasilamaz' ile kosuyu bitirir (dis dongu en cok 3 deneme)
                            private _mf = moveToFailed _b;
                            // v8.797 (RPT 9d04962c: moveToFailed false iken 6 sn'den uzun durma 24 alternatif noktayi bosuna denedi ve kosuyu 'ulasilamaz' bitirdi; asil neden 'ATTACK' idi): alternatif nokta YALNIZ yol gercekten bulunamadiysa (moveToFailed); aksi halde ayni hedefe emir yenilenir
                            if (_mf) then {
                                if (_altList isEqualTo []) then {
                                    { private _r = _x; for "_aci" from 0 to 7 do { private _pp = _hp getPos [_r, _aci * 45]; if (!surfaceIsWater _pp) then { _altList pushBack _pp; }; }; } forEach [10, 25, 45];
                                };
                                if (_altIdx < (count _altList)) then {
                                    private _alt = _altList select _altIdx;
                                    _altIdx = _altIdx + 1;
                                    _b doMove _alt;
                                    _sonEmir = _alt;
                                    _altBitis = time + 6;
                                    _dmT = time + 6;
                                    private _al = missionNamespace getVariable ["lambs_danger_eypAltLogN", 0];
                                    if (_al < 20) then {
                                        missionNamespace setVariable ["lambs_danger_eypAltLogN", _al + 1];
                                        diag_log format ["[EYP-KOS] ALT NOKTA | %1 | hedef %2 m | moveToFailed %3 | aday %4 / %5 | duruyor %6 sn", name _b, round _m, _mf, _altIdx, count _altList, (time - _stallT) toFixed 1];
                                    };
                                } else {
                                    _sonuc = "ulasilamaz";
                                    _bitti = true;
                                };
                            } else {
                                if ((currentCommand _b) isEqualTo "ATTACK") then { doStop _b; _b doWatch objNull; };
                                _b doMove _hp;
                                _sonEmir = _hp;
                                _dmT = time + 2.5;
                            };
                            // v8.800: komut MOVE degilken (ATTACK / FIRE / STOP ...) kimin / neyin komut verdigini ayirmak icin teshis (ilk 15): atanmis hedef, motorun beklenen varis noktasi, ates denemesi
                            if ((currentCommand _b) isNotEqualTo "MOVE") then {
                                private _kt = missionNamespace getVariable ["lambs_danger_eypKomutTeshisN", 0];
                                if (_kt < 15) then {
                                    missionNamespace setVariable ["lambs_danger_eypKomutTeshisN", _kt + 1];
                                    private _at = assignedTarget _b;
                                    diag_log format ["[EYP-KOS] KOMUT-TESHIS | %1 | komut '%2' | atanmis hedef %3 | beklenen varis %4 | hedefim %5 m | beh %6 | muharebe %7 | ates denemesi %8 | hiz %9 | sipEskiCM '%10' | forceMove %11", name _b, currentCommand _b, ["yok", typeOf _at] select !isNull _at, expectedDestination _b, round _m, behaviour _b, unitCombatMode _b, _atesN, round (speed _b), _b getVariable [QGVAR(sipEskiCM), ""], _b getVariable [QGVAR(forceMove), false]];
                                };
                            };
                            private _dl = missionNamespace getVariable ["lambs_danger_eypDurLogN2", 0];
                            if (_dl < 20) then {
                                missionNamespace setVariable ["lambs_danger_eypDurLogN2", _dl + 1];
                                diag_log format ["[EYP-KOS] DURAKLAMA | %1 | hedef %2 m | duruyor %3 sn | baski %4 | hasar %5 (bacak %6) | komut '%7' | anim %8 | durus %9 | AI MOVE %10 PATH %11 ANIM %12 SUPPRESSION %13 | captive %14 | yasam %15 | beh %16 | hazir %17 | zorlaYuru %18 | hizModu %19 | muharebe %20", name _b, round _m, (time - _stallT) toFixed 1, (getSuppression _b) toFixed 2, (damage _b) toFixed 2, (_b getHitPointDamage "HitLegs") toFixed 2, ((["", "moveToFailed "] select _mf) + (currentCommand _b)), animationState _b, stance _b, _b checkAIFeature "MOVE", _b checkAIFeature "PATH", _b checkAIFeature "ANIM", _b checkAIFeature "SUPPRESSION", captive _b, lifeState _b, behaviour _b, unitReady _b, isForcedWalk _b, speedMode _b, unitCombatMode _b];
                            };
                        };
                    } else {
                        _stallT = -1;
                        if ((speed _b) > 4 && {_altList isNotEqualTo []} && {time >= _altBitis}) then { _altList = []; _altIdx = 0; };
                    };
                };
            };
        };
        if (time >= _logT) then {
            _logT = time + 5;
            private _kl = missionNamespace getVariable ["lambs_danger_eypKosLogN", 0];
            if (_kl < 200) then {
                missionNamespace setVariable ["lambs_danger_eypKosLogN", _kl + 1];
                diag_log format ["[EYP-KOS] %1 | %2 | hedef %3 %4 m | hiz %5 km/s | %6 | surge %7 | gecen %8 sn | komut %9 | beh %10 | yardim %11", name _b, typeOf _v, typeOf _h, round _m, round (speed _v), ["piyade dogrudan", "arac dogrudan"] select _arac, _surge, round (time - _t0), currentCommand _b, behaviour _b, _yardim];
            };
        };
    };
    if (!_bitti) then { sleep _dt; };
};
if (alive _b && {!_arac}) then { _b doWatch objNull; };
// v8.782 (RPT 53423fd4: birim silinince 'Error: No vehicle' + patlama xy [0,0]): silinen (null) birim patlamaz; olum patlamasi son bilinen konumda
if (isNull _b) then {
    _sonuc = "silindi";
} else {
    if ((!alive _b || {(lifeState _b) in ["INCAPACITATED", "UNCONSCIOUS"]} || {_b getVariable ["ACE_isUnconscious", false]}) && {_sonuc isNotEqualTo "PATLADI"}) then { _sonuc = "vuruldu / oldu"; };
};
if (_sonuc isEqualTo "PATLADI" || {isNull _v} || {!alive _v}) then { deleteVehicle (_v getVariable [QGVAR(eypVaril), objNull]); };

// referans (canl_bomba / aral_canl_bomba): hedefe varamadan vurulursa cihaz olunce patlayabilir
if (_sonuc isEqualTo "vuruldu / oldu") then {
    private _ovO = _v getVariable [QGVAR(eypOlumSans), -1];
    private _ol = (((if (_ovO >= 0) then {_ovO} else {missionNamespace getVariable ["lambs_danger_canliBombaOlumSans", 0.5]})) max 0) min 1;
    if ((random 1) < _ol) then {
        sleep 0.3;
        [_sonPoz, ["piyade", "arac"] select _arac, _gucOv] call FUNC(eypPatlat);
        private _sy = missionNamespace getVariable ["lambs_danger_eypKosSay", createHashMap];
        missionNamespace setVariable ["lambs_danger_eypKosSay", _sy];
        _sy set ["olum_patlama", (_sy getOrDefault ["olum_patlama", 0]) + 1];
        diag_log format ["[EYP-KOS] OLUM PATLAMASI | %1 | %2 | sans %3", name _b, ["piyade", "arac"] select _arac, _ol];
    };
};

if (_catis && {!_arac} && {!isNull _b}) then {
    // v8.799: catisarak ozet (kosarken ates calisti mi: forceWeaponFire denemesi ve harcanan mermi)
    private _cl = missionNamespace getVariable ["lambs_danger_eypCatisLogN", 0];
    if (_cl < 20) then {
        missionNamespace setVariable ["lambs_danger_eypCatisLogN", _cl + 1];
        diag_log format ["[EYP-KOS] CATISARAK OZET | %1 | sonuc %2 | sure %3 sn | ates denemesi %4 | harcanan mermi %5 | davranis %6", name _b, _sonuc, round (time - _t0), _atesN, _mermi0 - (if ((primaryWeapon _b) isNotEqualTo "") then {_b ammo (primaryWeapon _b)} else {0}), behaviour _b];
    };
};
if (!isNull _grp) then {
    _grp setVariable [QGVAR(disableGroupAI), [nil, true] select _gDAI0];
    _grp setVariable [QGVAR(gorev), [nil, _gGorev0] select (_gGorev0 isNotEqualTo "")];
    _grp setVariable [QGVAR(isExecutingTactic), [nil, true] select _tak0];
};
if (!isNull _b) then { _b setVariable [QGVAR(taktikKilit), time]; _b setVariable [QGVAR(bombaKosuyor), nil, true]; };
if (alive _b) then {
    { _b enableAI _x; } forEach ["TARGET", "AUTOTARGET", "AUTOCOMBAT", "COVER", "SUPPRESSION", "FSM"];
    _b forceSpeed -1;
    if (_izole) then {
        if (!isNull _g0 && {(count (units _g0)) > 0}) then { [_b] joinSilent _g0; };
    } else {
        _b setBehaviour _bh0;
        _b setCombatMode _cm0;
    };
    _b setVariable [QGVAR(disableAI), false];
    if (_arac && {alive _v}) then { _v limitSpeed 1000; _v allowCrewInImmobile false; };
};
_sonuc
