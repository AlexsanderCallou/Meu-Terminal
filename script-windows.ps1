<#
  Meu Terminal — setup portátil do terminal no Windows.

  Espelha o script-linux.sh: num PC Windows novo, instala e configura
  PowerShell 7 + Windows Terminal + oh-my-posh (Catppuccin Mocha) +
  Neovim/LazyVim + ferramentas CLI, com wizard instalar / adicionar / rollback.

  Idempotente, sem segredos. Rode de preferência no PowerShell 7 (pwsh); em
  cima do Windows PowerShell 5.1 ele dá o bootstrap e instala o PS7.

  Uso:
    pwsh -ExecutionPolicy Bypass -File .\script-windows.ps1 [install|add|rollback]
    (sem argumento abre o wizard)
#>

[CmdletBinding()]
param(
  [Parameter(Position = 0)]
  [ValidateSet('install', 'nova', 'add', 'adicionar', 'merge', 'rollback', '')]
  [string]$Action = '',
  [switch]$Install,
  [switch]$Add,
  [switch]$Rollback
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Log
# ---------------------------------------------------------------------------
function Info($m) { Write-Host "[info]  $m" -ForegroundColor Cyan }
function Warn($m) { Write-Host "[aviso] $m" -ForegroundColor Yellow }
function Step($m) { Write-Host ""; Write-Host "==> $m" -ForegroundColor Green }
function Die($m)  { Write-Host "[erro]  $m" -ForegroundColor Red; exit 1 }

# Executa um bloco; se falhar, só avisa (não aborta o resto) — igual ao Linux.
function Safe($name, [scriptblock]$block) {
  try { & $block }
  catch { Warn "$name falhou: $($_.Exception.Message)" }
}

function Have($cmd) { [bool](Get-Command $cmd -ErrorAction SilentlyContinue) }

# ---------------------------------------------------------------------------
# Globais
# ---------------------------------------------------------------------------
$Script:AddMode      = $false
$Script:SnapshotRoot = Join-Path $env:LOCALAPPDATA 'meu-terminal\snapshots'
$Script:SnapshotDir  = $null
$Script:Manifest     = $null
$Script:FontsReg     = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
$Script:FontFamily   = 'D2KodingLigature Nerd Font Mono'

# ---------------------------------------------------------------------------
# Snapshot / manifesto (mesma filosofia do Linux: só remove o que criou)
#   manifesto TSV: <kind>\t<type>\t<path>
#     kind: created (rollback REMOVE) | modified (rollback RESTAURA)
#     type: file | dir | regfont
# ---------------------------------------------------------------------------
function SnapBegin {
  $ts = Get-Date -Format 'yyyyMMdd-HHmmss'
  $Script:SnapshotDir = Join-Path $Script:SnapshotRoot $ts
  if (Test-Path $Script:SnapshotDir) { $Script:SnapshotDir = "$($Script:SnapshotDir)-$PID" }
  New-Item -ItemType Directory -Force -Path (Join-Path $Script:SnapshotDir 'files') | Out-Null
  $Script:Manifest = Join-Path $Script:SnapshotDir 'manifest.tsv'
  New-Item -ItemType File -Force -Path $Script:Manifest | Out-Null
  Info "snapshot: $($Script:SnapshotDir)"
}

function SnapMark($kind, $type, $path) {
  if (-not $Script:Manifest) { return }
  "$kind`t$type`t$path" | Add-Content -Path $Script:Manifest -Encoding UTF8
}

function SnapSeen($path) {
  if (-not $Script:Manifest -or -not (Test-Path $Script:Manifest)) { return $false }
  foreach ($ln in Get-Content $Script:Manifest) {
    $c = $ln -split "`t"
    if ($c.Count -ge 3 -and $c[2] -eq $path) { return $true }
  }
  return $false
}

# Mapeia C:\a\b -> <SnapshotDir>\files\C\a\b
function SnapBackupPath($path) {
  $enc = $path -replace ':', ''
  return (Join-Path (Join-Path $Script:SnapshotDir 'files') $enc)
}

function SnapSaveOriginal($path) {
  if (-not $Script:SnapshotDir) { return }
  if (-not (Test-Path $path -PathType Leaf)) { return }
  $dest = SnapBackupPath $path
  New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
  Copy-Item $path $dest -Force
}

# Para arquivos que o script modifica (não reescreve do zero): guarda o
# original e marca como modified — a 1ª marca de cada caminho vence.
function SnapTouch($path) {
  if (SnapSeen $path) { return }
  if (Test-Path $path) { SnapSaveOriginal $path; SnapMark modified file $path }
  else { SnapMark created file $path }
}

# ---------------------------------------------------------------------------
# Escrita de arquivo com snapshot + backup .bak + idempotência
# ---------------------------------------------------------------------------
function WriteIfChanged($path, $content) {
  if (Test-Path $path) {
    $cur = Get-Content $path -Raw -ErrorAction SilentlyContinue
    if ($cur -eq $content) { Info "sem mudança: $path"; return }
  }
  if (-not (SnapSeen $path)) {
    if (Test-Path $path) { SnapSaveOriginal $path; SnapMark modified file $path }
    else { SnapMark created file $path }
  }
  if (Test-Path $path) {
    Copy-Item $path "$path.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')" -Force
  }
  $dir = Split-Path $path -Parent
  if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  Set-Content -Path $path -Value $content -Encoding UTF8
  Info "gravado: $path"
}

# No modo adicionar, não sobrescreve config que já existe.
function AddModeKeep($path) { return ($Script:AddMode -and (Test-Path $path)) }

# ---------------------------------------------------------------------------
# Gerenciadores de pacote: winget (apps) + scoop (CLI user-space)
# ---------------------------------------------------------------------------
function EnsureWinget {
  if (Have winget) { return }
  Die "winget não encontrado. Atualize o 'App Installer' pela Microsoft Store e rode de novo."
}

function WingetInstall($id) {
  $listed = (winget list --id $id -e --accept-source-agreements 2>$null | Out-String)
  if ($listed -match [regex]::Escape($id)) { Info "já instalado: $id"; return }
  Info "winget: instalando $id"
  winget install --id $id -e --silent --accept-source-agreements --accept-package-agreements 2>&1 | Out-Null
}

function EnsureScoop {
  if (Have scoop) { Info "scoop já instalado"; return }
  Info "instalando o scoop (user-space, sem admin)"
  # Precisa de RemoteSigned no escopo do usuário para o instalador do scoop.
  try { Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force }
  catch { Warn "não consegui ajustar a ExecutionPolicy: $($_.Exception.Message)" }
  Invoke-RestMethod -Uri 'https://get.scoop.sh' | Invoke-Expression
}

function ScoopInstall($pkg) {
  if (-not (Have scoop)) { Warn "scoop ausente; pulei $pkg"; return }
  $have = (scoop list 2>$null | Out-String)
  if ($have -match "(?im)^\s*$([regex]::Escape($pkg))\s") { Info "scoop: já tem $pkg"; return }
  Info "scoop: instalando $pkg"
  scoop install $pkg 2>&1 | Out-Null
}

function InstallPSModule($name) {
  if (Get-Module -ListAvailable -Name $name) { Info "módulo já instalado: $name"; return }
  Info "instalando módulo $name (CurrentUser)"
  if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue)) {
    Install-PackageProvider -Name NuGet -Scope CurrentUser -Force | Out-Null
  }
  if ((Get-PSRepository -Name PSGallery -ErrorAction SilentlyContinue).InstallationPolicy -ne 'Trusted') {
    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
  }
  Install-Module -Name $name -Scope CurrentUser -Force -AllowClobber -Repository PSGallery
}

