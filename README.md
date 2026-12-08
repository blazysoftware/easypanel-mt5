# MT5 no Linux via Wine 10 + noVNC (KasmVNC) para Easypanel

Imagem Docker que roda o **MetaTrader 5** num desktop gráfico acessível pelo
navegador, com **Wine 10.0.0.0 fixado** e volume persistente em `/config`.

Base: `ghcr.io/linuxserver/baseimage-kasmvnc:debianbookworm` (desktop KasmVNC,
mesma base da referência [gmag11/MetaTrader5-Docker-Image](https://github.com/gmag11/MetaTrader5-Docker-Image), MIT).

## Por que o Wine é fixado na 10

As imagens `gmag11/metatrader5_vnc` e `hudsonventura/mt5` passaram a falhar com
o popup **"A debugger has been found running in your system"** depois que o
repo do WineHQ liberou o Wine 11 como `wine-stable` — o MT5 detecta o Wine 11
como depurador. A solução conhecida é usar Wine 10.

Nesta imagem:

- O Wine é instalado com versão exata: `wine-stable 10.0.0.0~bookworm-1`
  (última 10.x estável do repo do WineHQ).
- Os pacotes ficam **retidos** com `apt-mark hold`, então nenhum
  `apt upgrade` dentro do container puxa o Wine 11.
- Para atualizar a versão do Wine de propósito, mude `WINE_VERSION` no
  `Dockerfile` (mas **não** suba para 11.x — o popup volta).

## Variáveis de ambiente

| Variável | Padrão | Descrição |
|---|---|---|
| `PASSWORD` | gerada aleatoriamente e impressa nos logs do container | Senha do desktop web (KasmVNC). **Defina sempre.** |
| `CUSTOM_USER` | `abc` | Usuário do login web do desktop. |
| `PUID` / `PGID` | `1000` / `1000` | UID/GID do usuário no container (dono do `/config`). |
| `TZ` | `Etc/UTC` | Fuso horário do desktop (ex.: `America/Sao_Paulo`). |
| `TITLE` | `MetaTrader5` | Título da página web. |
| `MT5_CMD_OPTIONS` | *(vazio)* | Parâmetros extra passados ao `terminal64.exe` (ex.: `/portable`). |
| `MT5_SETUP_URL` | URL oficial da MetaQuotes | Instalador do MT5 (já aponta para `https://download.mql5.com/cdn/web/metaquotes.ltd/mt5/mt5setup.exe`). |
| `MT5_SETUP_WAIT` | `3600` | Tempo máximo (segundos) aguardando o usuário concluir a instalação pelo wizard gráfico. |

O instalador do MT5 é baixado **apenas da URL oficial da MetaQuotes**. Na
primeira execução o script abre o **wizard gráfico do instalador no desktop** —
a instalação é concluída manualmente, clicando no wizard (estilo tutorial em
vídeo). Nos próximos boots, com `terminal64.exe` já presente no volume, o
terminal inicia direto.

## Portas

| Porta | Uso |
|---|---|
| `3000` | Desktop web (KasmVNC) via **HTTP** — é a porta usada no navegador/Easypanel |
| `3001` | Desktop web via **HTTPS** (websocket seguro do KasmVNC) |

## Volume

| Caminho | Conteúdo |
|---|---|
| `/config` | Prefixo do Wine (`/config/.wine`) + terminal MT5 instalado + logs (`mt5.log`) |

Com o volume persistido, o MT5 **não reinstala** a cada deploy: na primeira
execução o script cria o prefixo, baixa e instala o terminal; nos próximos
boots só inicia o `terminal64.exe`.

## Buildar e rodar local

```bash
docker build -t mt5-wine10:latest .

mkdir -p config
docker run -d --name mt5 \
  -p 3000:3000 -p 3001:3001 \
  -e PUID=1000 -e PGID=1000 \
  -e TZ=America/Sao_Paulo \
  -e CUSTOM_USER=admin \
  -e PASSWORD='sua-senha' \
  -v "$(pwd)/config:/config" \
  mt5-wine10:latest
```

Depois abra `http://localhost:3000` e faça login com `CUSTOM_USER`/`PASSWORD`.
A primeira inicialização baixa e instala o MT5 — leva alguns minutos.
O log do MT5 fica em `/config/mt5.log` (acessível no volume).

## docker-compose

```bash
cp .env.example .env   # edite PUID/PGID/TZ/CUSTOM_USER/PASSWORD
docker compose up -d --build
```

## Easypanel (App/Template)

1. Aponte o serviço para este repositório e escolha **Dockerfile** como método
   de build (o Easypanel builda o `Dockerfile` da raiz).
2. Porta de serviço: **3000** (a 3001 fica exposta apenas se você quiser HTTPS
   direto do websocket do VNC).
3. Volume: monte `/config` num volume persistente do Easypanel.
4. Defina as envs `PASSWORD`, `CUSTOM_USER`, `PUID`, `PGID`, `TZ`.
5. O primeiro boot pode levar 5–10 min (download do instalador + instalação).
   Acompanhe por `docker logs` do container ou lendo `/config/mt5.log`.

## Verificação

```bash
# versão do Wine dentro do container (deve imprimir wine-10.0.0.0)
docker run --rm mt5-wine10:latest wine --version

# pacotes retidos (hold), nenhum em versão 11
docker run --rm mt5-wine10:latest apt-mark showhold
```

O teste definitivo do popup *"A debugger has been found"* é visual (desktop
aberto no navegador) — confirmar no primeiro deploy no Easypanel.

## Solução de problemas

- **Popup de debugger**: só deve ocorrer com Wine 11+. Confirme com
  `wine --version` (deve ser `wine-10.0.0.0`). Se ocorrer com a 10.x, capture
  o `/config/mt5.log` e reavalie.
- **Instalação não termina**: veja `docker logs` e `/config/mt5.log`; apague o
  volume `/config` para forçar reinstall limpo (perde login de corretora).
- **Login da corretora**: é feito na interface do MT5 pelo desktop web, com
  suas credenciais — nada fica commitado aqui.
