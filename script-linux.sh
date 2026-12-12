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
ACTION=""                                     # install | add | rollback (vazio => wizard)
ADD_MODE=0                                     # 1 = "adicionar às existentes" (não sobrescreve)
SNAPSHOT_ROOT="$HOME/.local/share/meu-terminal/snapshots"
SNAPSHOT_DIR=""                               # definido em snap_begin (na instalação)
MANIFEST=""                                   # $SNAPSHOT_DIR/manifest.tsv

usage() {
  cat <<'EOF'
Uso: bash script-linux.sh [install|add|rollback] [desktop|server] [--asdf]

  install   instalação nova — gera os configs no padrão do script (sobrescreve,
            com backup). Ideal para máquina nova ou para resetar ao padrão.
  add       adicionar às existentes — aplica o setup SEM destruir o que você já
            tem: não sobrescreve configs existentes e, no ~/.zshrc, move as suas
            linhas próprias para ~/.zshrc.local (que o script nunca toca).
  rollback  desfaz a última instalação — restaura os arquivos ao estado anterior
            e remove SÓ o que o script criou. NÃO desinstala pacotes de sistema.
  desktop   força o perfil desktop (Ghostty + fonte Nerd Font)
  server    força o perfil servidor (headless, sem Ghostty)
  --asdf    instala também o asdf + Node.js (opcional)

Sem ação e num terminal interativo, o script pergunta o que fazer.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    install|nova)         ACTION="install" ;;
    add|adicionar|merge)  ACTION="add" ;;
    rollback)             ACTION="rollback" ;;
    desktop|server)       PROFILE="$1" ;;
    --asdf)               WITH_ASDF=1 ;;
    -h|--help)            usage; exit 0 ;;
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

# ---------------------------------------------------------------------------
# Snapshot / manifesto — base do rollback
#
# Regra de ouro: o manifesto só é escrito no MOMENTO da ação, refletindo o que
# de fato aconteceu:
#   created  = o script criou o item do zero  -> rollback REMOVE
#   modified = o item já existia e foi trocado -> rollback RESTAURA o original
# Assim o rollback nunca remove algo que o usuário já tinha antes.
# Formato do manifesto (TSV): <action>\t<kind>\t<path>   (kind: file|dir|bin)
# ---------------------------------------------------------------------------
snap_begin() {
  SNAPSHOT_DIR="$SNAPSHOT_ROOT/$(date +%Y%m%d-%H%M%S)"
  [ -e "$SNAPSHOT_DIR" ] && SNAPSHOT_DIR="$SNAPSHOT_DIR-$$"
  mkdir -p "$SNAPSHOT_DIR/files"
  MANIFEST="$SNAPSHOT_DIR/manifest.tsv"
  : > "$MANIFEST"
  info "snapshot: $SNAPSHOT_DIR"
}

snap_mark() {  # snap_mark <action> <kind> <path>
  [ -n "$MANIFEST" ] || return 0
  printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$MANIFEST"
}

# Verdadeiro se o caminho já foi registrado no manifesto (o 1º snapshot vence:
# evita que um passo posterior sobrescreva o original capturado antes).
snap_seen() {  # snap_seen <path>
  [ -n "$MANIFEST" ] && [ -f "$MANIFEST" ] || return 1
  awk -F'\t' -v p="$1" '$3==p{f=1} END{exit !f}' "$MANIFEST"
}

# Guarda a cópia original de um arquivo (antes de sobrescrever) dentro do snapshot.
snap_save_original() {
  local path="$1" dest
  [ -n "$SNAPSHOT_DIR" ] || return 0
  [ -f "$path" ] || return 0
  dest="$SNAPSHOT_DIR/files$path"
  mkdir -p "$(dirname "$dest")"
  cp -a "$path" "$dest"
}

# Registra criação de um dir/binário SÓ se ele não existia antes da ação.
snap_note_created() {  # snap_note_created <kind> <path> <existia_antes:0|1>
  if [ "$3" -eq 0 ] && [ -e "$2" ]; then
    snap_mark created "$1" "$2"
  fi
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
  if snap_seen "$dst"; then
    :   # já registrado antes (ex.: ~/.zshrc capturado antes do Oh My Zsh)
  elif [ -e "$dst" ]; then
    snap_save_original "$dst"
    snap_mark modified file "$dst"
  else
    snap_mark created file "$dst"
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
    "rg ripgrep" \
    "jq jq" \
    "tmux tmux" \
    "btop btop" \
    "tree tree" \
    "zip zip" \
    "mosh mosh"
}

pkg_extra() {
  case "$PKG" in
    dnf)    echo "fd-find bat fastfetch 7zip bind-utils moby-engine" ;;
    apt)    echo "fd-find bat fastfetch p7zip-full dnsutils docker.io" ;;
    pacman) echo "fd bat fastfetch p7zip bind docker" ;;
    zypper) echo "fd bat fastfetch p7zip bind-utils docker" ;;
  esac
}

# Pacotes extras têm binários cujos nomes mudam entre distros (ou cujo pacote
# muda de nome). O mapa abaixo diz, para cada nome de pacote, qual comando ele
# fornece — assim o script pula o que já existe.
extra_present() {
  case "$1" in
    fd|fd-find)                   have fd || have fdfind ;;
    bat)                          have bat || have batcat ;;
    gh|github-cli)                have gh ;;
    7zip|p7zip|p7zip-full)        have 7z || have 7zz || have 7za ;;
    bind-utils|dnsutils|bind)     have dig ;;
    moby-engine|docker.io|docker) have docker ;;
    *)                            have "$1" ;;
  esac
}

# ---------------------------------------------------------------------------
# Handlers por pacote — para os que o repo nativo não cobre bem (sobretudo na
# família EL). Cada um tem a MELHOR cadeia pro seu caso; nada de motor universal.
# Todos são idempotentes (curto-circuitam em `have`) e nunca matam o script.
# ---------------------------------------------------------------------------

