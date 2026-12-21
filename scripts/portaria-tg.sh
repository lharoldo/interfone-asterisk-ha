#!/bin/bash
# portaria-tg.sh — aviso no Telegram sobre o interfone.
# Uso (do dialplan e dos scripts): portaria-tg.sh <atendida|recado|kap|armado|desarmado|CANCEL|...> [detalhe]
# Credencial (TG_TOKEN/TG_CHAT) em /etc/interfone.env.
export TZ=${TZ:-America/Sao_Paulo}   # senão a hora sai em UTC
. /etc/interfone.env
case "$1" in
  atendida)  m="✅ [interfone] A portaria chamou e alguém atendeu em casa (${2}s de ligação).";;
  recado)    m="📦 [interfone] A portaria chamou (você fora de casa): atendi e toquei o recado de entrega por ${2}s até desligarem.";;
  kap)       m="⚠️ [interfone] O ATA travou ($2). Reiniciei sozinho; volta em ~1 min.";;
  armado)    m="📦 [interfone] Recado de entrega ARMADO: você está fora de casa. Se a portaria chamar, atendo no 1º toque e toco o recado.";;
  desarmado) m="🏠 [interfone] Recado de entrega desarmado: você chegou. A portaria volta a só tocar.";;
  CANCEL)    m="ℹ️ [interfone] A portaria chamou e desligou antes de alguém atender.";;
  *)         m="⚠️ [interfone] A portaria chamou ($1).";;
esac
# 3 tentativas + log (journalctl -t portaria-tg): um aviso perdido sem rastro já aconteceu
txt="$m $(date '+%H:%M')"
for i in 1 2 3; do
  r=$(curl -s -m 15 "https://api.telegram.org/bot${TG_TOKEN}/sendMessage" --data-urlencode "chat_id=${TG_CHAT}" --data-urlencode "text=$txt" 2>&1)
  echo "$r" | grep -q '"ok":true' && { logger -t portaria-tg "ok $1 (tentativa $i)"; exit 0; }
  sleep 10
done
logger -t portaria-tg "FALHOU $1: ${r:0:200}"
