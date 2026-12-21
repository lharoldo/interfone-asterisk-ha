#!/bin/bash
# recado-mqtt.sh — chave "Recado de entrega" do HA (MQTT) <-> AstDB casa/recado do Asterisk. Serviço systemd.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
. /etc/interfone.env
pub(){ mosquitto_pub -h "$MQTT_HOST" -u "$MQTT_USER" -P "$MQTT_PW" "$@"; }
# discovery: o HA passa a ver um switch "Recado de entrega"
pub -r -t homeassistant/switch/asterisk_recado/config -m '{"name":"Recado de entrega","unique_id":"asterisk_recado","object_id":"asterisk_recado","icon":"mdi:package-variant-closed","command_topic":"casa/asterisk/recado/set","state_topic":"casa/asterisk/recado","payload_on":"ON","payload_off":"OFF","device":{"identifiers":["asterisk_pbx"],"name":"Asterisk (PBX da casa)"}}'
mosquitto_sub -h "$MQTT_HOST" -u "$MQTT_USER" -P "$MQTT_PW" -t casa/asterisk/recado/set | while read -r m; do
  case "$m" in ON) v=1;; OFF) v=0;; *) continue;; esac
  old=$(asterisk -rx "database get casa recado" 2>/dev/null | awk '/Value:/{print $2}')
  asterisk -rx "database put casa recado $v" >/dev/null && pub -r -t casa/asterisk/recado -m "$m"
  # só avisa se o valor mudou
  [ "$old" != "$v" ] && { [ $v = 1 ] && /usr/local/bin/portaria-tg.sh armado || /usr/local/bin/portaria-tg.sh desarmado; }
  logger -t recado-mqtt "recado -> $m"
done
