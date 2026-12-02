<#
.SYNOPSIS
Compares saved deterministic results using the Regression, Release, and Continuous Evaluation workshop gates.
.DESCRIPTION
Reports matched outcomes and evidence coverage against the selected dataset files.
Exit 0 means the comparison gates passed and the candidate is ready for further review.
Exit 1 means HOLD. Neither outcome changes routing or grants release approval.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $BaselineCsv,
    [Parameter(Mandatory)] [string] $CandidateCsv,
    [string[]] $DatasetPath = @(
        (Join-Path $PSScriptRoot '../datasets/v2/smoke.jsonl')
        (Join-Path $PSScriptRoot '../datasets/v2/regression.jsonl')
        (Join-Path $PSScriptRoot '../datasets/v2/challenge.jsonl')
    )
)

$ErrorActionPreference = 'Stop'

$cases = [ordered]@{}
foreach ($path in $DatasetPath) {
    foreach ($line in Get-Content -LiteralPath $path -Encoding UTF8) {
        if (-not $line.Trim()) { continue }
        $case = $line | ConvertFrom-Json
        if (-not $case.id -or -not $case.tier -or -not $case.query -or $cases.Contains($case.id)) {
            throw "Missing case fields or duplicate case ID in '$path': '$($case.id)'."
        }
        $cases.Add($case.id, $case)
    }
}
if ($cases.Count -eq 0) { throw 'No required cases were loaded.' }

function Import-CaseResults([string] $Path) {
    $byId = @{}
    foreach ($row in Import-Csv -LiteralPath $Path) {
        $case = $cases[$row.Id]
        if (-not $case -or $byId.ContainsKey($row.Id) -or $row.Tier -cne $case.tier -or $row.Query -cne $case.query) {
            throw "Unexpected, duplicate, or mismatched case in '$Path': '$($row.Id)'."
        }
        if ($row.Verdict -notin @('PASS', 'FAIL', 'UNSCORED') -or
            ($row.Verdict -ne 'UNSCORED' -and $row.ToolSelectionPass -notin @('True', 'False')) -or
            ($row.Verdict -eq 'PASS' -and $row.ToolSelectionPass -ne 'True')) {
            throw "Invalid result in '$Path' for '$($row.Id)'."
        }
        $byId.Add($row.Id, $row)
    }
    return $byId
}

$baseline = Import-CaseResults $BaselineCsv
$candidate = Import-CaseResults $CandidateCsv
$paired = foreach ($case in $cases.Values) {
    $before = $baseline[$case.id]
    $after = $candidate[$case.id]
    $outcome = switch ("$($before.Verdict)/$($after.Verdict)") {
        'PASS/PASS' { 'Still passing' }
        'PASS/FAIL' { 'Regression' }
        'FAIL/PASS' { 'Improvement' }
        'FAIL/FAIL' { 'Existing failure' }
        default { 'Missing or unscored' }
    }

    [pscustomobject]@{
        CaseId = $case.id
        Tier = $case.tier
        Baseline = if ($before) { $before.Verdict } else { 'MISSING' }
        Candidate = if ($after) { $after.Verdict } else { 'MISSING' }
        Outcome = $outcome
        MissingText = $after.MissingText
        ForbiddenText = $after.ForbiddenText
    }
}

Write-Output "Evidence coverage ($($cases.Count) required cases)"
foreach ($side in @('Baseline', 'Candidate')) {
    $pass = @($paired | Where-Object -Property $side -EQ 'PASS').Count
    $fail = @($paired | Where-Object -Property $side -EQ 'FAIL').Count
    $unscored = @($paired | Where-Object -Property $side -EQ 'UNSCORED').Count
    $missing = @($paired | Where-Object -Property $side -EQ 'MISSING').Count
    Write-Output "${side}: $($pass + $fail + $unscored) attempted, $($pass + $fail) scored ($pass pass, $fail fail), $unscored unscored, $missing missing"
}

Write-Output "`nPaired outcomes"
foreach ($outcome in @('Still passing', 'Regression', 'Improvement', 'Existing failure', 'Missing or unscored')) {
    Write-Output "${outcome}: $(@($paired | Where-Object Outcome -eq $outcome).Count)"
}
Write-Output (($paired | Where-Object Outcome -ne 'Still passing' | Format-Table -AutoSize | Out-String).TrimEnd())

$complete = 'Missing or unscored' -notin $paired.Outcome
$toolSelectionPassed = $complete -and @($candidate.Values | Where-Object ToolSelectionPass -ne 'True').Count -eq 0
$noRegressions = $complete -and 'Regression' -notin $paired.Outcome
Write-Output "`nRequired evidence: $(if ($complete) { 'PASS' } else { 'BLOCK' })"
Write-Output "Candidate tool selection: $(if ($toolSelectionPassed) { 'PASS' } else { 'BLOCK' })"
Write-Output "No new failures: $(if ($noRegressions) { 'PASS' } else { 'BLOCK' })"

if (-not ($complete -and $toolSelectionPassed -and $noRegressions)) {
    Write-Output 'Decision: HOLD (do not promote).'
    exit 1
}
Write-Output 'Decision: comparison gates passed; independent validation and approval still required.'
