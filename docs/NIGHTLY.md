# Nightly insights: Windows Task Scheduler

T-029 command, verified in `src/remixer/adapters/insight_job.py`:

```powershell
Set-Location -LiteralPath 'C:\Pastiche'
& 'C:\Pastiche\.venv\Scripts\python.exe' -u -m remixer.cli insights nightly
```

The task **Pastiche Nightly Insights** runs daily at **03:00 local Windows time**
as **ARCASVIVOPRO\Arnav**, only while that user is logged on. Its executable is
`C:\Pastiche\.venv\Scripts\python.exe`, working directory `C:\Pastiche`.
Both stdout and stderr append as UTF-8 to `C:\Pastiche\data\logs\nightly.log`;
start time, end time, and the child exit code are also logged. The task returns
the child exit code to Task Scheduler.

The inline Python action starts the installed Ollama server if its local API
is down and waits up to 60 seconds. It does not stop an existing or newly started
server. The profile uses the already installed `qwen3:4b`; no model is downloaded.
An earlier wrapper, `scripts/nightly_insights.cmd`, was never used by the task and was removed on 2026-11-03.

The job runs once per local day after 03:00. An already completed day reports
`{"skipped": "not due"}`. Unavailable Ollama reports
`{"skipped": "llm unavailable"}`, exits **0**, and preserves prior insight state.
The unavailable-server CLI check passed, so no source fix was needed.

## Project-local Python runtime repair

The first scheduled launch returned 103 before Python could open the log:

```text
No Python at '"C:\Users\Arnav\AppData\Roaming\uv\python\cpython-3.11.15-windows-x86_64-none\python.exe'
```

A temporary diagnostic action, restored to Python afterwards, confirmed that
the scheduled account could not see that runtime, although the hand-run process
could. The account SID matched. To keep the task limited and avoid changing any
global permissions or system settings, copy the same runtime into this project's
ignored data directory. Preserve the old venv configuration and change only its
`home` line. Installed packages and Python version stay unchanged.

These are the repair commands used (wait for existing Python jobs to finish
before changing `pyvenv.cfg`):

```powershell
$sourceRuntime='C:\Users\Arnav\AppData\Roaming\uv\python\cpython-3.11.15-windows-x86_64-none'
$localRuntime='C:\Pastiche\data\runtime\cpython-3.11.15-windows-x86_64-none'
New-Item -ItemType Directory -Path 'C:\Pastiche\data\runtime','C:\Pastiche\data\nightly-scheduler-check' -Force | Out-Null
if (-not (Test-Path -LiteralPath $localRuntime)) {
    Copy-Item -LiteralPath $sourceRuntime -Destination $localRuntime -Recurse
}
foreach ($runtimeFile in @('python.exe','python311.dll')) {
    $sourceHash=(Get-FileHash -LiteralPath (Join-Path $sourceRuntime $runtimeFile) -Algorithm SHA256).Hash
    $copyHash=(Get-FileHash -LiteralPath (Join-Path $localRuntime $runtimeFile) -Algorithm SHA256).Hash
    if ($sourceHash -ne $copyHash) { throw "Runtime copy differs: $runtimeFile" }
}
$backupPath='C:\Pastiche\data\nightly-scheduler-check\pyvenv-before-nightly-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')+'.cfg'
Copy-Item -LiteralPath 'C:\Pastiche\.venv\pyvenv.cfg' -Destination $backupPath
$configuration=[IO.File]::ReadAllText('C:\Pastiche\.venv\pyvenv.cfg')
$configuration=$configuration -replace '(?m)^home = [^\r\n]+', ('home = '+$localRuntime)
[IO.File]::WriteAllText('C:\Pastiche\.venv\pyvenv.cfg',$configuration,[Text.UTF8Encoding]::new($false))
& 'C:\Pastiche\.venv\Scripts\python.exe' -c 'import sys; print(sys._base_executable); print(sys.version)'
```

The original global runtime and the backup are retained; no files are deleted.

## Commands used to run and register

Run this PowerShell block as the intended user. The principal uses
`Interactive` and `Limited`: no password is stored and elevation is not requested
by the task. `StartWhenAvailable` enables missed-start catch-up.
No OS power setting is changed; the task does not wake the laptop. Default
Task Scheduler battery restrictions remain in effect. `IgnoreNew` prevents
overlapping executions.

