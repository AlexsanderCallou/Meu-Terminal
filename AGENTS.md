# AGENTS.md

Guia para agentes de IA (Command Code, Codex, Claude etc.) que trabalhem neste
repositório.

## O que é

Este repo mantém o setup portátil do terminal do Alexsander. O alvo principal é
`script-linux.sh`: um script bash único, idempotente e **sem segredos**, que
configura o ambiente CLI em qualquer distro Linux.

## Regras ao editar

- Bash puro (não `zsh`). Pode usar `bash`; evite depender de binários que o próprio script ainda não instalou.
- **Idempotência**: rodar duas vezes não pode duplicar nada nem quebrar config.
- **Backups com timestamp** antes de sobrescrever arquivos existentes (`*.bak-<timestamp>`).
- **Nunca embutir segredos**: chaves, senhas, tokens, IPs corporativos ou VPN.
- **Não forçar** `chsh`, reboot nem troca de shell de login — só avisar o comando.
- Distros suportadas: Fedora/Rocky/Alma/RHEL (`dnf`), Debian/Ubuntu (`apt`), Arch (`pacman`), openSUSE (`zypper`).
- Respeitar binários que mudam de nome entre distros (`fdfind`→`fd`, `batcat`→`bat`).
- Testar sintaxe após editar: `bash -n script-linux.sh`.

## Convenções do usuário (taste)

- Terminal: **Ghostty** (desktop) + **zsh** + Oh My Zsh com tema **MTSH** (nunca Starship/P10k).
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
