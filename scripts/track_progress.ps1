#Requires -Version 5.1
<#
.SYNOPSIS
    Track 60-day Terraform learning progress in progress.json and render PROGRESS.md.

.DESCRIPTION
    Maintains a per-day record (status, mastery 0-5, note) for days 1-60.
    - list    : print the current progress table.
    - update  : record/update one day, then regenerate PROGRESS.md.

.EXAMPLE
    .\scripts\track_progress.ps1 -Action list

.EXAMPLE
    .\scripts\track_progress.ps1 -Action update -Day 1 -Status completed -Mastery 4 -Note "fmt/validate/test passed"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('list', 'update')]
    [string]$Action,

    [ValidateRange(1, 60)]
    [int]$Day,

    [ValidateSet('not-started', 'in-progress', 'completed', 'blocked')]
    [string]$Status = 'in-progress',

    [ValidateRange(0, 5)]
    [int]$Mastery = 0,

    [string]$Note = ''
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$dataPath = Join-Path $repoRoot 'progress.json'
$mdPath = Join-Path $repoRoot 'PROGRESS.md'

function Get-Progress {
    if (-not (Test-Path -LiteralPath $dataPath)) {
        return [pscustomobject]@{ days = @{}; updated = (Get-Date).ToString('s') }
    }
    $raw = Get-Content -LiteralPath $dataPath -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return [pscustomobject]@{ days = @{}; updated = (Get-Date).ToString('s') }
    }
    $obj = ConvertFrom-Json -InputObject $raw

    $days = @{}
    if ($null -ne $obj.days) {
        foreach ($prop in $obj.days.PSObject.Properties) {
            $days[$prop.Name] = $prop.Value
        }
    }
    $updated = if ($null -ne $obj.updated) { $obj.updated } else { (Get-Date).ToString('s') }
    return [pscustomobject]@{ days = $days; updated = $updated }
}

function Save-Progress {
    param([Parameter(Mandatory = $true)] $Progress)

    $Progress.updated = (Get-Date).ToString('s')
    $json = ($Progress | ConvertTo-Json -Depth 6)
    [System.IO.File]::WriteAllText($dataPath, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Write-ProgressMarkdown {
    param([Parameter(Mandatory = $true)] $Progress)

    $completed = 0
    $totalMastery = 0
    $rows = New-Object System.Collections.Generic.List[string]

    for ($i = 1; $i -le 60; $i++) {
        $key = [string]$i
        $entry = $Progress.days[$key]
        $status = if ($null -ne $entry) { $entry.status } else { 'not-started' }
        $mastery = if ($null -ne $entry) { [int]$entry.mastery } else { 0 }
        $note = if ($null -ne $entry) { $entry.note } else { '' }

        if ($status -eq 'completed') { $completed++ }
        $totalMastery += $mastery

        $rows.Add(('| {0} | {1} | {2} | {3} |' -f $i, $status, $mastery, ($note -replace '\|', '/')))
    }

    $average = [math]::Round(($totalMastery / 60), 2)

    $content = @(
        '# Progress Dashboard',
        '',
        "Generated: $($Progress.updated)",
        '',
        "- Days completed: $completed / 60",
        "- Average mastery: $average / 5",
        '',
        '| Day | Status | Mastery | Note |',
        '|---|---|---|---|'
    ) + $rows

    $content | Set-Content -LiteralPath $mdPath -Encoding UTF8
}

$progress = Get-Progress

switch ($Action) {
    'list' {
        $completed = 0
        $table = for ($i = 1; $i -le 60; $i++) {
            $key = [string]$i
            $entry = $Progress.days[$key]
            if ($null -eq $entry) {
                [pscustomobject]@{ Day = $i; Status = 'not-started'; Mastery = 0; Note = '' }
            }
            else {
                [pscustomobject]@{ Day = $i; Status = $entry.status; Mastery = $entry.mastery; Note = $entry.note }
            }
            if ($null -ne $entry -and $entry.status -eq 'completed') { $completed++ }
        }
        $table | Format-Table -AutoSize | Out-String -Width 200 | Write-Output
        Write-Output ("Completed: {0}/60" -f $completed)
    }
    'update' {
        $key = [string]$Day
        $record = [ordered]@{
            status  = $Status
            mastery = $Mastery
            note    = $Note
            updated = (Get-Date).ToString('s')
        }

        if ($null -eq $progress.days) { $progress.days = @{} }
        $progress.days[$key] = $record

        Save-Progress -Progress $progress
        Write-ProgressMarkdown -Progress $progress

        Write-Output ("Day {0}: {1} (mastery {2}) - {3}" -f $Day, $Status, $Mastery, $Note)
    }
}

