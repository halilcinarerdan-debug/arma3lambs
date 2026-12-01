#include "script_component.hpp"
/*
 * Author: Cinar (ELITE fork)
 * SAKINLIK (v8.860; kullanici: 'cok hiperaktifler'; RPT 8434b299: durus degisimi birim basina dakikada ~7 (402 birim-dk, 2816 degisim), bilinen dusman varken askerlerin %35'i hareketli, siper mikro / korku / yat-kalk katmanlari birbirinden bagimsiz sik tetikleniyordu):
 * CBA lambs_danger_sakinlik (0-1; 0 = eski davranis) TEK hiperaktiflik freni: kendi baslattigi yer / duruş degisiminden sonraki bekleme surelerini (durusDisiplin, durusAkici penceresi + kilidi, siperMikro bekleme / kapali suresi,
 * korku siper / refleks tekrar araligi, atis yonu bakis) birlikte uzatir. Hayatta kalma (isabet, yakin mermi, es zamanli bomba) KAPATILMAZ: yalniz tekrar araliklari uzar.
 * Arguments: None
 * Return Value: Sakinlik 0-1 <NUMBER>
 * Public: No
*/
(((missionNamespace getVariable ["lambs_danger_sakinlik", 0]) max 0) min 1)
