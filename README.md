# Meu Terminal

Setup portátil de terminal Linux: um único script bash **idempotente** que
instala e configura um ambiente CLI completo — shell, prompt, ferramentas de
busca/navegação, multiplexador, editor, git e utilitários — em qualquer distro.

O objetivo é chegar numa máquina nova (ou num servidor via SSH) e, com um
comando, deixar o terminal com a mesma cara e os mesmos atalhos de sempre.

> Feito em torno do meu fluxo pessoal: Ghostty + zsh + Oh My Zsh (tema MTSH) +
> tmux + Neovim (LazyVim) + Catppuccin Mocha. Mas é 100% editável.

---

## Sumário

- [Como usar](#como-usar)
- [Perfis: desktop vs servidor](#perfis-desktop-vs-servidor)
- [Programas instalados e configurados](#programas-instalados-e-configurados)
  - [Terminal e shell](#terminal-e-shell)
  - [Prompt e tema](#prompt-e-tema)
  - [Busca e navegação](#busca-e-navegação)
  - [Multiplexador (tmux)](#multiplexador-tmux)
  - [Editor (Neovim + LazyVim)](#editor-neovim--lazyvim)
  - [Git](#git)
  - [Monitor e utilitários](#monitor-e-utilitários)
  - [Versionamento (opcional)](#versionamento-opcional)
- [Temas e fonte](#temas-e-fonte)
- [Arquivos de configuração criados](#arquivos-de-configuração-criados)
- [Por que o servidor não precisa de fontes](#por-que-o-servidor-não-precisa-de-fontes)
- [Roadmap](#roadmap)
- [Notas](#notas)

---

## Como usar

```bash
# 1) Baixa o repositório
git clone https://github.com/AlexsanderCallou/Meu-Terminal.git
cd Meu-Terminal

# 2) Roda o setup (auto-detecta desktop vs servidor)
bash script-linux.sh

# Ou escolhe explicitamente o perfil
bash script-linux.sh desktop     # máquina com interface gráfica
bash script-linux.sh server      # servidor headless / via SSH
```

Flags opcionais:

| Flag | Efeito |
|------|--------|
| `desktop` | Força o perfil desktop (Ghostty + checagem de fonte). |
| `server` | Força o perfil headless (sem Ghostty, sem fontes). |
| `--asdf` | Também instala o asdf + Node.js. |

O script é **idempotente**: pode rodar de novo sem duplicar nada. Arquivos que
já existiam são preservados como backup `*.bak-<timestamp>`.

> Precisa de `sudo` para instalar os pacotes do sistema — o próprio script
> chama `sudo` e o terminal pede a senha normalmente.

---

## Perfis: desktop vs servidor

| | **desktop** | **server** |
|---|---|---|
| Objetivo | Estação de trabalho com GUI | Servidor headless, acesso via SSH |
| Emulador | **Ghostty** | nenhum (o teu SSH client faz o papel) |
| Fontes Nerd Font | instaladas/checadas | desnecessárias (ver [nota](#por-que-o-servidor-não-precisa-de-fontes)) |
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

### Versionamento (opcional)

| Programa | O que é | Repositório |
|---|---|---|
| [asdf](https://asdf-vm.com) | Gerenciador de versões de linguagens (Node, Python, etc.). | [asdf-vm/asdf](https://github.com/asdf-vm/asdf) |
| [asdf-nodejs](https://github.com/asdf-vm/asdf-nodejs) | Plugin do asdf para instalar Node.js. | [asdf-vm/asdf-nodejs](https://github.com/asdf-vm/asdf-nodejs) |

> Ativado com a flag `--asdf`. Por padrão o script não instala linguagens —
> só o ambiente de terminal.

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
| `~/.zshrc` | Tema MTSH, plugins, PATH (`~/.local/bin`, `~/.asdf/shims`, `~/bin`), histórico de 100k linhas e o helper `clone`. |
| `~/.tmux.conf` | Mouse, numeração de janelas/painéis a partir de 1, modo vi, atalhos de split e tema Catppuccin Mocha. |
| `~/.config/nvim/` | Starter do LazyVim + `lua/plugins/colorscheme.lua` forçando o tema `catppuccin-mocha`. |
| `~/.config/ghostty/config` | Fonte, tamanho, ligaduras, transparência (5%), sem barra de título/abas, scrollback de 50 MB. *(só no perfil desktop)* |

---

## Por que o servidor não precisa de fontes

Quando você acessa um servidor via SSH, o servidor apenas **envia texto** pela
conexão. Quem desenha os caracteres (e, portanto, os glifos Nerd Font do tema
MTSH) é o **emulador de terminal no seu cliente** — por exemplo, o Ghostty do
seu laptop, que já tem a fonte instalada.

Por isso o perfil `server` não instala fontes: elas seriam inúteis lá. O tema
funciona normalmente, porque a renderização acontece do seu lado.

---

## Inventário completo da minha máquina (referência)

Além do que o script instala, este é o conjunto de programas que uso no dia a
dia — fica aqui como documentação do ambiente. O script **não** instala os itens
desta seção (são de contexto/uso pessoal).

### Editores e IDEs

| Programa | Descrição |
|---|---|
| VS Code | Editor principal (extensões: Python, SQL Server, PostgreSQL, .NET, Docker, Todo Tree). |
| Neovim + LazyVim | Editor de terminal (já coberto pelo script). |
| Kate / KWrite | Editores leves do KDE. |

### Navegação, arquivos e mídia

| Programa | Descrição |
|---|---|
| Google Chrome | Navegador principal. |
| Dolphin | Gerenciador de arquivos do KDE. |
| Okular | Leitor de PDF. |
| Gwenview | Visualizador de imagens. |
| VLC | Player de vídeo (instalado via Flatpak). |
| OBS Studio | Gravação e streaming de tela. |

### Comunicação e produtividade

| Programa | Descrição |
|---|---|
| Discord | Comunicação por voz/texto. |
| Spotify | Música. |
| LibreOffice | Suíte de escritório (RPM da distro). |
| KMail / Kontact | E-mail e PIM do KDE. |
| Bitwarden | Gerenciador de senhas (Flatpak, autostart). |

### Desenvolvimento e infra

| Programa | Descrição |
|---|---|
| Docker + Podman | Contêineres. |
| DBeaver | Cliente de banco de dados (SQL Server, PostgreSQL). |
| uv | Gerenciador de pacotes/ambientes Python. |
| FortiClient | VPN corporativa (obrigatória no trabalho). |
| OneDrive + OneDrive Tray | Sincronização com o OneDrive (autostart). |
| cloudflared | Túnel Cloudflare — usado no acesso SSH ao servidor `rocky`. |

### CAD e áudio

| Programa | Descrição |
|---|---|
| FreeCAD | CAD 3D (Flatpak, com MCP próprio). |
| Audacity | Edição de áudio. |
| Bottles | Execução de aplicações Windows via Wine. |

### Agentes de IA e MCP

| Programa | Descrição |
|---|---|
| Command Code | Agente de terminal principal. |
| Claude Code | Agente de terminal. |
| OpenAI Codex | Agente de terminal. |
| FreeCAD MCP | Servidor MCP para pilotar o FreeCAD. |
| Pen (pen.dev) | Servidor MCP de design. |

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

## Roadmap

- [ ] `script-windows.ps1` — versão para PowerShell / Windows Terminal.

---

## Notas

- O script **não** troca seu shell de login (`chsh`) nem força reboot; ele
  apenas avisa o comando caso você queira zsh como padrão.
- Scripts pessoais de máquina (ex.: `clima`, `connect-ollama-local`) ficam fora
  deste repositório — coloque os seus em `~/.local/bin`.
