# PreToolUse guard for Claude Code (DRAFT - not active until reviewed and tested).
# Reads the hook JSON from stdin. Exit 2 = block. Fail-closed: any internal error blocks.
# Runs on the host by design (it is control code, not application code) - see docs/adr/0001.
Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'

function Deny([string]$Why) {
    [Console]::Error.WriteLine('BLOQUEADO (guard): ' + $Why)
    exit 2
}

$secretPath = '(\.ssh[\\/]|id_(ed25519|rsa)|\.git-credentials|\.gnupg|\.aws[\\/]|\.npmrc|(^|[\\/])\.env($|\.(?!example)))'
$hostBlocked = @(
    'npm','npx','pnpm','yarn','pip','pip3','python','python3','py','node','deno','bun',
    'cargo','rustc','go','dotnet','java','javac','mvn','gradle',
    'winget','choco','scoop','msiexec','setx','reg','sc','netsh','schtasks',
    'curl','wget','invoke-webrequest','iwr','invoke-restmethod','irm',
    'ssh','scp','sftp','rsync','ssh-keygen','ssh-add',
    'powershell','pwsh','cmd','bash','sh','zsh','wscript','cscript','mshta','rundll32','certutil','bitsadmin',
    'set-executionpolicy','install-module','install-package','set-itemproperty','new-itemproperty','remove-itemproperty'
)
$writeVerb = '(?i)(\b(add|commit|cp|copy|mv|move|rm|del|remove|ren|rename|tee|robocopy|xcopy|tar|zip|scp|rsync|push|Copy-Item|Move-Item|Remove-Item|Set-Content|Add-Content|Out-File|Compress-Archive|New-Item)\b|>)'

function Test-Docker([string]$s, [string]$root) {
    if ($s -match '(?i)--privileged|--volumes-from|--pid[= ]+host|--ipc[= ]+host|--userns|--net(work)?[= ]+host|--cap-add|--device|docker\.sock|/var/run|\\\\\.\\pipe|unconfined') { Deny 'opcao Docker proibida (privilegios, rede/PID do anfitriao, socket)' }
    if ($s -match '(?i)\b(prune|system|login|logout|push|context)\b') { Deny 'subcomando Docker proibido (prune/system/login/push/context)' }
    if ($s -match '(?i)\bvolume\s+(rm|remove)\b|\brmi\b|\bimage\s+(rm|remove)\b|\bnetwork\s+(rm|remove)\b|\bdocker(\.exe)?\s+cp\b') { Deny 'remocao generica de recursos Docker proibida' }
    if ($s -match '(?i)--mount') { Deny '--mount nao permitido; usar -v com origem dentro do projeto' }
    foreach ($m in [regex]::Matches($s, '(?:^|\s)(?:-v|--volume)[ =]+("[^"]+"|''[^'']+''|\S+)')) {
        $spec = $m.Groups[1].Value.Trim('"', "'")
        if ($spec -match '^([A-Za-z]:[\\/][^:]*)') {
            $full = [IO.Path]::GetFullPath($Matches[1]).TrimEnd('\')
            $inside = ($full -ieq $root) -or $full.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)
            if (-not $inside) { Deny ('montagem fora do projeto: ' + $Matches[1]) }
        }
        elseif ($spec -match '^\.\.') { Deny 'montagem fora do projeto (..)' }
        elseif ($spec -match '^(\.|\$PWD|\$\{PWD\}|\$\(pwd\)|lm[-_])') { }
        else { Deny ('montagem nao permitida: ' + $spec) }
    }
    if ($s -match '(?i)\bdocker(\.exe)?\s+(run|create)\b') {
        if ($s -notmatch 'lm\.project=lm') { Deny 'docker run sem --label lm.project=lm' }
        if ($s -notmatch '--name[= ]+lm[-_]') { Deny 'docker run sem --name lm-...' }
    }
    if ($s -match '(?i)\bdocker(\.exe)?\s+compose\b') {
        if ($s -notmatch '(?i)(-p|--project-name)[= ]+lm\b') { Deny 'docker compose sem -p lm' }
        if ($s -match '(?i)\bdown\b.*(\s-v\b|--volumes)') { Deny 'down com remocao de volumes proibido' }
        foreach ($f in [regex]::Matches($s, '(?i)(?:\s-f|--file)[= ]+("[^"]+"|\S+\.ya?ml)')) {
            $val = $f.Groups[1].Value.Trim('"', "'")
            $okFile = ($val -match '^(\.[\\/])?compose\.yaml$') -or ($val -ieq (Join-Path $root 'compose.yaml'))
            if (-not $okFile) { Deny ('ficheiro compose nao permitido: ' + $val) }
        }
    }
    if ($s -match '(?i)\bdocker(\.exe)?\s+(rm|stop|kill|restart|start|exec)\b') {
        $tokens = @(($s -split '\s+') | Where-Object { $_ -and -not $_.StartsWith('-') })
        if ($tokens.Count -lt 3) { Deny 'alvo Docker em falta' }
        $verb = $tokens[1].ToLowerInvariant()
        $last = if ($verb -eq 'exec') { 2 } else { $tokens.Count - 1 }
        for ($i = 2; $i -le $last; $i++) {
            if ($tokens[$i] -notmatch '^lm[-_]') { Deny ('so se podem gerir contentores lm-*: ' + $tokens[$i]) }
        }
    }
}

