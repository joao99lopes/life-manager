# Single entry point for Docker in this project (DRAFT). Fixes project name, file and refuses risky flags.
param(
    [Parameter(Position = 0, Mandatory = $true)]
    [ValidateSet('config', 'build', 'up', 'down', 'run', 'exec', 'ps', 'logs', 'clean')]
    [string]$Cmd,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Rest
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$refused = '^(-v|--volumes?|--mount|--privileged|--cap-add|--device|--pid|--ipc|--net|--network|--user|-u|-p|--publish|--project-name|--volumes-from)(=.*)?$'
foreach ($a in $Rest) {
    if ($a -match $refused) { throw "Opcao recusada pelo wrapper: $a" }
}
if ($Rest -match 'docker\.sock') { throw 'Socket Docker recusado.' }

$base = @('compose', '-p', 'lm', '-f', (Join-Path $root 'compose.yaml'))
if ($Cmd -eq 'clean') {
    # Removes only this compose project's containers/networks. Never volumes, never other projects.
    & docker @base 'down' '--remove-orphans'
}
else {
    & docker @base $Cmd @Rest
}
exit $LASTEXITCODE