```powershell
$ErrorActionPreference = 'Stop'
$root = 'C:\Pastiche'
$python = 'C:\Pastiche\.venv\Scripts\python.exe'
$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
Set-Location -LiteralPath $root
if (-not (Test-Path -LiteralPath $python)) { throw 'Project Python is missing' }
New-Item -ItemType Directory -Path "$root\data\logs" -Force | Out-Null

$nightlyRunner = @'
import datetime
import os
import pathlib
import subprocess
import sys
import time
import urllib.error
import urllib.request

root = pathlib.Path(r'C:\Pastiche')
log_path = root / 'data' / 'logs' / 'nightly.log'
log_path.parent.mkdir(parents=True, exist_ok=True)

def ollama_up():
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        with opener.open('http://127.0.0.1:11434/api/tags', timeout=2) as response:
            return response.status == 200
    except (urllib.error.URLError, OSError):
        return False

with log_path.open('a', encoding='utf-8', buffering=1) as output:
    stamp = lambda: datetime.datetime.now().astimezone().isoformat(timespec='seconds')
    print('\n[' + stamp() + '] START insights nightly', file=output, flush=True)
    if not ollama_up():
        print('Ollama not answering; starting ollama serve', file=output, flush=True)
        try:
            subprocess.Popen(
                [r'C:\Users\Arnav\AppData\Local\Programs\Ollama\ollama.exe', 'serve'],
                cwd=str(root), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                creationflags=subprocess.CREATE_NO_WINDOW,
            )
            deadline = time.monotonic() + 60
            while not ollama_up() and time.monotonic() < deadline:
                time.sleep(1)
        except OSError as exc:
            print('Ollama start failed: ' + str(exc), file=output, flush=True)
        if not ollama_up():
            print('Ollama unavailable; the CLI will skip safely', file=output, flush=True)
    env = os.environ.copy()
    env['REMIXER_PROFILE'] = str(root / 'profile.yaml')
    env['REMIXER_DATA_DIR'] = str(root / 'data')
    result = subprocess.run(
        [sys.executable, '-u', '-m', 'remixer.cli', 'insights', 'nightly'] + sys.argv[1:],
        cwd=str(root), env=env, stdout=output, stderr=subprocess.STDOUT,
    )
    print('[' + stamp() + '] END exit_code=' + str(result.returncode), file=output, flush=True)
sys.exit(result.returncode)
'@

# Hand-run the actual job once, even if today already ran.
& $python -u -c $nightlyRunner --force
if ($LASTEXITCODE -ne 0) { throw 'Manual nightly run failed' }

# Encode only to preserve the multiline Python argument in Task Scheduler.
# The decoded code is exactly $nightlyRunner above; no helper file is required.
$encodedRunner = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($nightlyRunner))
$taskArguments = '-u -c "import base64;exec(base64.b64decode(''{0}''))"' -f $encodedRunner
$action = New-ScheduledTaskAction -Execute $python -Argument $taskArguments -WorkingDirectory $root
$trigger = New-ScheduledTaskTrigger -Daily -At '03:00'
# Local wall-clock time, without a fixed UTC offset, follows daylight saving time.
$trigger.StartBoundary = (Get-Date).Date.AddHours(3).ToString('yyyy-MM-ddTHH:mm:ss')
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 1)
Register-ScheduledTask -TaskName 'Pastiche Nightly Insights' -Description 'Pastiche T-029 nightly insights; append data\logs\nightly.log' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force
```

## Test and inspect

```powershell
$beforeRun = (Get-ScheduledTaskInfo -TaskName 'Pastiche Nightly Insights').LastRunTime
$beforeLength = (Get-Item -LiteralPath 'C:\Pastiche\data\logs\nightly.log').Length
schtasks /run /tn "Pastiche Nightly Insights"
if ($LASTEXITCODE -ne 0) { throw 'Task Scheduler refused the test run' }
Start-Sleep -Seconds 2
if ((Get-ScheduledTask -TaskName 'Pastiche Nightly Insights').State -eq 'Queued') {
    # The actual test was queued by the unchanged AC-only condition (on battery).
    # /I ignores constraints for this one test; it changes no stored setting.
    Stop-ScheduledTask -TaskName 'Pastiche Nightly Insights'
    schtasks /run /tn "Pastiche Nightly Insights" /I
    if ($LASTEXITCODE -ne 0) { throw 'Immediate test was refused' }
}
$deadline = (Get-Date).AddMinutes(3)
do {
    Start-Sleep -Seconds 1
    $task = Get-ScheduledTask -TaskName 'Pastiche Nightly Insights'
    $info = Get-ScheduledTaskInfo -TaskName 'Pastiche Nightly Insights'
    $newLog = (Get-Item -LiteralPath 'C:\Pastiche\data\logs\nightly.log').Length -gt $beforeLength
    $finishedLog = $newLog -and ((Get-Content -LiteralPath 'C:\Pastiche\data\logs\nightly.log' -Tail 1) -match 'END exit_code=0$')
} until (($info.LastRunTime -gt $beforeRun -and $task.State -eq 'Ready' -and $finishedLog) -or (Get-Date) -ge $deadline)
$info | Select-Object LastRunTime, LastTaskResult, NextRunTime, NumberOfMissedRuns
Get-Content -LiteralPath 'C:\Pastiche\data\logs\nightly.log' -Tail 12
if ($task.State -ne 'Ready' -or -not $finishedLog) { throw 'No fresh completed run; inspect the log' }
if ($info.LastRunTime -le $beforeRun) { throw 'The task has not started yet' }
if ($info.LastTaskResult -ne 0) { throw "Task returned $($info.LastTaskResult)" }

# Verify stored action, account, daily trigger, and catch-up setting.
(Get-ScheduledTask -TaskName 'Pastiche Nightly Insights').Actions | Format-List Execute,WorkingDirectory,Arguments
(Get-ScheduledTask -TaskName 'Pastiche Nightly Insights').Principal | Format-List UserId,LogonType,RunLevel
(Get-ScheduledTask -TaskName 'Pastiche Nightly Insights').Triggers | Format-List StartBoundary,DaysInterval,Enabled
(Get-ScheduledTask -TaskName 'Pastiche Nightly Insights').Settings | Format-List StartWhenAvailable,MultipleInstances,WakeToRun
```

