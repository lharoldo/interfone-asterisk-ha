#!/bin/bash
# instala.sh — aplica a configuração do PBX no servidor do Asterisk (rodar como root).
# Pré-requisitos: Asterisk 22 instalado, mosquitto-clients, curl, openssl, sox.
# Gera certificado TLS e senhas SIP se ainda não existirem.
set -e
D=$(cd "$(dirname "$0")" && pwd)
command -v curl >/dev/null || apt-get install -y -qq curl          # sem curl o aviso do Telegram falha calado
command -v mosquitto_pub >/dev/null || apt-get install -y -qq mosquitto-clients

# --- configuração local (.env -> /etc/interfone.env) ---
[ -f "$D/.env" ] && install -m 640 -o root -g asterisk "$D/.env" /etc/interfone.env
[ -f /etc/interfone.env ] || { echo "crie o .env a partir do .env.example"; exit 1; }
. /etc/interfone.env

# --- Asterisk ---
for f in pjsip.conf extensions.conf rtp.conf http.conf modules.conf dsp.conf; do install -m 640 "$D/asterisk/$f" /etc/asterisk/$f; done
install -m 640 "$D/voz/extensions-200.conf" /etc/asterisk/extensions-200.conf
mkdir -p /etc/asterisk/keys
[ -f /etc/asterisk/keys/asterisk.crt ] || openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$ASTERISK_IP" \
  -addext "subjectAltName=IP:$ASTERISK_IP,DNS:asterisk" -keyout /etc/asterisk/keys/asterisk.key -out /etc/asterisk/keys/asterisk.crt 2>/dev/null
# senhas SIP aleatórias, geradas só no servidor (fora do git). Use-as no Linphone e no KAP.
if [ ! -f /etc/asterisk/pjsip_auth.conf ]; then
  for r in 101 102 103 104 300 310; do p=$(openssl rand -hex 6)
    printf "[%s-auth]\ntype=auth\nauth_type=userpass\nusername=%s\npassword=%s\n\n" $r $r $p >> /etc/asterisk/pjsip_auth.conf; done
  chmod 640 /etc/asterisk/pjsip_auth.conf
fi

# --- scripts ---
for s in portaria-tg.sh portaria-mqtt.sh recado-mqtt.sh asterisk-ha.sh kap-fxo.sh kap-reinicia.sh kap-backup.sh; do
  install -m 755 "$D/scripts/$s" /usr/local/bin/$s; done
echo "* * * * * root /usr/local/bin/asterisk-ha.sh >/dev/null 2>&1" > /etc/cron.d/asterisk-ha
echo "30 4 * * 0 root /usr/local/bin/kap-backup.sh >/dev/null 2>&1" > /etc/cron.d/kap-backup

# --- áudio do recado ---
mkdir -p /opt/voz/sons
[ -f "$D/sons/entrega-portaria.wav" ] || "$D/sons/gera-recado.sh"
install -m 644 "$D/sons/entrega-portaria.wav" /opt/voz/sons/entrega-portaria.wav

# --- chave do recado (HA/MQTT -> AstDB casa/recado) ---
install -m 644 "$D/systemd/recado-mqtt.service" /etc/systemd/system/recado-mqtt.service

# --- voz (ramal 200) — opcional: precisa de /opt/voz com venv Python, faster-whisper e Piper ---
if [ -x /opt/voz/bin/python ]; then
  install -m 755 "$D/voz/agi-assistente.py" /opt/voz/agi-assistente.py
  install -m 755 "$D/voz/stt-server.py" /opt/voz/stt-server.py
  install -m 644 "$D/systemd/voz-stt.service" /etc/systemd/system/voz-stt.service
  mkdir -p /tmp/voz; chown asterisk:asterisk /tmp/voz
  fala(){ [ -f "/opt/voz/sons/$2.wav" ] || { echo "$1" | /opt/voz/bin/piper -m /opt/voz/vozes/pt_BR-faber-medium.onnx -f /tmp/p.wav >/dev/null 2>&1
          sox /tmp/p.wav -r 8000 -c 1 -b 16 "/opt/voz/sons/$2.wav"; }; }
  fala "Deixa eu ver." pensando
  fala "Este ramal só atende os moradores." so-moradores
fi

chown -R asterisk:asterisk /etc/asterisk 2>/dev/null || true
systemctl daemon-reload
systemctl enable --now recado-mqtt >/dev/null 2>&1; systemctl restart recado-mqtt
[ -f /etc/systemd/system/voz-stt.service ] && { systemctl enable --now voz-stt >/dev/null 2>&1; systemctl restart voz-stt; }
systemctl restart asterisk
echo "ok — senhas SIP em /etc/asterisk/pjsip_auth.conf"
