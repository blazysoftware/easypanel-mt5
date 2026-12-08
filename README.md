# MT5 no Linux via Wine + KasmVNC para Easypanel

Imagem Docker que roda o **MetaTrader 5** num desktop gráfico acessível pelo
navegador, com **Wine fixado**, volume persistente em `/config` e instalação
pelo wizard gráfico (estilo tutorial em vídeo).

Base: `ghcr.io/linuxserver/baseimage-kasmvnc:debianbookworm` (desktop KasmVNC,
mesma base da referência [gmag11/MetaTrader5-Docker-Image](https://github.com/gmag11/MetaTrader5-Docker-Image), MIT).

## Por que o Wine é fixado (e em qual versão)

O MT5 tem uma checagem anti-debug que gera o popup falso
**"A debugger has been found running in your system"**. Histórico do problema:

1. A checagem começou a falhar com o **Wine 11 estável** (início de 2026).
   A solução da época era pinar o Wine 10 — era o que este projeto fazia.
2. O **update do MT5 de 18/10/2026 ampliou a checagem**: builds novos do
   terminal marcam Wine 9, 10 e 11 estável como debugger também
   ([mql5.com/en/forum/518725](https://www.mql5.com/en/forum/518725)).
3. A MetaQuotes corrigiu o falso positivo no pacote macOS exigindo os perfis
   **Wine 11.7 + Windows 11** (build 6283). No Linux, a orientação oficial é
   usar **wine-staging 11.1+ com prefixo Windows 11**
   ([mql5.com/en/forum/503128](https://www.mql5.com/en/forum/503128)).

Estado atual (testado em produção, sem popup e sem travar):

- **`winehq-stable 11.0.0.0~bookworm-1`**, com `apt-mark hold` contra upgrades.
- Prefixo forçado para **Windows 11** (`HKCU\Software\Wine\Version = win11`).
- Prefixo em `/config/.wine-w11` — novo por versão do Wine, sem herança de
  estado antigo.

**Se o popup voltar** (a MetaQuotes muda a checagem sem aviso): troque
`WINE_VERSION` no `Dockerfile` para `winehq-staging 11.7~bookworm-1` — o combo
staging 11.7 + win11 também foi validado aqui e é o fallback conhecido.

Print do popup que este combo elimina:
![popup de debugger do MT5 sob Wine de estoque](docs/debugger-popup.png)

## Estabilidade e resolução

- O script roda o Wine com **`nice -n 10`**: quando o MT5 redesenha um
  gráfico pesado (ex.: XAUUSD com histórico completo), o servidor X nunca
  perde a CPU e o desktop continua clicável.
- Resolução do desktop **fixa em 1920x1080** (`allow_resize: false` no
  `kasmvnc.yaml`): o cliente KasmVNC escala o stream para caber na janela do
  navegador, e painéis de EA não ficam desproporcionais. O arquivo de
  referência está em [`docs/kasmvnc-reference.yaml`](docs/kasmvnc-reference.yaml)
  e é injetado via file mount em `/etc/kasmvnc/kasmvnc.yaml`.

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

## Fluxo de instalação do MT5

1. Primeiro boot: o script cria o prefixo, força `win11` e baixa o instalador
   oficial da MetaQuotes.
2. O **wizard gráfico abre no desktop** — a instalação é concluída com cliques,
   como no tutorial em vídeo. O modo silencioso `/auto` falha com os builds
   atuais (exit 1 antes de gerar `terminal64.exe`).
3. O script espera `terminal64.exe` aparecer (até 1 h), percebe se o wizard
   já abriu o terminal e mantém o processo vivo com respawn automático.
4. Nos próximos boots, com `terminal64.exe` no volume, o terminal inicia direto.

## Portas e volume

| Porta | Uso |
|---|---|
| `3000` | Desktop web (KasmVNC) via **HTTP** — porta usada no navegador/Easypanel |
| `3001` | Desktop web via **HTTPS** (websocket seguro do KasmVNC) |

| Caminho | Conteúdo |
|---|---|
| `/config` | Prefixo do Wine (`/config/.wine-w11`), terminal MT5 instalado, log (`mt5.log`) |

## Buildar e rodar local

```bash
docker build -t mt5-wine:latest .

mkdir -p config
docker run -d --name mt5 \
  -p 3000:3000 -p 3001:3001 \
  -e PUID=1000 -e PGID=1000 \
  -e TZ=America/Sao_Paulo \
  -e CUSTOM_USER=admin \
  -e PASSWORD='sua-senha' \
  -v "$(pwd)/config:/config" \
  mt5-wine:latest
```

Depois abra `http://localhost:3000` e faça login com `CUSTOM_USER`/`PASSWORD`.
A primeira inicialização abre o wizard do MT5 no desktop.

## docker-compose

```bash
cp .env.example .env   # edite PUID/PGID/TZ/CUSTOM_USER/PASSWORD
docker compose up -d --build
```

## Configuração do serviço no Easypanel

Dois arquivos, dois papéis:

- [`schema.json`](schema.json) — exportação da configuração **real** do
  serviço `metatrader/mt5` em produção (source GitHub, volume, file-mounts do
  autostart e do `kasmvnc.yaml`, domínio). Referência do que está no ar.
- [`easypanel-template.json`](easypanel-template.json) — template portátil
  para **recriar** o serviço num painel novo, com placeholders
  (`$(rand 20)` para senha, `$(EASYPANEL_DOMAIN)` para domínio).

### Importar o template num painel novo

1. No painel, abra o projeto desejado e crie um serviço pelo recurso de
   **templates** (Create from template → colar JSON).
2. Cole o conteúdo de `easypanel-template.json` e confirme.
3. Faça o primeiro boot e conclua a instalação do MT5 pelo wizard no desktop.

Nenhum segredo real vive nestes arquivos.

## Verificação

```bash
# versão do Wine dentro do container (deve imprimir wine-11.0)
docker run --rm mt5-wine:latest wine --version

# pacotes retidos (hold), nenhum em outra versão
docker run --rm mt5-wine:latest apt-mark showhold
```

## Solução de problemas

- **Popup de debugger**: deve ocorrer apenas com Wine fora do combo
  (estável 9/10/11.0 sem win11, ou builds novos da MetaQuotes). Confirme
  `wine --version` (= `wine-11.0`) e a chave `HKCU\Software\Wine\Version` =
  `win11`. Se aparecer mesmo assim, troque para
  `winehq-staging 11.7~bookworm-1` no `Dockerfile` e capture o
  `/config/mt5.log`.
- **Instalação não termina**: veja `docker logs` e `/config/mt5.log`; apague o
  volume `/config` para forçar reinstall limpo (perde login de corretora).
- **Login da corretora**: é feito na interface do MT5 pelo desktop web, com
  suas credenciais — nada fica commitado aqui.
- **Desktop lento/congelado**: confirme que está na versão com `nice`
  (commit atual). Reduza `Max bars in chart` (MT5 → `Tools` → `Options` →
  `Charts` → 5000) e evite muitos gráficos com histórico longo.