function Test-Git([string]$s) {
    if ($s -match '(?i)\bpush\b' -and $s -match '(?i)(--force|--force-with-lease|\s-f\b|\s\+\S)') { Deny 'git push forcado proibido' }
    if ($s -match '(?i)\breset\s+(--hard|--merge)|\bclean\s+-|\bfilter-(branch|repo)\b|\bupdate-ref\s+-d|\breflog\s+(expire|delete)|\bgc\s+--prune') { Deny 'operacao Git destrutiva proibida' }
    if ($s -match '(?i)--no-verify|--no-gpg-sign|core\.hooksPath|\bconfig\b.*--(global|system)|\bremote\s+(add|set-url|rename|remove)') { Deny 'alteracao de configuracao/remotos/verificacoes Git proibida' }
}

function Test-Gh([string]$s) {
    if ($s -match '(?i)\bauth\b|\b(repo|secret|ruleset|release|workflow|ssh-key|gpg-key|codespace|extension|alias|config)\b') { Deny 'gh: comando sensivel proibido' }
    if ($s -match '(?i)\bapi\b' -and $s -match '(?i)((-X|--method)\s*(POST|PUT|PATCH|DELETE)|\s(-f|-F|--field|--raw-field|--input)\b)') { Deny 'gh api com escrita proibido' }
}

