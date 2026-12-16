#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * SIPERE YAPISMA — secilen siper "iyi" ama asker siperin yarim metre uzaginda / ayakta durup govdesi gorunuyordu.
 *
 * DOKTRIN (siperden ates, FM 3-21.8 "fighting position / use of cover"):
 *   - siperin ARKASINDA, yuzeye 30-50 cm kala dur (tam dayanma YOK: parca / sekme / yuzey vurusu bunu cezalandirir)
 *   - gorunur profili minimuma indir: dusmandan GIZLI olan EN YUKSEK durus (omuz + bas gizli); baski altindaysa
 *     bir kademe alcal
 *   - dusmana dogru bak (doWatch); siperin arkasindan sag/sol kenardan ates (LAMBS FSM zaten gerektiginde acar)
 *
 * Calisma: catisma halindeki yerel AI gruplarinda, duran (speed < 0.6), binada olmayan, aractan inmis askerlerde
 * 1.5 sn'de bir (en fazla 5 asker / tik):
 *   1) en yakin bilinen dusmanin gozunden askere ray -> hattaki ILK sert (FIRE geometri) yuzey bulunur
 *   2) yuzey 3.5 m icindeyse: hedef nokta = yuzeyin hug mesafesi ARKASI (v8.588: askere bakan yuzden + yuzey normali; eskiden dusman -> asker yonunde); en fazla 2.2 m kayar
 *      (0.3 sn'lik yumusak kayma, isinlanma yok)
 *   3) durus: bas + iki omuz noktasi dusmandan gizliyse o stance (UP > MIDDLE > DOWN); hicbiri degilse DOWN
 *   - ayni noktada 20 sn tekrar etmez; ayni noktada kalan askere dokunmaz
 *
 * ATLANIR: oyuncu, arac, bina ici, hareket (speed >= 0.6 / forceMove), retreat / evade / temas kes, dusman < 6 m
 * KAPATMA ANAHTARI: lambs_danger_coverHugOff = true
 *
 * RPG degil, RPT: [SIPER-YAPIS] (ayrintili log: lambs_danger_coverHugLog = true)
 *
 * Arguments:
 * None
 *
 * Return Value:
 * Baslatildi mi <BOOL>
 *
 * Public: No
*/

if (!isNil "lambs_danger_coverHugStarted") exitWith {false};
lambs_danger_coverHugStarted = true;

diag_log "[SIPER-YAPIS] sipere yapisma (hull-down / yuzeyin 45 cm arkasi) watchdog baslatildi";