# zoxide: o EPEL 10 não tem build el10. Cadeia: pacote nativo → Snap (se houver)
# → COPR atim/zoxide (dnf) → release oficial do GitHub (binário estático musl em
# ~/.local/bin). Obs.: "snap" aqui é o snapd — nada a ver com os snap_* do
# snapshot/rollback.
install_zoxide() {
  have zoxide && { info "já instalado: zoxide"; return 0; }
  info "Instalando o zoxide"

  case "$PKG" in
    dnf)    as_root dnf install -y zoxide || true ;;
    apt)    as_root apt-get install -y zoxide || true ;;
    pacman) as_root pacman -S --needed --noconfirm zoxide || true ;;
    zypper) as_root zypper --non-interactive install zoxide || true ;;
  esac
  have zoxide && { info "ok: zoxide (via $PKG)"; return 0; }

  if have snap; then
    info "sem zoxide no $PKG; tentando via Snap"
    as_root snap install zoxide || true
    have zoxide && { info "ok: zoxide (via Snap)"; return 0; }
  fi

  if [ "$PKG" = dnf ]; then
    info "sem zoxide; tentando via COPR atim/zoxide"
    as_root dnf install -y 'dnf-command(copr)' || true
    as_root dnf copr enable -y atim/zoxide || true
    as_root dnf install -y zoxide || true
    have zoxide && { info "ok: zoxide (via COPR)"; return 0; }
  fi

  # Fallback: release oficial do GitHub (binário estático musl) -> ~/.local/bin.
  local arch
  case "$(uname -m)" in
    x86_64)  arch="x86_64" ;;
    aarch64) arch="aarch64" ;;
    *)       warn "arch $(uname -m) sem binário oficial de zoxide; seguindo sem ele."; return 0 ;;
  esac
  info "sem pacote de zoxide; tentando o release oficial (~/.local/bin)"
  ensure_local_bin
  local json ver tmp url existed=0
  json="$(curl -fsSL https://api.github.com/repos/ajeetdsouza/zoxide/releases/latest || true)"
  ver="$(printf '%s' "$json" | grep -oE '"tag_name": *"v[0-9.]+"' | grep -oE 'v[0-9.]+' | head -n1 || true)"
  if [ -z "$ver" ]; then
    warn "não obtive a versão do zoxide; seguindo sem ele."
    return 0
  fi
  tmp="$(mktemp -d)"
  url="https://github.com/ajeetdsouza/zoxide/releases/download/${ver}/zoxide-${ver#v}-${arch}-unknown-linux-musl.tar.gz"
  [ -e "$HOME/.local/bin/zoxide" ] && existed=1
  if curl -fsSL "$url" -o "$tmp/zoxide.tar.gz" && tar -xzf "$tmp/zoxide.tar.gz" -C "$tmp" && [ -f "$tmp/zoxide" ]; then
    install -m 0755 "$tmp/zoxide" "$HOME/.local/bin/zoxide"
    snap_note_created bin "$HOME/.local/bin/zoxide" "$existed"
    info "ok: zoxide (via release ${ver})"
  else
    warn "falhou baixar/extrair o zoxide; seguindo sem ele."
  fi
  rm -rf "$tmp"
  return 0
}

# Neovim: na família EL o repo nativo nem sempre tem (el10 não tem no base/EPEL).
# Cadeia: pacote nativo → Snap (--classic, se houver) → release oficial do GitHub
# (tarball nvim-linux-<arch> em ~/.local/opt + symlink em ~/.local/bin).
install_neovim() {
  have nvim && { info "já instalado: neovim"; return 0; }
  info "Instalando o Neovim"

  case "$PKG" in
    dnf)    as_root dnf install -y neovim || true ;;
    apt)    as_root apt-get install -y neovim || true ;;
    pacman) as_root pacman -S --needed --noconfirm neovim || true ;;
    zypper) as_root zypper --non-interactive install neovim || true ;;
  esac
  have nvim && { info "ok: neovim (via $PKG)"; return 0; }

  if have snap; then
    info "sem neovim no $PKG; tentando via Snap"
    as_root snap install nvim --classic || true
    have nvim && { info "ok: neovim (via Snap)"; return 0; }
  fi

  # Fallback: release oficial do GitHub -> ~/.local (user-space, sem root).
  local arch
  case "$(uname -m)" in
    x86_64)  arch="x86_64" ;;
    aarch64) arch="arm64" ;;
    *)       warn "arch $(uname -m) sem binário oficial de neovim; seguindo sem ele."; return 0 ;;
  esac
  info "sem pacote de neovim; tentando o release oficial (~/.local)"
  ensure_local_bin
  local tmp url dir existed_opt=0 existed_dir=0 existed_bin=0
  tmp="$(mktemp -d)"
  url="https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${arch}.tar.gz"
  dir="$HOME/.local/opt/nvim-linux-${arch}"
  [ -e "$HOME/.local/opt" ] && existed_opt=1
  [ -e "$dir" ] && existed_dir=1
  [ -e "$HOME/.local/bin/nvim" ] && existed_bin=1
  if curl -fsSL "$url" -o "$tmp/nvim.tar.gz" \
      && tar -xzf "$tmp/nvim.tar.gz" -C "$tmp" \
      && [ -x "$tmp/nvim-linux-${arch}/bin/nvim" ]; then
    mkdir -p "$HOME/.local/opt"
    rm -rf "$dir"
    mv "$tmp/nvim-linux-${arch}" "$dir"
    ln -sf "$dir/bin/nvim" "$HOME/.local/bin/nvim"
    # Ordem no manifesto: pai (~/.local/opt) antes do filho; o rollback é
    # reverso, então remove o symlink, depois o dir do nvim, por fim o ~/.local/opt
    # (só se o script o criou agora — se já existia, não é mexido).
    snap_note_created dir "$HOME/.local/opt" "$existed_opt"
    snap_note_created dir "$dir" "$existed_dir"
    snap_note_created bin "$HOME/.local/bin/nvim" "$existed_bin"
    info "ok: neovim (via release oficial)"
  else
    warn "falhou baixar/extrair o Neovim; seguindo sem ele."
  fi
  rm -rf "$tmp"
  return 0
}

# GitHub CLI (gh): o método recomendado é o repo oficial (cli.github.com), pois
# o gh nem sempre está — ou está velho — nos repos das distros.
install_gh() {
  have gh && { info "já instalado: gh"; return 0; }
  info "Instalando o GitHub CLI (gh)"
  local ts; ts="$(date +%Y%m%d-%H%M%S)"
  case "$PKG" in
    dnf)
      local repo=/etc/yum.repos.d/github-cli.repo
      [ -f "$repo" ] && as_root cp -a "$repo" "$repo.bak-$ts"
      curl -fsSL https://cli.github.com/packages/rpm/gh-cli.repo | as_root tee "$repo" >/dev/null || true
      as_root dnf install -y gh || true
      ;;
    apt)
      local key=/etc/apt/keyrings/githubcli-archive-keyring.gpg
      local src=/etc/apt/sources.list.d/github-cli.list
      as_root mkdir -p /etc/apt/keyrings
      [ -f "$src" ] && as_root cp -a "$src" "$src.bak-$ts"
      curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | as_root tee "$key" >/dev/null || true
      as_root chmod go+r "$key" || true
      echo "deb [arch=$(dpkg --print-architecture) signed-by=$key] https://cli.github.com/packages stable main" \
        | as_root tee "$src" >/dev/null || true
      as_root apt-get update -y || true
      as_root apt-get install -y gh || true
      ;;
    pacman) as_root pacman -S --needed --noconfirm github-cli || true ;;
    zypper) as_root zypper --non-interactive install gh || true ;;
  esac
  have gh && { info "ok: gh"; return 0; }
  warn "não consegui instalar o gh; seguindo sem ele."
  return 0
}

