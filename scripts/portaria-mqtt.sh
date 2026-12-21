#!/bin/bash
# portaria-mqtt.sh — avisa o HA na hora que a portaria toca (binary_sensor "Portaria tocando", volta a OFF sozinho em 60 s).
# Chamado pelo dialplan [portaria]. Útil para acender um painel/tela.
. /etc/interfone.env
pub(){ mosquitto_pub -h "$MQTT_HOST" -u "$MQTT_USER" -P "$MQTT_PW" "$@"; }
pub -r -t homeassistant/binary_sensor/portaria_tocando/config -m '{"name":"Portaria tocando","unique_id":"portaria_tocando","object_id":"portaria_tocando","state_topic":"casa/asterisk/portaria_tocando","payload_on":"ON","payload_off":"OFF","off_delay":60,"device_class":"sound","icon":"mdi:doorbell","device":{"identifiers":["asterisk_pbx"],"name":"Asterisk (PBX da casa)"}}'
# cada toque = borda nova (OFF->ON); senão um 2º toque dentro dos 60 s não reacende o painel
[ "${1:-ON}" = ON ] && pub -t casa/asterisk/portaria_tocando -m OFF
pub -t casa/asterisk/portaria_tocando -m "${1:-ON}"
