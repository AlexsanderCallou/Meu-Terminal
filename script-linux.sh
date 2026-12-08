#!/usr/bin/env bash
# =============================================================================
# Meu Terminal — script-linux.sh
# Setup portátil do terminal Linux: zsh + Oh My Zsh (MTSH), fzf, zoxide, tmux,
# Neovim (LazyVim + Catppuccin Mocha), lazygit, btop e utilitários CLI.
#
# Uso:
#   bash script-linux.sh              auto-detecta desktop vs servidor
#   bash script-linux.sh desktop      força perfil desktop (Ghostty + fonte)
#   bash script-linux.sh server       força perfil servidor (headless)
#   bash script-linux.sh --asdf       também instala asdf + Node.js
#
# Idempotente: pode rodar de novo. Arquivos existentes ganham backup *.bak-*.
# =============================================================================

set -euo pipefail

PROFILE=""
WITH_ASDF=0

usage() {
  cat <<'EOF'
Uso: bash script-linux.sh [desktop|server] [--asdf]

  desktop   força o perfil desktop (Ghostty + fonte Nerd Font)
  server    força o perfil servidor (headless, sem Ghostty)
  --asdf    instala também o asdf + Node.js (opcional)
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    desktop|server) PROFILE="$1" ;;
    --asdf) WITH_ASDF=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Argumento desconhecido: $1" >&2; usage; exit 2 ;;
  esac
  shift
done

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
if [ -t 1 ]; then
  B='\033[1m'; G='\033[32m'; Y='\033[33m'; R='\033[31m'; C='\033[36m'; N='\033[0m'
else
  B=''; G=''; Y=''; R=''; C=''; N=''
fi
info() { printf "${C}[info]${N}  %s\n" "$*"; }
step() { printf "\n${B}${G}==>${N} ${B}%s${N}\n" "$*"; }
warn() { printf "${Y}[aviso]${N} %s\n" "$*" >&2; }
die()  { printf "${R}[erro]${N}  %s\n" "$*" >&2; exit 1; }

backup_file() {
  local f="$1"
  [ -e "$f" ] || return 0
  local bak="$f.bak-$(date +%Y%m%d-%H%M%S)"
  [ -e "$bak" ] && bak="$bak-$$"
  cp -a "$f" "$bak"
  info "backup: $f -> $bak"
}

ensure_local_bin() {
  mkdir -p "$HOME/.local/bin"
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
  esac
}

as_root() {
  if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi
}

have() {
  command -v "$1" >/dev/null 2>&1
}

write_if_changed() {
  local dst="$1"
  local tmp; tmp="$(mktemp)"
  cat > "$tmp"
  if [ -f "$dst" ] && cmp -s "$tmp" "$dst"; then
    rm -f "$tmp"
    info "inalterado: $dst"
    return
  fi
  backup_file "$dst"
  chmod 644 "$tmp"
  mv "$tmp" "$dst"
  info "escrito: $dst"
}

# ---------------------------------------------------------------------------
# Detecção
# ---------------------------------------------------------------------------
detect_distro() {
  if [ -f /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    DISTRO_ID="${ID:-unknown}"
    DISTRO_NAME="${PRETTY_NAME:-$DISTRO_ID}"
    DISTRO_LIKE="${ID_LIKE:-}"
  else
    DISTRO_ID="unknown"; DISTRO_NAME="desconhecida"; DISTRO_LIKE=""
  fi

  PKG=""
  case "$DISTRO_ID" in
    fedora|rocky|almalinux|centos|rhel|ol|amzn) PKG="dnf" ;;
    debian|ubuntu|linuxmint|pop|elementary|zorin) PKG="apt" ;;
    arch|manjaro|endeavouros|artix) PKG="pacman" ;;
    opensuse-leap|opensuse-tumbleweed|sles) PKG="zypper" ;;
  esac
  if [ -z "$PKG" ]; then
    case "$DISTRO_LIKE" in
      *rhel*|*fedora*|*centos*) PKG="dnf" ;;
      *debian*|*ubuntu*) PKG="apt" ;;
      *arch*) PKG="pacman" ;;
      *suse*) PKG="zypper" ;;
    esac
  fi
  [ -n "$PKG" ] || die "Distro não suportada: $DISTRO_NAME ($DISTRO_ID)."
}

detect_profile() {
  if [ -n "$PROFILE" ]; then return; fi
  if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
    PROFILE="desktop"
  else
    PROFILE="server"
  fi
}

