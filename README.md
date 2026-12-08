# MT5 no Linux via Wine 10 + noVNC (KasmVNC) para Easypanel

Imagem Docker que roda o **MetaTrader 5** num desktop gráfico acessível pelo
navegador, com **Wine 10.0.0.0 fixado** e volume persistente em `/config`.

Base: `ghcr.io/linuxserver/baseimage-kasmvnc:debianbookworm` (desktop KasmVNC,
mesma base da referência [gmag11/MetaTrader5-Docker-Image](https://github.com/gmag11/MetaTrader5-Docker-Image), MIT).

## Por que o Wine é fixado em staging 11.7 + prefixo win11

O MT5 tem uma checagem anti-debug que gera o popup falso
**"A debugger has been found running in your system"**. A história do problema:

1. A checagem começou a falhar com o **Wine 11 estável** (início de 2026).
   A solução da época era pinar o Wine 10 — era o que este projeto fazia.
2. O **update do MT5 de 18/10/2026 ampliou a checagem**: builds novos do
   terminal instalado a partir dessa data marcam Wine 9, 10 e 11 estável
   como debugger também (thread oficial:
   [mql5.com/en/forum/518725](https://www.mql5.com/en/forum/518725)).
3. A própria MetaQuotes corrigiu o falso positivo no pacote macOS, exigindo
   os perfis **Wine 11.7 + Windows 11** (build 6283). No Linux, a orientação
   oficial deles (fevereiro/2026) é usar **wine-staging 11.1+ com prefixo
   Windows 11** ([mql5.com/en/forum/503128](https://www.mql5.com/en/forum/503128)).

Nesta imagem:

- Wine fixado em `winehq-staging 11.7~bookworm-1` (mesma versão do perfil
  oficial da MetaQuotes), com `apt-mark hold` contra upgrades.
- O script força `Version=win11` no prefixo antes de qualquer programa rodar.
- O prefixo fica em `/config/.wine-w11` — novo por Wine novo, sem herança
  de estado antigo.

Print do popup que este combo elimina:
![popup de debugger do MT5 sob Wine de estoque](docs/debugger-popup.png)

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
| `MT5_SETUP_WAIT` | `3600` | Tempo máximo (s) aguardando o usuário concluir a instalação pelo wizard. |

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

## Configuração do serviço no Easypanel

Dois arquivos, dois papéis:

- [`schema.json`](schema.json) — exportação da configuração **real** do
  serviço `metatrader/mt5` em produção (source GitHub, volume, file-mount do
  autostart, domínio). Referência do que está no ar.
- [`easypanel-template.json`](easypanel-template.json) — template portátil
  para **recriar** o serviço num painel novo, com placeholders
  (`$(rand 20)` para senha, `$(EASYPANEL_DOMAIN)` para domínio).

### Importar o template num painel novo

1. No painel, abra o projeto desejado e crie um serviço pelo recurso de
   **templates** (Create from template → colar JSON).
2. Cole o conteúdo de `easypanel-template.json` e confirme.
3. Faça o primeiro boot e conclua a instalação do MT5 pelo wizard no desktop.

Nenhum segredo real vive nestes arquivos.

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
# versão do Wine dentro do container (deve imprimir wine-11.7)
docker run --rm mt5-wine10:latest wine --version

# pacotes retidos (hold), nenhum em outra versão
docker run --rm mt5-wine10:latest apt-mark showhold
```

O teste definitivo do popup *"A debugger has been found"* é visual (desktop
aberto no navegador) — confirmar no primeiro deploy no Easypanel.

## Solução de problemas

- **Popup de debugger**: deve ocorrer apenas com Wine fora do perfil
  (estável 9/10/11 ou staging < 11.1) ou com prefixo sem `win11`. Confirme
  `wine --version` (= `wine-11.7`) e a chave
  `HKCU\Software\Wine\Version` = `win11`. Se aparecer mesmo assim, capture
  `/config/mt5.log` e reavalie o `WINE_VERSION` no `Dockerfile`.
- **Instalação não termina**: veja `docker logs` e `/config/mt5.log`; apague o
  volume `/config` para forçar reinstall limpo (perde login de corretora).
- **Login da corretora**: é feito na interface do MT5 pelo desktop web, com
  suas credenciais — nada fica commitado aqui.
