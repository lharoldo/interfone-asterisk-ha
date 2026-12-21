# Interfone do prédio no celular, com recado automático de entrega

Asterisk + ATA FXO + Home Assistant: o interfone analógico do apartamento passa a tocar no celular e, quando
não há ninguém em casa, o próprio sistema atende a portaria e toca um recado gravado para o entregador.

> Projeto pessoal de homelab, em produção desde novembro de 2026, testado com chamadas reais da portaria
> e do porteiro eletrônico da rua. Não há IA no caminho do interfone: são regras fixas (Home Assistant +
> plano de discagem do Asterisk + um áudio gravado). Funciona sem internet; a internet só é usada pelo
> aviso do Telegram.

## O problema

Encomenda perdida. O entregador chama o apartamento pelo interfone, ninguém atende e ele vai embora.
A central do prédio é analógica (uma porta de ramal por apartamento) e não tem nenhuma integração.

## O resultado

| Situação | O que acontece |
|---|---|
| Morador **em casa** | A portaria chama. Tocam o telefone analógico, o painel da sala e o celular, por 40 s. |
| **Fora há 30 min ou mais** | A portaria chama. O Asterisk **atende no primeiro toque** e repete o recado (*"Entregas: deixe na portaria. Obrigado."*) até o entregador desligar (máx. 3 min). Depois chega um aviso no Telegram. |
| Saiu de casa | 30 min depois o Telegram avisa: 📦 *recado ARMADO*. |
| Chegou | O Telegram avisa: 🏠 *recado desarmado*. |
| Painel do HA | Sensores de Asterisk no ar, ramais registrados, ATA na rede, linha da portaria e "Portaria tocando". |

Extra: o **ramal 200** conversa por voz com um assistente LLM (Whisper local → assistente → Piper pt-BR),
para consultar e comandar a casa pelo telefone.

## Arquitetura

```mermaid
flowchart TD
    rua[Porteiro eletrônico da rua] --> central
    portaria[Portaria interna] --> central
    central["Central de interfone do prédio<br/>(Intelbras Comunic 48)"] -- "par telefônico do apartamento<br/>(linha analógica)" --> fxo

    subgraph ata["ATA Khomp KAP 311"]
        fxo["FXO → SIP trunk<br/>ramal 310 'Portaria'"]
        fxs["FXS → ramal 300<br/>telefone analógico"]
    end

    fxo -- "SIP UDP 5060" --> ast
    fxs -- SIP --> ast

    subgraph srv["Servidor Linux (LXC Debian)"]
        ast["Asterisk 22<br/>contexto [portaria]<br/>AstDB casa/recado"]
        rec["recado-mqtt.sh<br/>(systemd)"]
        st["asterisk-ha.sh<br/>(cron 1/min)"]
        rec -- "database put" --> ast
        st -- "asterisk -rx" --> ast
    end

    ast -- SIP --> c1["101 celular<br/>(Linphone)"]
    ast -- SIP --> c2["102 painel da sala<br/>(Linphone)"]
    ast -- "WSS 8089" --> web["103 WebRTC"]
    ast -- "curl" --> tg["Telegram<br/>(avisos)"]

    ha["Home Assistant<br/>presença Wi-Fi + GPS"] -- "switch 'Recado de entrega'" --> mqtt[(Mosquitto)]
    mqtt -- "casa/asterisk/recado/set" --> rec
    st -- "discovery + estados" --> mqtt
    mqtt --> ha
```

## Hardware

| Peça | Modelo usado | Observação |
|---|---|---|
| Central do prédio | Intelbras **Comunic 48** | Não é alterada. Ela só vê o apartamento como um telefone comum. |
| ATA | Khomp **KAP 311** (1 FXO + 1 FXS + 2 LAN) | Firmware V3.21. Qualquer ATA com FXO serve; os nomes dos campos mudam. |
| Servidor | Contêiner LXC Debian no Proxmox | Asterisk 22 LTS compilado do fonte (o Debian 13 não tem pacote). |
| Automação | Home Assistant + Mosquitto | Presença e a chave do recado. |
| Telefones | Celulares Android com **Linphone** | Um celular antigo vira painel fixo na sala. |
| Energia | Fonte 12 V / 1 A do ATA no nobreak | Sem o ATA, o apartamento fica sem interfone. |

Cabos: RJ11 do ponto do interfone até a porta **Line/FXO** do ATA; telefone analógico (opcional) na **Phone/FXS**.

## Plano de ramais

| Ramal | Uso |
|---|---|
| 101 | Celular principal |
| 102 | Painel da sala (celular antigo) |
| 103 | WebRTC (navegador / HA), WSS :8089 |
| 104 | Reserva |
| 300 | FXS do ATA (telefone analógico) |
| 310 | FXO do ATA (linha da portaria) → contexto `[portaria]` |
| 8 / 8+nº | Pegar a linha do prédio / discar um número na central |
| 9 | Toca todos |
| 200 | Assistente LLM por voz (só 101 e 102) |
| 600 | Teste de eco |
| 700 | Ouvir o recado |

## Estrutura do repositório