function InstallPackages {
  Step "Pacotes (winget + scoop)"
  EnsureWinget
  foreach ($id in 'Microsoft.PowerShell', 'Microsoft.WindowsTerminal', 'JanDeDobbeleer.OhMyPosh', 'Git.Git', 'GitHub.cli') {
    Safe "winget $id" { WingetInstall $id }
  }
  Safe 'scoop' { EnsureScoop }
  foreach ($p in 'fd', 'ripgrep', 'bat', 'fzf', 'jq', 'zoxide', '7zip', 'neovim') {
    Safe "scoop $p" { ScoopInstall $p }
  }
  foreach ($m in 'PSReadLine', 'Terminal-Icons', 'PSFzf') {
    Safe "módulo $m" { InstallPSModule $m }
  }
}

# ---------------------------------------------------------------------------
# $PROFILE (PowerShell 7) + personalizações em *.local.ps1
# ---------------------------------------------------------------------------
# Caminho do profile do PS7, mesmo quando rodando sob o 5.1.
function GetProfilePath {
  $docs = [Environment]::GetFolderPath('MyDocuments')
  return (Join-Path $docs 'PowerShell\Microsoft.PowerShell_profile.ps1')
}

function ProfileTemplate {
@'
# PowerShell $PROFILE — gerado pelo Meu Terminal.
# Suas personalizações vão em Microsoft.PowerShell_profile.local.ps1 (nunca
# sobrescrito pelo script); este arquivo pode ser regerado.

# Prompt: oh-my-posh com tema Catppuccin Mocha.
if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
  $__omp = Join-Path $env:POSH_THEMES_PATH 'catppuccin_mocha.omp.json'
  if (-not (Test-Path $__omp)) { $__omp = Join-Path $env:POSH_THEMES_PATH 'catppuccin.omp.json' }
  if (Test-Path $__omp) { oh-my-posh init pwsh --config $__omp | Invoke-Expression }
  else { oh-my-posh init pwsh | Invoke-Expression }
}