preflight() {
  step "Pré-requisitos"

  if [ "$(id -u)" -ne 0 ] && ! have sudo; then
    die "sudo não encontrado. Instale o sudo e adicione teu usuário ao grupo wheel/sudo."
  fi

  if ! getent hosts github.com >/dev/null 2>&1; then
    warn "Sem resolução DNS para github.com — downloads e clones podem falhar."
  fi
}

# ---------------------------------------------------------------------------
# Pacotes
# ---------------------------------------------------------------------------
# Mapa "comando pacote": o script só instala o pacote se o comando ainda não existe.
base_pkg_cmd() {
  printf '%s\n' \
    "git git" \
    "curl curl" \
    "wget wget" \
    "tar tar" \
    "unzip unzip" \
    "zsh zsh" \
    "fzf fzf" \
    "zoxide zoxide" \
    "rg ripgrep" \
    "jq jq" \
    "tmux tmux" \
    "nvim neovim" \
    "btop btop"
}

pkg_extra() {
  case "$PKG" in
    dnf)    echo "fd-find bat fastfetch lazygit gh" ;;
    apt)    echo "fd-find bat fastfetch lazygit gh" ;;
    pacman) echo "fd bat fastfetch lazygit gh" ;;
    zypper) echo "fd bat fastfetch lazygit gh" ;;
  esac
}

# Pacotes extras têm binários com nomes que mudam entre distros.
extra_present() {
  case "$1" in
    fd|fd-find) have fd || have fdfind ;;
    bat)        have bat || have batcat ;;
    *)          have "$1" ;;
  esac
}

install_packages() {
  step "Instalando pacotes CLI ($PKG: $DISTRO_NAME)"

  case "$PKG" in
    dnf)
      case "$DISTRO_ID" in
        rocky|almalinux|centos|rhel)
          if dnf repolist --enabled 2>/dev/null | grep -qi epel; then
            info "EPEL já habilitado"
          else
            info "Habilitando EPEL (RHEL-family)"
            as_root dnf install -y epel-release || warn "falhou ao instalar epel-release"
            as_root dnf config-manager --set-enabled crb 2>/dev/null || true
          fi
          ;;
      esac
      ;;
    apt)
      info "Atualizando índice de pacotes"
      as_root apt-get update -y
      ;;
    pacman)
      info "Sincronizando banco de dados"
      as_root pacman -Sy --noconfirm
      ;;
  esac

  # Base: instala apenas os pacotes cujo comando ainda não existe.
  local missing="" line cmd pkg
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    cmd="${line%% *}"; pkg="${line#* }"
    if have "$cmd"; then
      info "já instalado: $pkg"
    else
      missing="$missing $pkg"
    fi
  done < <(base_pkg_cmd)

  if [ -n "$missing" ]; then
    case "$PKG" in
      dnf)    as_root dnf install -y $missing ;;
      apt)    as_root apt-get install -y $missing ;;
      pacman) as_root pacman -S --needed --noconfirm $missing ;;
      zypper) as_root zypper --non-interactive install $missing ;;
    esac
  else
    info "pacotes base já todos instalados"
  fi

  # Extras: um a um, pulando o que já existe.
  local pkg
  for pkg in $(pkg_extra); do
    if extra_present "$pkg"; then
      info "já instalado: $pkg"
      continue
    fi
    case "$PKG" in
      dnf)    as_root dnf install -y "$pkg" && info "ok: $pkg" || warn "indisponível no dnf: $pkg" ;;
      apt)    as_root apt-get install -y "$pkg" && info "ok: $pkg" || warn "indisponível no apt: $pkg" ;;
      pacman) as_root pacman -S --needed --noconfirm "$pkg" && info "ok: $pkg" || warn "indisponível no pacman: $pkg" ;;
      zypper) as_root zypper --non-interactive install "$pkg" && info "ok: $pkg" || warn "indisponível no zypper: $pkg" ;;
    esac
  done

  ensure_local_bin
  if ! command -v fd >/dev/null 2>&1 && command -v fdfind >/dev/null 2>&1; then
    ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
    info "symlink: fd -> fdfind"
  fi
  if ! command -v bat >/dev/null 2>&1 && command -v batcat >/dev/null 2>&1; then
    ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat"
    info "symlink: bat -> batcat"
  fi
}

