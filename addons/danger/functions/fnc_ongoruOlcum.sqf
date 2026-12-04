#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * ONGORU OLCUMU (v8.730; kullanici: 'on gorunun gercekten ise yarayip yaramayacagini olcecek sistem ekle'). Roadmap Asama 13 madde 8.
 * fnc_ongoruKayit'in olcum kuyrugundaki (lambs_danger_ogKayit) her siper secimini 12 sn izler ve iki soruyu yanitlar:
 *  1) TAHMIN DOGRU MU? ongoruSure sn sonra GERCEK dusman konumu ile 'ileri' senaryo konumu arasi hata (m) vs 'dusman oldugu yerde kalir' tabani (daha kucuk = ileri senaryo ise yarar); dusmanin siperden bakilan
 *     yanal kaymasi >= 12 / >= 25 derece olan oran (kanat senaryosu gercekci mi).
 *  2) SECIM IYILESTI MI? (kontrollu deney) Secimlerin CBA ongoruKontrolOran'i KONTROL (ceza uygulanmaz), digerleri TEDAVI (ceza uygulanir). Her secimde siper noktasinin 2 / 4 / 6 / 8 / 10. sn'de GERCEK dusmanin goz hattindan
 *     ACIK olup olmadigi (FIRE LOD, asker siperde = 3 m icinde) ve 12 sn icinde hasar (>= 0.05) / olum izlenir. Gruplar: K0 / K1 (kontrol, ham ceza = 0 / > 0), T0 / T1 (tedavi, ham ceza = 0 / > 0).
 *     TAHMIN GUCU = kontrolde (K1 acik% - K0 acik%): senaryolara acik noktalar gercekten daha acik mi? (kontrolde secim ongoruden etkilenmedigi icin yansiz). TEDAVI ETKISI = (T tumu acik% - K tumu acik%) (negatif iyi).
 * Log: [ONGORU-OLCUM] 120 sn'de bir (kumulatif) + HUKUM (ISE YARIYOR / YARAMIYOR / BELIRSIZ / VERI AZ; her grupta >= 12 kayit gerekir). Karne: ONGORU OLCUMU.
 * CBA: lambs_danger_ongoruOlcum (varsayilan ACIK), lambs_danger_ongoruKontrolOran (0.25; 0 = kontrol yok, olcum yalniz tahmin hatasi).
 * SINIR: yalniz nesne arkasi siper secimleri (acikSiper); 'acik %' siperdeki asker icin gercek dusman goz hattidir, atis degil; hasar nadir -> hasar orani icin cok kayit gerekir (acik % daha hizli oturur).
 *
 * Arguments: None
 * Return Value: Baslatildi mi <BOOL>
 * Public: No
*/

if (!isNil "lambs_danger_ongoruOlcumStarted") exitWith {false};
lambs_danger_ongoruOlcumStarted = true;
diag_log "[ONGORU-OLCUM] ongoru olcum sistemi (tahmin hatasi + kontrollu karsilastirma) baslatildi (v8.730)";