# PSReadLine: histórico preditivo + edição estilo emacs.
if (Get-Module -ListAvailable PSReadLine) {
  Import-Module PSReadLine
  Set-PSReadLineOption -PredictionSource History -PredictionViewStyle ListView -EditMode Emacs
  Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
}

# Ícones de arquivo no ls.
if (Get-Module -ListAvailable Terminal-Icons) { Import-Module Terminal-Icons }

# fzf: Ctrl+t (arquivos) e Ctrl+r (histórico).
if (Get-Module -ListAvailable PSFzf) {
  Import-Module PSFzf
  Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+t' -PSReadlineChordReverseHistory 'Ctrl+r'
}

# zoxide (cd inteligente): z <dir>.
if (Get-Command zoxide -ErrorAction SilentlyContinue) {
  Invoke-Expression (& { (zoxide init powershell | Out-String) })
}

# Carrega personalizações locais (o script nunca mexe neste arquivo).
$__local = Join-Path (Split-Path $PROFILE) 'Microsoft.PowerShell_profile.local.ps1'
if (Test-Path $__local) { . $__local }
'@
}

function SetupProfile {
  Step "PowerShell `$PROFILE + personalizações locais"
  $profilePath = GetProfilePath
  $dir = Split-Path $profilePath -Parent
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  $local = Join-Path $dir 'Microsoft.PowerShell_profile.local.ps1'

  # Modo adicionar: move as linhas próprias (fora do template) para o *.local.ps1.
  if ($Script:AddMode -and (Test-Path $profilePath)) {
    SnapTouch $profilePath
    $tpl = (ProfileTemplate) -split "`r?`n"
    $orig = Get-Content $profilePath
    $personal = $orig | Where-Object {
      $_ -match '\S' -and $_ -notmatch '^\s*#' -and ($tpl -notcontains $_) -and
      $_ -notmatch 'oh-my-posh|PSReadLine|Terminal-Icons|PSFzf|zoxide|profile\.local|Import-Module'
    }
    if ($personal) {
      if (-not (Test-Path $local)) { SnapMark created file $local }
      else { SnapTouch $local }
      $existing = if (Test-Path $local) { Get-Content $local } else { @() }
      $toAdd = $personal | Where-Object { $existing -notcontains $_ }
      if ($toAdd) {
        Add-Content -Path $local -Value $toAdd -Encoding UTF8
        Info "modo adicionar: $($toAdd.Count) linha(s) movida(s) para $local"
      }
    }
  }

  WriteIfChanged $profilePath (ProfileTemplate)
}

# ---------------------------------------------------------------------------
# Windows Terminal: esquema Catppuccin Mocha + fonte + pwsh padrão
# (merge cuidadoso — nunca reescreve o arquivo inteiro; sempre com backup)
# ---------------------------------------------------------------------------
function CatppuccinMochaScheme {
  return [pscustomobject][ordered]@{
    name                = 'Catppuccin Mocha'
    cursorColor         = '#F5E0DC'
    selectionBackground = '#585B70'
    background          = '#1E1E2E'
    foreground          = '#CDD6F4'
    black               = '#45475A'
    red                 = '#F38BA8'
    green               = '#A6E3A1'
    yellow              = '#F9E2AF'
    blue                = '#89B4FA'
    purple              = '#F5C2E7'
    cyan                = '#94E2D5'
    white               = '#BAC2DE'
    brightBlack         = '#585B70'
    brightRed           = '#F38BA8'
    brightGreen         = '#A6E3A1'
    brightYellow        = '#F9E2AF'
    brightBlue          = '#89B4FA'
    brightPurple        = '#F5C2E7'
    brightCyan          = '#94E2D5'
    brightWhite         = '#A6ADC8'
  }
}

