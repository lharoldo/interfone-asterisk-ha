#!/bin/bash
# kap-fxo.sh — imprime o estado da linha FXO do KAP 311 (Conectada / Desconectada / Chamando / ?).
# A web do KAP exige um CheckString por página; o login é feito com curl e cookie temporário.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
. /etc/interfone.env; K=http://$KAP_HOST; J=$(mktemp)
CS=$(curl -s -m8 -c $J $K/index.asp | grep -o 'CheckString" value="[A-Z0-9]*' | head -1 | cut -d'"' -f3)
curl -s -m8 -b $J -c $J -o /dev/null -X POST $K/goform/websLogin --data-urlencode "CheckString=$CS" --data-urlencode "user_name=$KAP_USER" --data-urlencode "password=$KAP_PW"
s=$(curl -s -m8 -b $J $K/status/Status_Basic.asp | grep -o 'fxo1_stat\\">[^&]*' | sed 's/.*>//; s/^ *//; s/ *$//'); rm -f $J
echo "${s:-?}"
