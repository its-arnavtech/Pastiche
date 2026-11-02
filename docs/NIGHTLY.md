# Nightly insight job (T-029)

The insight pass (`remixer insights nightly`, decision 0028) runs once per local night. Windows Task Scheduler starts
`scripts/nightly_insights.cmd` daily at 3:00 AM. The script:

1. Changes to the repo root, so the profile and `data/` resolve as usual.
2. Checks Ollama at `http://127.0.0.1:11434`. If it is not answering, the script starts `ollama serve` and waits up to 60 s. It stops that server again at the end, but only if it started it; a server you run yourself is left alone.
3. Runs `C:\Pastiche\.venv\Scripts\python.exe -m remixer.cli insights nightly` with the project's `.venv` Python.
4. Appends everything to `data\logs\nightly.log`. Ollama's own output goes to `data\logs\ollama-serve.log`.

The job runs at most once per local day (`due()`: after 03:00 local, not yet run that day). If Ollama is unavailable,
the job prints `{"skipped": "llm unavailable"}`, leaves the stored state untouched and exits 0; the night counts as not run, so a later start that day
tries again. Power settings are not touched: the task does not wake the machine. Task Scheduler's defaults apply, so the
task starts only on AC power, and a 3:00 AM start missed while the laptop was asleep or off runs as soon as possible afterwards.

## Register (run once, in PowerShell as yourself)

```powershell
$action = New-ScheduledTaskAction -Execute "C:\Windows\System32\cmd.exe" -Argument '/c "C:\Pastiche\scripts\nightly_insights.cmd"' -WorkingDirectory "C:\Pastiche"
$trigger = New-ScheduledTaskTrigger -Daily -At 3:00AM
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 1) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName "Pastiche Nightly Insights" -Description "Pastiche T-029 nightly insight job (docs/NIGHTLY.md)" -Action $action -Trigger $trigger -Settings $settings
```

- `-StartWhenAvailable` is Task Scheduler's "Run task as soon as possible after a scheduled start is missed" setting.
- The task runs as you, only while you are logged on, so no password is stored. A console window may appear briefly at 3:00 AM.

## Test, check, disable, remove

```powershell
schtasks /run /tn "Pastiche Nightly Insights"                      # run now
Get-Content C:\Pastiche\data\logs\nightly.log -Tail 20              # what it did
schtasks /query /tn "Pastiche Nightly Insights" /v /fo list        # last run time and result
Disable-ScheduledTask -TaskName "Pastiche Nightly Insights"         # pause it (Enable-ScheduledTask to resume)
Unregister-ScheduledTask -TaskName "Pastiche Nightly Insights" -Confirm:$false   # remove it
```

The `schtasks` equivalent of the remove command is `schtasks /delete /tn "Pastiche Nightly Insights" /f`.

A manual run uses the same script: `cmd /c C:\Pastiche\scripts\nightly_insights.cmd`. Add `--force` to run even if
tonight's pass already ran.