# lazygit: raramente está no repo nativo (EL não tem). Cadeia: nativo → COPR
# atim/lazygit (dnf) → binário oficial do release do GitHub em ~/.local/bin.
install_lazygit() {
  have lazygit && { info "já instalado: lazygit"; return 0; }
  info "Instalando o lazygit"

  case "$PKG" in
    apt)    as_root apt-get install -y lazygit || true ;;
    pacman) as_root pacman -S --needed --noconfirm lazygit || true ;;
    zypper) as_root zypper --non-interactive install lazygit || true ;;
    dnf)
      as_root dnf install -y lazygit || true
      have lazygit || {
        info "sem lazygit; tentando via COPR atim/lazygit"
        as_root dnf install -y 'dnf-command(copr)' || true
        as_root dnf copr enable -y atim/lazygit || true
        as_root dnf install -y lazygit || true
      }
      ;;
  esac
  have lazygit && { info "ok: lazygit (via pacote)"; return 0; }

  # Fallback: release oficial do GitHub -> ~/.local/bin (user-space, sem root).
  local arch
  case "$(uname -m)" in
    x86_64)  arch="x86_64" ;;
    aarch64) arch="arm64" ;;
    armv*)   arch="armv6" ;;
    *)       warn "arch $(uname -m) sem binário de lazygit; seguindo sem ele."; return 0 ;;
  esac
  info "sem pacote de lazygit; tentando o release oficial (~/.local/bin)"
  ensure_local_bin
  local json ver
  json="$(curl -fsSL https://api.github.com/repos/jesseduffield/lazygit/releases/latest || true)"
  ver="$(printf '%s' "$json" | grep -oE '"tag_name": *"v[0-9.]+"' | grep -oE 'v[0-9.]+' | head -n1 || true)"
  if [ -z "$ver" ]; then
    warn "não obtive a versão do lazygit; seguindo sem ele."
    return 0
  fi
  local tmp url existed=0
  tmp="$(mktemp -d)"
  url="https://github.com/jesseduffield/lazygit/releases/download/${ver}/lazygit_${ver#v}_Linux_${arch}.tar.gz"
  [ -e "$HOME/.local/bin/lazygit" ] && existed=1
  if curl -fsSL "$url" -o "$tmp/lazygit.tar.gz" && tar -xzf "$tmp/lazygit.tar.gz" -C "$tmp" lazygit; then
    install -m 0755 "$tmp/lazygit" "$HOME/.local/bin/lazygit"
    snap_note_created bin "$HOME/.local/bin/lazygit" "$existed"
    info "ok: lazygit (via release ${ver})"
  else
    warn "falhou baixar/extrair o lazygit; seguindo sem ele."
  fi
  rm -rf "$tmp"
  return 0
}

install_packages() {
  step "Instalando pacotes CLI ($PKG: $DISTRO_NAME)"

  case "$PKG" in
    dnf)
      case "$DISTRO_ID" in
        rocky|almalinux|centos|rhel)
          if dnf repolist --enabled 2>/dev/null | grep -i epel >/dev/null; then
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
    # Tenta o lote de uma vez (rápido no caso comum). Se falhar — p.ex. um pacote
    # não existe no repo desta distro —, cai pro modo um-a-um para NÃO abortar o
    # resto nem matar o script (set -euo pipefail), igual ao loop de extras.
    local batch_ok=1 p
    case "$PKG" in
      dnf)    as_root dnf install -y $missing || batch_ok=0 ;;
      apt)    as_root apt-get install -y $missing || batch_ok=0 ;;
      pacman) as_root pacman -S --needed --noconfirm $missing || batch_ok=0 ;;
      zypper) as_root zypper --non-interactive install $missing || batch_ok=0 ;;
    esac
    if [ "$batch_ok" -eq 0 ]; then
      warn "lote base falhou; instalando um a um (algum pacote pode não existir no repo)"
      for p in $missing; do
        case "$PKG" in
          dnf)    as_root dnf install -y "$p" && info "ok: $p" || warn "indisponível no dnf: $p" ;;
          apt)    as_root apt-get install -y "$p" && info "ok: $p" || warn "indisponível no apt: $p" ;;
          pacman) as_root pacman -S --needed --noconfirm "$p" && info "ok: $p" || warn "indisponível no pacman: $p" ;;
          zypper) as_root zypper --non-interactive install "$p" && info "ok: $p" || warn "indisponível no zypper: $p" ;;
        esac
      done
    fi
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

  # Pacotes com tratamento específico (fora do repo nativo em parte das distros).
  install_neovim
  install_zoxide
  install_gh
  install_lazygit

  # wl-clipboard: só faz sentido em Wayland (wl-copy/wl-paste).
  if [ -n "${WAYLAND_DISPLAY:-}" ] || [ "${XDG_SESSION_TYPE:-}" = "wayland" ]; then
    if have wl-copy; then
      info "já instalado: wl-clipboard"
    else
      case "$PKG" in
        dnf)    as_root dnf install -y wl-clipboard && info "ok: wl-clipboard" || warn "indisponível: wl-clipboard" ;;
        apt)    as_root apt-get install -y wl-clipboard && info "ok: wl-clipboard" || warn "indisponível: wl-clipboard" ;;
        pacman) as_root pacman -S --needed --noconfirm wl-clipboard && info "ok: wl-clipboard" || warn "indisponível: wl-clipboard" ;;
        zypper) as_root zypper --non-interactive install wl-clipboard && info "ok: wl-clipboard" || warn "indisponível: wl-clipboard" ;;
      esac
    fi
  else
    info "ambiente não-Wayland; pulando wl-clipboard"
  fi

  ensure_local_bin
  local e
  if ! command -v fd >/dev/null 2>&1 && command -v fdfind >/dev/null 2>&1; then
    e=0; [ -e "$HOME/.local/bin/fd" ] && e=1
    ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
    info "symlink: fd -> fdfind"
    snap_note_created bin "$HOME/.local/bin/fd" "$e"
  fi
  if ! command -v bat >/dev/null 2>&1 && command -v batcat >/dev/null 2>&1; then
    e=0; [ -e "$HOME/.local/bin/bat" ] && e=1
    ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat"
    info "symlink: bat -> batcat"
    snap_note_created bin "$HOME/.local/bin/bat" "$e"
  fi
}

# ---------------------------------------------------------------------------
# Shell (zsh)
# ---------------------------------------------------------------------------
# No modo "adicionar", mantém intacto um arquivo de config que já existe.
add_mode_keep() {  # retorna 0 (pular/manter) se ADD_MODE e o arquivo já existe
  [ "$ADD_MODE" = 1 ] && [ -e "$1" ]
}