# ---------------------------------------------------------------------------
# Shell (zsh)
# ---------------------------------------------------------------------------
write_zshrc() {
  write_if_changed "$HOME/.zshrc" <<'EOF'
# ~/.zshrc — gerado pelo Meu Terminal (script-linux.sh)

export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="mtsh"

# Tema MTSH (https://github.com/FPGArtktic/ohmyzsh-mtsh-theme)
MTSH_GLYPHS=nerd
MTSH_SHOW_DATE=1
MTSH_SHOW_TIME=1
MTSH_SHOW_IP=1
MTSH_SHOW_CPU=1
MTSH_SHOW_RAM=1
MTSH_SHOW_USERS=0
MTSH_SHOW_GIT=1
MTSH_SHOW_STATUS=1
MTSH_SHOW_ELAPSED=1

plugins=(
  git
  zsh-autosuggestions
  zsh-syntax-highlighting
)

HISTFILE="$HOME/.zsh_history"
HISTSIZE=100000
SAVEHIST=100000

typeset -U path
path=("$HOME/.local/bin" "$HOME/bin" $path)
[ -d "$HOME/.asdf/shims" ] && path=("$HOME/.asdf/shims" $path)

zstyle ':completion:*' menu select

source "$ZSH/oh-my-zsh.sh"

[ -n "$(command -v fzf)" ] && source <(fzf --zsh)
[ -n "$(command -v zoxide)" ] && eval "$(zoxide init zsh)"

# clone: clona para ~/Projects/ThirdParty (padrão) ou ~/Projects/Code (-p).
clone() {
  local base="$HOME/Projects/ThirdParty"
  if [ "${1:-}" = "-p" ]; then
    shift
    base="$HOME/Projects/Code"
  fi
  if [ "$#" -eq 1 ]; then
    local repo="${1%/}"
    local name="${repo##*/}"
    name="${name%.git}"
    mkdir -p "$base"
    command git clone "$1" "$base/$name"
  else
    command git clone "$@"
  fi
}
EOF
}

setup_shell() {
  step "Shell: zsh + Oh My Zsh + MTSH + plugins"

  command -v zsh >/dev/null 2>&1 || die "zsh não instalado; instale primeiro."
  command -v git >/dev/null 2>&1 || die "git não instalado; instale primeiro."

  if [ -d "$HOME/.oh-my-zsh" ]; then
    info "Oh My Zsh já instalado"
  else
    info "Instalando Oh My Zsh"
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
  fi

  local custom="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
  mkdir -p "$custom/themes" "$custom/plugins"

  local theme="$custom/themes/mtsh.zsh-theme"
  if [ -f "$theme" ]; then
    info "Tema MTSH já instalado"
  else
    info "Baixando tema MTSH"
    curl -fsSL -o "$theme" https://raw.githubusercontent.com/FPGArtktic/ohmyzsh-mtsh-theme/master/mtsh.zsh-theme
  fi

  local za="$custom/plugins/zsh-autosuggestions"
  if [ -d "$za" ]; then
    info "zsh-autosuggestions já instalado"
  else
    git clone --depth 1 https://github.com/zsh-users/zsh-autosuggestions "$za"
  fi

  local zs="$custom/plugins/zsh-syntax-highlighting"
  if [ -d "$zs" ]; then
    info "zsh-syntax-highlighting já instalado"
  else
    git clone --depth 1 https://github.com/zsh-users/zsh-syntax-highlighting "$zs"
  fi

  write_zshrc
}

# ---------------------------------------------------------------------------
# tmux
# ---------------------------------------------------------------------------
write_tmux_conf() {
  write_if_changed "$HOME/.tmux.conf" <<'EOF'
# ~/.tmux.conf — gerado pelo Meu Terminal (Catppuccin Mocha)

set -g default-terminal "tmux-256color"
set -ga terminal-overrides ",*256col*:Tc"

set -g mouse on
set -g history-limit 50000
set -g base-index 1
setw -g pane-base-index 1
set -g renumber-windows on
setw -g mode-keys vi
set -g escape-time 10

# janelas e painéis
bind \\ split-window -h -c "#{pane_current_path}"
bind -  split-window -v -c "#{pane_current_path}"
bind c  new-window   -c "#{pane_current_path}"
unbind '"'
unbind %

# Catppuccin Mocha
set -g status-style "bg=#1e1e2e,fg=#cdd6f4"
set -g status-left "#[bg=#cba6f7,fg=#1e1e2e,bold] #S "
set -g status-right "#[bg=#313244,fg=#cdd6f4] #h %H:%M "
setw -g window-status-format "#[bg=#313244,fg=#6c7086] #I:#W "
setw -g window-status-current-format "#[bg=#89b4fa,fg=#1e1e2e,bold] #I:#W "
setw -g window-status-separator ""
EOF
}

setup_tmux() {
  step "tmux + config"
  command -v tmux >/dev/null 2>&1 || { warn "tmux não instalado; pulando"; return; }
  write_tmux_conf
}

