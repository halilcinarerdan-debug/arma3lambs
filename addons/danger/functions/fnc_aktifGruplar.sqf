#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * AKTIF GRUPLAR (v8.931; kullanici: cache sistemleri ile uyum): allGroups'un cache uyumlu hali. Bir grup, uyelerinden EN AZ BIRI simulasyonu acik ve gizli degilse aktiftir.
 * Bos gruplar (uyesi olmayan) listede KALIR (eski davranis; bos grup temizligi bozulmasin). Tum uyeleri cache edilmis grup (simulasyonu kapali / gizli) listeden CIKAR.
 * Sonuc ayni kare icinde onbelleklenir (diag_frameno). CBA lambs_danger_cacheUyum kapaliysa dogrudan allGroups doner.
 *
 * Arguments: None
 * Return Value: aktif gruplar <ARRAY of GROUP>
 * Public: No
*/

if !(missionNamespace getVariable ["lambs_danger_cacheUyum", true]) exitWith { allGroups };
private _kare = diag_frameno;
if ((missionNamespace getVariable [QGVAR(aktifGrupKare), -1]) isEqualTo _kare) exitWith { +(missionNamespace getVariable [QGVAR(aktifGrupListe), []]) };
private _aktif = allGroups select {
    private _u = units _x;
    (_u isEqualTo []) || {(_u findIf { simulationEnabled _x && {!isObjectHidden _x} }) >= 0}
};
missionNamespace setVariable [QGVAR(aktifGrupKare), _kare];
missionNamespace setVariable [QGVAR(aktifGrupListe), _aktif];
+_aktif