# Conteúdo padrão do ~/.zshrc (portátil, sem segredos). No fim, carrega o
# ~/.zshrc.local, onde ficam as configurações pessoais de cada máquina.
zshrc_template() {
  cat <<'EOF'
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

# fzf: usa a integração nova (fzf >= 0.48) quando houver; senão, cai nos
# scripts de key-bindings/completion que a distro instala (fzf antigo).
if command -v fzf >/dev/null 2>&1; then
  if fzf --zsh >/dev/null 2>&1; then
    source <(fzf --zsh)
  else
    for _f in /usr/share/fzf/shell/key-bindings.zsh /usr/share/doc/fzf/examples/key-bindings.zsh \
              /usr/share/fzf/shell/completion.zsh  /usr/share/doc/fzf/examples/completion.zsh; do
      [ -r "$_f" ] && source "$_f"
    done
    unset _f
  fi
fi

[ -n "$(command -v zoxide)" ] && eval "$(zoxide init zsh)"

# Command Code: usa wl-paste no Wayland (evita o Ctrl+V travado em "Pasting…").
export COMMANDCODE_CLIPBOARD_NO_NATIVE=1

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

# Configurações pessoais desta máquina — o script NUNCA sobrescreve este arquivo.
[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"
EOF
}

write_zshrc() {
  local dst="$HOME/.zshrc"

  # Modo "adicionar": preserva as suas linhas próprias (as que não fazem parte
  # do template) em ~/.zshrc.local, que o template carrega no fim. A fonte é a
  # cópia do seu .zshrc ORIGINAL guardada no snapshot (antes do Oh My Zsh mexer).
  if [ "$ADD_MODE" = 1 ] && [ -n "$SNAPSHOT_DIR" ] && [ -f "$SNAPSHOT_DIR/files$dst" ]; then
    local orig="$SNAPSHOT_DIR/files$dst" local_f="$HOME/.zshrc.local" std personal
    std="$(mktemp)"; zshrc_template > "$std"
    # Linhas que estão no SEU .zshrc e não no template, descartando: linhas em
    # branco, comentários, e o que o template já cobre (framework do OMZ, PATH,
    # fzf/zoxide, histórico) — para o .zshrc.local ficar só com o que é seu.
    personal="$(grep -vxF -f "$std" "$orig" 2>/dev/null \
      | grep -vE '^[[:space:]]*(#.*)?$' \
      | grep -vE '^(export ZSH=|ZSH_THEME=|MTSH_|HISTFILE=|HISTSIZE=|SAVEHIST=|typeset -U path|path=\(|zstyle |source "\$ZSH/oh-my-zsh\.sh")' \
      | grep -vE 'fzf --zsh|zoxide init|COMMANDCODE_CLIPBOARD_NO_NATIVE' \
      || true)"
    rm -f "$std"
    if [ -n "$personal" ]; then
      if [ -e "$local_f" ]; then
        snap_save_original "$local_f"; snap_mark modified file "$local_f"
        personal="$(printf '%s\n' "$personal" | grep -vxF -f "$local_f" 2>/dev/null || true)"
      else
        snap_mark created file "$local_f"
      fi
      if [ -n "$personal" ]; then
        {
          printf '\n# --- linhas pessoais preservadas pelo meu-terminal (%s) ---\n' "$(date +%Y-%m-%d)"
          printf '%s\n' "$personal"
        } >> "$local_f"
        info "linhas pessoais preservadas em $local_f"
      fi
    fi
  fi

  write_if_changed "$dst" < <(zshrc_template)
}

setup_shell() {
  step "Shell: zsh + Oh My Zsh + MTSH + plugins"

  command -v zsh >/dev/null 2>&1 || die "zsh não instalado; instale primeiro."
  command -v git >/dev/null 2>&1 || die "git não instalado; instale primeiro."

  # O instalador do Oh My Zsh reescreve o ~/.zshrc. Capturamos o original ANTES
  # dele rodar, para o rollback restaurar o teu arquivo de verdade (e não o
  # template do OMZ). O 1º snapshot vence (write_zshrc não re-registra depois).
  local zshrc="$HOME/.zshrc"
  if [ -e "$zshrc" ]; then
    snap_save_original "$zshrc"
    snap_mark modified file "$zshrc"
  else
    snap_mark created file "$zshrc"
  fi

  if [ -d "$HOME/.oh-my-zsh" ]; then
    info "Oh My Zsh já instalado"
  else
    info "Instalando Oh My Zsh"
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended \
      || warn "falhou instalar o Oh My Zsh (rede?); rode o script de novo quando houver conexão"
    [ -d "$HOME/.oh-my-zsh" ] && snap_mark created dir "$HOME/.oh-my-zsh"
  fi

  local custom="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
  mkdir -p "$custom/themes" "$custom/plugins"

  local theme="$custom/themes/mtsh.zsh-theme"
  if [ -f "$theme" ]; then
    info "Tema MTSH já instalado"
  else
    info "Baixando tema MTSH"
    curl -fsSL -o "$theme" https://raw.githubusercontent.com/FPGArtktic/ohmyzsh-mtsh-theme/master/mtsh.zsh-theme \
      || { rm -f "$theme"; warn "falhou baixar o tema MTSH (rede?); o zsh usará o tema padrão até você rodar de novo"; }
    [ -f "$theme" ] && snap_mark created file "$theme"
  fi

  local za="$custom/plugins/zsh-autosuggestions"
  if [ -d "$za" ]; then
    info "zsh-autosuggestions já instalado"
  else
    git clone --depth 1 https://github.com/zsh-users/zsh-autosuggestions "$za" \
      || warn "falhou clonar zsh-autosuggestions"
    [ -d "$za" ] && snap_mark created dir "$za"
  fi

  local zs="$custom/plugins/zsh-syntax-highlighting"
  if [ -d "$zs" ]; then
    info "zsh-syntax-highlighting já instalado"
  else
    git clone --depth 1 https://github.com/zsh-users/zsh-syntax-highlighting "$zs" \
      || warn "falhou clonar zsh-syntax-highlighting"
    [ -d "$zs" ] && snap_mark created dir "$zs"
  fi

  write_zshrc
}

# ---------------------------------------------------------------------------
# tmux
# ---------------------------------------------------------------------------
write_tmux_conf() {
  if add_mode_keep "$HOME/.tmux.conf"; then
    info "mantido (modo adicionar): ~/.tmux.conf"; return
  fi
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
  if add_mode_keep "$HOME/.config/nvim/lua/plugins/colorscheme.lua"; then
    info "mantido (modo adicionar): nvim colorscheme.lua"; return
  fi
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

# Picker de projetos do snacks.nvim apontando para ~/Projects (e variações).
write_lazyvim_projects() {
  if add_mode_keep "$HOME/.config/nvim/lua/plugins/projects.lua"; then
    info "mantido (modo adicionar): nvim projects.lua"; return
  fi
  mkdir -p "$HOME/.config/nvim/lua/plugins"
  write_if_changed "$HOME/.config/nvim/lua/plugins/projects.lua" <<'EOF'
return {
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          projects = {
            dev = { "~/Projects", "~/dev", "~/projects" },
            max_depth = 3,
          },
        },
      },
    },
  },
}
EOF
}

setup_nvim() {
  step "Neovim + LazyVim + Catppuccin Mocha"
  command -v nvim >/dev/null 2>&1 || { warn "neovim não instalado; pulando"; return; }

  if [ -d "$HOME/.config/nvim" ]; then
    info "Neovim já configurado; garantindo tema e projects"
    write_lazyvim_colorscheme
    write_lazyvim_projects
    return
  fi

  info "Clonando starter do LazyVim"
  if git clone https://github.com/LazyVim/starter "$HOME/.config/nvim"; then
    snap_mark created dir "$HOME/.config/nvim"
    rm -rf "$HOME/.config/nvim/.git"
    write_lazyvim_colorscheme
    write_lazyvim_projects
  else
    warn "falhou clonar o starter do LazyVim (rede?); pulando configuração do Neovim"
  fi
}

