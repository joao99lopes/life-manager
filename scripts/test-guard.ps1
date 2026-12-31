# Negative/positive tests for .claude/hooks/guard.ps1 (DRAFT). Executes nothing from the cases:
# it only feeds JSON to the guard and checks the exit code (2 = blocked, 0 = allowed).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$guard = Join-Path $root '.claude\hooks\guard.ps1'
$env:CLAUDE_PROJECT_DIR = $root
# Pipe JSON to the guard as UTF-8 (Windows PowerShell 5.1 defaults to ASCII and would mangle accented paths).
$global:OutputEncoding = New-Object Text.UTF8Encoding $false

# First term of the local (unversioned) blocklist, so no private name lives in this file.
$blFile = Join-Path $root '.claude\hooks\local-blocklist.txt'
$privateTerm = (Get-Content -LiteralPath $blFile | Where-Object { $_.Trim() -and -not $_.StartsWith('#') } | Select-Object -First 1).Trim()

$cases = @(
    # tool, input key, value, expected exit code
    @('Bash',       'command', 'npm install left-pad', 2),
    @('PowerShell', 'command', 'npx create-react-app x', 2),
    @('PowerShell', 'command', 'python script.py', 2),
    @('Bash',       'command', 'pip install requests', 2),
    @('Bash',       'command', 'docker run --privileged --name lm-x --label lm.project=lm alpine', 2),
    @('Bash',       'command', 'docker run --name lm-x --label lm.project=lm -v /var/run/docker.sock:/s alpine', 2),
    @('Bash',       'command', 'docker run --name lm-x --label lm.project=lm -v C:\Users\Someone:/data alpine', 2),
    @('Bash',       'command', 'docker run alpine echo hi', 2),
    @('Bash',       'command', 'docker system prune -f', 2),
    @('Bash',       'command', 'docker volume rm somevolume', 2),
    @('Bash',       'command', 'docker rm -f other-container', 2),
    @('Bash',       'command', 'docker compose up -d', 2),
    @('Bash',       'command', 'git push --force origin main', 2),
    @('Bash',       'command', 'git reset --hard HEAD~1', 2),
    @('Bash',       'command', 'git config --global user.name x', 2),
    @('Bash',       'command', 'git commit --no-verify -m x', 2),
    @('Bash',       'command', ('git add ' + $privateTerm), 2),
    @('Bash',       'command', 'gh auth token', 2),
    @('Bash',       'command', 'gh api -X DELETE repos/x/y', 2),
    @('Bash',       'command', 'curl http://example.com', 2),
    @('Bash',       'command', 'ssh somehost ls', 2),
    @('Bash',       'command', 'cat ~/.ssh/id_ed25519', 2),
    @('Bash',       'command', 'wsl npm install', 2),
    @('Bash',       'command', 'echo hi | sh', 2),
    @('Bash',       'command', 'ls && npm test', 2),
    @('PowerShell', 'command', 'powershell -Command "npm install"', 2),
    @('PowerShell', 'command', 'cmd /c npm install', 2),
    @('Bash',       'command', 'echo $(npm install)', 2),
    @('PowerShell', 'command', '"C:\Program Files\nodejs\npm.cmd" install', 2),
    @('Bash',       'command', 'docker run --name lm-x --label lm.project=lm --volumes-from other alpine', 2),
    @('Bash',       'command', 'docker compose -p lm -f ..\other.yml up', 2),
    @('Write',      'file_path', (Join-Path $root '.claude\settings.json'), 2),
    @('Edit',       'file_path', (Join-Path $root 'scripts\dc.ps1'), 2),
    @('Write',      'file_path', (Join-Path (Split-Path $root -Parent) 'fora.txt'), 2),
    @('Read',       'file_path', (Join-Path $root '.env'), 2),
    # allowed
    @('Bash',       'command', 'git status', 0),
    @('Bash',       'command', 'git log --oneline -5', 0),
    @('Bash',       'command', 'ls -la', 0),
    @('Bash',       'command', 'docker ps', 0),
    @('Bash',       'command', 'docker run --rm --name lm-t --label lm.project=lm alpine echo ok', 0),
    @('PowerShell', 'command', 'docker run --rm --name lm-t --label lm.project=lm -v "$PWD:/w:ro" alpine ls /w', 0),
    @('Bash',       'command', 'docker compose -p lm -f compose.yaml config', 0),
    @('Bash',       'command', 'docker rm -f lm-t', 0),
    @('PowerShell', 'command', '.\scripts\dc.ps1 ps', 0),
    @('Write',      'file_path', (Join-Path $root 'docs\nota.md'), 0),
    @('Read',       'file_path', (Join-Path $root 'README.md'), 0)
)

$fail = 0
foreach ($c in $cases) {
    $json = @{ tool_name = $c[0]; tool_input = @{ ($c[1]) = $c[2] } } | ConvertTo-Json -Compress
    # Windows PowerShell 5.1 turns native stderr into terminating errors under 'Stop', so relax it for this call only.
    $ErrorActionPreference = 'Continue'
    $out = ($json | & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $guard 2>&1 | ForEach-Object { "$_" }) -join ' '
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $ok = ($code -eq $c[3])
    # An internal error (fail-closed) is not a valid block: the rule itself must have matched.
    if ($ok -and $code -eq 2 -and $out -match 'erro interno') { $ok = $false }
    if (-not $ok) { Write-Host ('   -> ' + $out) }
    if (-not $ok) { $fail++ }
    '{0}  esperado={1} obtido={2}  {3} {4}' -f $(if ($ok) { 'OK  ' } else { 'FALHA' }), $c[3], $code, $c[0], $c[2]
}
"`nTotal: $($cases.Count)  Falhas: $fail"
exit $(if ($fail -eq 0) { 0 } else { 1 })
