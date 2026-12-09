# Meu Terminal

Setup portátil de terminal Linux: um único script bash **idempotente** que
instala e configura um ambiente CLI completo — shell, prompt, ferramentas de
busca/navegação, multiplexador, editor, git e utilitários — em qualquer distro.

O objetivo é chegar numa máquina nova (ou num servidor via SSH) e, com um
comando, deixar o terminal com a mesma cara e os mesmos atalhos de sempre.

<p align="center">
  <img src="assets/hero.png" alt="Meu Terminal — fastfetch e prompt MTSH (Catppuccin Mocha) no Ghostty" width="820">
</p>

> Feito em torno do meu fluxo pessoal: Ghostty + zsh + Oh My Zsh (tema MTSH) +
> tmux + Neovim (LazyVim) + Catppuccin Mocha. Mas é 100% editável.

> **Windows:** há um equivalente, o [`script-windows.ps1`](#windows-script-windowsps1)
> — PowerShell 7 + Windows Terminal + oh-my-posh (Catppuccin Mocha), com a mesma
> lógica de instalar / adicionar / rollback.

---

## Sumário

- [Vitrine](#vitrine)
- [Pré-requisitos](#pré-requisitos)
- [Como usar](#como-usar)
  - [Modos: nova vs adicionar](#modos-nova-vs-adicionar)
  - [Rollback](#rollback)
- [Perfis: desktop vs servidor](#perfis-desktop-vs-servidor)
- [Programas instalados e configurados](#programas-instalados-e-configurados)
  - [Terminal e shell](#terminal-e-shell)
  - [Prompt e tema](#prompt-e-tema)
  - [Busca e navegação](#busca-e-navegação)
  - [Multiplexador (tmux)](#multiplexador-tmux)
  - [Editor (Neovim + LazyVim)](#editor-neovim--lazyvim)
  - [Git](#git)
  - [Monitor e utilitários](#monitor-e-utilitários)
  - [Utilitários básicos (download e arquivos)](#utilitários-básicos-download-e-arquivos)
  - [Rede e área de transferência](#rede-e-área-de-transferência)
  - [Contêineres](#contêineres)
  - [Python](#python)
  - [Versionamento (opcional)](#versionamento-opcional)
- [Temas e fonte](#temas-e-fonte)
- [Arquivos de configuração criados](#arquivos-de-configuração-criados)
- [Por que o servidor não precisa de fontes](#por-que-o-servidor-não-precisa-de-fontes)
- [Windows (`script-windows.ps1`)](#windows-script-windowsps1)
- [Roadmap](#roadmap)
- [Notas](#notas)

---

## Vitrine

Tudo abaixo é o terminal **de verdade** depois do setup — Ghostty + zsh + Oh My Zsh
(tema MTSH), fonte D2Koding Nerd e Catppuccin Mocha. Sem mock, sem edição.

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="assets/ls.png" alt="Listagem colorida com ls --color no Ghostty"><br>
      <sub><b>ls colorido</b> — listagem com as cores do shell (sem depender de eza).</sub>
    </td>
    <td width="50%" valign="top">
      <img src="assets/bat.png" alt="bat com syntax highlight Catppuccin e números de linha"><br>
      <sub><b>bat</b> — preview com syntax highlight, números de linha e git gutter.</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="assets/tmux.png" alt="Sessão tmux com status bar Catppuccin Mocha"><br>
      <sub><b>tmux</b> — multiplexador com status bar Catppuccin e panes lado a lado.</sub>
    </td>
    <td width="50%" valign="top">
      <img src="assets/nvim.png" alt="Neovim LazyVim com tema Catppuccin Mocha"><br>
      <sub><b>Neovim</b> — LazyVim + Catppuccin, lualine e números relativos.</sub>
    </td>
  </tr>
</table>

---

## Pré-requisitos

- **`sudo`** — para instalar pacotes do sistema; teu usuário no grupo `wheel`
  (Fedora/RHEL) ou `sudo` (Debian/Ubuntu).
- **Perfil desktop:** o script instala o **Ghostty** e a **fonte**
  `D2KodingLigature Nerd Font Mono` automaticamente. Onde a distro não empacota
  o Ghostty (ex.: Debian/Ubuntu antigos), ele usa o **Snap** como fallback —
  tenha o `snapd` instalado para esse caso.

Distros suportadas, detectadas automaticamente: Fedora, Rocky/Alma/RHEL,
Debian/Ubuntu, Arch, openSUSE.

---

## Como usar

```bash
# 1) Baixa o repositório
git clone https://github.com/AlexsanderCallou/Meu-Terminal.git
cd Meu-Terminal

# 2) Roda o setup — sem argumento, ele pergunta (instalar ou rollback)
#    e auto-detecta desktop vs servidor
bash script-linux.sh

# Ou escolhe explicitamente a ação e/ou o perfil
bash script-linux.sh install desktop   # instalação nova, máquina com GUI
bash script-linux.sh add desktop        # adiciona às configs existentes
bash script-linux.sh server             # servidor headless / via SSH
bash script-linux.sh rollback           # desfaz a última instalação
```

Argumentos (todos opcionais, em qualquer ordem):

| Argumento | Efeito |
|------|--------|
| `install` | **Instalação nova**: gera os configs no padrão do script (sobrescreve, com backup). Ideal para máquina nova ou resetar ao padrão. Padrão. |
| `add` | **Adicionar às existentes**: não sobrescreve configs que já existem; no `~/.zshrc`, move as suas linhas próprias para `~/.zshrc.local`. Ver [Modos](#modos-nova-vs-adicionar). |
| `rollback` | Desfaz a última instalação (ver seção [Rollback](#rollback)). |
| `desktop` | Força o perfil desktop (Ghostty + checagem de fonte). |
| `server` | Força o perfil headless (sem Ghostty, sem fontes). |
| `--asdf` | Também instala o asdf + Node.js. |

Sem ação, num terminal interativo, o script mostra um menu (nova / adicionar /
rollback).

### Modos: nova vs adicionar

| | **install** (nova) | **add** (adicionar) |
|---|---|---|
| Configs que já existem (`.tmux.conf`, Ghostty, plugins nvim) | sobrescreve (com backup) | **mantém** como estão |
| `~/.zshrc` | regrava no padrão (com backup) | regrava no padrão, mas move suas linhas próprias para `~/.zshrc.local` |
| `~/.zshrc.local` | — | carregado no fim do `.zshrc`; o script **nunca** o sobrescreve |

Use **install** numa máquina nova (ou para voltar ao padrão) e **add** numa
máquina que já tem as suas personalizações e você não quer perdê-las.

O script é **idempotente**: pode rodar de novo sem duplicar nada. Arquivos que
já existiam são preservados como backup `*.bak-<timestamp>`.

> Precisa de `sudo` para instalar os pacotes do sistema — o próprio script
> chama `sudo` e o terminal pede a senha normalmente.

### Rollback

Antes de instalar, o script tira um **snapshot** em
`~/.local/share/meu-terminal/snapshots/<timestamp>/`: copia os arquivos que vai
alterar e grava um **manifesto** anotando, por item, se ele já existia
(`modified` → será *restaurado*) ou foi criado do zero (`created` → será
*removido*). O manifesto é escrito **no momento da ação**, então o rollback só
remove aquilo que o script realmente criou — nunca algo que você já tinha.

```bash
bash script-linux.sh rollback    # usa o snapshot mais recente
```

O rollback restaura os arquivos de config ao estado anterior e remove o que o
script instalou no seu `$HOME` (`~/.oh-my-zsh`, `~/.config/nvim` clonado, asdf,
binários `uv`/`cloudflared`, etc.). **Não desinstala pacotes de sistema**
(`dnf`/`apt`/…), porque isso poderia quebrar dependências de outros programas —
remova-os à mão se quiser.

---

## Perfis: desktop vs servidor

| | **desktop** | **server** |
|---|---|---|
| Objetivo | Estação de trabalho com GUI | Servidor headless, acesso via SSH |
| Emulador | **Ghostty** | nenhum (o teu SSH client faz o papel) |
| Fontes Nerd Font | instaladas/checadas | desnecessárias (ver [nota](#por-que-o-servidor-não-precisa-de-fontes)) |
| Extras só do desktop | uv, cloudflared (+ `wl-clipboard` se Wayland) | — |
| Todo o resto | zsh, tmux, Neovim, git, utilitários | zsh, tmux, Neovim, git, utilitários |

O perfil é detectado automaticamente pela presença de sessão gráfica
(`DISPLAY`/`WAYLAND_DISPLAY`). Numa máquina com GUI ele vira `desktop`; num
servidor via SSH, `server`.

---

## Programas instalados e configurados

### Terminal e shell

| Programa | O que é | Repositório |
|---|---|---|
| [Ghostty](https://ghostty.org) | Emulador de terminal moderno, rápido e nativo (desktop). | [ghostty-org/ghostty](https://github.com/ghostty-org/ghostty) |
| [zsh](https://www.zsh.org) | Shell interativo com ótima conclusão e histórico. | [zsh-users/zsh](https://github.com/zsh-users/zsh) |
| [Oh My Zsh](https://ohmyz.sh) | Framework que gerencia tema e plugins do zsh. | [ohmyzsh/ohmyzsh](https://github.com/ohmyzsh/ohmyzsh) |

### Prompt e tema

| Programa | O que é | Repositório |
|---|---|---|
| [MTSH](https://github.com/FPGArtktic/ohmyzsh-mtsh-theme) | Tema do Oh My Zsh com prompt denso: data/hora, host, git, CPU/RAM, status e tempo do último comando. | [FPGArtktic/ohmyzsh-mtsh-theme](https://github.com/FPGArtktic/ohmyzsh-mtsh-theme) |
| [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions) | Sugere comandos enquanto você digita, baseado no histórico. | [zsh-users/zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions) |
| [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting) | Colore a linha de comando em tempo real (comando válido/inválido). | [zsh-users/zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting) |

### Busca e navegação

| Programa | O que é | Repositório |
|---|---|---|
| [fzf](https://github.com/junegunn/fzf) | Buscador fuzzy genérico. Integrado ao `Ctrl+R` (histórico), `Ctrl+T` (arquivos) e `Alt+C` (pastas). | [junegunn/fzf](https://github.com/junegunn/fzf) |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | `cd` inteligente que aprende as pastas que você mais usa. Comandos `z` e `zi`. | [ajeetdsouza/zoxide](https://github.com/ajeetdsouza/zoxide) |
| [fd](https://github.com/sharkdp/fd) | Alternativa rápida e amigável ao `find`. | [sharkdp/fd](https://github.com/sharkdp/fd) |
| [ripgrep (rg)](https://github.com/BurntSushi/ripgrep) | Busca de conteúdo em arquivos, muito mais rápido que o `grep`. | [BurntSushi/ripgrep](https://github.com/BurntSushi/ripgrep) |

### Multiplexador (tmux)

| Programa | O que é | Repositório |
|---|---|---|
| [tmux](https://github.com/tmux/tmux) | Multiplexador de terminal: mantém sessões, divide janelas e painéis. | [tmux/tmux](https://github.com/tmux/tmux) |

O `~/.tmux.conf` gerado ativa mouse, numeração a partir de 1, modo vi e tema
Catppuccin Mocha.

### Editor (Neovim + LazyVim)

| Programa | O que é | Repositório |
|---|---|---|
| [Neovim](https://neovim.io) | Editor de texto modal, fork moderno do Vim. | [neovim/neovim](https://github.com/neovim/neovim) |
| [LazyVim](https://www.lazyvim.org) | Distribuição do Neovim com plugins e atalhos já configurados. | [LazyVim/LazyVim](https://github.com/LazyVim/LazyVim) |
| [catppuccin/nvim](https://github.com/catppuccin/nvim) | Tema Catppuccin para Neovim (aqui na variação Mocha). | [catppuccin/nvim](https://github.com/catppuccin/nvim) |

O script clona o [starter](https://github.com/LazyVim/starter) do LazyVim e
depois aplica o tema Catppuccin Mocha.

### Git

| Programa | O que é | Repositório |
|---|---|---|
| [git](https://git-scm.com) | Controle de versão. | [git/git](https://github.com/git/git) |
| [lazygit](https://github.com/jesseduffield/lazygit) | Interface de terminal para o git (staging, commits, branches, diffs). | [jesseduffield/lazygit](https://github.com/jesseduffield/lazygit) |
| [GitHub CLI (gh)](https://cli.github.com) | Git e GitHub direto do terminal (PRs, issues, releases, auth). | [cli/cli](https://github.com/cli/cli) |

### Monitor e utilitários

| Programa | O que é | Repositório |
|---|---|---|
| [btop](https://github.com/aristocratos/btop) | Monitor de recursos bonito e leve (CPU, RAM, discos, rede, processos). | [aristocratos/btop](https://github.com/aristocratos/btop) |
| [bat](https://github.com/sharkdp/bat) | `cat` com syntax highlighting e numeração de linhas. | [sharkdp/bat](https://github.com/sharkdp/bat) |
| [fastfetch](https://github.com/fastfetch-cli/fastfetch) | Mostra informações do sistema (distro, kernel, hardware) no terminal. | [fastfetch-cli/fastfetch](https://github.com/fastfetch-cli/fastfetch) |
| [jq](https://jqlang.github.io/jq) | Processador de JSON na linha de comando. | [jqlang/jq](https://github.com/jqlang/jq) |

### Utilitários básicos (download e arquivos)

| Programa | O que é | Repositório |
|---|---|---|
| [curl](https://curl.se) | Cliente HTTP/CLI para transferir dados. | [curl/curl](https://github.com/curl/curl) |
| [wget](https://www.gnu.org/software/wget/) | Download de arquivos via HTTP/HTTPS/FTP. | [wget (GNU Savannah)](https://git.savannah.gnu.org/cgit/wget.git) |
| [tar](https://www.gnu.org/software/tar/) | Empacota/extrai arquivos `.tar`. | [tar (GNU Savannah)](https://git.savannah.gnu.org/cgit/tar.git) |
| [unzip](https://infozip.sourceforge.net) | Extrai arquivos `.zip` (Info-ZIP). | [Info-ZIP](https://sourceforge.net/projects/infozip/) |
| [zip](https://infozip.sourceforge.net) | Compacta arquivos `.zip` (Info-ZIP). | [Info-ZIP](https://sourceforge.net/projects/infozip/) |
| [p7zip / 7-Zip](https://www.7-zip.org) | Compactação no formato `.7z` (comando `7z`). | [p7zip-project/p7zip](https://github.com/p7zip-project/p7zip) |
| [tree](https://gitlab.com/OldManProgrammer/unix-tree) | Lista diretórios em forma de árvore. | [OldManProgrammer/unix-tree](https://gitlab.com/OldManProgrammer/unix-tree) |

### Rede e área de transferência

| Programa | O que é | Repositório |
|---|---|---|
| [dig](https://www.isc.org/bind/) | Consultas DNS (pacote `bind-utils`/`dnsutils`). | [isc-projects/bind9](https://github.com/isc-projects/bind9) |
| [mosh](https://mosh.org) | Shell remoto resiliente a quedas e troca de rede (roaming de IP, eco local). Traz cliente e servidor. | [mobile-shell/mosh](https://github.com/mobile-shell/mosh) |
| [cloudflared](https://developers.cloudflare.com/cloudflare-one/) | Túnel Cloudflare — usado no acesso SSH ao servidor `rocky`. Binário oficial em `~/.local/bin`. **Só no perfil desktop.** | [cloudflare/cloudflared](https://github.com/cloudflare/cloudflared) |
| [wl-clipboard](https://github.com/bugaevc/wl-clipboard) | Copiar/colar no Wayland (`wl-copy`/`wl-paste`). **Só instalado em ambiente Wayland.** | [bugaevc/wl-clipboard](https://github.com/bugaevc/wl-clipboard) |

### Contêineres

| Programa | O que é | Repositório |
|---|---|---|
| [Docker](https://www.docker.com) | Contêineres (pacote `moby-engine`/`docker.io`). O script instala o pacote; habilitar o serviço e o grupo `docker` fica a seu critério. | [moby/moby](https://github.com/moby/moby) |

### Python

| Programa | O que é | Repositório |
|---|---|---|
| [uv](https://docs.astral.sh/uv/) | Gerenciador de pacotes/ambientes Python, ultrarrápido. Instalador oficial em `~/.local/bin`. **Só no perfil desktop.** | [astral-sh/uv](https://github.com/astral-sh/uv) |

### Versionamento (opcional)

| Programa | O que é | Repositório |
|---|---|---|
| [asdf](https://asdf-vm.com) | Gerenciador de versões de linguagens (Node, Python, etc.). | [asdf-vm/asdf](https://github.com/asdf-vm/asdf) |
| [asdf-nodejs](https://github.com/asdf-vm/asdf-nodejs) | Plugin do asdf para instalar Node.js. | [asdf-vm/asdf-nodejs](https://github.com/asdf-vm/asdf-nodejs) |

> Ativado com a flag `--asdf`. Por padrão o script não instala linguagens —
> só o ambiente de terminal. O asdf é instalado como **binário oficial** (Go,
> v0.16+) em `~/.local/bin`; os shims ficam em `~/.asdf/shims` (já no PATH).

---

## Temas e fonte

- **Tema de prompt:** [MTSH](https://github.com/FPGArtktic/ohmyzsh-mtsh-theme) —
  layout denso com data/hora, `usuário@host`, caminho, branch/status do git,
  CPU/RAM, resultado do último comando e tempo decorrido. Cada bloco pode ser
  ligado/desligado pelas variáveis `MTSH_SHOW_*` no `~/.zshrc`.
- **Paleta de cores:** [Catppuccin](https://github.com/catppuccin/catppuccin) na
  variação **Mocha** — usada de forma coerente no tmux e no Neovim.
- **Fonte:** `D2KodingLigature Nerd Font Mono`, tamanho 12 — uma fonte com
  ligaduras de programação e os glifos do [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts)
  usados pelo prompt MTSH.

---

## Arquivos de configuração criados

| Arquivo | O que configura |
|---|---|
| `~/.zshrc` | Tema MTSH, plugins, PATH (`~/.local/bin`, `~/.asdf/shims`, `~/bin`), histórico de 100k linhas, integração fzf/zoxide, o helper `clone` e `COMMANDCODE_CLIPBOARD_NO_NATIVE=1` (corrige o Ctrl+V travado no Wayland). |
| `~/.tmux.conf` | Mouse, numeração de janelas/painéis a partir de 1, modo vi, atalhos de split e tema Catppuccin Mocha. |
| `~/.config/nvim/` | Starter do LazyVim + `colorscheme.lua` (tema `catppuccin-mocha`) + `projects.lua` (picker de projetos do snacks apontando para `~/Projects`). |
| `~/.config/ghostty/config` | Fonte, ligaduras, transparência (5%), janela sem bordas, **barra de abas no rodapé** (lista crua) e scrollback de 50 MB, além das linhas que forçam o zsh nas novas janelas/abas. *(só no perfil desktop)* |
| `~/.config/ghostty/tabs.css` | CSS que transforma a barra de abas do Ghostty numa lista crua no rodapé (sem pílulas/botões), integrada ao fundo do terminal. *(só no perfil desktop)* |
| `~/.gitconfig` | Identidade (nome/email, **perguntados ao rodar**) e helper de credencial do GitHub via `gh`. Nada pessoal fica embutido no repositório. |

---

## Por que o servidor não precisa de fontes

Quando você acessa um servidor via SSH, o servidor apenas **envia texto** pela
conexão. Quem desenha os caracteres (e, portanto, os glifos Nerd Font do tema
MTSH) é o **emulador de terminal no seu cliente** — por exemplo, o Ghostty do
seu laptop, que já tem a fonte instalada.

Por isso o perfil `server` não instala fontes: elas seriam inúteis lá. O tema
funciona normalmente, porque a renderização acontece do seu lado.

---

## Outros programas CLI que uso

Além do que o script instala/configura, também uso no terminal — ficam fora do
script por serem de contexto/uso pessoal.

### Editores de texto

| Programa | Descrição |
|---|---|
| nano | Editor de texto simples, direto no terminal. |
| Neovim + LazyVim | Editor de terminal (já coberto pelo script acima). |

### Acesso remoto e rede

| Programa | Descrição |
|---|---|
| ssh / scp | Acesso remoto e cópia de arquivos entre máquinas. |

### Desenvolvimento

| Programa | Descrição |
|---|---|
| podman | Contêineres (alternativa ao Docker; **não** instalado pelo script). |
| python3 | Interpretador Python (vem com a distro). |

### Segredos

| Programa | Descrição |
|---|---|
| secret-tool | Leitura/gravação de segredos no keyring (freedesktop). |

### Agentes de IA (CLI)

| Programa | Descrição |
|---|---|
| Command Code | Agente de terminal principal. |
| Claude Code | Agente de terminal. |
| OpenAI Codex | Agente de terminal. |

### Scripts pessoais (`~/.local/bin`)

| Script | Descrição |
|---|---|
| `anatel-rdp` | Acesso remoto corporativo via FreeRDP. |
| `reset-forticlient` | Reseta o cliente de VPN. |
| `clima` | Previsão do tempo (Open-Meteo) para Terra Nova/PE. |
| `connect-ollama-local` | Túnel SSH para o Ollama do desktop. |
| `cheatsheet` | Índice dos comandos personalizados. |
| `puxar-backup.sh` | Sincroniza backups. |
| `ydotoold-*` | Controle do daemon ydotool (automação de teclado/mouse). |

---

## Windows (`script-windows.ps1`)

Equivalente do setup para Windows, espelhando o script Linux: mesmo wizard
**instalar / adicionar / rollback** (snapshot + manifesto), sem admin no dia a dia.

- **Gerenciadores:** `winget` (PowerShell 7, Windows Terminal, oh-my-posh, Git,
  GitHub CLI) + `scoop` (fd, ripgrep, bat, fzf, jq, zoxide, 7zip, Neovim — em
  user-space).
- **Prompt:** oh-my-posh com tema **Catppuccin Mocha** (equivale ao MTSH do zsh;
  não é Starship nem P10k).
- **`$PROFILE`:** gera o profile do PowerShell 7 com oh-my-posh, PSReadLine
  (histórico preditivo), Terminal-Icons, PSFzf (`Ctrl+t`/`Ctrl+r`) e zoxide; suas
  personalizações ficam em `Microsoft.PowerShell_profile.local.ps1` (nunca
  sobrescrito — é o par do `~/.zshrc.local`).
- **Windows Terminal:** faz *merge* no `settings.json` (com backup) adicionando o
  esquema Catppuccin Mocha, a fonte D2Koding Nerd Font e `pwsh` como perfil padrão.
- **Fonte:** baixa a **D2Koding Nerd Font** e instala **sem admin**
  (`%LOCALAPPDATA%\Microsoft\Windows\Fonts` + registro em `HKCU`).
- **Neovim + LazyVim + Catppuccin** igual ao Linux.
- **Fora do escopo:** `tmux` (não é nativo no Windows — só WSL).

Uso (de preferência no PowerShell 7):

```powershell
# sem argumento: abre o wizard (instalar / adicionar / rollback)
pwsh -ExecutionPolicy Bypass -File .\script-windows.ps1

# ou explícito
pwsh -ExecutionPolicy Bypass -File .\script-windows.ps1 install
pwsh -ExecutionPolicy Bypass -File .\script-windows.ps1 add
pwsh -ExecutionPolicy Bypass -File .\script-windows.ps1 rollback
```

> Validação sem ter Windows: `PSScriptAnalyzer` + parser localmente, e um workflow
> do **GitHub Actions** (`windows-latest`) que roda o script como smoke test.
> Aparência (fonte/cores) só numa máquina Windows real.

---

## Roadmap

- [x] `script-windows.ps1` — PowerShell 7 + Windows Terminal + oh-my-posh.
- [ ] Node via `fnm` no Windows (hoje fora do v1).

---

## Notas

- O script **não** troca seu shell de login (`chsh`) nem força reboot; ele
  apenas avisa o comando caso você queira zsh como padrão.
- Scripts pessoais de máquina (ex.: `clima`, `connect-ollama-local`) ficam fora
  deste repositório — coloque os seus em `~/.local/bin`.