# ---------------------------------------------------------------------------
# Desktop (Ghostty)
# ---------------------------------------------------------------------------
# CSS da barra de abas: deixa a tab bar do Ghostty como uma lista crua no
# rodapé (sem pílulas/botões), integrada ao fundo do terminal. Só afeta a
# tab bar — não mexe na fonte nem nas cores do terminal.
write_ghostty_tabs_css() {
  local css="$HOME/.config/ghostty/tabs.css"
  if add_mode_keep "$css"; then
    info "mantido (modo adicionar): ~/.config/ghostty/tabs.css"; return
  fi
  mkdir -p "$(dirname "$css")"
  write_if_changed "$css" <<'EOF'
/* Ghostty — barra de abas no rodapé como lista crua (gerado pelo Meu Terminal)
 * Fundo = padrão do Ghostty (#282c34), opaco (background-opacity = 1).
 * Se você usar um tema, ajuste o rgba() abaixo para o fundo do seu tema. */
tabbar {
  background-color: rgba(40, 44, 52, 1);
  box-shadow: none;
  border: none;
  color: inherit;
  padding: 0;
  min-height: 0;
}

tabbar > revealer,
tabbar .box {
  background: transparent;
  background-color: transparent;
  box-shadow: none;
  border: none;
  color: inherit;
  min-height: 0;
}

/* Linha horizontal que não chega nas laterais */
tabbar .box {
  border-top: 1px solid alpha(currentColor, 0.22);
  margin-left: 48px;
  margin-right: 48px;
  padding: 0 2px;
}

/* Cada aba vira texto, com traço separando */
tabbar tab {
  background: transparent;
  box-shadow: none;
  border: none;
  border-right: 1px solid alpha(currentColor, 0.25);
  border-radius: 0;
  padding: 0 6px;
  margin: 0;
  min-height: 0;
  color: inherit;
  font-size: 9pt;
}
tabbar tab .tab-title {
  font-size: inherit;
}
tabbar tabbox {
  min-height: 0;
}
tabbar tab:hover,
tabbar tab:active,
tabbar tab:selected {
  background: transparent;
  box-shadow: none;
  border-radius: 0;
}
tabbar tab:selected {
  font-weight: bold;
}

/* Esconde os botões (fechar / indicador) */
tabbar tab .tab-close-button,
tabbar tab:hover .tab-close-button,
tabbar tab:selected .tab-close-button,
tabbar tab .tab-indicator {
  opacity: 0;
  min-width: 0;
  min-height: 0;
  padding: 0;
  margin: 0;
  border: none;
}

/* Sem foco: neutraliza o filter: opacity(0.5) do AdwToolbarView (senão a
 * barra fica sem fundo). O escurecer geral fica a cargo do compositor. */
toolbarview > .top-bar:backdrop > windowhandle,
toolbarview > .bottom-bar:backdrop > windowhandle {
  filter: none;
}
tabbar:backdrop {
  background-color: rgba(40, 44, 52, 1);
  color: var(--headerbar-fg-color);
}
tabbar .box:backdrop {
  background: transparent;
  box-shadow: none;
  border: none;
  color: inherit;
}
tabbar .box:backdrop > scrolledwindow,
tabbar .box:backdrop > .start-action,
tabbar .box:backdrop > .end-action {
  filter: none;
}
tabbar tab:backdrop {
  background: transparent;
  box-shadow: none;
  color: inherit;
}
tabbar tab:backdrop:selected {
  background: transparent;
  box-shadow: none;
  font-weight: bold;
}
EOF
}

write_ghostty_config() {
  if add_mode_keep "$HOME/.config/ghostty/config"; then
    info "mantido (modo adicionar): ~/.config/ghostty/config"; return
  fi
  mkdir -p "$HOME/.config/ghostty"
  local zsh_path; zsh_path="$(command -v zsh || echo /usr/bin/zsh)"
  write_if_changed "$HOME/.config/ghostty/config" <<EOF
# Ghostty — gerado pelo Meu Terminal
font-family = "D2KodingLigature Nerd Font Mono"
font-size = 12
font-feature = +liga
font-feature = +calt
scrollback-limit-bytes = 50000000
window-padding-x = 8
window-padding-y = 8
background-opacity = 1
window-decoration = none
gtk-titlebar = true

# Barra de abas no rodapé: lista crua, flat, sem pílulas/botões (CSS abaixo)
gtk-tabs-location = bottom
gtk-wide-tabs = false
gtk-toolbar-style = flat
window-show-tab-bar = always
gtk-custom-css = $HOME/.config/ghostty/tabs.css

# Copia a seleção só para o clipboard de seleção (não mexe no clipboard global)
copy-on-select = primary

# Garante zsh nas novas janelas/abas mesmo quando \$SHELL ainda aponta para
# /bin/bash na sessão atual (o login shell em /etc/passwd já pode ser zsh).
command = direct:${zsh_path} -l
env = SHELL=${zsh_path}
shell-integration = zsh

# Rolagem por teclado (Shift+setas)
keybind = shift+up=scroll_page_lines:-4
keybind = shift+down=scroll_page_lines:4

# Splits no estilo vim (h/j/k/l).
# Antes, redimensionar split era Super+Ctrl+Shift+setas, que colide com o KWin
# (Meta+Ctrl+Shift+setas = mover a janela entre áreas de trabalho); o KWin ganha
# a tecla, então soltamos esse atalho no Ghostty e movemos tudo para h/j/k/l.
keybind = super+ctrl+shift+up=unbind
keybind = super+ctrl+shift+down=unbind
keybind = super+ctrl+shift+left=unbind
keybind = super+ctrl+shift+right=unbind
# Navegar entre splits (as setas Ctrl+Alt+setas continuam valendo, por padrão)
keybind = ctrl+alt+h=goto_split:left
keybind = ctrl+alt+j=goto_split:down
keybind = ctrl+alt+k=goto_split:up
keybind = ctrl+alt+l=goto_split:right
# Redimensionar splits
keybind = ctrl+alt+shift+h=resize_split:left,10
keybind = ctrl+alt+shift+j=resize_split:down,10
keybind = ctrl+alt+shift+k=resize_split:up,10
keybind = ctrl+alt+shift+l=resize_split:right,10
EOF
  write_ghostty_tabs_css
}

# Ghostty pode estar no PATH ou só como binário do Snap (/snap/bin).
have_ghostty() { have ghostty || [ -x /snap/bin/ghostty ]; }

