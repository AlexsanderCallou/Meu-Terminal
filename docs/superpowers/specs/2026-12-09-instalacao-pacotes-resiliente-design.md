# Design — instalação de pacotes resiliente + handlers por pacote

Data: 2026-12-09

## Intenção e porquê

Num servidor **Rocky Linux 10** (EL10), `bash script-linux.sh server` morreu em
`No match for argument: zoxide / Error: Unable to find a match: zoxide`. Causa
raiz: o `zoxide` não tem build no EPEL 10, e os pacotes base são instalados num
**único** `dnf install -y $missing` (`install_packages`); um pacote inexistente
aborta a transação inteira e, com `set -euo pipefail`, mata o script ali — nada
mais é configurado.

A intenção é dupla: (1) **o script nunca mais morrer** por causa de um pacote
que falta num repo; (2) cada pacote ter o **melhor método de instalação** por
distro, com tratamento específico onde o repo nativo não cobre — sem "motor
universal" (nada de um `curl | sh` genérico pra tudo).

Filosofia (decisão do usuário): o método ideal de cada pacote é o **pacote
nativo da distro**; o tratamento específico entra **só** onde o nativo falha.

## Objetivos

- Lote base **resiliente**: uma falha num pacote não aborta o resto nem mata o
  script.
- Handlers específicos pros 3 pacotes que o repo nativo não cobre bem na família
  EL: `zoxide`, `lazygit`, `gh`.
- Idempotente (rodar 2x não duplica nada), sem segredos, sem `curl | sh`
  genérico, respeitando o estilo e os helpers já existentes (`have`, `as_root`,
  `info/warn`, `ensure_local_bin`, `snap_note_created`).
- `bash -n script-linux.sh` continua limpo.

## Não-objetivos / anti-objetivos

- **Não** instalar `snapd` sozinho (igual o `install_ghostty` já faz: só usa o
  `snap` se já existir).
- **Não** transformar os ~13 pacotes universais (`git curl wget tar unzip zip
  tree jq zsh tmux fzf ripgrep neovim`) em funções próprias — é boilerplate
  inútil; eles só precisam do lote resiliente.
- **Não** rastrear instalação de pacotes de sistema / repos adicionados em
  `/etc` no rollback (o manifesto hoje só cobre arquivos/bins em `$HOME`;
  manter esse comportamento).
- **Não** mexer no terminfo do `xterm-ghostty` aqui (problema separado do
  `clear`; fica pra outra conversa).

## Auditoria por distro (base da decisão)

Na família EL10 (a dor real); nas demais (apt/pacman/zypper) quase tudo está no
repo nativo:

| Pacote | EL10 | Método |
|---|---|---|
| `zoxide` | sem EPEL 10 | nativo → snap → COPR `atim/zoxide` |
| `lazygit` | sem oficial/EPEL | nativo → COPR `atim/lazygit` → release do GitHub (`~/.local/bin`) |
| `gh` | não confiável no EPEL | repo oficial `cli.github.com` |
| `fastfetch` | EPEL 10.1 ✅ | nativo (EPEL) |
| `btop`, `fzf`, `neovim` | EPEL 10 ✅ | nativo |
| `mosh`, `ripgrep` | não confirmado | nativo; loop resiliente avisa se faltar |

## Abordagens consideradas

- **A (escolhida): base resiliente + handler por pacote-problema.** Universais
  num lote que não aborta tudo; só `zoxide`/`lazygit`/`gh` ganham função própria.
  Equilibra robustez e manutenção.
- **B: handler explícito pra TODO pacote.** Controle máximo, verboso e chato de
  manter. Rejeitada (boilerplate pros triviais).
- **C: mínimo (só base resiliente + zoxide).** Pouco pro pedido "revise pra todo
  mundo". Rejeitada.

## Como fica (o que o builder decide vs. decidido)

### 1. Lote base resiliente (`install_packages`)
- Tirar `zoxide` de `base_pkg_cmd` (vai pra handler).
- O install do `$missing` passa a: **tentar o lote de uma vez** (rápido no caso
  comum) e, **se falhar**, cair pro loop um-a-um com `warn` por pacote (igual o
  loop de extras já faz). Assim nunca mais um pacote derruba o resto.

### 2. `install_zoxide` (novo)
Ordem decidida com o usuário: nativo → `snap` (se existir) → COPR `atim/zoxide`
(dnf). Sem `curl | sh`. Checa `have zoxide` em cada etapa; no fim, `warn` se não
conseguir.

### 3. `install_lazygit` (novo)
- Tirar `lazygit` de `pkg_extra`.
- nativo → (dnf) COPR `atim/lazygit` → fallback **release do GitHub** extraído em
  `~/.local/bin` (específico do lazygit, com detecção de arquitetura; registrado
  no manifesto via `snap_note_created bin`). Não é motor universal — é o método
  próprio do lazygit.

### 4. `install_gh` (novo)
- Tirar `gh`/`github-cli` de `pkg_extra`.
- **Método oficial por distro:**
  - dnf: escrever `/etc/yum.repos.d/github-cli.repo` a partir de
    `https://cli.github.com/packages/rpm/gh-cli.repo` (com backup `*.bak-<ts>` se
    já existir), depois `dnf install -y gh`.
  - apt: adicionar keyring + source `cli.github.com/packages` (com backup),
    `apt-get update`, `apt-get install -y gh`.
  - pacman/zypper: nativo (`github-cli`/`gh`).
- Idempotente: se `have gh`, não faz nada.

### Chamada
`install_zoxide`, `install_lazygit`, `install_gh` chamados dentro de
`install_packages`, depois do loop de extras e antes do `wl-clipboard`.

## Deixado ao builder

- Detalhe exato da detecção de arquitetura do release do lazygit (x86_64/arm64) e
  do parse da última tag.
- Mensagens `info/warn` (seguir o padrão existente).
- Se o lote base vira "batch-first + fallback loop" ou loop puro — recomendo
  batch-first pela velocidade.

## Como validar

```bash
bash -n script-linux.sh            # sintaxe
bash script-linux.sh server        # teste headless (container/VM Rocky 10)
```
