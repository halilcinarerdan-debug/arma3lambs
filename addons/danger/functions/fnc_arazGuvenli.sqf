#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * ARAZI GUVENCESI (v8.862; kullanici: 'raycaste fazla guvenmemek lazim cunku kucuk bir tepe duz acikliga cekebiliyor' + 'hafif aci degistirince aciga cikiyorlar'; RPT 383adfe6: hareketsiz askerin %68-72'si 'uzak engel (arazi)' ile KORUNAKLI sayildi ama %25'i yatsa bile gorunur):
 * TEK isin (dusman gozu -> asker) arazi tarafindan kesiliyorsa asker 'gizli' sayiliyordu; kucuk bir tumsek / kot farki yalniz O isini keser, dusman birkac metre yana kayinca (hafif aci degisimi) ya da asker 1-2 m oynayinca duz acikliga cikar.
 * Bu fonksiyon arazi ortusunu DAYANIKLILIK testinden gecirir: (1) merkez isin kapali; (2) dusman konumu hat dik yonde +- (mesafe x tan(aci)) m (en az 5, en cok 45 m) kaydirilinca (goz yuksekligi korunur) iki yan isin da kapali; (3) asker dusmana dogru 1.5 m ilerlese bile kapali (derinlik: tepenin sirtindan en az 1.5 m geride).
 * CBA lambs_danger_araziGuvenAci (0-20 derece; 0 = yalniz merkez isin = eski davranis; onerilen 6). Mesafe < 8 m: yalniz merkez isin.
 * Arguments: 0: Dusman goz konumu <ARRAY ASL>; 1: Asker zemin konumu <ARRAY ASL>; 2: Duruş yuksekligi (0.4 yat / 1.0 comel / 1.7 ayakta) <NUMBER>
 * Return Value: Arazi ortusu dayanikli mi <BOOL> (false = gorunur YA DA kirilgan)
 * Public: No
*/
params [["_eASL", [0, 0, 0], [[]]], ["_pASL", [0, 0, 0], [[]]], ["_h", 0.4, [0]]];
private _hedef = _pASL vectorAdd [0, 0, _h];
if !(terrainIntersectASL [_eASL, _hedef]) exitWith {false};
private _aci = ((missionNamespace getVariable ["lambs_danger_araziGuvenAci", 0]) max 0) min 20;
if (_aci <= 0) exitWith {true};
private _dx = (_pASL select 0) - (_eASL select 0);
private _dy = (_pASL select 1) - (_eASL select 1);
private _dist = sqrt ((_dx * _dx) + (_dy * _dy));
if (_dist < 8) exitWith {true};
private _ux = _dx / _dist;
private _uy = _dy / _dist;
private _yan = (((_dist * (tan _aci)) max 5) min 45);
private _eh = ((_eASL select 2) - (getTerrainHeightASL [_eASL select 0, _eASL select 1])) max 0.5;
private _ok = true;
{
    private _qx = (_eASL select 0) - (_uy * _x);
    private _qy = (_eASL select 1) + (_ux * _x);
    private _q = [_qx, _qy, (getTerrainHeightASL [_qx, _qy]) + _eh];
    if !(terrainIntersectASL [_q, _hedef]) exitWith { _ok = false; };
} forEach [_yan, -_yan];
if (!_ok) exitWith {false};
private _fx = (_pASL select 0) - (_ux * 1.5);
private _fy = (_pASL select 1) - (_uy * 1.5);
terrainIntersectASL [_eASL, [_fx, _fy, (getTerrainHeightASL [_fx, _fy]) + _h]]
