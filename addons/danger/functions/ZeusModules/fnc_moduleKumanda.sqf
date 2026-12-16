#include "script_component.hpp"

// ELITE fork (v8.33; v8.179: adi "Koordinasyon" - HQ / US NOKTASI degil, gruplar arasi telsiz agi: kanat / destek atesi; HQ / US icin "ELITE HQ / US Kur"): "ELITE Koordinasyon" Zeus modulu (LAMBS Danger kategorisi).
// Yerlestirilince secenek penceresi acilir; Tamam = kumanda aktif (lambs_danger_hqAktif, herkese yayinlanir). Kumanda baska hicbir yolla acilmaz.
// Ayni modul tekrar yerlestirilip "Kumanda aktif" kapatilirsa kumanda durur.

params ["_logic", "", "_activated"];

if (_activated && local _logic) then {
    private _tip = {
        params ["_ad", "_varsayilan"];
        missionNamespace getVariable [_ad, _varsayilan]
    };

    [
        "ELITE Koordinasyon (gruplar arasi telsiz agi)",
        [
            ["Kumanda aktif", "BOOLEAN", "Kapali: kumanda hicbir sey yapmaz. Acik: gruplar arasi koordinasyon calisir (asagidaki secenekler).", true, ""],
            ["Istihbarat paylasimi (temkinli)", "BOOLEAN", "Bir grubun gordugu dusman telsiz menzilindeki diger gruplara GECIKMELI ve belirsiz bildirilir. Temkinli: alan grup yalniz o yone dikkat eder (AWARE), kendi basina hucum / kanat baslatmaz.", ["lambs_danger_hqIstihbaratV1", true] call _tip, ""],
            ["Kanat manevrasi (sabitle + kusat)", "BOOLEAN", "Temasta sabit bir gruba ikinci grup dusmanin kanadindan hucum eder; yeterli grup varsa cift kusatma.", ["lambs_danger_hqKanatV1", true] call _tip, ""],
            ["LAMBS dynamic reinforcement'i kapat", "BOOLEAN", "Acik: LAMBS'in kendi takviye sistemi (bayrakli tum gruplar ayni anda kosar) kapatilir; takviyeyi yalniz kumanda yapar.", ["lambs_danger_hqUpstreamKapat", true] call _tip, ""]
        ],
        {
            params ["_data", "_args"];
            _args params ["_logic"];
            _data params ["_aktif", "_ist", "_kan", "_upKapat"];
            missionNamespace setVariable ["lambs_danger_hqAktif", _aktif, true];
            missionNamespace setVariable ["lambs_danger_hqIstihbaratV1", _ist, true];
            missionNamespace setVariable ["lambs_danger_hqKanatV1", _kan, true];
            missionNamespace setVariable ["lambs_danger_hqUpstreamKapat", _upKapat, true];
            diag_log format ["[HQ-MODUL] kumanda %1 | istihbarat:%2 kanat:%3 | LAMBS reinforcement kapat:%4", ["KAPALI", "AKTIF"] select _aktif, _ist, _kan, _upKapat];
            deleteVehicle _logic;
        }, {
            params ["_logic"];
            deleteVehicle _logic;
        }, {
            params ["_logic"];
            deleteVehicle _logic;
        }, [_logic]
    ] call EFUNC(main,showDialog);
};
