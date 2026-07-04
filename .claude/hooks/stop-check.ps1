[Console]::OutputEncoding = [Text.Encoding]::UTF8

$json = ($input | Out-String) | ConvertFrom-Json
$cwd = $json.cwd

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
        reason = "Found $($todos.Count) TODO/FIXME marker(s)."
        hookSpecificOutput = @{
            hookEventName = 'Stop'
            additionalContext = "STOP BLOCKED: TODO/FIXME items found: $todoList. Address these before stopping, or tell the user first if they are intentional."
        }
    } | ConvertTo-Json -Compress
    Write-Output $msg
}
# No TODOs: silently allow stop, no soft reminder
exit 0