try {
    # Read stdin as UTF-8 explicitly (Windows PowerShell 5.1 would use the console code page and corrupt paths like "Joao" with accents).
    $reader = New-Object IO.StreamReader([Console]::OpenStandardInput(), (New-Object Text.UTF8Encoding $false))
    $raw = $reader.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { Deny 'entrada vazia' }
    $evt  = $raw | ConvertFrom-Json
    $tool = [string]$evt.tool_name
    $inp  = $evt.tool_input

    $root = $env:CLAUDE_PROJECT_DIR
    if ([string]::IsNullOrWhiteSpace($root)) { $root = Join-Path $PSScriptRoot '..\..' }
    $root = [IO.Path]::GetFullPath($root).TrimEnd('\')

    $terms = @()
    $blFile = Join-Path $PSScriptRoot 'local-blocklist.txt'
    if (Test-Path -LiteralPath $blFile) {
        $terms = @(Get-Content -LiteralPath $blFile | Where-Object { $_.Trim() -and -not $_.StartsWith('#') } | ForEach-Object { $_.Trim() })
    }

    if ($tool -in @('Edit', 'Write', 'MultiEdit', 'NotebookEdit', 'Read')) {
        $p = $null
        foreach ($k in @('file_path', 'notebook_path', 'path')) {
            if ($inp.PSObject.Properties.Name -contains $k) { $p = [string]$inp.$k; break }
        }
        if (-not $p) { if ($tool -eq 'Read') { exit 0 } else { Deny 'caminho de ficheiro em falta' } }
        $abs = if ([IO.Path]::IsPathRooted($p)) { $p } else { Join-Path $root $p }
        $full = [IO.Path]::GetFullPath($abs)
        if ($full -match $secretPath) { Deny ('acesso a ficheiro de segredos: ' + $full) }
        if ($tool -ne 'Read') {
            if (-not $full.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) { Deny ('escrita fora do projeto: ' + $full) }
            $rel = $full.Substring($root.Length + 1)
            if ($rel -match '^(\.claude|\.git|\.githooks)([\\/]|$)') { Deny ('ficheiro de controlo protegido: ' + $rel) }
            if ($rel -match '^scripts[\\/](dc|test-guard)\.ps1$') { Deny ('ficheiro de controlo protegido: ' + $rel) }
            foreach ($t in $terms) { if ($full.IndexOf($t, [StringComparison]::OrdinalIgnoreCase) -ge 0) { Deny 'escrita em local privado proibida' } }
        }
        exit 0
    }

    if ($tool -in @('Bash', 'PowerShell')) {
        $cmd = [string]$inp.command
        if ([string]::IsNullOrWhiteSpace($cmd)) { Deny 'comando vazio' }
        if ($cmd -match $secretPath) { Deny 'referencia a ficheiros de segredos' }
        foreach ($t in $terms) {
            if ($cmd.IndexOf($t, [StringComparison]::OrdinalIgnoreCase) -ge 0 -and $cmd -match $writeVerb) { Deny 'operacao de escrita envolvendo local privado' }
        }
        if ($cmd -match '(?i)-EncodedCommand|\biex\b|Invoke-Expression|Invoke-Command|Start-Process|\bsaps\b|\bicm\b|Add-Type|Diagnostics\.Process|Set-Alias|New-Alias|Invoke-Item|\|\s*(sh|bash|powershell|pwsh)\b') { Deny 'execucao indireta proibida' }

        # Also split on subexpressions/parentheses/backticks so "echo $(npm i)" is inspected.
        foreach ($seg in [regex]::Split($cmd, '\r?\n|;|&&|\|\||\||&|\$\(|\(|\)|`')) {
            $s = $seg.Trim()
            if (-not $s) { continue }
            $s = $s -replace '^(&\s*|\.\s+|sudo\s+|time\s+|command\s+|exec\s+)', ''
            while ($s -match '^[A-Za-z_][A-Za-z0-9_]*=\S*\s+') { $s = $s -replace '^[A-Za-z_][A-Za-z0-9_]*=\S*\s+', '' }
            # First token, honouring quotes (so "C:\Program Files\...\npm.cmd" is recognised as npm).
            $first = $s
            if ($s -match '^("[^"]*"|''[^'']*''|\S+)') { $first = $Matches[1].Trim('"', "'") }
            $name = ([IO.Path]::GetFileName($first.Replace('/', '\')).ToLowerInvariant()) -replace '\.(exe|cmd|bat)$', ''
            if ($hostBlocked -contains $name) { Deny ('programa proibido no anfitriao: ' + $name + ' (usar scripts/dc.ps1 / Docker)') }
            if ($name -eq 'wsl' -and $s -notmatch '(?i)^\S+\s+(-l|--list|--status)\b') { Deny 'wsl so permitido para listar' }
            if ($name -eq 'docker') { Test-Docker $s $root }
            if ($name -eq 'git') { Test-Git $s }
            if ($name -eq 'gh') { Test-Gh $s }
        }
    }
    exit 0
}
catch {
    Deny ('erro interno (fail-closed): ' + $_.Exception.Message)
}
