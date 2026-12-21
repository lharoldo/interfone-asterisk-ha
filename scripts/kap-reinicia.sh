#!/bin/bash
# kap-reinicia.sh — reinicia o KAP 311 pela web (destrava a FXO quando ela fica gerando chamadas fantasmas
# ou perde o registro SIP). Uso: kap-reinicia.sh [motivo]
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin TZ=${TZ:-America/Sao_Paulo}
. /etc/interfone.env; K=http://$KAP_HOST; J=$(mktemp)
# trava de 5 min: não reiniciar em sequência
L=/tmp/kap-reinicia.lock; [ -f $L ] && [ $(( $(date +%s) - $(stat -c %Y $L) )) -lt 300 ] && exit 0; touch $L
CS=$(curl -s -m10 -c $J $K/index.asp | grep -o 'CheckString" value="[A-Z0-9]*' | head -1 | cut -d'"' -f3)
curl -s -m10 -b $J -c $J -o /dev/null -X POST $K/goform/websLogin --data-urlencode "CheckString=$CS" --data-urlencode "user_name=$KAP_USER" --data-urlencode "password=$KAP_PW" --data "forcelogout=1"
curl -s -m10 -b $J -o /dev/null $K/reboot.asp; rm -f $J
logger -t kap-reinicia "reiniciei o KAP: ${1:-manual}"
[ -x /usr/local/bin/portaria-tg.sh ] && /usr/local/bin/portaria-tg.sh kap "${1:-manual}"
