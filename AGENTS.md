# AGENTS.md

Guia para agentes de IA (Command Code, Codex, Claude etc.) que trabalhem neste
repositório.

## O que é

Este repo mantém o setup portátil do terminal do Alexsander. O alvo principal é
`script-linux.sh`: um script bash único, idempotente e **sem segredos**, que
configura o ambiente CLI em qualquer distro Linux.

Há também o `script-windows.ps1` (PowerShell 7 + Windows Terminal + oh-my-posh),
que **espelha** a lógica do Linux: mesmo wizard instalar / adicionar / rollback,
mesma filosofia (idempotente, sem segredos, backups com timestamp). Equivalências:
zsh→pwsh, Oh My Zsh/MTSH→oh-my-posh (Catppuccin Mocha), `~/.zshrc.local`→
`Microsoft.PowerShell_profile.local.ps1`, pacotes→winget (apps) + scoop (CLI).
`tmux` fica de fora no Windows (não é nativo).

## Regras ao editar

- Bash puro (não `zsh`). Pode usar `bash`; evite depender de binários que o próprio script ainda não instalou.
- **Idempotência**: rodar duas vezes não pode duplicar nada nem quebrar config.
- **Backups com timestamp** antes de sobrescrever arquivos existentes (`*.bak-<timestamp>`).
- **Nunca embutir segredos**: chaves, senhas, tokens, IPs corporativos ou VPN.
- **Não forçar** `chsh`, reboot nem troca de shell de login: para o shell, **perguntar** (opt-in, default *não*) e só trocar com consentimento; nunca trocar sem perguntar nem em modo não-interativo (aí, só avisar o comando).
- Distros suportadas: Fedora/Rocky/Alma/RHEL (`dnf`), Debian/Ubuntu (`apt`), Arch (`pacman`), openSUSE (`zypper`).
- Respeitar binários que mudam de nome entre distros (`fdfind`→`fd`, `batcat`→`bat`).
- Testar sintaxe após editar: `bash -n script-linux.sh`.

## Convenções do usuário (taste)

- Terminal: **Ghostty** (desktop) + **zsh** + Oh My Zsh com tema **MTSH** (nunca Starship/P10k).
- Ghostty: janela sem bordas e **barra de abas no rodapé** como lista crua (via `~/.config/ghostty/tabs.css`), sem pílulas/botões.
- Ghostty splits no estilo **vim**: `Ctrl+Alt+h/j/k/l` navega, `Ctrl+Alt+Shift+h/j/k/l` redimensiona. O `Super+Ctrl+Shift+setas` fica **solto de propósito** (`unbind`) porque colide com o KWin (`Meta+Ctrl+Shift+setas` = mover janela entre áreas de trabalho) — não reintroduzir.
- Tema de cores: **Catppuccin Mocha** (coerente entre Ghostty/tmux/Neovim).
- Fonte: **D2KodingLigature Nerd Font Mono**, tamanho 12.
- Plugins zsh: `git`, `zsh-autosuggestions`, `zsh-syntax-highlighting` (este último por último).
- Servidores headless: sem Ghostty/fontes; **zsh + tmux + Neovim** é o "terminal".
- Node.js gerenciado por **asdf** (não NVM/DNF).

## Como validar

```bash
bash -n script-linux.sh          # sintaxe
bash script-linux.sh server      # teste headless (num container/VM)
```

Windows (dá pra validar sem Windows): `PSScriptAnalyzer` + o parser do PowerShell
localmente (pwsh user-space serve), e o workflow `.github/workflows/windows.yml`
roda o script de verdade no `windows-latest`. Lint configurado em
`PSScriptAnalyzerSettings.psd1`; o `.ps1` é salvo em **UTF-8 com BOM** (pro 5.1
ler os acentos).
