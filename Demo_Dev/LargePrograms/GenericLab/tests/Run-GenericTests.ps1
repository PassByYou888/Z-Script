# GenericLab test harness. Exercises the generic record preprocessor on all
# three script backends: the closed-loop demo, a two-parameter edge case,
# a standalone --check, and three malformed inputs that must fail cleanly.
$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
$Bin = Join-Path $Root 'Bin'
$LibDir = (Resolve-Path (Join-Path $PSScriptRoot '..\lib')).Path
$MainScript = (Resolve-Path (Join-Path $PSScriptRoot '..\GenericLab.zps')).Path
$CheckScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenCheck.zps')).Path
$EdgeScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenEdge.zps')).Path
$DelphiScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenDelphi.zps')).Path
$UnusedScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenUnused.zps')).Path
$FuncDelphiScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenFuncDelphi.zps')).Path
$NestedScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenNested.zps')).Path
$ConstraintScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenConstraint.zps')).Path
$ClassMethodScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenClassMethod.zps')).Path
$ClassUnitScript = (Resolve-Path (Join-Path $PSScriptRoot 'GenClassUnit.zps')).Path
$BadScripts = @(
    (Resolve-Path (Join-Path $PSScriptRoot 'BadUnknown.zps')).Path,
    (Resolve-Path (Join-Path $PSScriptRoot 'BadArity.zps')).Path,
    (Resolve-Path (Join-Path $PSScriptRoot 'BadUnclosed.zps')).Path
)

$script:Checks = 0
$script:MainHashes = @()

function Assert-True {
    param([bool]$Condition, [string]$What)
    $script:Checks = $script:Checks + 1
    if (-not $Condition) {
        throw "FAILED: $What"
    }
}

function Invoke-Backend {
    param([string]$Name, [string]$Exe, [string[]]$Arguments)
    $text = (& $Exe @Arguments 2>&1 | Out-String)
    $code = $LASTEXITCODE
    return [pscustomobject]@{ Name = $Name; Code = $code; Text = $text }
}

foreach ($backend in @(
    @{ Name = 'FPC'; Exe = (Join-Path $Bin 'RunScriptFPC.exe') },
    @{ Name = 'Lazarus'; Exe = (Join-Path $Bin 'RunScriptLaz.exe') },
    @{ Name = 'Delphi'; Exe = (Join-Path $Bin 'RunScriptDelphi.exe') }
)) {
    Assert-True (Test-Path $backend.Exe) "$($backend.Name) runner exists"

    $main = Invoke-Backend $backend.Name $backend.Exe @('-I', $LibDir, $MainScript)
    Assert-True ($main.Code -eq 0) "$($backend.Name) GenericLab exits 0"
    Assert-True ($main.Text -notmatch '\[FAIL\]') "$($backend.Name) GenericLab has no failed check"
    Assert-True ($main.Text -match 'DONE checks=90') "$($backend.Name) GenericLab reports 90 checks"
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $script:MainHashes += [Convert]::ToHexString(
            $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($main.Text)))
    } finally {
        $sha.Dispose()
    }

    $edge = Invoke-Backend $backend.Name $backend.Exe @($EdgeScript)
    Assert-True ($edge.Code -eq 0) "$($backend.Name) edge case exits 0"
    Assert-True ($edge.Text -match 'pair=4:four strpair=five:5') "$($backend.Name) two-parameter pair output"
    Assert-True ($edge.Text -match 'grid=6 n=2') "$($backend.Name) 2D generic grid output"

    $delphi = Invoke-Backend $backend.Name $backend.Exe @($DelphiScript)
    Assert-True ($delphi.Code -eq 0) "$($backend.Name) Delphi-style generic exits 0"
    Assert-True ($delphi.Text -match 'delphi box=12 used=1 str=delphi') "$($backend.Name) Delphi-style output"

    $unused = Invoke-Backend $backend.Name $backend.Exe @($UnusedScript)
    Assert-True ($unused.Code -eq 0) "$($backend.Name) unused template exits 0"
    Assert-True ($unused.Text -match 'unused template removed') "$($backend.Name) unused template removed"

    $funcDelphi = Invoke-Backend $backend.Name $backend.Exe @($FuncDelphiScript)
    Assert-True ($funcDelphi.Code -eq 0) "$($backend.Name) Delphi-style generic function exits 0"
    Assert-True ($funcDelphi.Text -match 'delphi func=12 pick=3') "$($backend.Name) Delphi-style generic function output"

    $nested = Invoke-Backend $backend.Name $backend.Exe @($NestedScript)
    Assert-True ($nested.Code -eq 0) "$($backend.Name) nested generic exits 0"
    Assert-True ($nested.Text -match 'nested=5') "$($backend.Name) nested generic output"

    $constraint = Invoke-Backend $backend.Name $backend.Exe @($ConstraintScript)
    Assert-True ($constraint.Code -eq 0) "$($backend.Name) constrained generic exits 0"
    Assert-True ($constraint.Text -match 'constraint=8') "$($backend.Name) constrained generic output"

    $classMethod = Invoke-Backend $backend.Name $backend.Exe @($ClassMethodScript)
    Assert-True ($classMethod.Code -eq 0) "$($backend.Name) generic class methods exit 0"
    Assert-True ($classMethod.Text -notmatch '\[FAIL\]') "$($backend.Name) generic class methods have no failures"
    Assert-True ($classMethod.Text -match 'DONE checks=4') "$($backend.Name) generic class methods report 4 checks"

    $classUnit = Invoke-Backend $backend.Name $backend.Exe @('-I', $LibDir, $ClassUnitScript)
    Assert-True ($classUnit.Code -eq 0) "$($backend.Name) generic class in unit exits 0"
    Assert-True ($classUnit.Text -match 'unitclass=13') "$($backend.Name) generic class in unit output"

    $check = Invoke-Backend $backend.Name $backend.Exe @('--check', $CheckScript)
    Assert-True ($check.Code -eq 0) "$($backend.Name) --check exits 0"
    Assert-True ($check.Text -match 'SYNTAX OK') "$($backend.Name) --check accepts generic declarations"

    foreach ($bad in $BadScripts) {
        $probe = Invoke-Backend $backend.Name $backend.Exe @($bad)
        Assert-True ($probe.Code -ne 0) "$($backend.Name) rejects $(Split-Path $bad -Leaf)"
        Assert-True ($probe.Text -notmatch 'Access violation|Runtime error 216|Stack overflow') `
            "$($backend.Name) does not crash on $(Split-Path $bad -Leaf)"
        Assert-True ($probe.Text -match 'ERROR|Error') "$($backend.Name) reports an error for $(Split-Path $bad -Leaf)"
    }
}

Assert-True (($script:MainHashes | Select-Object -Unique).Count -eq 1) 'three backends produce identical GenericLab logs'

Write-Host ''
Write-Host "GENERIC TESTS OK  backends=3  assertions=$script:Checks"