```
asterisk/        pjsip.conf, extensions.conf e demais configs do Asterisk
scripts/         portaria-tg.sh (Telegram), portaria-mqtt.sh, recado-mqtt.sh, asterisk-ha.sh,
                 kap-fxo.sh, kap-reinicia.sh, kap-backup.sh (web do ATA)
systemd/         recado-mqtt.service, voz-stt.service
homeassistant/   automacoes.yaml (arma/desarma o recado)
sons/            gera-recado.sh (o .wav é gerado localmente e não vai para o git)
voz/             ramal 200: AGI, servidor Whisper, ponte para o assistente, ha-voz, diretrizes
instala.sh       instala tudo no servidor do Asterisk
.env.example     modelo da configuração local (IPs, MQTT, Telegram, senha do ATA)
```

## Instalação

1. **Rede.** Ligue o ATA na mesma rede (VLAN) do Asterisk e reserve um IP fixo no DHCP.
   Em OpenWrt, ao mudar a VLAN de uma porta, aplique com `uci commit network && ubus call network reload`:
   mudar só ao vivo (`bridge vlan add`) não basta, o `netifd` devolve a porta à VLAN antiga quando o cabo conecta.
2. **Asterisk.** Instale o Asterisk 22, `mosquitto-clients`, `curl`, `sox` e `openssl` no servidor.
3. **Configuração.** Copie `.env.example` para `.env` e preencha (IPs, usuário MQTT próprio, bot do Telegram,
   senha do ATA, texto do recado).
4. **Áudio.** `sons/gera-recado.sh` (usa `edge-tts` + `ffmpeg`, ou Piper se não houver `edge-tts`).
5. **Instalar.** `sudo ./instala.sh`. Ele copia as configs, gera o certificado TLS, gera senhas SIP
   aleatórias em `/etc/asterisk/pjsip_auth.conf`, instala os scripts, o cron e os serviços.
6. **ATA** (próxima seção) com as senhas dos ramais 300 e 310.
7. **Celulares.** Linphone com os ramais 101/102 (senhas do `pjsip_auth.conf`).
8. **Home Assistant.** O switch e os sensores aparecem sozinhos (MQTT discovery). Importe
   `homeassistant/automacoes.yaml` trocando os `device_tracker` pelos seus.

### Configuração do KAP 311

A página do KAP é montada em JavaScript; mandar formulários "às cegas" com `curl` pode apagar outros campos.
Configure pelo navegador (ou com Playwright) e confira campo por campo.

1. Entre na web do ATA e **troque a senha de fábrica** (e atualize `KAP_PW` no `.env`).
2. Aparelho já usado: *Administração › Restaurar padrão de fábrica **sem WAN*** (zera tudo menos a rede).
3. **FXS › Linha 1:** *Endereço do Servidor* **e** *Endereço Outbound Server* = IP do Asterisk
   (só o Outbound não basta: ele tenta registrar em `0.0.0.0`). Número/Conta `300`, senha do `300-auth`.
   Em *Status* deve aparecer "Registrado 300".
4. **FXO › SIP Trunk:** registro habilitado, servidor = IP do Asterisk, porta 5060, Número/Conta `310`, senha do `310-auth`.
5. **FXO › Roteamento:**

   | Nome | Origem | Destino | Prefixo | Alterar número |
   |---|---|---|---|---|
   | portaria-in | FXO1 | sip_trunk1 | `x.` | `interfone` |
   | casa-out | sip_trunk1 | FXO1 | — | — |

6. **FXO › Porta FXO:** tom `Brasil`, impedância `600 Ohms`, **identificação de chamada = Não**,
   **tensão de ring = 21 V** (ver lições abaixo).
7. Opcional: portas LAN do KAP em **bridge** (*Rede › WAN › Nova Conexão*, serviço `INTERNET`, modo `Bridge`)
   para usá-las como switch de emergência.
8. Reinicie e confira: Linha 1 *Registrado 300*, SIP Trunk 1 registrado, FXO 1 *Conectada*.

## Como funciona o recado automático

1. O Home Assistant acompanha a presença por **dois sinais**: o celular no Wi-Fi do roteador e o GPS do app.
2. Quando **os dois** dizem `not_home` por 30 min, a automação liga o switch MQTT **"Recado de entrega"**.
   Na chegada, qualquer um dos dois desliga.
3. O switch publica `ON`/`OFF` em `casa/asterisk/recado/set`. O serviço `recado-mqtt.sh` escuta esse tópico,
   grava `1`/`0` em `casa/recado` no **AstDB** (banco interno do Asterisk), devolve o estado ao HA e, se mudou,
   avisa no Telegram.
4. Quando a portaria chama, a linha entra pela FXO como ramal 310 e cai no contexto `[portaria]`:
   - avisa o HA (`portaria-mqtt.sh` → sensor "Portaria tocando", para acender um painel);
   - lê `casa/recado`;
   - **desligado:** chama todos os contatos registrados de 101 e 102 (Wi-Fi e VPN) e o telefone 300, por 40 s;
   - **ligado:** `Answer()` imediato e `Playback` do recado em loop, com `TIMEOUT(absolute)=180`.
