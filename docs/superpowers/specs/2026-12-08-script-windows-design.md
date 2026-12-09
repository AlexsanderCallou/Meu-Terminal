# Design — `script-windows.ps1`

Data: 2026-12-08

## Intenção e porquê

Portar o setup do terminal pro Windows, **espelhando o `script-linux.sh`**: num
PC Windows novo, rodar um script único e ter o mesmo terminal — PowerShell 7 +
Windows Terminal + prompt Catppuccin + Neovim/LazyVim + ferramentas CLI — com a
mesma rede de segurança (wizard **instalar / adicionar / rollback** por
snapshot/manifesto). O Windows já traz `winget`, então a dependência inicial é
mínima.

## Objetivos

- Um `.ps1` único, **idempotente**, **sem segredos**.
- Wizard: instalação nova / adicionar a existentes / rollback.
- **winget** (apps pesados): PowerShell 7, Windows Terminal, oh-my-posh, Git,
  GitHub CLI.
- **scoop** (CLI em user-space, sem admin): fd, ripgrep, bat, fzf, jq, zoxide,
  7zip.
- Módulos PowerShell: PSReadLine (predição+histórico), Terminal-Icons, PSFzf.
- Gerar o `$PROFILE` (oh-my-posh Catppuccin Mocha, PSReadLine, zoxide, PSFzf,
  Terminal-Icons) que no fim carrega um **`$PROFILE.local`** — o equivalente ao
  `~/.zshrc.local` do modo *adicionar* (o script nunca sobrescreve o `.local`).
- **Windows Terminal `settings.json`**: aplicar esquema **Catppuccin Mocha** +
  fonte **D2Koding Nerd Font** + `pwsh` como perfil padrão (com backup).
- **Fonte D2Koding Nerd Font**: instalar em **user-space** (sem admin —
  `%LOCALAPPDATA%\Microsoft\Windows\Fonts` + registro em `HKCU`).
- **Neovim + LazyVim + Catppuccin Mocha** (igual ao Linux).
- **Rollback** por snapshot/manifesto, mesma regra do Linux: só remove o que o
  script criou; **não desinstala pacotes** de sistema.

## Não-objetivos

- **tmux** — não roda nativo no Windows (só WSL). Fora; fica um aviso.
- **Perfil server/headless** no Windows — fora (Windows Server é raro no uso).
- **Validação visual** (fonte/cores renderizadas) automática — só numa máquina
  Windows real; CI valida sintaxe/lint e smoke test, não aparência.

## Anti-objetivos (fracasso mesmo "funcionando")

- Sobrescrever o `$PROFILE` ou o `settings.json` do usuário **sem backup** nem
  cobertura do rollback.
- Exigir **admin** pro dia a dia (por isso scoop + fonte user-space).
- Deixar **rastro de autoria de IA** em commits/PRs (ver memória do projeto).

## Restrições

- **PowerShell 5.1** (o que já vem no Windows) precisa conseguir dar o bootstrap
  e instalar o PS7; a lógica principal é validada no **pwsh 7**. O script detecta
  e, se preciso, orienta reabrir no `pwsh`.
- `winget` existe no Windows 10 1809+/11; `scoop` instala em user-space.
- **ExecutionPolicy**: rodar via `pwsh -ExecutionPolicy Bypass -File ...` ou
  `Set-ExecutionPolicy -Scope Process Bypass`; o script explica.

## Abordagens consideradas

1. **Espelhar o `script-linux.sh` 1:1** — *escolhida*. Mesma estrutura (wizard
   install/add/rollback, snapshot/manifesto), consistência e a feature de
   rollback que o usuário valoriza.
2. Script mínimo (só instala + escreve `$PROFILE`, sem rollback) — descartado:
   perde a rede de segurança.
3. winget para tudo (inclusive CLI tools) — descartado: nem tudo está no winget
   com qualidade; scoop é melhor pro espaço de usuário e combina com o ethos
   `~/.local/bin`.

Gerenciadores: **winget + scoop** (decidido). settings.json do Terminal e fonte
Nerd Font **entram no v1** (decidido).

## Partes decididas (o "como")

- **Wizard** idêntico em espírito ao Linux (install / add / rollback).
- **`settings.json`**: merge via `ConvertFrom-Json`/`ConvertTo-Json`, com backup
  `*.bak-<timestamp>` e marcação no manifesto como *modified* (rollback restaura
  o original).
- **oh-my-posh**: tema **Catppuccin Mocha** embutido (`catppuccin_mocha.omp.json`).
  Não é Starship nem P10k, então respeita o *taste*. *(minha chamada — ajustável)*
- **Fonte D2Koding**: baixar o `.zip` do nerd-fonts (`releases/latest`), instalar
  per-user. *(minha chamada)*
- **Modo adicionar**: `$PROFILE` recebe o template e as linhas próprias do usuário
  vão pro `$PROFILE.local`; `settings.json`, config do nvim etc. não são
  sobrescritos se já existirem.
- **Node.js**: no Linux é opcional (asdf, via flag `--asdf`). O asdf não roda bem
  no Windows. **Decisão v1: Node fica fora do núcleo** (como já é opt-in no Linux);
  se quisermos depois, o equivalente no Windows é o `fnm`. *(minha chamada —
  diga se quer `fnm` já no v1)*

## O que fica pro builder

- IDs exatos no winget (verificar: `Microsoft.PowerShell`,
  `Microsoft.WindowsTerminal`, `JanDeDobbeleer.OhMyPosh`, `Git.Git`, `GitHub.cli`)
  e nomes no scoop (`fd`, `ripgrep`, `bat`, `fzf`, `jq`, `zoxide`, `7zip`).
- Esquema **Catppuccin Mocha** do Windows Terminal (do repo
  `catppuccin/windows-terminal`).
- Local do `settings.json` (pacote da Store vs. unpackaged/portable).
- Instalação per-user de fonte no Windows sem admin (caminho + registro `HKCU`).

## Validação (sem ter Windows)

- **Local (Fedora)**: instalar **pwsh** em user-space + **PSScriptAnalyzer** →
  `Invoke-ScriptAnalyzer` + checagem de parse (sintaxe). Pega erro de
  sintaxe/estilo sem Windows.
- **GitHub Actions** (`windows-latest`, com winget pré-instalado): roda o script
  em modo *install* como smoke test de verdade. Aparência não é validável em CI
  (mesmo raciocínio do perfil server no Linux).

## Onde fica

`docs/superpowers/specs/2026-12-08-script-windows-design.md` (este arquivo).