function SetupWindowsTerminal {
  Step "Windows Terminal (Catppuccin Mocha + fonte + pwsh padrão)"
  $candidates = @(
    (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'),
    (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json'),
    (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\settings.json')
  )
  $settings = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
  if (-not $settings) {
    Warn "settings.json do Windows Terminal não encontrado (abra o Terminal uma vez). Pulando."
    return
  }

  SnapTouch $settings
  Copy-Item $settings "$settings.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')" -Force

  $json = Get-Content $settings -Raw | ConvertFrom-Json

  # Esquema de cores
  if (-not ($json.PSObject.Properties.Name -contains 'schemes')) {
    $json | Add-Member -NotePropertyName schemes -NotePropertyValue @() -Force
  }
  $has = @($json.schemes) | Where-Object { $_.name -eq 'Catppuccin Mocha' }
  if (-not $has) { $json.schemes = @(@($json.schemes) + (CatppuccinMochaScheme)) }

  # profiles.defaults: esquema + fonte
  if (-not ($json.PSObject.Properties.Name -contains 'profiles')) {
    $json | Add-Member -NotePropertyName profiles -NotePropertyValue ([pscustomobject]@{}) -Force
  }
  if (-not ($json.profiles.PSObject.Properties.Name -contains 'defaults')) {
    $json.profiles | Add-Member -NotePropertyName defaults -NotePropertyValue ([pscustomobject]@{}) -Force
  }
  $json.profiles.defaults | Add-Member -NotePropertyName colorScheme -NotePropertyValue 'Catppuccin Mocha' -Force
  $font = [pscustomobject][ordered]@{ face = $Script:FontFamily; size = 12 }
  $json.profiles.defaults | Add-Member -NotePropertyName font -NotePropertyValue $font -Force

  # Perfil padrão -> PowerShell 7 (pwsh), se houver
  if ($json.profiles.PSObject.Properties.Name -contains 'list') {
    $pwshProfile = @($json.profiles.list) | Where-Object {
      ($_.PSObject.Properties.Name -contains 'commandline' -and $_.commandline -match 'pwsh') -or
      ($_.PSObject.Properties.Name -contains 'name' -and $_.name -match 'PowerShell')
    } | Select-Object -First 1
    if ($pwshProfile -and ($pwshProfile.PSObject.Properties.Name -contains 'guid')) {
      $json | Add-Member -NotePropertyName defaultProfile -NotePropertyValue $pwshProfile.guid -Force
    }
  }

  $json | ConvertTo-Json -Depth 32 | Set-Content -Path $settings -Encoding UTF8
  Info "settings.json atualizado: $settings"
}

# ---------------------------------------------------------------------------
# Fonte D2Koding Nerd Font (user-space, sem admin)
# ---------------------------------------------------------------------------
function InstallFont {
  Step "Fonte D2Koding Nerd Font (user-space)"
  if ((Test-Path $Script:FontsReg) -and
      ((Get-ItemProperty $Script:FontsReg -ErrorAction SilentlyContinue).PSObject.Properties.Name -match 'D2Koding')) {
    Info "fonte D2Koding já instalada"
    return
  }
  $localFonts = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
  New-Item -ItemType Directory -Force -Path $localFonts | Out-Null
  if (-not (Test-Path $Script:FontsReg)) { New-Item -Path $Script:FontsReg -Force | Out-Null }

  $tmp = Join-Path $env:TEMP ('d2koding-' + [guid]::NewGuid())
  New-Item -ItemType Directory -Force -Path $tmp | Out-Null
  $zip = Join-Path $tmp 'font.zip'

  # O nerd-fonts renomeou D2Coding -> D2Koding; tenta os dois.
  $ok = $false
  foreach ($n in 'D2Koding', 'D2Coding') {
    try {
      Invoke-WebRequest -Uri "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$n.zip" -OutFile $zip -UseBasicParsing
      $ok = $true; break
    } catch { Write-Verbose "falha ao baixar $n.zip: $($_.Exception.Message)" }
  }
  if (-not $ok) {
    Warn "falhou baixar a fonte D2Koding; instale manualmente de https://github.com/ryanoasis/nerd-fonts/releases"
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    return
  }

  Expand-Archive -Path $zip -DestinationPath $tmp -Force
  $ttfs = Get-ChildItem $tmp -Filter '*.ttf' -Recurse
  foreach ($f in $ttfs) {
    $dest = Join-Path $localFonts $f.Name
    $existed = Test-Path $dest
    Copy-Item $f.FullName $dest -Force
    $regName = [System.IO.Path]::GetFileNameWithoutExtension($f.Name) + ' (TrueType)'
    New-ItemProperty -Path $Script:FontsReg -Name $regName -Value $dest -PropertyType String -Force | Out-Null
    if (-not $existed) {
      SnapMark created file $dest
      SnapMark created regfont $regName
    }
  }
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Info "fonte instalada ($($ttfs.Count) arquivo(s)) em $localFonts"
}

# ---------------------------------------------------------------------------
# Neovim + LazyVim + Catppuccin Mocha
# ---------------------------------------------------------------------------
function ColorschemeLua {
@'
return {
  { "catppuccin/nvim", name = "catppuccin", priority = 1000, opts = { flavour = "mocha" } },
  { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin-mocha" } },
}
'@
}

function ProjectsLua {
@'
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
'@
}

function SetupNvim {
  Step "Neovim + LazyVim + Catppuccin Mocha"
  if (-not (Have nvim)) { Warn "neovim não instalado; pulando"; return }
  $cfg = Join-Path $env:LOCALAPPDATA 'nvim'
  $init = Join-Path $cfg 'init.lua'

  if (AddModeKeep $init) {
    Info "mantido (modo adicionar): config do nvim"
  }
  elseif (-not (Test-Path $init)) {
    if (-not (Have git)) { Warn "git ausente; não clonei o LazyVim starter"; }
    else {
      $existed = Test-Path $cfg
      git clone 'https://github.com/LazyVim/starter' $cfg 2>&1 | Out-Null
      Remove-Item (Join-Path $cfg '.git') -Recurse -Force -ErrorAction SilentlyContinue
      if (-not $existed) { SnapMark created dir $cfg }
    }
  }

  if (Test-Path $cfg) {
    $plugins = Join-Path $cfg 'lua\plugins'
    if (-not (Test-Path $plugins)) { New-Item -ItemType Directory -Force -Path $plugins | Out-Null }
    $cs = Join-Path $plugins 'colorscheme.lua'
    $pj = Join-Path $plugins 'projects.lua'
    if (AddModeKeep $cs) { Info "mantido (modo adicionar): nvim colorscheme.lua" } else { WriteIfChanged $cs (ColorschemeLua) }
    if (AddModeKeep $pj) { Info "mantido (modo adicionar): nvim projects.lua" } else { WriteIfChanged $pj (ProjectsLua) }
  }
}

# ---------------------------------------------------------------------------
# Git: identidade (pergunta ao rodar) + helper de credencial do gh
# ---------------------------------------------------------------------------
function SetupGit {
  Step "Git (identidade + helper do gh)"
  if (-not (Have git)) { Warn "git não instalado; pulando"; return }
  $gitconfig = Join-Path $env:USERPROFILE '.gitconfig'
  SnapTouch $gitconfig

  if (Have gh) {
    git config --global --replace-all 'credential.https://github.com.helper' '' 2>$null | Out-Null
    git config --global --add 'credential.https://github.com.helper' '!gh auth git-credential'
    Info "helper de credencial do gh configurado"
  }

  $name  = (git config --global user.name)  2>$null
  $email = (git config --global user.email) 2>$null
  if (-not $env:CI) {
    if (-not $name)  { $n = Read-Host 'Git user.name (Enter p/ pular)';  if ($n)  { git config --global user.name  $n } }
    if (-not $email) { $e = Read-Host 'Git user.email (Enter p/ pular)'; if ($e) { git config --global user.email $e } }
  }
}

# ---------------------------------------------------------------------------
# Relatório
# ---------------------------------------------------------------------------
function PrintReport {
  Step "Resumo"
  foreach ($c in 'pwsh', 'oh-my-posh', 'git', 'gh', 'nvim', 'scoop', 'fzf', 'rg', 'bat', 'fd', 'zoxide') {
    if (Have $c) { Info "ok   : $c" } else { Warn "falta: $c" }
  }
  if ((Test-Path $Script:FontsReg) -and
      ((Get-ItemProperty $Script:FontsReg -ErrorAction SilentlyContinue).PSObject.Properties.Name -match 'D2Koding')) {
    Info "ok   : fonte D2Koding Nerd Font"
  } else {
    Warn "falta: fonte D2Koding Nerd Font"
  }
  Write-Host ""
  Info "Pronto. Abra um NOVO terminal (pwsh) para o prompt e as ferramentas valerem."
  Warn "tmux não roda nativo no Windows (só via WSL) — fora do escopo."
}

# ---------------------------------------------------------------------------
# Instalação / Rollback / Wizard
# ---------------------------------------------------------------------------
function DoInstall {
  if ($Script:AddMode) { Info "modo: ADICIONAR às configs existentes" }
  else { Info "modo: INSTALAÇÃO nova" }
  SnapBegin
  Safe 'pacotes'          { InstallPackages }
  Safe 'profile'          { SetupProfile }
  Safe 'windows terminal' { SetupWindowsTerminal }
  Safe 'fonte'            { InstallFont }
  Safe 'neovim'           { SetupNvim }
  Safe 'git'              { SetupGit }
  PrintReport
}

function DoRollback {
  Step "Rollback"
  $latest = Get-ChildItem $Script:SnapshotRoot -Directory -ErrorAction SilentlyContinue |
    Where-Object { Test-Path (Join-Path $_.FullName 'manifest.tsv') } |
    Sort-Object Name | Select-Object -Last 1
  if (-not $latest) { Warn "nenhum snapshot em $Script:SnapshotRoot"; return }

  $Script:SnapshotDir = $latest.FullName
  $man = Join-Path $latest.FullName 'manifest.tsv'
  Info "usando snapshot: $($latest.FullName)"

  $lines = @(Get-Content $man)
  [array]::Reverse($lines)
  foreach ($ln in $lines) {
    $c = $ln -split "`t"
    if ($c.Count -lt 3) { continue }
    $kind = $c[0]; $type = $c[1]; $path = $c[2]

    if ($type -eq 'regfont') {
      if ($kind -eq 'created') {
        Remove-ItemProperty -Path $Script:FontsReg -Name $path -Force -ErrorAction SilentlyContinue
        Info "removido (regfont): $path"
      }
      continue
    }

    # Guardas: nunca mexe em caminhos suspeitos.
    if ([string]::IsNullOrWhiteSpace($path) -or $path -eq $env:USERPROFILE -or $path -eq $env:LOCALAPPDATA) {
      Warn "ignorado (suspeito): $path"; continue
    }

    if ($kind -eq 'created') {
      if (Test-Path $path) { Remove-Item $path -Recurse -Force -ErrorAction SilentlyContinue; Info "removido ($type): $path" }
    }
    elseif ($kind -eq 'modified') {
      $bak = SnapBackupPath $path
      if (Test-Path $bak) { Copy-Item $bak $path -Force; Info "restaurado: $path" }
    }
  }

  Rename-Item $latest.FullName "$($latest.FullName).rolledback"
  Info "rollback concluído."
}

function ChooseAction {
  Write-Host ""
  Write-Host "Meu Terminal — Windows" -ForegroundColor Green
  Write-Host "  [1] Instalação nova"
  Write-Host "  [2] Adicionar às configurações existentes"
  Write-Host "  [3] Rollback (desfazer a última execução)"
  $c = Read-Host "Escolha [1/2/3]"
  switch ($c) { '1' { 'install' } '2' { 'add' } '3' { 'rollback' } default { 'install' } }
}

# ---------------------------------------------------------------------------
# Dispatcher
# ---------------------------------------------------------------------------
$act = $Action
if ($Install)  { $act = 'install' }
if ($Add)      { $act = 'add' }
if ($Rollback) { $act = 'rollback' }
if (-not $act) { $act = ChooseAction }

switch ($act) {
  { $_ -in 'add', 'adicionar', 'merge' } { $Script:AddMode = $true; DoInstall }
  { $_ -in 'install', 'nova' }           { DoInstall }
  'rollback'                             { DoRollback }
  default                                { Die "ação inválida: $act" }
}

# Sucesso: zera o código de saída (comandos nativos como `git config` ao ler um
# valor ausente deixam $LASTEXITCODE != 0 e o pwsh em CI propagaria isso).
exit 0