# Instala o Ghostty: 1) pacote da distro; 2) fallback Snap (snapd é
# pré-requisito pra esse caso — o script não instala o snapd sozinho).
# O projeto não publica binário universal pro Linux, então é só isso.
install_ghostty() {
  have_ghostty && { info "Ghostty já instalado"; return 0; }
  info "Instalando o Ghostty"
  case "$PKG" in
    dnf)
      # No Fedora o Ghostty vem do COPR scottames/ghostty (não do repo oficial).
      if grep -qi '^ID=fedora' /etc/os-release 2>/dev/null; then
        info "habilitando o COPR scottames/ghostty"
        as_root dnf install -y 'dnf-command(copr)' || true
        as_root dnf copr enable -y scottames/ghostty || true
      fi
      as_root dnf install -y ghostty || true ;;
    pacman) as_root pacman -S --needed --noconfirm ghostty || true ;;
    zypper) as_root zypper --non-interactive install ghostty || true ;;
    apt)    as_root apt-get install -y ghostty || true ;;
  esac
  if have_ghostty; then info "Ghostty instalado (via $PKG)"; return 0; fi

  if have snap; then
    info "sem pacote de Ghostty no $PKG; tentando via Snap"
    as_root snap install ghostty --classic || true
    if have_ghostty; then info "Ghostty instalado (via Snap)"; return 0; fi
    warn "falhou instalar o Ghostty via Snap"
  else
    warn "Ghostty não está empacotado no seu $PKG e o 'snap' não existe."
    warn "Instale o snapd (pré-requisito do fallback) e rode de novo, ou"
    warn "instale o Ghostty manualmente: https://ghostty.org/docs/install/binary"
  fi
  return 1
}

# Baixa e instala a D2Koding Nerd Font em ~/.local/share/fonts (user-space).
install_font() {
  if fc-list 2>/dev/null | grep -i "D2KodingLigature Nerd Font" >/dev/null; then
    info "Fonte Nerd Font já instalada"
    return 0
  fi
  info "Baixando a fonte D2Koding Nerd Font (nerd-fonts)"
  local dir="$HOME/.local/share/fonts/MeuTerminal-D2Koding" existed=0 tmpd name got=1
  [ -d "$dir" ] && existed=1
  mkdir -p "$dir"
  tmpd="$(mktemp -d)"
  # .zip (usa unzip, que está na base) em vez de .tar.xz (exigiria o xz).
  # O nerd-fonts renomeou D2Coding -> D2Koding; tenta os dois nomes.
  for name in D2Koding D2Coding; do
    if curl -fsSL -o "$tmpd/font.zip" \
         "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${name}.zip"; then
      got=0; break
    fi
  done
  if [ "$got" -eq 0 ] && unzip -qo "$tmpd/font.zip" -d "$dir" 2>/dev/null; then
    fc-cache -f "$HOME/.local/share/fonts" >/dev/null 2>&1 || true
    info "fonte instalada em $dir"
    snap_note_created dir "$dir" "$existed"
  else
    warn "falhou baixar/instalar a fonte D2Koding; instale manualmente de"
    warn "https://github.com/ryanoasis/nerd-fonts/releases"
    [ "$existed" -eq 0 ] && rmdir "$dir" 2>/dev/null || true
  fi
  rm -rf "$tmpd"
}

setup_desktop() {
  step "Desktop: Ghostty + fonte Nerd Font"
  install_ghostty || true   # falha do Ghostty não aborta nem pula a fonte
  if have_ghostty; then
    write_ghostty_config
  else
    warn "Ghostty ausente; pulei a configuração dele por ora"
  fi
  install_font
}

# ---------------------------------------------------------------------------
# asdf (opcional)
# ---------------------------------------------------------------------------
setup_asdf() {
  step "asdf + Node.js (opcional)"
  ensure_local_bin

  # Desde a v0.16 o asdf é um binário único em Go (não existe mais asdf.sh nem
  # o método de git clone + source). Baixamos o release pré-compilado.
  if have asdf; then
    info "asdf já instalado ($(asdf --version 2>/dev/null))"
  else
    local arch tag url tmpd
    case "$(uname -m)" in
      x86_64)        arch="amd64" ;;
      aarch64|arm64) arch="arm64" ;;
      *) warn "arquitetura não suportada para asdf: $(uname -m); pulando"; return ;;
    esac
    tag="$(curl -fsSL https://api.github.com/repos/asdf-vm/asdf/releases/latest 2>/dev/null \
            | grep -oE '"tag_name"[[:space:]]*:[[:space:]]*"[^"]+"' | head -1 \
            | sed -E 's/.*"([^"]+)".*/\1/')"
    [ -n "$tag" ] || tag="v0.20.2"
    url="https://github.com/asdf-vm/asdf/releases/download/${tag}/asdf-${tag}-linux-${arch}.tar.gz"
    tmpd="$(mktemp -d)"
    if curl -fsSL -o "$tmpd/asdf.tar.gz" "$url" && tar -xzf "$tmpd/asdf.tar.gz" -C "$tmpd" asdf 2>/dev/null; then
      install -m 0755 "$tmpd/asdf" "$HOME/.local/bin/asdf"
      info "asdf ${tag} instalado em ~/.local/bin/asdf"
      snap_mark created bin "$HOME/.local/bin/asdf"
    else
      rm -rf "$tmpd"
      warn "falhou baixar o asdf ($url); instale manualmente de https://asdf-vm.com"
      return
    fi
    rm -rf "$tmpd"
  fi

  # Shims em ~/.asdf/shims já entram no PATH pelo .zshrc gerado.
  export ASDF_DATA_DIR="${ASDF_DATA_DIR:-$HOME/.asdf}"
  local asdf_data_existed=0; [ -d "$ASDF_DATA_DIR" ] && asdf_data_existed=1

  if ! asdf plugin list 2>/dev/null | grep -x nodejs >/dev/null; then
    asdf plugin add nodejs || warn "falhou adicionar o plugin nodejs"
  fi
  if asdf install nodejs latest; then
    local nv; nv="$(asdf latest nodejs 2>/dev/null || true)"
    if [ -n "$nv" ]; then
      asdf set -u nodejs "$nv" 2>/dev/null || true
      info "Node.js $nv definido como padrão (via asdf)"
    fi
  else
    warn "falhou instalar Node.js via asdf (rode: asdf install nodejs <versão>)"
  fi

  snap_note_created dir "$ASDF_DATA_DIR" "$asdf_data_existed"
}

# ---------------------------------------------------------------------------
# uv (Python) — instalador oficial, binário em ~/.local/bin
# ---------------------------------------------------------------------------
setup_uv() {
  if have uv; then
    info "uv já instalado ($(command -v uv))"
    return
  fi
  step "uv (gerenciador Python)"
  ensure_local_bin
  # INSTALLER_NO_MODIFY_PATH: não deixa o instalador mexer nos nossos rc files
  # (o ~/.local/bin já entra no PATH pelo .zshrc gerado).
  if curl -LsSf https://astral.sh/uv/install.sh | env INSTALLER_NO_MODIFY_PATH=1 sh; then
    info "uv instalado"
    local b
    for b in uv uvx; do
      [ -x "$HOME/.local/bin/$b" ] && snap_mark created bin "$HOME/.local/bin/$b"
    done
  else
    warn "falhou instalar o uv (veja https://docs.astral.sh/uv/)"
  fi
}

