#!/bin/bash
# gera-recado.sh — gera o áudio do recado UMA vez (sintetizador de voz) e converte para telefonia (8 kHz mono).
# Na hora da chamada não há IA nenhuma: o Asterisk só toca o arquivo.
# Uso: sons/gera-recado.sh ["texto"]   (padrão: RECADO_TEXTO do .env)
# Dica: escreva números por extenso ("cento e três") para a voz não ler dígito por dígito.
set -e
D=$(cd "$(dirname "$0")" && pwd)
[ -f "$D/../.env" ] && . "$D/../.env"
TXT=${1:-${RECADO_TEXTO:-"Entregas: deixe na portaria. Obrigado."}}
T=$(mktemp -d)
if command -v edge-tts >/dev/null; then        # voz neural (precisa de internet só para gerar)
  edge-tts --voice pt-BR-AntonioNeural --rate=-10% --text "$TXT" --write-media $T/recado.mp3
  ffmpeg -loglevel error -y -i $T/recado.mp3 -af "volume=1.6" -ar 8000 -ac 1 -c:a pcm_s16le "$D/entrega-portaria.wav"
else                                           # alternativa 100% local: Piper
  echo "$TXT" | /opt/voz/bin/piper -m /opt/voz/vozes/pt_BR-faber-medium.onnx -f $T/recado.wav
  sox $T/recado.wav -r 8000 -c 1 -b 16 "$D/entrega-portaria.wav"
fi
rm -rf $T; echo "ok: $D/entrega-portaria.wav"
