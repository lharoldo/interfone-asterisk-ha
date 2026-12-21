#!/bin/bash
# asterisk-ha.sh — estado do Asterisk, dos ramais e do ATA -> MQTT (com discovery do Home Assistant).
# Cron 1/min no servidor do Asterisk. Configuração em /etc/interfone.env.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin   # cron não tem /usr/sbin (asterisk)
. /etc/interfone.env
pub(){ mosquitto_pub -h "$MQTT_HOST" -u "$MQTT_USER" -P "$MQTT_PW" "$@"; }
DEV='"device":{"identifiers":["asterisk_pbx"],"name":"Asterisk (PBX da casa)","manufacturer":"Asterisk","model":"Asterisk 22 LTS"}'
DEVK='"device":{"identifiers":["kap311"],"name":"KAP 311 (interfone)","manufacturer":"Khomp","model":"KAP 311","via_device":"asterisk_pbx"}'
disc(){ # tipo id nome extra device
  pub -r -t "homeassistant/$1/$2/config" -m "{\"name\":\"$3\",\"unique_id\":\"$2\",\"object_id\":\"$2\",\"state_topic\":\"casa/asterisk/$2\",\"expire_after\":180,$4,$5}"; }
CON='"device_class":"connectivity","payload_on":"ON","payload_off":"OFF"'
# Asterisk no ar?
if asterisk -rx "core show uptime" >/dev/null 2>&1; then A=ON; else A=OFF; fi
disc binary_sensor asterisk_no_ar "No ar" "$CON" "$DEV"; pub -t casa/asterisk/asterisk_no_ar -m $A
# chamadas ativas
N=$(asterisk -rx "core show channels count" 2>/dev/null | awk '/active call/{print $1}'); N=${N:-0}
disc sensor asterisk_chamadas "Chamadas ativas" '"icon":"mdi:phone-in-talk","state_class":"measurement"' "$DEV"; pub -t casa/asterisk/asterisk_chamadas -m "$N"
# ramais registrados
C=$(asterisk -rx "pjsip show contacts" 2>/dev/null)
for r in 101:Celular 102:Painel 103:WebRTC 300:"Interfone (ATA)"; do
  n=${r%%:*}; nome=${r#*:}
  echo "$C" | grep -qE "Contact: +$n/.* (Avail|NonQual)" && s=ON || s=OFF
  dv="$DEV"; [ "$n" = 300 ] && dv="$DEVK"
  disc binary_sensor ramal_$n "Ramal $n $nome" "$CON" "$dv"; pub -t casa/asterisk/ramal_$n -m $s
done
# ATA responde na rede?
ping -c1 -W2 "$KAP_HOST" >/dev/null 2>&1 && k=ON || k=OFF
disc binary_sensor kap311_rede "Na rede" "$CON" "$DEVK"; pub -t casa/asterisk/kap311_rede -m $k
# chave do recado (AstDB casa/recado) -> estado no HA
rv=$(asterisk -rx "database get casa recado" 2>/dev/null | awk '/Value:/{print $2}')
[ "$rv" = 1 ] && pub -r -t casa/asterisk/recado -m ON || pub -r -t casa/asterisk/recado -m OFF
# linha da portaria ligada na FXO? (a cada 5 min, para não sobrecarregar a web do ATA)
if [ -n "$FORCAR" ] || [ $(( 10#$(date +%M) % 5 )) -eq 0 ]; then
  f=$(/usr/local/bin/kap-fxo.sh 2>/dev/null); case "$f" in Desconectada) l=OFF;; Conectada|Chamando) l=ON;; *) l="";; esac
  pub -r -t homeassistant/binary_sensor/kap311_linha/config -m "{\"name\":\"Linha da portaria\",\"unique_id\":\"kap311_linha\",\"object_id\":\"kap311_linha\",\"state_topic\":\"casa/asterisk/kap311_linha\",\"expire_after\":900,$CON,$DEVK}"
  [ -n "$l" ] && pub -r -t casa/asterisk/kap311_linha -m $l
fi
