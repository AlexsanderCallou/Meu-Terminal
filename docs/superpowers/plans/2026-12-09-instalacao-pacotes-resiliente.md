# Instalação de pacotes resiliente + handlers por pacote — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Impedir que o `script-linux.sh` morra por um pacote ausente no repo e dar a `zoxide`/`gh`/`lazygit` o melhor método de instalação por distro.

**Architecture:** Lote base vira resiliente (tenta o lote; se falhar, loop um-a-um com `warn`). Três pacotes que o repo nativo não cobre bem na família EL ganham função própria (`install_zoxide`, `install_gh`, `install_lazygit`), chamadas dentro de `install_packages`. Sem motor universal (`curl | sh`).

**Tech Stack:** Bash puro, `set -euo pipefail`. Helpers existentes: `have`, `as_root`, `info/warn`, `ensure_local_bin`, `snap_note_created`.

**Spec:** `docs/superpowers/specs/2026-12-09-instalacao-pacotes-resiliente-design.md`

## Global Constraints

- Bash puro; `bash -n script-linux.sh` limpo após cada tarefa.
- Idempotente: cada handler começa com `if have X; then info "já instalado"; return 0; fi`.
- Sem segredos; sem `curl | sh` genérico.
- Não instalar `snapd` sozinho (só usar `snap` se já existir — igual `install_ghostty`).
- Backup `*.bak-<timestamp>` antes de sobrescrever arquivo de repo já existente em `/etc`.
- Não forçar nada; `warn` e seguir quando um método falha.

## Review Focus

- **`$missing` vazio:** o lote base não pode tentar instalar `""`. O bloco já trata (`if [ -n "$missing" ]`); manter.
- **`snap` existe mas não tem o pacote:** `snap install zoxide` falha → cair pro COPR sem matar o script (`|| true` + re-checagem `have`).
- **COPR plugin ausente:** `dnf install -y 'dnf-command(copr)'` antes do `copr enable`; tudo com `|| true`.
- **Arquitetura não-x86_64 no release do lazygit:** mapear `uname -m` (x86_64→`x86_64`, aarch64→`arm64`); se não mapear, `warn` e pular o fallback de release.
- **Rodar 2x:** repo do `gh` reescrito idêntico (sem duplicar); handlers curto-circuitam em `have`.

---

### Task 1: Lote base resiliente (sem matar o script)

**Files:**
- Modify: `script-linux.sh` — `base_pkg_cmd` (tirar `zoxide`) e o bloco `if [ -n "$missing" ]` em `install_packages`.

**Interfaces:**
- Produces: nada novo; muda comportamento do install base.

- [ ] **Step 1:** Em `base_pkg_cmd`, remover a linha `"zoxide zoxide" \`.
- [ ] **Step 2:** No bloco `if [ -n "$missing" ]`, trocar o `install` único por: tentar o lote (`dnf install -y $missing` etc.) e, se falhar, cair pro loop um-a-um com `warn "indisponível no <pkg mgr>: $pkg"` (espelhando o loop de extras).
- [ ] **Step 3:** `bash -n script-linux.sh` → sem erro.
- [ ] **Step 4:** Commit.

### Task 2: `install_zoxide`

**Files:**
- Modify: `script-linux.sh` — nova função perto de `install_packages`; chamada no fim de `install_packages`.

**Interfaces:**
- Produces: `install_zoxide` (sem args).

- [ ] **Step 1:** Escrever `install_zoxide`: curto-circuito em `have zoxide`; nativo (`case $PKG`) → se `have snap`: `as_root snap install zoxide || true` → se `$PKG=dnf`: `dnf-command(copr)` + `dnf copr enable -y atim/zoxide` + `dnf install -y zoxide`; re-checar `have zoxide` em cada etapa; `warn` final se falhar.
- [ ] **Step 2:** Chamar `install_zoxide` em `install_packages` (depois do loop de extras).
- [ ] **Step 3:** `bash -n script-linux.sh` → sem erro.
- [ ] **Step 4:** Commit.

### Task 3: `install_gh` (repo oficial)

**Files:**
- Modify: `script-linux.sh` — tirar `gh`/`github-cli` de `pkg_extra`; nova função; chamada em `install_packages`.

**Interfaces:**
- Produces: `install_gh` (sem args).

- [ ] **Step 1:** Remover `gh` (dnf/apt/zypper) e `github-cli` (pacman) de `pkg_extra`. Deixar `extra_present` como está (inofensivo).
- [ ] **Step 2:** Escrever `install_gh`: curto-circuito em `have gh`; dnf → escrever `/etc/yum.repos.d/github-cli.repo` de `https://cli.github.com/packages/rpm/gh-cli.repo` (backup se existir) + `dnf install -y gh`; apt → keyring + source `cli.github.com/packages` (backup) + `apt-get update` + install; pacman → `github-cli`; zypper → `gh`. `warn` se falhar.
- [ ] **Step 3:** Chamar `install_gh` em `install_packages`.
- [ ] **Step 4:** `bash -n script-linux.sh` → sem erro.
- [ ] **Step 5:** Commit.

### Task 4: `install_lazygit` (nativo → COPR → release GitHub)

**Files:**
- Modify: `script-linux.sh` — tirar `lazygit` de `pkg_extra`; nova função; chamada em `install_packages`.

**Interfaces:**
- Consumes: `ensure_local_bin`, `snap_note_created`.
- Produces: `install_lazygit` (sem args).

- [ ] **Step 1:** Remover `lazygit` de `pkg_extra` (todas as distros).
- [ ] **Step 2:** Escrever `install_lazygit`: curto-circuito em `have lazygit`; nativo → se `$PKG=dnf`: COPR `atim/lazygit` → fallback release do GitHub: detectar arch (`uname -m`), pegar última tag via API, baixar/extrair o binário em `~/.local/bin` (via `ensure_local_bin`), registrar com `snap_note_created bin`. `warn` se nada funcionar.
- [ ] **Step 3:** Chamar `install_lazygit` em `install_packages`.
- [ ] **Step 4:** `bash -n script-linux.sh` → sem erro.
- [ ] **Step 5:** Commit.

### Task 5: Validação final

- [ ] **Step 1:** `bash -n script-linux.sh` → limpo.
- [ ] **Step 2:** Revisar o diff inteiro (idempotência, `|| true` nos pontos certos, sem segredo).
- [ ] **Step 3:** (Usuário) `bash script-linux.sh server` num Rocky 10.