5. Ao desligar, um *hangup handler* (`[portaria-fim]`) grava a hora e chama `portaria-tg.sh`
   com o resultado (`recado`, `atendida`, `CANCEL`...).

Teste sem tocar nenhum telefone:

```bash
asterisk -rx "channel originate Local/teste@portaria-teste application Wait 25"   # recado + Telegram
asterisk -rx "database get casa recado"                                           # 1 = armado
asterisk -rx "pjsip show contacts"                                                # 300 e 310 registrados
```

## Ramal 200: assistente por voz

`agi-assistente.py` grava a fala (para após 2 s de silêncio), transcreve com **faster-whisper** (modelo
`small`, int8, CPU) servido por `stt-server.py`, envia o texto por SSH para `assistente-voz` e responde
com **Piper** (voz pt-BR) convertida para 8 kHz.

- A ponte `assistente-voz` chama qualquer CLI de assistente LLM definida em `LLM_CMD`, com
  `DIRETRIZES-VOZ.md` como prompt de sistema (respostas curtas, sem markdown, números por extenso).
- A chave SSH do servidor do Asterisk só executa a ponte (`command=` forçado em `assistente-voz-ssh`).
- O assistente controla a casa **apenas** pelo `ha-voz`, que aceita poucos domínios do HA e bloqueia
  entidades de infraestrutura. O que ele não pode fazer vira pendência em arquivo (`voz-anota`).

## Lições aprendidas

- **Identificação de chamada desligada no FXO.** A Comunic 48 não envia o número de quem chama. Com a
  identificação ligada, em qualquer padrão (DTMF Anatel, DTMF após ring, Bell FSK), o KAP segura a chamada
  real esperando um número que nunca chega.
- **Limiar de toque em 21 V.** Para filtrar chamadas falsas, o limiar foi subido para 45 V; o toque da
  Comunic 48 é mais fraco e o ATA deixou de detectar até as chamadas reais (status "Conectada", nunca "Chamando").
- **Chamadas fantasmas.** Com a identificação desligada, o KAP às vezes trava depois de uma chamada e repete
  o INVITE a cada ~10 s. A prova: tirando o cabo da FXO, as chamadas continuaram, então era o ATA e não a
  linha. Reiniciar resolve. Um filtro no dialplan ("chamada < 25 s após a anterior = fantasma") foi usado
  por um tempo e depois retirado: hoje toda chamada da portaria é tratada, e o reinício automático
  (`kap-reinicia.sh`) fica com um vigia externo que olha o registro SIP do ATA.
- **Não testar saída pela FXO sem alguém em casa.** Um teste de discagem deixou a linha fora do gancho e a
  portaria não conseguia chamar até reiniciar o ATA.
- **Painel que atende sozinho.** O Linphone do painel da sala estava em atendimento automático: a chamada
  ficava presa nele, em silêncio, e o recado nunca entrava. Com o recado armado, o sistema agora atende
  direto, sem tocar ninguém: o importante é o entregador ouvir o recado.
- **Celular em Wi-Fi e VPN.** Ao sair de casa o endereço do Wi-Fi fica morto. O dialplan usa
  `PJSIP_DIAL_CONTACTS()` para chamar todos os contatos registrados, e `max_contacts=1` + `remove_existing`
  fazem o registro novo substituir o antigo.
- **Registro vencendo na hora errada.** Celular com tela apagada responde OPTIONS com atraso (falso "Unavail")
  e o registro curto chegou a vencer segundos antes de a portaria chamar. Solução: sem qualify e
  `minimum_expiration=3600`.
- **Cron sem `/usr/sbin`.** Sem `export PATH`, o `asterisk -rx` não é encontrado e tudo aparece "Desconectado" no HA.
- **`curl` faltando** no contêiner fazia o aviso do Telegram falhar calado; o script agora tenta 3 vezes e loga.
- **Durante a montagem, deixe o interfone original à mão.** Com o fio no ATA, o apartamento depende do sistema.

## Segurança

- Nenhuma senha no repositório: `pjsip_auth.conf` é gerado no servidor; IPs, MQTT, Telegram e senha do ATA
  ficam em `/etc/interfone.env` (640, `root:asterisk`), criado a partir do `.env` local (no `.gitignore`).
- Troque a senha de fábrica do ATA.
- MQTT com usuário próprio, não anônimo.
- O backup da config do ATA (`kap-backup.sh`) contém as senhas SIP: fica em `/root/kap-backup`, permissão 600.
- O Asterisk não tem tronco de operadora: não liga para a rede pública e não gera custo.

## Códigos úteis da Comunic 48

Discados do telefone do apartamento (pelo ramal `8` do Asterisk também funcionam):

| Função | Código |
|---|---|
| Siga-me para outro apartamento | `#81` + nº · cancelar `#81` |
| Não perturbe | `#607 1 00` · cancelar `#607 0 00` |
| Transferir | `Flash` + nº |
| Conferência (até 5) | `Flash` + `#33` |
| Retorno se ocupado / não atende | `Flash` + `#70` |

## Licença

MIT — ver [LICENSE](LICENSE).