The hand run uses `--force` to exercise the job. The scheduled action omits it
so normal once-per-night gating applies. A scheduler test after a successful
hand run is expected to log `not due` and return 0.

## Unavailable-Ollama verification

This tests the real CLI against a closed localhost port in an isolated data
directory, without stopping the live Ollama server or changing the real state:

```powershell
New-Item -ItemType Directory -Path 'C:\Pastiche\data\nightly-scheduler-check' -Force | Out-Null
@'
llm:
  url: http://127.0.0.1:1
  model: qwen3:4b
'@ | Set-Content -LiteralPath 'C:\Pastiche\data\nightly-scheduler-check\unavailable.yaml' -Encoding utf8
$previousProfile = $env:REMIXER_PROFILE
$previousData = $env:REMIXER_DATA_DIR
try {
    $env:REMIXER_PROFILE='C:\Pastiche\data\nightly-scheduler-check\unavailable.yaml'
    $env:REMIXER_DATA_DIR='C:\Pastiche\data\nightly-scheduler-check\unavailable-data'
    & 'C:\Pastiche\.venv\Scripts\python.exe' -u -m remixer.cli insights nightly --force
    $nightlyExit=$LASTEXITCODE
    Write-Output "unavailable_ollama_exit_code=$nightlyExit"
    if ($nightlyExit -ne 0) { throw 'Unavailable-server check failed' }
} finally {
    $env:REMIXER_PROFILE=$previousProfile
    $env:REMIXER_DATA_DIR=$previousData
}
```

Observed: `{"day": "2026-11-02", "skipped": "llm unavailable"}`,
`unavailable_ollama_exit_code=0`.

## Disable or remove

```powershell
Disable-ScheduledTask -TaskName 'Pastiche Nightly Insights'
Unregister-ScheduledTask -TaskName 'Pastiche Nightly Insights' -Confirm:$false
```

To enable a disabled task again:

```powershell
Enable-ScheduledTask -TaskName 'Pastiche Nightly Insights'
```

Removing the task does not delete the log, project files, or insight state.

## Scope and verification record

This request authorizes the Windows scheduled task and Ollama startup, and
requires committing only this document. This is the only tracked file changed.
The runtime copy, venv configuration repair, isolated unavailable-server fixture,
and logs are local ignored files. No global permissions, power settings, project
source, task-board files, or changelog files are changed. The prior T-029 scheduling
deferral in `docs/NEEDS_USER.md` is superseded by this request and this record.

Verified on **2026-11-02**:

- The live forced hand run completed with zero candidates and no errors.
- The unavailable-Ollama CLI run exited 0 without altering the real state.
- After the local runtime repair, the actual scheduled Python action completed
  at 18:11:49 Central time with `LastTaskResult = 0`. Its next run was
  2026-11-03 at 03:00. The stored account SID matched the current user;
  `Interactive`, `Limited`, `StartWhenAvailable = True`, and `WakeToRun = False`
  were checked.
- The normal `schtasks /run` request was queued by the unchanged battery
  condition. The successful on-demand test used `/I`; it did not alter that
  condition. Ordinary nightly runs still require AC power.
- The retained configuration backup is
  `data/nightly-scheduler-check/pyvenv-before-nightly-20261102-181024701.cfg`.

Actual scheduled log output:

```text
[2026-11-02T18:11:48-06:00] START insights nightly
{"skipped": "not due", "last_run_day": "2026-11-02"}
[2026-11-02T18:11:49-06:00] END exit_code=0
```

Repository validation used the existing venv without syncing dependencies:

```powershell
$env:CUDA_VISIBLE_DEVICES=''
$env:OMP_NUM_THREADS='1'
$env:MKL_NUM_THREADS='1'
$env:OPENBLAS_NUM_THREADS='1'
& 'C:\Pastiche\.venv\Scripts\python.exe' -m pytest -q --tb=short
& 'C:\Pastiche\.venv\Scripts\python.exe' -m pytest tests/contracts/test_insight_job.py 'tests/web/test_player.py::test_shows_project_name_and_endpoint[fastapi]' 'tests/web/test_player.py::test_shows_project_name_and_endpoint[mock]' -v --tb=short
```

The full invocation had two browser failures (`ERR_NETWORK_IO_SUSPENDED` and
an audio-readiness timeout). Both failed cases and all eight nightly contracts
passed on the focused rerun: **10 passed in 21.81 seconds**. No test or application
source was changed. The test environment variables above apply to that
PowerShell session only; the task does not set them.
