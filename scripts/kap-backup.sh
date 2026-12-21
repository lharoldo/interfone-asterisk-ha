#!/bin/bash
# kap-backup.sh — guarda a configuração do KAP 311. O arquivo contém as senhas SIP:
# fica em /root/kap-backup (700/600), guarda 8 cópias e NÃO vai para o git. Cron semanal.
# Restaurar: web do KAP › Administração › Configuração › enviar o arquivo.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
. /etc/interfone.env; K=http://$KAP_HOST; J=$(mktemp); D=/root/kap-backup; mkdir -p $D; chmod 700 $D
CS=$(curl -s -m10 -c $J $K/index.asp | grep -o 'CheckString" value="[A-Z0-9]*' | head -1 | cut -d'"' -f3)
curl -s -m10 -b $J -c $J -o /dev/null -X POST $K/goform/websLogin --data-urlencode "CheckString=$CS" --data-urlencode "user_name=$KAP_USER" --data-urlencode "password=$KAP_PW" --data "forcelogout=1"
CS=$(curl -s -m10 -b $J $K/adm/management.asp | grep -o 'CheckString" value="[A-Z0-9]*' | head -1 | cut -d'"' -f3)
F=$D/kap311-$(date +%F).cfg; curl -s -m20 -b $J -X POST $K/goform/down_cfg_file --data "CheckString=$CS" -o $F; rm -f $J
# confere se o arquivo baixado é mesmo a config (aponta para o nosso Asterisk) antes de girar as cópias
grep -q "DBID_SIP_TRUNK_SERVER=$ASTERISK_IP" $F && chmod 600 $F && ls -t $D/kap311-*.cfg | tail -n +9 | xargs -r rm -f && echo "ok $F" || { rm -f $F; echo "falhou"; exit 1; }