# ---------------------------------------------------------------------------
# cloudflared — binário oficial em ~/.local/bin
# ---------------------------------------------------------------------------
setup_cloudflared() {
  if have cloudflared; then
    info "cloudflared já instalado ($(command -v cloudflared))"
    return
  fi
  step "cloudflared"
  ensure_local_bin
  local arch url
  case "$(uname -m)" in
    x86_64)        arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    armv7l)        arch="arm" ;;
    *) warn "arquitetura não suportada para cloudflared: $(uname -m); pulando"; return ;;
  esac
  url="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${arch}"
  if curl -fsSL -o "$HOME/.local/bin/cloudflared" "$url"; then
    chmod +x "$HOME/.local/bin/cloudflared"
    info "cloudflared instalado em ~/.local/bin/cloudflared"
    snap_mark created bin "$HOME/.local/bin/cloudflared"
  else
    rm -f "$HOME/.local/bin/cloudflared"
    warn "falhou baixar o cloudflared ($url)"
  fi
}

# ---------------------------------------------------------------------------
# git — identidade (pergunta ao rodar) e helper de credencial do gh
# ---------------------------------------------------------------------------
setup_git() {
  step "git: identidade e credenciais"
  have git || { warn "git ausente; pulando"; return; }

  # Snapshot do ~/.gitconfig só é registrado na 1ª escrita de verdade (abaixo),
  # para o rollback refletir exatamente se o script criou ou alterou o arquivo.
  local gc="$HOME/.gitconfig" gc_existed=0 gc_saved=0
  [ -e "$gc" ] && gc_existed=1
  _gc_snap() {
    [ "$gc_saved" -eq 1 ] && return 0
    if [ "$gc_existed" -eq 1 ]; then
      snap_save_original "$gc"; snap_mark modified file "$gc"
    else
      snap_mark created file "$gc"
    fi
    gc_saved=1
  }

  # Helper de credencial via gh (idempotente: só escreve se ainda não existe).
  if have gh; then
    local gh_bin; gh_bin="$(command -v gh)"
    if git config --global --get-all "credential.https://github.com.helper" 2>/dev/null \
         | grep "gh auth git-credential" >/dev/null; then
      info "helper de credencial do gh já configurado"
    else
      _gc_snap
      git config --global --replace-all "credential.https://github.com.helper" "" 2>/dev/null || true
      git config --global --add "credential.https://github.com.helper" "!$gh_bin auth git-credential"
      info "helper de credencial do gh configurado"
    fi
  fi

  local cur_name cur_email
  cur_name="$(git config --global user.name  2>/dev/null || true)"
  cur_email="$(git config --global user.email 2>/dev/null || true)"
  if [ -n "$cur_name" ] && [ -n "$cur_email" ]; then
    info "identidade git já configurada: $cur_name <$cur_email>"
    return
  fi

  if [ ! -t 0 ]; then
    warn "sem terminal interativo; defina depois com:"
    warn "  git config --global user.name 'Seu Nome'"
    warn "  git config --global user.email 'voce@exemplo.com'"
    return
  fi

  local in_name in_email
  printf "  Nome para o git (enter para pular): "
  IFS= read -r in_name  || in_name=""
  printf "  Email para o git (enter para pular): "
  IFS= read -r in_email || in_email=""
  [ -n "$in_name" ]  && { _gc_snap; git config --global user.name  "$in_name"; }
  [ -n "$in_email" ] && { _gc_snap; git config --global user.email "$in_email"; }
  if [ -n "$in_name$in_email" ]; then
    info "identidade git atualizada"
  else
    info "identidade git inalterada"
  fi
}

# ---------------------------------------------------------------------------
# Relatório
# ---------------------------------------------------------------------------
# Troca do shell de login para zsh — OPT-IN: pergunta e só troca se o usuário
# aceitar. Nunca força (nem em modo não-interativo, onde apenas avisa o comando).
maybe_switch_shell() {
  local zsh_path login user
  zsh_path="$(command -v zsh)" || return 0
  user="$(id -un)"
  # Shell de login REAL vem do /etc/passwd (não de $SHELL, que é o shell atual).
  login="$(getent passwd "$user" 2>/dev/null | cut -d: -f7 || true)"
  [ -n "$login" ] || login="$SHELL"
  if [ "$login" = "$zsh_path" ]; then
    info "zsh já é o seu shell de login"
    return 0
  fi

  # Não-interativo (pipe/CI): não força — só avisa.
  if [ ! -t 0 ]; then
    warn "zsh ainda não é o shell de login. Para trocar: chsh -s $zsh_path"
    return 0
  fi

  printf "  Trocar seu shell de login para zsh agora? [s/N]: "
  local ans; IFS= read -r ans || ans=""
  case "$ans" in
    s|S|sim|SIM|y|Y|yes|YES) ;;
    *) warn "shell mantido. Para trocar depois: chsh -s $zsh_path"; return 0 ;;
  esac

  # chsh recusa shells fora de /etc/shells — garante o zsh listado antes.
  if [ -r /etc/shells ] && ! grep -qxF "$zsh_path" /etc/shells; then
    info "adicionando $zsh_path a /etc/shells"
    printf '%s\n' "$zsh_path" | as_root tee -a /etc/shells >/dev/null \
      || warn "não consegui editar /etc/shells"
  fi

  if as_root chsh -s "$zsh_path" "$user"; then
    info "shell de login trocado para zsh. Saia e entre de novo (ou rode: exec zsh)."
  else
    warn "chsh falhou. Troque manualmente: chsh -s $zsh_path"
  fi
}

print_report() {
  step "Concluído"
  info "Perfil: $PROFILE | Distro: $DISTRO_NAME | Gerenciador: $PKG"

  local c
  for c in zsh git tmux nvim lazygit btop fzf zoxide fd bat rg fastfetch gh \
           tree zip 7z jq docker dig mosh; do
    if command -v "$c" >/dev/null 2>&1; then
      info "ok   : $c ($(command -v "$c"))"
    else
      warn "falta: $c"
    fi
  done

  if [ -n "${WAYLAND_DISPLAY:-}" ] || [ "${XDG_SESSION_TYPE:-}" = "wayland" ]; then
    if command -v wl-copy >/dev/null 2>&1; then
      info "ok   : wl-clipboard ($(command -v wl-copy))"
    else
      warn "falta: wl-clipboard (Wayland)"
    fi
  fi

  if [ "$PROFILE" = desktop ]; then
    if have_ghostty; then info "ok   : ghostty"; else warn "falta: ghostty"; fi
    if fc-list 2>/dev/null | grep -i "D2KodingLigature Nerd Font" >/dev/null; then
      info "ok   : fonte D2Koding Nerd Font"
    else
      warn "falta: fonte D2Koding Nerd Font"
    fi
    for c in uv cloudflared; do
      if command -v "$c" >/dev/null 2>&1; then
        info "ok   : $c ($(command -v "$c"))"
      else
        warn "falta: $c"
      fi
    done
  fi

  maybe_switch_shell

  step "Próximos passos"
  if [ "$PROFILE" = desktop ]; then
    info "Ghostty: feche e reabra o Ghostty para aplicar config, barra de abas e fonte."
    info "Shell/tema: abra um terminal novo (ou rode 'exec zsh') para ver o zsh + MTSH."
  else
    info "Servidor: saia e reconecte o SSH (ou rode 'exec zsh') para iniciar a sessão zsh."
    info "Só então o prompt MTSH, o 'clear' (terminfo xterm-ghostty) e o PATH do asdf valem."
  fi
  info 'Confirmar: prompt MTSH aparece; "echo $SHELL" aponta pro zsh; "clear" funciona;'
  info '           "node -v" mostra a versão (se instalou via asdf).'
  info "Backups de arquivos antigos: *.bak-<timestamp>"
}