[] spawn {
    private _acc = createHashMap;
    private _ekle = { params ["_k", "_v"]; _acc set [_k, (_acc getOrDefault [_k, 0]) + _v]; };
    private _oran = { params ["_a", "_b"]; if (_b <= 0) then {"-"} else { (100 * _a / _b) toFixed 0 }; };
    private _ozetT = time + 120;
    private _dongu = 0;   // v8.882 tani: isleyici dongu sayaci
    while {true} do {
        sleep 1;
        _dongu = _dongu + 1;
        private _list = missionNamespace getVariable ["lambs_danger_ogKayit", []];
        private _kalan = [];
        {
            _x params ["_t0", "_u", "_en", "_ep0", "_s1", "_cp", "_ham", "_kon", "_d0", "_sure", "_st", "_up0", ["_sk", []]];
            private _age = time - _t0;
            private _bitti = false;
            if (isNull _u) then { continue };   // silindi: sayilmaz
            // 1) tahmin puani (ongoruSure sonra)
            if (!(_st select 0) && {_age >= _sure}) then {
                _st set [0, true];
                if (!isNull _en && {alive _en}) then {
                    private _ac = getPosASL _en;
                    private _hrk = _ac distance2D _ep0;
                    ["pr_n", 1] call _ekle;
                    ["pr_hareket", _hrk] call _ekle;
                    if (_s1 isNotEqualTo []) then {
                        private _eS1 = _ac distance2D _s1;
                        ["pr_s1N", 1] call _ekle;
                        ["pr_errS1", _eS1] call _ekle;
                        ["pr_errTaban", _hrk] call _ekle;
                        if (_eS1 < _hrk) then { ["pr_s1Iyi", 1] call _ekle; };
                    };
                    // olasi siper kumesi isabeti: dusman ongoruSure sn sonra tahmin edilen siper noktalarindan birine <= 8 m mi? (taban: oldugu yerde <= 8 m)
                    if (_sk isNotEqualTo []) then {
                        private _mnD = 1e9;
                        { _mnD = _mnD min (_ac distance2D _x); } forEach _sk;
                        ["pr_kumeN", 1] call _ekle;
                        _acc set ["pr_ongoruSure", _sure];
                        if (_mnD <= 8) then { ["pr_kumeIsabet", 1] call _ekle; };
                        if (_hrk <= 8) then { ["pr_kumeKaldi", 1] call _ekle; };
                    };
                    private _dB = abs ((((_up0 getDir _ac) - (_up0 getDir _ep0)) + 540) mod 360 - 180);
                    if (_dB >= 12) then { ["pr_kay12", 1] call _ekle; };
                    if (_dB >= 25) then { ["pr_kay25", 1] call _ekle; };
                };
            };
            // 2) acik orani ornekleri: 2 / 4 / 6 / 8 / 10. sn
            private _ni = _st select 3;
            if (_ni < 5 && {_age >= (2 + (2 * _ni))}) then {
                _st set [3, _ni + 1];
                // STABILITE (v8.733): yol uzunlugu (ornekler arasi yer degistirme toplami)
                if (alive _u) then { _st set [4, (_st select 4) + (((getPosASL _u) distance2D (_st select 5)))]; _st set [5, getPosASL _u]; };
                if (alive _u && {!isNull _en} && {alive _en} && {((getPosATL _u) distance2D _cp) < 3}) then {
                    private _pa = (AGLToASL [_cp select 0, _cp select 1, 0]) vectorAdd [0, 0, 1.0];
                    private _ge = eyePos _en;
                    private _acik = ((lineIntersectsSurfaces [_ge, _pa, _en, _u, true, 1, "FIRE", "NONE"]) isEqualTo []) && {!(terrainIntersectASL [_ge, _pa])};
                    _st set [2, (_st select 2) + 1];
                    if (_acik) then { _st set [1, (_st select 1) + 1]; };
                };
            };
            // 3) bitis: 12 sn ya da asker oldu
            if (_age >= 12 || {!alive _u}) then { _bitti = true; };
            if (_bitti) then {
                private _g = (["T", "K"] select _kon) + (["0", "1"] select (_ham > 0));
                // v8.884 SONUC = YARA (kullanici: 'ongoru neden ise yaramiyor'): vanilla damage ACE altinda yukselmez -> 'hasar' hep %0'di; secimden sonraki 12 sn'de ACE yarasi (ace_medical_woundReceived, fnc_vurulmaTepki) ya da olum sayilir
                private _yaraT = _u getVariable [QGVAR(aceYaraT), -999];
                private _yara = (_yaraT >= _t0) && {_yaraT <= (_t0 + 13)};
                private _hasar = (!alive _u) || {((damage _u) - _d0) >= 0.05} || _yara;
                [_g + "_n", 1] call _ekle;
                if ((_st select 1) > 0) then { [_g + "_acikSec", 1] call _ekle; };   // SECIM duzeyi: ayni secimin 5 ornegi bagimsiz degil (eskiden ornek duzeyi z-testi sahte anlamlilik uretebiliyordu)
                [_g + "_acik", _st select 1] call _ekle;
                [_g + "_ornek", _st select 2] call _ekle;
                [_g + "_yol", _st select 4] call _ekle;
                private _ah = _u getVariable [QGVAR(acikSiperHedef), []];
                if (_ah isNotEqualTo [] && {(_ah select 1) > (_t0 + 0.5)}) then { [_g + "_tekrar", 1] call _ekle; };
                if (_hasar) then { [_g + "_hasar", 1] call _ekle; };
                if (!alive _u) then { [_g + "_olum", 1] call _ekle; };
            } else {
                _kalan pushBack _x;
            };
        } forEach _list;
        missionNamespace setVariable ["lambs_danger_ogKayit", _kalan];

        if (time > _ozetT) then {
            _ozetT = time + 120;
            private _n = _acc getOrDefault ["pr_n", 0];
            private _toplamKayit = 0;
            { _toplamKayit = _toplamKayit + (_acc getOrDefault [_x + "_n", 0]); } forEach ["K0", "K1", "T0", "T1"];
            // v8.882 TANI (RPT 0525ce4d: 69 nesne secimi, 0 kayit): kayit hattinin her adimi + CBA durumu + islemci canlilik; kayit olmasa da HER 120 sn yazilir
            private _ot = missionNamespace getVariable ["lambs_danger_ogTani", createHashMap];
            diag_log format ["[ONGORU-TANI] 120 sn (kumulatif): nesne secimi %1 | kayit cagrisi %2 -> eklendi %3 | red: gecersiz %4, kuyruk dolu %5 | atlandi: senaryo bos %6, olcum kapali %7 | kuyrukta bekleyen %8 | isleyici dongu %9 | tamamlanan olcum %10 (tahmin puani %11) | CBA: ongoru %12, ongoruOlcum %13, ongoruKanat %14, kontrol orani %15",
                _ot getOrDefault ["nesne_secim", 0], _ot getOrDefault ["kayit_cagri", 0], _ot getOrDefault ["kayit_eklendi", 0], _ot getOrDefault ["red_gecersiz", 0], _ot getOrDefault ["red_kuyruk_dolu", 0],
                _ot getOrDefault ["atlandi_senaryo_bos", 0], _ot getOrDefault ["atlandi_olcum_kapali", 0], count (missionNamespace getVariable ["lambs_danger_ogKayit", []]), _dongu, _toplamKayit, _n,
                missionNamespace getVariable ["lambs_danger_ongoru", true], missionNamespace getVariable ["lambs_danger_ongoruOlcum", true], missionNamespace getVariable ["lambs_danger_ongoruKanat", false], missionNamespace getVariable ["lambs_danger_ongoruKontrolOran", 0.25]];
            if (_toplamKayit > 0 || {_n > 0}) then {
                private _s1N = _acc getOrDefault ["pr_s1N", 0];
                private _grup = {
                    params ["_g"];
                    format ["%1 n=%2 acik=%%%3 (%4/%5; secim %6) yara/olum=%%%7 (%8)", _g, _acc getOrDefault [_g + "_n", 0], [_acc getOrDefault [_g + "_acik", 0], _acc getOrDefault [_g + "_ornek", 0]] call _oran, _acc getOrDefault [_g + "_acik", 0], _acc getOrDefault [_g + "_ornek", 0], _acc getOrDefault [_g + "_acikSec", 0], [_acc getOrDefault [_g + "_hasar", 0], _acc getOrDefault [_g + "_n", 0]] call _oran, _acc getOrDefault [_g + "_hasar", 0]]
                };
                // toplamlar: kontrol / tedavi
                private _kN = (_acc getOrDefault ["K0_n", 0]) + (_acc getOrDefault ["K1_n", 0]);
                private _tN = (_acc getOrDefault ["T0_n", 0]) + (_acc getOrDefault ["T1_n", 0]);
                private _kA = (_acc getOrDefault ["K0_acik", 0]) + (_acc getOrDefault ["K1_acik", 0]);
                private _kO = (_acc getOrDefault ["K0_ornek", 0]) + (_acc getOrDefault ["K1_ornek", 0]);
                private _tA = (_acc getOrDefault ["T0_acik", 0]) + (_acc getOrDefault ["T1_acik", 0]);
                private _tO = (_acc getOrDefault ["T0_ornek", 0]) + (_acc getOrDefault ["T1_ornek", 0]);
                private _kAr = if (_kO > 0) then {100 * _kA / _kO} else {-1};
                private _tAr = if (_tO > 0) then {100 * _tA / _tO} else {-1};
                private _k0 = if ((_acc getOrDefault ["K0_ornek", 0]) > 0) then {100 * (_acc getOrDefault ["K0_acik", 0]) / (_acc getOrDefault ["K0_ornek", 0])} else {-1};
                private _k1 = if ((_acc getOrDefault ["K1_ornek", 0]) > 0) then {100 * (_acc getOrDefault ["K1_acik", 0]) / (_acc getOrDefault ["K1_ornek", 0])} else {-1};
                private _guc = if (_k0 >= 0 && {_k1 >= 0}) then { (_k1 - _k0) toFixed 0 } else {"-"};
                private _etki = if (_kAr >= 0 && {_tAr >= 0}) then { (_tAr - _kAr) toFixed 0 } else {"-"};
                // v8.877 HUKUM DUZELTMESI (RPT 45f9f86a: 7 dk, kontrol 29 / tedavi 77 olcumle 'YARAMIYOR' hukmu verildi; kontrol acik 0 / 29, tedavi 11 / 77 - K0 yalniz 3 olcum, T0 (ham ceza 0 = ongoru secimi degistirmedi) 5 / 41 = %12: ayni tedavisiz gruplar arasi fark gurultu): (1) yeterli veri: her kolda >= 30 SECIM ve >= 60 OLCUM (eskiden 12 kayit); (2) iki oran z-testi (birlesik varyans): |z| >= 1.64 (tek kuyruk %5) degilse BELIRSIZ (eskiden yalniz 5 puan farki); olcumler ayni secimden tekrar ornek oldugu icin z iyimser: hukum kesin degil, yonlendiricidir
                // v8.884 HUKUM: SECIM duzeyi z-testi (kontrol vs tedavi). Birincil sonuc YARA / OLUM (>= 10 olay), olay azsa ikincil sonuc ACIK (en az 8 acik secim); ikisi de azsa VERI AZ.
                private _zf = {
                    params ["_x1", "_n1", "_x2", "_n2"];
                    if (_n1 <= 0 || {_n2 <= 0}) then {0} else {
                        private _pp = (_x1 + _x2) / (_n1 + _n2);
                        private _se = sqrt ((_pp * (1 - _pp) * ((1 / _n1) + (1 / _n2))) max 1e-6);
                        ((_x2 / _n2) - (_x1 / _n1)) / _se
                    }
                };
                private _kYara = (_acc getOrDefault ["K0_hasar", 0]) + (_acc getOrDefault ["K1_hasar", 0]);
                private _tYara = (_acc getOrDefault ["T0_hasar", 0]) + (_acc getOrDefault ["T1_hasar", 0]);
                private _kAS = (_acc getOrDefault ["K0_acikSec", 0]) + (_acc getOrDefault ["K1_acikSec", 0]);
                private _tAS = (_acc getOrDefault ["T0_acikSec", 0]) + (_acc getOrDefault ["T1_acikSec", 0]);
                private _zYara = [_kYara, _kN, _tYara, _tN] call _zf;
                private _zAcik = [_kAS, _kN, _tAS, _tN] call _zf;
                private _ozetH = format ["yara/olum: kontrol %1/%2, tedavi %3/%4 (z=%5) | acik secim: kontrol %6/%2, tedavi %7/%4 (z=%8)", _kYara, _kN, _tYara, _tN, _zYara toFixed 2, _kAS, _tAS, _zAcik toFixed 2];
                private _yeter = _kN >= 30 && {_tN >= 30};
                private _hukum = if (!_yeter) then {format ["VERI AZ (her kolda >= 30 secim gerekir; simdi kontrol %1 secim, tedavi %2 secim | %3)", _kN, _tN, _ozetH]} else {
                    if ((_kYara + _tYara) >= 10) then {
                        if (_zYara <= -1.64) then {format ["ISE YARIYOR (tedavide daha az yara / olum; %1)", _ozetH]} else {
                            if (_zYara >= 1.64) then {format ["YARAMIYOR (tedavide daha cok yara / olum; %1)", _ozetH]} else {format ["BELIRSIZ (yara / olum farki anlamli degil; %1)", _ozetH]}
                        }
                    } else {
                        if ((_kAS + _tAS) >= 8) then {
                            if (_zAcik <= -1.64) then {format ["ISE YARIYOR (yara verisi az: %1 olay; tedavide daha az acik secim; %2)", _kYara + _tYara, _ozetH]} else {
                                if (_zAcik >= 1.64) then {format ["YARAMIYOR (yara verisi az: %1 olay; tedavide daha cok acik secim; %2)", _kYara + _tYara, _ozetH]} else {format ["BELIRSIZ (yara verisi az: %1 olay; acik secim farki anlamli degil; %2)", _kYara + _tYara, _ozetH]}
                            }
                        } else {format ["VERI AZ (yara / olum %1 olay (>= 10 gerekir), acik secim %2 (>= 8 gerekir); %3)", _kYara + _tYara, _kAS + _tAS, _ozetH]}
                    }
                };
                // STABILITE: yeniden siper secimi % ve ort. yol (kontrol vs tedavi) -> 'ongoru stabilite / smoothluk / zaman kazandiriyor mu'
                private _kYol = (_acc getOrDefault ["K0_yol", 0]) + (_acc getOrDefault ["K1_yol", 0]);
                private _tYol = (_acc getOrDefault ["T0_yol", 0]) + (_acc getOrDefault ["T1_yol", 0]);
                private _kTk = (_acc getOrDefault ["K0_tekrar", 0]) + (_acc getOrDefault ["K1_tekrar", 0]);
                private _tTk = (_acc getOrDefault ["T0_tekrar", 0]) + (_acc getOrDefault ["T1_tekrar", 0]);
                private _kTkR = if (_kN > 0) then {100 * _kTk / _kN} else {-1};
                private _tTkR = if (_tN > 0) then {100 * _tTk / _tN} else {-1};
                private _kYolO = if (_kN > 0) then {_kYol / _kN} else {-1};
                private _tYolO = if (_tN > 0) then {_tYol / _tN} else {-1};
                private _kuN = _acc getOrDefault ["pr_kumeN", 0];
                if (_kuN > 0) then {
                    diag_log format ["[ONGORU-KUME] olasi siper kumesi (3 nokta, dusmanin 15 m'si): olcum %1 | dusman %2 sn sonra tahmin noktalarindan birine <= 8 m: %%%3 | 'oldugu yerde kalir' tabani (<= 8 m): %%%4 | not: kume noktalari dusmanin 15 m'sinde, bu yuzden durgun dusmanda iki oran birbirine yakin cikar; fark = siper degistiren dusmanin kume tarafindan yakalanmasi", _kuN, _acc getOrDefault ["pr_ongoruSure", 0], [_acc getOrDefault ["pr_kumeIsabet", 0], _kuN] call _oran, [_acc getOrDefault ["pr_kumeKaldi", 0], _kuN] call _oran];
                };
                diag_log format ["[ONGORU-STABILITE] kontrol n=%1: 12 sn'de yeniden siper secimi %%%2, ort. yol %3 m | tedavi n=%4: yeniden secim %%%5, ort. yol %6 m | FARK (tedavi - kontrol; negatif = ongoru daha stabil / az hareket): yeniden secim %7 puan, yol %8 m%9",
                    _kN, if (_kTkR >= 0) then {_kTkR toFixed 0} else {"-"}, if (_kYolO >= 0) then {_kYolO toFixed 1} else {"-"}, _tN, if (_tTkR >= 0) then {_tTkR toFixed 0} else {"-"}, if (_tYolO >= 0) then {_tYolO toFixed 1} else {"-"},
                    if (_kTkR >= 0 && {_tTkR >= 0}) then {(_tTkR - _kTkR) toFixed 0} else {"-"}, if (_kYolO >= 0 && {_tYolO >= 0}) then {(_tYolO - _kYolO) toFixed 1} else {"-"}, if (_yeter) then {""} else {" | VERI AZ"}];
                diag_log format ["[ONGORU-OLCUM] TAHMIN: olcum %1 | ileri senaryolu %2: ort hata %3 m vs 'yerinde kalir' tabani %4 m (ileri daha iyi %%%5) | dusman ort. hareket %6 m | yanal kayma >=12 derece %%%7, >=25 derece %%%8 || SONUC: %9 | %10 | %11 | %12 || TAHMIN GUCU (kontrolde ham>0 acik - ham=0 acik) %13 puan | TEDAVI ETKISI (tedavi - kontrol acik) %14 puan || HUKUM: %15",
                    _n, _s1N, ((_acc getOrDefault ["pr_errS1", 0]) / (_s1N max 1)) toFixed 1, ((_acc getOrDefault ["pr_errTaban", 0]) / (_s1N max 1)) toFixed 1, [_acc getOrDefault ["pr_s1Iyi", 0], _s1N] call _oran, ((_acc getOrDefault ["pr_hareket", 0]) / (_n max 1)) toFixed 1,
                    [_acc getOrDefault ["pr_kay12", 0], _n] call _oran, [_acc getOrDefault ["pr_kay25", 0], _n] call _oran,
                    ["K0"] call _grup, ["K1"] call _grup, ["T0"] call _grup, ["T1"] call _grup, _guc, _etki, _hukum];
            };
        };
    };
};
true
