[Console]::OutputEncoding = [Text.Encoding]::UTF8

$json = ($input | Out-String) | ConvertFrom-Json
$cwd = $json.cwd

# Scan for TODO/FIXME markers in project files
$todos = @()
if ($cwd -and (Test-Path $cwd)) {
    $todos = Get-ChildItem $cwd -Recurse -Include *.js,*.ts,*.ps1,*.py,*.html -ErrorAction SilentlyContinue |
        Select-String -Pattern '\bTODO\b|\bFIXME\b' -List -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Path -notlike '*node_modules*' -and
            $_.Path -notlike '*.git*' -and
            $_.Path -notlike '*\.claude\*' -and
            $_.Path -notlike '*.min.*' -and
            $_.Filename -notlike '*.min.*'
        } |
        Select-Object -First 5
}

if ($todos.Count -gt 0) {
    $todoList = ($todos | ForEach-Object { "$($_.Filename):$($_.LineNumber): $($_.Line.Trim())" }) -join ' | '
    $msg = @{
        decision = 'block'
        reason = "Found $($todos.Count) TODO/FIXME marker(s). Address them before stopping."
        hookSpecificOutput = @{
            hookEventName = 'Stop'
            additionalContext = "STOP BLOCKED: TODO/FIXME items found:`n$todoList`n`nAddress these before stopping. If these are intentional, tell the user first."
        }
    } | ConvertTo-Json -Compress
    Write-Output $msg
} else {
    # No TODOs found — soft reminder only
    $msg = @{
        systemMessage = '[OK] No TODO/FIXME found - confirm all tasks done'
        hookSpecificOutput = @{
            hookEventName = 'Stop'
            additionalContext = 'STOP CHECK: Before ending, verify: 1) All user requests completed? 2) Code/commands verified? 3) Any unhandled errors? If ANY answer is NO, continue working.'
        }
    } | ConvertTo-Json -Compress
    Write-Output $msg
}
exit 0