# ---------------------------------------------------------------------------
# Neovim / LazyVim
# ---------------------------------------------------------------------------
write_lazyvim_colorscheme() {
  mkdir -p "$HOME/.config/nvim/lua/plugins"
  write_if_changed "$HOME/.config/nvim/lua/plugins/colorscheme.lua" <<'EOF'
return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    opts = {
      flavour = "mocha",
      transparent_background = false,
      auto_integrations = false,
    },
  },
  {
    "LazyVim/LazyVim",
    opts = { colorscheme = "catppuccin-mocha" },
  },
}
EOF
}

setup_nvim() {
  step "Neovim + LazyVim + Catppuccin Mocha"
  command -v nvim >/dev/null 2>&1 || { warn "neovim não instalado; pulando"; return; }

  if [ -d "$HOME/.config/nvim" ]; then
    info "Neovim já configurado; garantindo o tema"
    write_lazyvim_colorscheme
    return
  fi

  info "Clonando starter do LazyVim"
  git clone https://github.com/LazyVim/starter "$HOME/.config/nvim"
  rm -rf "$HOME/.config/nvim/.git"
  write_lazyvim_colorscheme
}

# ---------------------------------------------------------------------------
# Desktop (Ghostty)
# ---------------------------------------------------------------------------
write_ghostty_config() {
  mkdir -p "$HOME/.config/ghostty"
  write_if_changed "$HOME/.config/ghostty/config" <<'EOF'
# Ghostty — gerado pelo Meu Terminal
font-family = "D2KodingLigature Nerd Font Mono"
font-size = 12
font-feature = +liga
font-feature = +calt
scrollback-limit = 50000000
window-padding-x = 8
window-padding-y = 8
background-opacity = 0.95
window-decoration = none
gtk-titlebar = true
window-show-tab-bar = never
copy-on-select = true
EOF
}

setup_desktop() {
  step "Desktop: Ghostty + fonte Nerd Font"

  if command -v ghostty >/dev/null 2>&1; then
    write_ghostty_config
  else
    warn "ghostty não encontrado; instale o Ghostty e rode de novo"
  fi

  if fc-list 2>/dev/null | grep -qi "D2KodingLigature Nerd Font"; then
    info "Fonte Nerd Font encontrada"
  else
    warn "Fonte 'D2KodingLigature Nerd Font Mono' não encontrada"
    warn "Instale em ~/.local/share/fonts e rode: fc-cache -f"
  fi
}

# ---------------------------------------------------------------------------
# asdf (opcional)
# ---------------------------------------------------------------------------
setup_asdf() {
  step "asdf + Node.js (opcional)"

  if [ -d "$HOME/.asdf" ]; then
    info "asdf já instalado"
  else
    git clone https://github.com/asdf-vm/asdf.git "$HOME/.asdf"
  fi

  # shellcheck disable=SC1091
  . "$HOME/.asdf/asdf.sh" 2>/dev/null || true

  if ! asdf plugin list 2>/dev/null | grep -qx nodejs; then
    asdf plugin add nodejs https://github.com/asdf-vm/asdf-nodejs.git
  fi
  if asdf install nodejs latest; then
    asdf global nodejs latest
  else
    warn "falhou ao instalar Node.js via asdf (rode: asdf install nodejs <versão>)"
  fi
}

# ---------------------------------------------------------------------------
# Relatório
# ---------------------------------------------------------------------------
print_report() {
  step "Concluído"
  info "Perfil: $PROFILE | Distro: $DISTRO_NAME | Gerenciador: $PKG"

  local c
  for c in zsh git tmux nvim lazygit btop fzf zoxide fd bat rg fastfetch gh; do
    if command -v "$c" >/dev/null 2>&1; then
      info "ok   : $c ($(command -v "$c"))"
    else
      warn "falta: $c"
    fi
  done

  if [ "$PROFILE" = desktop ]; then
    if command -v ghostty >/dev/null 2>&1; then
      info "ok   : ghostty ($(command -v ghostty))"
    else
      warn "falta: ghostty"
    fi
  fi

  if [ "$SHELL" != "$(command -v zsh)" ]; then
    warn "zsh ainda não é o shell de login. Para trocar: chsh -s $(command -v zsh)"
  fi
  info "Backups de arquivos antigos: *.bak-<timestamp>"
}

# ---------------------------------------------------------------------------
main() {
  step "Meu Terminal — setup do terminal Linux"
  detect_distro
  detect_profile
  info "Distro: $DISTRO_NAME ($DISTRO_ID) | Gerenciador: $PKG | Perfil: $PROFILE"
  preflight

  install_packages
  setup_shell
  setup_tmux
  setup_nvim
  [ "$PROFILE" = desktop ] && setup_desktop
  [ "$WITH_ASDF" = 1 ] && setup_asdf
  print_report
}

main
