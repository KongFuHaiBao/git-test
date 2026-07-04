[Console]::OutputEncoding = [Text.Encoding]::UTF8

$json = ($input | Out-String) | ConvertFrom-Json
$transcriptPath = $json.transcript_path

if (-not $transcriptPath -or -not (Test-Path $transcriptPath)) {
    exit 0
}

$lines = @(Get-Content $transcriptPath -Encoding UTF8 -ErrorAction SilentlyContinue)
if ($lines.Count -eq 0) {
    exit 0
}

$modified = $false
$verified = $false

$modifyTools = @('Write', 'Edit')

$verifyCommands = @(
    'npm test', 'npm run test', 'npx jest', 'npx vitest', 'pytest', 'python -m pytest',
    'npm run lint', 'npx eslint', 'npx prettier --check', 'ruff check', 'mypy',
    'npx tsc --noEmit', 'tsc', 'typecheck', 'npm run typecheck',
    'cargo test', 'cargo clippy', 'go test', 'go vet',
    'test', 'lint', 'verify', 'check', 'validate'
)

$verifyOutputs = @(
    'pass', 'PASS', 'success', 'ok', 'OK',
    'verified', '验证', '通过', 'lint', 'typecheck',
    'no errors', '0 errors', 'all clear', 'formatting',
    'test', 'checked'
)

for ($i = 0; $i -lt $lines.Count; $i++) {
    $line = $lines[$i].Trim()
    if (-not $line) { continue }

    try {
        $entry = $line | ConvertFrom-Json

        # Get tool name - try both possible field names
        $toolName = $entry.tool_name
        if (-not $toolName) { $toolName = $entry.toolName }

        # Check for file modifications
        if ($toolName -and ($modifyTools -contains $toolName)) {
            $filePath = ""
            if ($entry.tool_input) { $filePath = $entry.tool_input.file_path }
            elseif ($entry.toolInput) { $filePath = $entry.toolInput.file_path }
            if ($filePath -notmatch '[\\/]\.claude[\\/]' -and $filePath -notmatch '\\memory\\') {
                $modified = $true
                $verified = $false
            }
        }

        # Check for verification: tool calls that run tests/lint
        if ($toolName -and ($toolName -eq 'Bash' -or $toolName -eq 'PowerShell')) {
            $cmd = ""
            if ($entry.tool_input) { $cmd = $entry.tool_input.command }
            elseif ($entry.toolInput) { $cmd = $entry.toolInput.command }
            foreach ($pat in $verifyCommands) {
                if ($cmd -and $cmd -match $pat) {
                    $verified = $true
                    break
                }
            }
        }

        # Check for verification in tool outputs
        $output = $null
        if ($entry.tool_output) { $output = $entry.tool_output.ToString() }
        elseif ($entry.toolOutput) { $output = $entry.toolOutput.ToString() }
        if ($output) {
            foreach ($pat in $verifyOutputs) {
                if ($output -match $pat) {
                    $verified = $true
                    break
                }
            }
        }

        # Check for assistant messages that mention verification
        $role = $entry.role
        if (-not $role) { $role = $entry.type }
        if ($role -and ($role -eq 'assistant' -or $role -eq 'message')) {
            $content = ""
            if ($entry.content) { $content = $entry.content.ToString() }
            elseif ($entry.message) { $content = $entry.message.ToString() }
            if ($content -and $content -match 'test|pass|验证|通过|lint|typecheck|verified|checked') {
                $verified = $true
            }
        }
    } catch {
        # Skip malformed lines
    }
}

if ($modified -and -not $verified) {
    $msg = @{
        decision = 'block'
        reason = "Code modified but no verification found. Run tests, lint, or typecheck before stopping."
        hookSpecificOutput = @{
            hookEventName = 'Stop'
            additionalContext = "DELIVERY CHECK FAILED: You modified files this session but did NOT report test/lint/typecheck/verification results. Before stopping, you MUST run verification and report results. If verification is not applicable, explicitly explain why."
        }
    } | ConvertTo-Json -Compress
    Write-Output $msg
}

exit 0