[] spawn {
    private _sayac = createHashMapFromArray [["ayarlandi", 0], ["arazi", 0], ["acikta", 0], ["reddedildi", 0], ["kaymaTop", 0], ["UP", 0], ["MIDDLE", 0], ["DOWN", 0]];
    private _sonOzet = time;
    while {true} do {
        // v8.312 HIZLI SIPER (kullanici: 'botlarin cover alma hizini ve tam covera yapismasini ayarlayabilir misin, genellikle acikta oluyorlar, ates ustunlugu kurarken'): tick 1.5 -> 0.8 sn, asker basina yeniden degerlendirme 3 -> 1.5 sn, tick butcesi 8 -> 12, yurume esigi 0.6 -> 1.0 km/s.
        //   CBA 'ELITE siper' lambs_danger_siperHizli (varsayilan acik); kapaliyken eski degerler.
        private _hizli = missionNamespace getVariable ["lambs_danger_siperHizli", true];
        sleep ([1.5, 0.8] select _hizli);
        if ((time - _sonOzet) >= 60) then {
            _sonOzet = time;
            private _a = _sayac get "ayarlandi";
            diag_log format ["[SIPER-YAPIS-OZET] 60 sn: ayarlandi:%1 (ort kayma %2 m) | acikta:%3 reddedildi:%4 | arazi siperi:%8 | durus UP:%5 MIDDLE:%6 DOWN:%7 | yakin nesne onceligi:%9 | ilk temas siperi:%10 | kirilgan arazi (acikta sayildi):%11", _a, ((_sayac get "kaymaTop") / (_a max 1)) toFixed 2, _sayac get "acikta", _sayac get "reddedildi", _sayac get "UP", _sayac get "MIDDLE", _sayac get "DOWN", _sayac getOrDefault ["arazi", 0], _sayac getOrDefault ["nesne_once", 0], _sayac getOrDefault ["ilk_siper", 0], _sayac getOrDefault ["arazi_kirilgan", 0]];
            if ((_sayac getOrDefault ["sahte_siper", 0]) > 0) then { diag_log format ["[SIPER-YAPIS-OZET] sahte_siper=%1 (v8.737: yakinda sert yuzey var ama gorunur + mermi geciren -> acikta sayildi)", _sayac getOrDefault ["sahte_siper", 0]]; };
            private _snO = missionNamespace getVariable ["lambs_danger_acikSinif", createHashMap];
            if (count _snO > 0) then {
                private _top = ((_snO getOrDefault ["sert<=20m", 0]) + (_snO getOrDefault ["yalniz agac", 0]) + (_snO getOrDefault ["yalniz cali", 0]) + (_snO getOrDefault ["hic yok", 0])) max 1;
                private _sn = _snO getOrDefault ["sert<=20m", 0];
                diag_log format ["[ACIKTA-SINIF-OZET] 60 sn, acikta %1 ornek: sert siper <=20 m %2 (%3 %%; ort %4 m) | yalniz agac %5 | yalniz cali %6 | hic yok %7 | grup: bounding %8, bounding-kosucu %9, diger %10", _top, _sn, round (100 * _sn / _top), ((_snO getOrDefault ["sert_mesafe_top", 0]) / (_sn max 1)) toFixed 1, _snO getOrDefault ["yalniz agac", 0], _snO getOrDefault ["yalniz cali", 0], _snO getOrDefault ["hic yok", 0], _snO getOrDefault ["grup:bounding", 0], _snO getOrDefault ["grup:bounding-kosucu", 0], _snO getOrDefault ["grup:diger", 0]];
            };
            missionNamespace setVariable ["lambs_danger_acikSinif", createHashMap];
            { _sayac set [_x, 0]; } forEach (keys _sayac);
        };
        if (missionNamespace getVariable ["lambs_danger_coverHugOff", false]) then { continue };
        private _butce = [8, 12] select _hizli;   // v8.19: 5 -> 8 asker / tik; v8.312 hizli: 12

        {
            private _g = _x;
            if (_butce <= 0) exitWith {};
            if (isNull _g || {!local _g}) then { continue };
            if (((units _g) findIf {isPlayer _x}) > -1) then { continue };   // v8.589: oyuncu gruplari muaf (setPos / durus / doWatch oyuncu emirlerini eziyordu; koseTemkin / cqbCevik ile ayni kural)
            if ((_g getVariable [QGVAR(contact), 0]) <= time && {!([_g] call FUNC(bilinenYakin))}) then { continue };   // v8.864: bilinen dusman CBA hugBilinenM icindeyse temasli gibi
            if (
                (_g getVariable [QGVAR(isRetreating), false])
                || {_g getVariable [QGVAR(isEvading), false]}
                || {_g getVariable [QGVAR(isBreakingContact), false]}
                || {_g getVariable [QGVAR(isSweeping), false]}
            ) then { continue };

            // v8.863 ILK SIPER ONCELIGI (kullanici: 'ilk cover oncelikli olsun, ates etmektense'): grup temasi >= 60 sn aradan sonra yeniden basladiysa ilk siperIlkSn sn icinde acikta olan askerin siper arayisi REFLEKS yolundan gider (tekrar araligi / taktik kilidi / es zamanli hareket siniri atlanir; asker basina 6 sn)
            if ((time - (_g getVariable [QGVAR(hugSonT), -999])) > 60) then { _g setVariable [QGVAR(hugBasT), time]; };
            _g setVariable [QGVAR(hugSonT), time];
            private _ilk = (missionNamespace getVariable ["lambs_danger_siperIlkOncelik", false]) && {(time - (_g getVariable [QGVAR(hugBasT), -999])) < (((missionNamespace getVariable ["lambs_danger_siperIlkSn", 25]) max 5) min 60)};
            {
                private _u = _x;
                if (_butce <= 0) exitWith {};
                if (
                    !alive _u || {!local _u} || {isPlayer _u} || {!isNull objectParent _u}
                    || {(speed _u) >= ([0.6, 1.0] select _hizli)} || {(insideBuilding _u) > 0.5}
                    || {_u getVariable [QGVAR(forceMove), false]} || {(_u getVariable [QGVAR(taktikKilit), 0]) > time}
                    || {captive _u} || {_u getVariable [QGVAR(teslim), false]}   // v8.352: teslim / esir siper aramaz
                    || {!((lifeState _u) in ["HEALTHY", "INJURED"])}
                    || {time < (_u getVariable [QGVAR(hugT), 0])}
                ) then { continue };

                // ayni noktada tekrar etme
                private _eskiPos = _u getVariable [QGVAR(hugPos), []];
                if (_eskiPos isNotEqualTo [] && {(_u distance2D _eskiPos) < 1.2} && {time < ((_u getVariable [QGVAR(hugAt), -999]) + 20)}) then { continue };

                private _en = _u findNearestEnemy _u;
                if (isNull _en || {!alive _en}) then { continue };
                private _ed = _u distance2D _en;
                if (_ed < 3 || {_ed > (((missionNamespace getVariable ["lambs_danger_hugMaxM", 400]) max 200) min 800)}) then { continue };   // v8.862: CBA hugMaxM (varsayilan 400 = eski)   // v8.524 CQB: 6 -> 3 m (yakin mesafede de acikta kalan siper arasin)

                _u setVariable [QGVAR(hugT), time + ([3, 1.5] select _hizli)];
                _butce = _butce - 1;

                private _eASL = eyePos _en;
                private _pASL = getPosASL _u;
                // v8.19: 3 yukseklikte (alcak duvar 0.4 / govde 1.1 / omuz 1.5) en YAKIN sert yuzey; mesafe 6 m'ye kadar
                private _uASL = _pASL vectorAdd [0, 0, 1.1];
                private _hP = [];
                private _d = 99;
                // v8.514 SIPER TANIMI SIKILASTI (kullanici: 'sipere yakinligini 2 kat arttir, su anda siper olarak saydigi yer aciklik'): eskiden TEK isin + 6 m: ince direk / agac govdesi / cit teli de
                //   'siper' sayiliyor, asker 6 m uzakta acikta duruyordu. Simdi: (a) govde genisligi (+-0.25 m yan isinlar) ucu de kapali olmali, (b) engel askere <= lambs_danger_siperYakinlik (3 m; eskiden 6),
                //   (c) elektrik teli / direk / lamba / kablo nesneleri sayilmaz.
                private _esik = [_u, "siperYakinlik", 3] call FUNC(ayarTaraf);
                private _gvK = missionNamespace getVariable ["lambs_danger_siperGovde", 0.25];   // v8.515: haritaya gore olculen govde toleransi (fnc_siperKalibre)
                private _lodK = missionNamespace getVariable ["lambs_danger_siperLod", "FIRE"];
                private _perpE = (vectorNormalized ((_pASL vectorAdd [0, 0, 1]) vectorDiff _eASL)) vectorCrossProduct [0, 0, 1];
                {
                    private _uH = _pASL vectorAdd [0, 0, _x];
                    private _hh = lineIntersectsSurfaces [_eASL, _uH, _en, _u, true, 1, _lodK, "NONE"];
                    if (_hh isNotEqualTo []) then {
                        private _hp = (_hh select 0) select 0;
                        private _ho = (_hh select 0) select 2;
                        private _dd = _uH distance _hp;
                        private _ad0 = toLower ([typeOf _ho, (getModelInfo _ho) select 0] select ((typeOf _ho) isEqualTo ""));
                        private _sahte = (["wire", "powerline", "powerpole", "pole", "cable", "lamp", "antenna", "pylon"] findIf {(_ad0 find _x) >= 0}) >= 0;
                        private _genis = ([-_gvK, _gvK] findIf {
                            (lineIntersectsSurfaces [_eASL, _uH vectorAdd (_perpE vectorMultiply _x), _en, _u, true, 1, _lodK, "NONE"]) isEqualTo []
                        }) < 0;
                        if (!_sahte && {_genis} && {_dd < _d} && {_dd > 0.01}) then { _d = _dd; _hP = _hp; _uASL = _uH; };
                    };
                } forEach [1.1, 0.4, 1.5];
                // v8.516 ARAZI SIPERI (RPT 13:27 chernarus: agaclarin %75'inde FIRE LOD yok, gövde genisligi medyan 0.00 m -> agac mermi durdurmuyor): nesne yok ama arazi kivrimi (yamac / cukur / tumsek)
                //   dusman hattini kesiyorsa (terrainIntersectASL) asker zaten siperde sayilir; yatma (0.4 m kapali) ya da comelme (1.1 m kapali) durusu uygulanir.
                // v8.863 YAKIN NESNE ONCELIGI (kullanici: 'sirf raycast kesiyor diye siperden 10 metre uzakta durmasinlar'): arazi 'gizli' saydirsa bile siperNesneOnceM icinde nesne / bina siperi varsa ONA git (yalniz nesne adaylari; arazi aranmaz); bulunamazsa arazi kabul edilir; asker basina 25 sn
                private _nesM = ((missionNamespace getVariable ["lambs_danger_siperNesneOnceM", 0]) max 0) min 30;
                if (_hP isEqualTo [] && {_nesM > 0} && {time >= (_u getVariable [QGVAR(nesneOnceT), 0])} && {terrainIntersectASL [_eASL, _pASL vectorAdd [0, 0, 0.4]]} && {([_u] call FUNC(baskiSeviye)) < 3}) then {
                    _u setVariable [QGVAR(nesneOnceT), time + 25];
                    if (([_u, _en, _nesM, _ilk, true] call FUNC(acikSiper)) isEqualTo true) then {
                        _sayac set ["nesne_once", (_sayac getOrDefault ["nesne_once", 0]) + 1];
                        continue
                    };
                };
                if (_hP isEqualTo [] && {(missionNamespace getVariable ["lambs_danger_siperArazi", true])} && {terrainIntersectASL [_eASL, _pASL vectorAdd [0, 0, 0.4]]} && {([_eASL, _pASL, 0.4] call FUNC(arazGuvenli)) || {_sayac set ["arazi_kirilgan", (_sayac getOrDefault ["arazi_kirilgan", 0]) + 1]; false}}) then {   // v8.862: tek isinla gizli sayilan (kirilgan) arazi siper DEGIL: acikta sayilir, acikSiper nesne / dayanikli arazi arar
                    _u setUnitPosWeak (["DOWN", "MIDDLE"] select (terrainIntersectASL [_eASL, _pASL vectorAdd [0, 0, 1.1]]));
                    _u doWatch _en;
                    _sayac set ["arazi", (_sayac getOrDefault ["arazi", 0]) + 1];
                    continue
                };
                // v8.737 SAHTE SIPER (kullanici: 'gercekten ya goremeyelim ya da islemesin', 'sus niyetine gizlenmesin'): yakinda sert yuzey VAR ama dusmanin mermisi onu AŞIYOR (yumusak) VE VIEW LOD hatti ACIK (gorunuyor) -> siper degil, acikta say (acikSiper gercek siperi arar); asker basina 20 sn'de bir
                private _sahteS = false;
                if (_hP isNotEqualTo [] && {_d <= _esik} && {missionNamespace getVariable ["lambs_danger_siperGercekCover", true]} && {time >= (_u getVariable [QGVAR(sahteT), 0])} && {([_u] call FUNC(baskiSeviye)) < 3}) then {
                    private _gPh = [_en] call FUNC(munisyonGucu);
                    private _prh = [_eASL, _pASL vectorAdd [0, 0, 1.0], _en, _u, _gPh] call FUNC(penetreGuc);
                    if ((_prh select 0) && {(_prh select 1) > 0} && {(lineIntersectsSurfaces [_eASL, _pASL vectorAdd [0, 0, 1.0], _en, _u, true, 1, "VIEW", "NONE"]) isEqualTo []} && {!(terrainIntersectASL [_eASL, _pASL vectorAdd [0, 0, 1.0]])}) then {
                        _sahteS = true;
                        _u setVariable [QGVAR(sahteT), time + 20];
                        _sayac set ["sahte_siper", (_sayac getOrDefault ["sahte_siper", 0]) + 1];
                    };
                };
                if (_hP isEqualTo [] || {_d > _esik} || {_sahteS}) then {
                    _sayac set ["acikta", (_sayac get "acikta") + 1];
                    // v8.519 ACIKTA SINIFLAMA (teshis; kullanici: 'Altis'te acikta sayisi hala yuksekse yakinda kaya / duvar / bina olup olmadigina bak'): acikta kalan askerin 16-20 m cevresinde ne var?
                    //   sert (kaya / duvar / bina / HIDE) | yalniz agac | yalniz cali | hic yok  +  grup durumu (bounding / kosucu / diger).  [ACIKTA-SINIF] 60 sn ozeti + ilk 15 ornek.
                    private _snf = missionNamespace getVariable ["lambs_danger_acikSinif", createHashMap];
                    missionNamespace setVariable ["lambs_danger_acikSinif", _snf];
                    private _sertO = nearestTerrainObjects [_u, ["ROCK", "ROCKS", "WALL", "BUILDING", "HIDE"], 20, false, true];
                    private _binaO = nearestObjects [_u, ["House"], 20];
                    private _agacO = nearestTerrainObjects [_u, ["TREE"], 16, false, true];
                    private _caliO = nearestTerrainObjects [_u, ["BUSH", "SMALL TREE"], 16, false, true];
                    private _kat = if (_sertO isNotEqualTo [] || {_binaO isNotEqualTo []}) then {"sert<=20m"} else { if (_agacO isNotEqualTo []) then {"yalniz agac"} else { if (_caliO isNotEqualTo []) then {"yalniz cali"} else {"hic yok"} } };
                    // v8.552 AGAC GOVDE TESHISI (kullanici: 'ormanda sert siper azligina calis'): 'yalniz agac' sayilan askerin en yakin agacinin GERCEK govde genisligi (1.1 m yukseklikte yanal FIRE LOD isin taramasi, 0.1 m adim) loga yazilir;
                    //   amac: agaclar mermi durduruyor mu / ince mi? (AGAC-TANI 'medyan 1.64 m' bounding-box olcusuyle supheli) -> kalibrasyon verisi. Ilk 15 ornek.
                    if (_kat isEqualTo "yalniz agac" && {(missionNamespace getVariable ["lambs_danger_agacGovdeLogN", 0]) < 15}) then {
                        missionNamespace setVariable ["lambs_danger_agacGovdeLogN", (missionNamespace getVariable ["lambs_danger_agacGovdeLogN", 0]) + 1];
                        private _tr = _agacO select 0;
                        private _trP = getPosASL _tr;
                        private _dirT = vectorNormalized ((_trP vectorDiff _eASL) vectorMultiply [1, 1, 0]);
                        private _perpT = [-(_dirT select 1), _dirT select 0, 0];
                        private _bas = _trP vectorAdd [0, 0, 1.1];
                        private _gen = 0;
                        for "_o" from -15 to 15 do {
                            private _ofs = _o * 0.1;
                            private _b0 = (_bas vectorAdd (_perpT vectorMultiply _ofs)) vectorAdd (_dirT vectorMultiply -6);
                            private _b1 = (_bas vectorAdd (_perpT vectorMultiply _ofs)) vectorAdd (_dirT vectorMultiply 6);
                            if ((lineIntersectsSurfaces [_b0, _b1, objNull, objNull, true, 1, "FIRE", "NONE"]) isNotEqualTo []) then { _gen = _gen + 0.1; };
                        };
                        diag_log format ["[AGAC-GOVDE] %1 | agac %2 | %3 m | FIRE LOD govde genisligi (1.1 m, yanal tarama): %4 m | bounding-box genisligi: %5 m", name _u, (getModelInfo _tr) select 0, round (_u distance2D _tr), _gen toFixed 2, ((((boundingBoxReal _tr) select 1) select 0) - (((boundingBoxReal _tr) select 0) select 0)) toFixed 1];
                    };
                    private _grD = if (_g getVariable [QGVAR(isBounding), false]) then { ["bounding", "bounding-kosucu"] select ((_u getVariable [QGVAR(forceMove), false]) isEqualTo true) } else {"diger"};
                    _snf set [_kat, (_snf getOrDefault [_kat, 0]) + 1];
                    _snf set ["grup:" + _grD, (_snf getOrDefault ["grup:" + _grD, 0]) + 1];
                    if (_kat isEqualTo "sert<=20m") then {
                        private _en0 = if (_sertO isNotEqualTo []) then {_sertO select 0} else {_binaO select 0};
                        _snf set ["sert_mesafe_top", (_snf getOrDefault ["sert_mesafe_top", 0]) + (_u distance2D _en0)];
                        if ((missionNamespace getVariable ["lambs_danger_acikSinifLogN", 0]) < 15) then {
                            missionNamespace setVariable ["lambs_danger_acikSinifLogN", (missionNamespace getVariable ["lambs_danger_acikSinifLogN", 0]) + 1];
                            private _mdl = (getModelInfo _en0) select 0;
                            diag_log format ["[ACIKTA-SINIF] %1 | %2 | acikta ama %3 m'de sert siper var: %4 | stance %5 | grup %6 | acikSiperKilit %7 sn | taktikKilit %8 sn | dusman %9 m", groupId _g, name _u, round (_u distance2D _en0), _mdl, stance _u, _grD, round (((_u getVariable [QGVAR(acikSiperT), 0]) - time) max 0), round (((_u getVariable [QGVAR(taktikKilit), 0]) - time) max 0), round _ed];
                        };
                    };
                    // v8.634 AGAC / NESNE ARKASINA YAPIS (kullanici: 'abi botlar gercekten sipere yakinlassin'; RPT a3b57501: [SIPER-YAPIS-OZET] ayarlandi:0 / acikta 60-81 dk, [SIPER-YAPIS-TANI] 'yuzey: YOK (govde genisliginde kapali yuzey yok)': ince govdeli agac govde genisligi testini gecemedigi icin yapisma HIC calismiyor,
                    //   asker acikSiper'in hedef noktasina doMove ile ~1-2 m toleransla yaklasip duruyordu): fnc_acikSiper'in SON hedef noktasi (acikSiperHedef, <= 40 sn) 3.5 m icindeyse ve asker durmusa (< 1.5 m/sn) nokta (govdenin 0.45 m arkasi) 8 adimda yumusak kayarak (setPosATL, <= 0.5 sn) hedefe oturtulur
                    private _ah = _u getVariable [QGVAR(acikSiperHedef), []];
                    if (_ah isNotEqualTo [] && {(_ah param [0, []]) isNotEqualTo []} && {(time - (_ah select 1)) < 40} && {(speed _u) < 1.5} && {time > (_u getVariable [QGVAR(agacYapT), 0])}) then {   // v8.899 (RPT 436cdb7f: 'Error Type Any, expected Number' fnc_coverHug 208): siper hedefi temizlenince acikSiperHedef [[], 0] kalir; bos konumla distance2D hatasi
                        private _apt = +(_ah select 0);
                        _apt set [2, (getPosATL _u) select 2];
                        private _add = (getPosATL _u) distance2D _apt;
                        if (_add >= 0.15 && {_add <= 3.5} && {!surfaceIsWater _apt}) then {
                            _u setVariable [QGVAR(agacYapT), time + 6];
                            [_u, _apt] spawn FUNC(yumusakKay);
                            _u doWatch _en;
                            _u setVariable [QGVAR(hugPos), _apt];
                            _u setVariable [QGVAR(hugAt), time];
                            if ((missionNamespace getVariable ["lambs_danger_agacYapLogN", 0]) < 20) then {
                                missionNamespace setVariable ["lambs_danger_agacYapLogN", (missionNamespace getVariable ["lambs_danger_agacYapLogN", 0]) + 1];
                                diag_log format ["[SIPER-YAPIS] %1 | %2 | nesne arkasi hedefe YAPISTI (%3 m kayma) | nesne %4 | dusman %5 m", groupId _g, name _u, _add toFixed 2, _ah param [2, "?"], round _ed];
                            };
                            continue
                        };
                    };
                    // v8.303 ACIKTA + yakinda BINA (kullanici: 'arkada ev var adam acikta ama evi siper kullanmiyor'): sert yuzey yok / uzaksa 28 m icindeki binada dusmandan gizli bir noktaya git
                    private _ilkRf = _ilk && {time >= (_u getVariable [QGVAR(ilkSiperT), 0])};
                    if (_ilkRf) then { _u setVariable [QGVAR(ilkSiperT), time + 6]; _sayac set ["ilk_siper", (_sayac getOrDefault ["ilk_siper", 0]) + 1]; };
                    [_u, _en, -1, _ilkRf] call FUNC(acikSiper);
                    // v8.595 BOS HARITA: 20 m icinde hicbir siper sinifi yoksa arazi ortusu / yatis (fnc_aciktaGizlen)
                    if (_kat isEqualTo "hic yok") then { [_u, _en] call FUNC(aciktaGizlen); };
                    if (isNil "lambs_danger_hugAcikLogN") then { lambs_danger_hugAcikLogN = 0; };
                    if (lambs_danger_hugAcikLogN < 25) then {
                        lambs_danger_hugAcikLogN = lambs_danger_hugAcikLogN + 1;
                        diag_log format ["[SIPER-YAPIS-TANI] %1 | %2 | dusman %3 m | yuzey: %4 | en yakin yuzey %5 m (esik %7) | stance:%6", groupId _g, name _u, round _ed, ["var ama uzak", "YOK (govde genisliginde kapali yuzey yok)"] select (_hP isEqualTo []), if (_hP isEqualTo []) then {"-"} else {_d toFixed 1}, stance _u, _esik];
                    };
                    continue
                };

                private _dir = vectorNormalized (_uASL vectorDiff _eASL);
                // v8.588 HASSAS SIPER NOKTASI (kullanici: 'sipere yapisma yakinligini arttir, daha profesyonel raycast hesaplasin, daha dogru ve daha yakin'): eskiden hedef nokta = dusman tarafindaki ILK yuzey + hug mesafesi (isin yonunde);
                //   kalin engelde (duvar / kaya / bina kosesi) bu nokta engelin ICINE dusebiliyor, egik isinda gercek mesafe de hug x cos(aci) kaliyordu. Simdi: askerden dusmana TERS isin -> askere BAKAN ilk sert yuz;
                //   hedef = o yuz + yuzey NORMALI (yatay izdusum, askere bakacak sekilde yonlendirilmis) x hug. Yuz yok / cok uzak (> 2.5 m kalinlik) / yatay yuzey ise eski formul (yedek).
                private _hugM = (([_u, "coverHugMesafe", 0.06] call FUNC(ayarTaraf)) max 0.03) min 0.7;   // v8.637: 0.17 -> 0.06 (3 kat yakin), alt sinir 0.10 -> 0.03
                private _tASL = _hP vectorAdd (_dir vectorMultiply _hugM);
                private _nokta = "yedek";
                private _ters = lineIntersectsSurfaces [_uASL, _eASL, _u, _en, true, 1, _lodK, "NONE"];
                if (_ters isNotEqualTo []) then {
                    private _fp = (_ters select 0) select 0;
                    private _fn = (_ters select 0) select 1;
                    if ((_fn vectorDotProduct (vectorNormalized (_eASL vectorDiff _uASL))) > 0) then { _fn = _fn vectorMultiply -1; };
                    private _fnH = [_fn select 0, _fn select 1, 0];
                    if ((vectorMagnitude _fnH) > 0.3 && {(_fp distance _hP) <= 2.5}) then {
                        _tASL = _fp vectorAdd ((vectorNormalized _fnH) vectorMultiply _hugM);
                        _nokta = "ters";
                    };
                };
                _tASL set [2, _pASL select 2];
                private _t = ASLToATL _tASL;
                _t set [2, (getPosATL _u) select 2];

                private _kayma = (getPosATL _u) distance2D _t;
                private _yapisik = _kayma < 0.08;   // v8.588: 0.15 -> 0.08 (daha yakin hedef gercekten uygulansin; ayni noktada 20 sn tekrar yok)

                // yeni nokta gecerli mi: su yok, 2.5 m icinde dost yok (v8.39: 0.9 -> 2.5, siperde yigilma yok), kayma <= 2.2 m, yon dusmana dogru
                if (!_yapisik) then {
                    if (_kayma > 4 || {surfaceIsWater _t}) then { _sayac set ["reddedildi", (_sayac get "reddedildi") + 1]; continue };
                    if (((_u nearEntities ["CAManBase", 5]) findIf {_x isNotEqualTo _u && {(_x distance2D _t) < 2.5}}) > -1) then { _sayac set ["reddedildi", (_sayac get "reddedildi") + 1]; continue };
                };

                // durus: bas + iki omuz dusmandan gizli en yuksek stance
                private _perp = [-(_dir select 1), _dir select 0, 0];
                private _zeminASL = _pASL select 2;
                // v8.19 YANAL INCE AYAR: 5 yanal sapma (0, +-0.3, +-0.6 m) icin en yuksek gizli stance; en iyi nokta (esitlikte en kucuk sapma) secilir
                private _enIyiOfs = 0;
                private _enIyiSk = -1;
                {
                    private _ofs = _x;
                    private _tO = _tASL vectorAdd (_perp vectorMultiply _ofs);
                    private _sk = 0;
                    {
                        _x params ["_ad", "_h", "_puan"];
                        private _bas = [_tO select 0, _tO select 1, (_pASL select 2) + _h];
                        private _gz = true;
                        {
                            private _nokta = _bas vectorAdd (_perp vectorMultiply _x);
                            if (!((lineIntersects [_nokta, _eASL, _u, _en]) || {terrainIntersectASL [_nokta, _eASL]})) exitWith { _gz = false; };
                        } forEach [0, 0.3, -0.3];
                        if (_gz) exitWith { _sk = _puan; };
                    } forEach [["UP", 1.62, 3], ["MIDDLE", 1.08, 2], ["DOWN", 0.38, 1]];
                    if (_sk > _enIyiSk || {_sk isEqualTo _enIyiSk && {(abs _ofs) < (abs _enIyiOfs)}}) then { _enIyiSk = _sk; _enIyiOfs = _ofs; };
                } forEach [0, 0.3, -0.3, 0.6, -0.6];
                if (_enIyiOfs isNotEqualTo 0) then {
                    _tASL = _tASL vectorAdd (_perp vectorMultiply _enIyiOfs);
                    _t = ASLToATL _tASL;
                    _t set [2, (getPosATL _u) select 2];
                };

                private _durus = "DOWN";
                {
                    _x params ["_ad", "_h"];
                    private _bas = [_tASL select 0, _tASL select 1, _zeminASL + _h];
                    private _gizli = true;
                    {
                        private _nokta = _bas vectorAdd (_perp vectorMultiply _x);
                        if (!((lineIntersects [_nokta, _eASL, _u, _en]) || {terrainIntersectASL [_nokta, _eASL]})) exitWith { _gizli = false; };
                    } forEach [0, 0.3, -0.3];
                    if (_gizli) exitWith { _durus = _ad; };
                } forEach [["UP", 1.62], ["MIDDLE", 1.08], ["DOWN", 0.38]];

                // TEK yumusak kayma: son nokta (yuzey + 35 cm + yanal ince ayar); en fazla 4.5 m, 8 adim
                if (!surfaceIsWater _t && {((getPosATL _u) distance2D _t) >= 0.08} && {((getPosATL _u) distance2D _t) <= 4.5}) then {
                    [_u, _t] spawn FUNC(yumusakKay);
                };

                // v8.593 SIPERDE ALCAK DURUS (kullanici: 'botlar sipere yapissin, botlari goremeyim neredeyse'): CBA siperDusuk 0-2 kademe alcal (setUnitPosWeak: ates gerekirse motor kalkabilir)
                // v8.662 DURUS CESITLILIGI coverHug'da da (RPT 4a0e73e9: hareketsiz askerlerin 34 / 41'i PRONE, 4 CROUCH, 3 STAND; acikSiper'deki siperDurusCesit yalniz nesne dalinda uyguluyordu): baski <= 0.35 ve MG degilse CBA siperDurusCesit orani bir kademe az alcalir
private _dusukKH = (round ([_u, "siperDusuk", 1] call FUNC(profilDeger)) max 0) min 2;   // v8.738: cevre profiline gore
if (([_u] call FUNC(baskiSeviye)) < 2 && {_dusukKH > 0} && {([_u] call (missionNamespace getVariable ["lambs_danger_fnc_getUnitRole", {"RIFLE"}])) isNotEqualTo "MG"} && {(["siperDurusCesit", [_u] call FUNC(birimId)] call FUNC(rastgele)) < (([_u, "siperDurusCesit", 0.5] call FUNC(ayarTaraf)) max 0 min 1)}) then { _dusukKH = _dusukKH - 1; };
for "_k" from 1 to _dusukKH do {
                    _durus = switch (_durus) do { case "UP": {"MIDDLE"}; default {"DOWN"} };
                };
                // baski altinda bir kademe alcal
                if (([_u] call FUNC(baskiSeviye)) >= 2) then {
                    _durus = switch (_durus) do { case "UP": {"MIDDLE"}; case "MIDDLE": {"DOWN"}; default {"DOWN"} };
                };
                // v8.729 YAKIN DOVUS (kullanici: 'face to face'de yere yatiyorlar'): dusman CBA siperYakinM (25 m) icinde ve gorunurse (arada engel yok) yatma yok, en cok comel
                private _ycM = (([_u, "siperYakinM", 25] call FUNC(profilDeger)) max 0) min 60;
                if (_ycM > 0 && {_durus isEqualTo "DOWN"} && {!isNull _en} && {_ed < _ycM} && {!(lineIntersects [eyePos _u, eyePos _en, _u, _en])}) then { _durus = "MIDDLE"; };
                _u setUnitPosWeak _durus;
                _u doWatch _en;

                _sayac set ["ayarlandi", (_sayac get "ayarlandi") + 1];
                _sayac set ["kaymaTop", (_sayac get "kaymaTop") + _kayma];
                _sayac set [_durus, (_sayac getOrDefault [_durus, 0]) + 1];
                _u setVariable [QGVAR(hugPos), _t];
                _u setVariable [QGVAR(hugAt), time];

                if (missionNamespace getVariable ["lambs_danger_coverHugLog", false]) then {
                    diag_log format [
                        "[SIPER-YAPIS] %1 | %2 | yuzey %3 m | kayma %4 m | durus %5 | dusman %6 m | nokta %7 (hug %8 m)",
                        groupId _g, name _u, _d toFixed 2, _kayma toFixed 2, _durus, round _ed, _nokta, _hugM toFixed 2
                    ];
                };
            } forEach ([units _g, [], {   // v8.522: grubun en yakin dusmanina gore siralama (en one cikan asker ilk siperi alir)
    private _eu = _x findNearestEnemy _x;
    if (isNull _eu) then {1e9} else {_x distance2D _eu}
}, "ASCEND"] call BIS_fnc_sortBy);
        } forEach ([(call FUNC(aktifGruplar)) select {local _x && {((_x getVariable [QGVAR(contact), 0]) > time) || {[_x] call FUNC(bilinenYakin)}}}, [], {   // v8.522 ONCELIK: dusmana EN YAKIN grup / asker once (cok adam varsa ilk siper en one cikanlara; kullanici istegi)
    private _lg = leader _x;
    private _eg = if (isNull _lg) then {objNull} else {_lg findNearestEnemy _lg};
    if (isNull _eg) then {1e9} else {_lg distance2D _eg}
}, "ASCEND"] call BIS_fnc_sortBy);
    };
};

true