# ---------------------------------------------------------------------------
# Instalação
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# terminfo do Ghostty
# ---------------------------------------------------------------------------
# Via SSH o Ghostty exporta TERM=xterm-ghostty; num servidor sem Ghostty essa
# entrada não existe no terminfo e 'clear'/'tput'/vim/tmux quebram com
# "unknown terminal type". Criamos um xterm-ghostty que HERDA do xterm-256color
# em ~/.terminfo (user-space, sem root, sem rede) — o fallback recomendado pela
# própria doc do Ghostty. Idempotente: se a entrada já existir (p.ex. desktop
# com Ghostty), não faz nada.
setup_terminfo() {
  step "terminfo (xterm-ghostty)"
  if infocmp xterm-ghostty >/dev/null 2>&1; then
    info "xterm-ghostty já conhecido; nada a fazer"
    return 0
  fi
  if ! have tic; then
    warn "'tic' não encontrado (pacote ncurses); pulei o terminfo do Ghostty."
    return 0
  fi
  local x="$HOME/.terminfo/x/xterm-ghostty" g="$HOME/.terminfo/g/ghostty"
  local ex=0 eg=0
  [ -e "$x" ] && ex=1
  [ -e "$g" ] && eg=1
  if printf 'xterm-ghostty|ghostty|Ghostty (alias -> xterm-256color),\n\tuse=xterm-256color,\n' \
       | tic -x -o "$HOME/.terminfo" - 2>/dev/null; then
    snap_note_created file "$x" "$ex"
    snap_note_created file "$g" "$eg"
    info "instalado xterm-ghostty -> xterm-256color em ~/.terminfo"
  else
    warn "falhou compilar o terminfo do Ghostty com tic; seguindo."
  fi
  return 0
}

do_install() {
  if [ "$ADD_MODE" = 1 ]; then
    step "Meu Terminal — instalação (modo: adicionar às existentes)"
  else
    step "Meu Terminal — instalação (modo: nova)"
  fi
  detect_distro
  detect_profile
  info "Distro: $DISTRO_NAME ($DISTRO_ID) | Gerenciador: $PKG | Perfil: $PROFILE"
  preflight
  snap_begin

  install_packages
  setup_terminfo
  setup_shell
  setup_git
  setup_tmux
  setup_nvim
  if [ "$PROFILE" = desktop ]; then
    setup_desktop
    setup_uv          # uv e cloudflared só no desktop
    setup_cloudflared
  fi
  [ "$WITH_ASDF" = 1 ] && setup_asdf
  print_report
}

# ---------------------------------------------------------------------------
# Rollback — desfaz a última instalação a partir do snapshot mais recente.
# "modified" é restaurado; "created" é removido. Pacotes de sistema não são
# tocados.
# ---------------------------------------------------------------------------
latest_snapshot() {
  [ -d "$SNAPSHOT_ROOT" ] || return 0
  local d last=""
  for d in "$SNAPSHOT_ROOT"/*/; do
    [ -d "$d" ] || continue
    case "$d" in *.rolledback/) continue ;; esac
    last="$d"            # globs expandem em ordem => o último é o mais recente
  done
  printf '%s' "$last"
}

do_rollback() {
  step "Meu Terminal — rollback"

  local snap; snap="$(latest_snapshot || true)"
  snap="${snap%/}"
  if [ -z "$snap" ] || [ ! -f "$snap/manifest.tsv" ]; then
    die "nenhum snapshot encontrado em $SNAPSHOT_ROOT — nada para desfazer."
  fi
  info "snapshot alvo: $snap"
  warn "o rollback NÃO desinstala pacotes de sistema (dnf/apt/etc.)."

  if [ -t 0 ]; then
    printf "  Desfazer a instalação deste snapshot? [s/N]: "
    local ans; IFS= read -r ans || ans=""
    case "$ans" in
      s|S|sim|SIM|y|Y) ;;
      *) info "rollback cancelado."; return ;;
    esac
  fi

  # Ordem reversa: desfaz primeiro o que foi criado por último.
  local action kind path dest tmp_rev
  tmp_rev="$(mktemp)"
  tac "$snap/manifest.tsv" > "$tmp_rev" 2>/dev/null || tail -r "$snap/manifest.tsv" > "$tmp_rev"
  while IFS=$'\t' read -r action kind path; do
    [ -n "${path:-}" ] || continue
    case "$path" in
      ""|"/"|"$HOME"|"$HOME/") warn "ignorando caminho suspeito: '$path'"; continue ;;
    esac
    case "$action" in
      created)
        if [ -e "$path" ] || [ -L "$path" ]; then
          rm -rf "$path"
          info "removido ($kind): $path"
        else
          info "já ausente ($kind): $path"
        fi
        ;;
      modified)
        dest="$snap/files$path"
        if [ -f "$dest" ]; then
          mkdir -p "$(dirname "$path")"
          cp -a "$dest" "$path"
          info "restaurado: $path"
        else
          warn "sem cópia original de $path (não restaurado)"
        fi
        ;;
      *) warn "entrada desconhecida no manifesto: $action $kind $path" ;;
    esac
  done < "$tmp_rev"
  rm -f "$tmp_rev"

  # Marca o snapshot como consumido para não reverter de novo o mesmo estado.
  mv "$snap" "$snap.rolledback" 2>/dev/null || true

  step "Rollback concluído"
  info "Configs restauradas e itens criados pelo script removidos."
  warn "Pacotes instalados pelo gerenciador continuam no sistema (remova à mão se quiser)."
}

# ---------------------------------------------------------------------------
# Wizard inicial: pergunta instalar vs rollback quando nada foi passado.
# ---------------------------------------------------------------------------
choose_action() {
  [ -n "$ACTION" ] && return 0
  if [ ! -t 0 ]; then
    ACTION="install"          # não-interativo => assume instalação
    return 0
  fi
  printf "\n  O que deseja fazer?\n"
  printf "    [1] Instalação nova          (gera os configs no padrão; sobrescreve, com backup)\n"
  printf "    [2] Adicionar às existentes  (não sobrescreve; preserva seus extras em ~/.zshrc.local)\n"
  printf "    [3] Rollback                 (desfazer a última instalação)\n"
  printf "  Escolha [1]: "
  local ans; IFS= read -r ans || ans=""
  case "$ans" in
    2|add|adicionar) ACTION="add" ;;
    3|rollback)      ACTION="rollback" ;;
    *)               ACTION="install" ;;
  esac
}

# ---------------------------------------------------------------------------
main() {
  step "Meu Terminal — setup do terminal Linux"
  choose_action
  case "$ACTION" in
    rollback) do_rollback ;;
    add)      ADD_MODE=1; do_install ;;
    *)        ADD_MODE=0; do_install ;;
  esac
}

main
