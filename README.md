# Meu Terminal

Repositório com o setup portátil do teu terminal Linux: um único script bash
idempotente que instala e configura o ambiente CLI (zsh + Oh My Zsh/MTSH, tmux,
Neovim/LazyVim, lazygit, btop e utilitários) em qualquer distro.

## O que ele faz

- Detecta a distro (`dnf`/`apt`/`pacman`/`zypper`) e o perfil (**desktop** ou **servidor** headless).
- Instala: `zsh`, `fzf`, `zoxide`, `ripgrep`, `jq`, `tmux`, `neovim`, `btop` + extras (`bat`, `fd`, `fastfetch`, `lazygit`, `gh`).
- Configura zsh com Oh My Zsh + tema **MTSH** + `zsh-autosuggestions` + `zsh-syntax-highlighting`.
- Escreve `~/.tmux.conf` com tema **Catppuccin Mocha**.
- Instala Neovim com **LazyVim** + tema **Catppuccin Mocha**.
- No desktop: escreve a config do **Ghostty** (fonte `D2KodingLigature Nerd Font Mono`).

## Uso

```bash
bash script-linux.sh            # auto-detecta desktop vs servidor
bash script-linux.sh server     # força perfil servidor (headless, sem Ghostty)
bash script-linux.sh desktop    # força perfil desktop
bash script-linux.sh --asdf     # também instala asdf + Node.js
```

É idempotente: pode rodar de novo. Arquivos existentes recebem backup `*.bak-<timestamp>`.

## Perfis

- **desktop** — Ghostty + fonte Nerd Font. A fonte precisa estar em `~/.local/share/fonts`; o script avisa se não achar.
- **server** — sem emulador gráfico: o "terminal" é o SSH + tmux/zsh. Nada de Ghostty nem fontes (a renderização dos glifos acontece no cliente).

## Roadmap

- [ ] `script-windows.ps1` (PowerShell / Windows Terminal)

## Notas

- O script **não** força `chsh` nem muda teu shell de login sozinho; ele avisa o comando.
- Scripts pessoais de máquina (ex.: `clima`, `connect-ollama-local`) ficam fora deste repo — adiciona os teus em `~/.local/bin`.
