#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * AKTIF BIRIMLER (v8.931; kullanici: 'botlari cacheleyen sistemlerde oyun cokmesin, cache sistemleri ile uyumlu olsun'): allUnits'in cache uyumlu hali.
 * Cache sistemleri (ALiVE profil, ZBE cache, dinamik simulasyon, mission scriptleri) uzaktaki AI'yi simulasyonu kapali (enableSimulation / dynamicSimulation) ya da gizli (hideObject) birakir.
 * Bu birimlere komut vermek (doMove, setUnitPos, selectWeapon, setVariable yayini) bosuna CPU ve ag yuku, bazi cache modlarinda da gecis sirasinda celiskidir. Izleyiciler bu fonksiyonu kullanir.
 * Sonuc ayni kare icinde onbelleklenir (diag_frameno): ayni karede cok sayida izleyici cagirsa da liste bir kez uretilir; kareler arasi bayat liste YOKTUR.
 * CBA lambs_danger_cacheUyum (varsayilan ACIK). Kapali ya da hata durumunda dogrudan allUnits doner (eski davranis).
 * Log: [CACHE-UYUM] (5 dk'da bir en cok, yalniz cache edilmis birim varken).
 *
 * Arguments: None
 * Return Value: simulasyonu acik ve gizli olmayan birimler <ARRAY of OBJECT>
 * Public: No
*/

if !(missionNamespace getVariable ["lambs_danger_cacheUyum", true]) exitWith { allUnits };
private _kare = diag_frameno;
if ((missionNamespace getVariable [QGVAR(aktifBirimKare), -1]) isEqualTo _kare) exitWith { +(missionNamespace getVariable [QGVAR(aktifBirimListe), []]) };
private _hepsi = allUnits;
private _aktif = _hepsi select { simulationEnabled _x && {!isObjectHidden _x} };
missionNamespace setVariable [QGVAR(aktifBirimKare), _kare];
missionNamespace setVariable [QGVAR(aktifBirimListe), _aktif];
if ((count _aktif) < (count _hepsi) && {time > (missionNamespace getVariable [QGVAR(cacheLogT), 0])}) then {
    missionNamespace setVariable [QGVAR(cacheLogT), time + 300];
    diag_log format ["[CACHE-UYUM] birim: %1 toplam, %2 aktif; %3 birim simulasyonu kapali ya da gizli (cache / dinamik simulasyon) -> izleyiciler atliyor", count _hepsi, count _aktif, (count _hepsi) - (count _aktif)];
};
+_aktif
