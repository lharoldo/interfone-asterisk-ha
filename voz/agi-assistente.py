#!/opt/voz/bin/python
# agi-assistente.py — ramal 200: conversa por voz com um assistente LLM.
# Loop: grava (para em 2 s de silêncio) -> Whisper (stt-server.py) -> ssh na ponte assistente-voz -> Piper pt-BR -> toca.
import sys, os, subprocess, urllib.request, re, signal
signal.signal(signal.SIGHUP, signal.SIG_IGN)

def le_env(caminho="/etc/interfone.env"):
    """Lê KEY=valor do arquivo de configuração (o mesmo dos scripts shell)."""
    cfg = {}
    try:
        for linha in open(caminho, encoding="utf-8"):
            linha = linha.split("#", 1)[0].strip()
            if "=" in linha:
                k, v = linha.split("=", 1); cfg[k.strip()] = v.strip().strip('"')
    except OSError:
        pass
    return cfg

ALVO = le_env().get("ASSISTENTE_SSH", "")

def agi(cmd):
    try:
        sys.stdout.write(cmd + "\n"); sys.stdout.flush()
        r = sys.stdin.readline().strip()
    except Exception:
        sys.exit(0)
    if not r or r.startswith(("HANGUP", "511")) or "result=-1" in r or "hangup" in r.lower():
        sys.exit(0)   # ligação encerrada: parar (sem isso ele repetia "não ouvi" 20 vezes)
    return r

# cabeçalho AGI
env = {}
while True:
    l = sys.stdin.readline().strip()
    if not l: break
    k, _, v = l.partition(": "); env[k] = v
uid = re.sub(r"[^a-zA-Z0-9.-]", "", env.get("agi_uniqueid", "x"))
D = "/tmp/voz"; os.makedirs(D, exist_ok=True)

def fala(txt, nome):
    raw, out = f"{D}/{nome}-raw.wav", f"{D}/{nome}.wav"
    subprocess.run(["/opt/voz/bin/piper", "-m", "/opt/voz/vozes/pt_BR-faber-medium.onnx", "-f", raw], input=txt.encode(), capture_output=True)
    subprocess.run(["sox", raw, "-r", "8000", "-c", "1", "-b", "16", out], capture_output=True)   # 8 kHz mono = telefonia
    agi(f'STREAM FILE {D}/{nome} ""')

fala("Olá, aqui é o assistente. Fale depois do bip e faça uma pausa quando terminar.", f"{uid}-oi")
for n in range(20):
    rec = f"{D}/{uid}-p{n}"
    agi(f"RECORD FILE {rec} wav # 12000 BEEP s=2")
    subprocess.run(["sox", rec + ".wav", "-r", "16000", f"{rec}-16.wav"], capture_output=True)
    try:
        q = urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:5005", data=(rec + "-16.wav").encode()), timeout=60).read().decode().strip()
    except Exception:
        q = ""
    if len(q) < 2:
        fala("Não ouvi nada. Pode repetir?", f"{uid}-r{n}"); continue
    if re.search(r"\b(tchau|até mais|encerrar a ligação|pode desligar a ligação)\b", q.lower()):
        fala("Tchau!", f"{uid}-fim"); break
    agi('STREAM FILE /opt/voz/sons/pensando ""')
    try:
        # a chave SSH do usuário asterisk só pode rodar assistente-voz (command= forçado no authorized_keys)
        r = subprocess.run(["ssh", "-o", "BatchMode=yes", ALVO, uid], input=q.encode(), capture_output=True, timeout=120).stdout.decode().strip()
    except Exception:
        r = ""
    fala(r or "Desculpe, não consegui responder agora.", f"{uid}-r{n}")
agi("HANGUP")
