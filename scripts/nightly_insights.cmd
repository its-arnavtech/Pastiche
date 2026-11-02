@echo off
rem Nightly insight job (T-029) for Windows Task Scheduler; see docs/NIGHTLY.md.
rem Starts Ollama if it is not answering, runs `remixer insights nightly` with the project's .venv Python
rem from the repo root, appends everything to data\logs\nightly.log, and stops Ollama again only if this
rem script started it. If Ollama cannot be reached the job skips the night and exits 0 (state untouched).
setlocal
cd /d "%~dp0.."
set "LOGDIR=%CD%\data\logs"
set "LOG=%LOGDIR%\nightly.log"
if not exist "%LOGDIR%" mkdir "%LOGDIR%"
set "OLLAMA=%LOCALAPPDATA%\Programs\Ollama\ollama.exe"
set "STARTED=0"
>>"%LOG%" echo ==== %DATE% %TIME% nightly insights: start

curl.exe -s -m 3 -o nul http://127.0.0.1:11434/api/tags
if not errorlevel 1 goto run
if not exist "%OLLAMA%" (
    >>"%LOG%" echo Ollama is not installed at %OLLAMA%; the job will skip the night
    goto run
)
>>"%LOG%" echo Ollama not answering; starting it
start "" /b "%OLLAMA%" serve >"%LOGDIR%\ollama-serve.log" 2>&1
set "STARTED=1"
set /a TRIES=0
:wait
set /a TRIES+=1
rem 2-second pause; `timeout` refuses to run without a console, which a scheduled task does not have
ping -n 3 127.0.0.1 >nul
curl.exe -s -m 3 -o nul http://127.0.0.1:11434/api/tags
if not errorlevel 1 goto run
if %TRIES% lss 30 goto wait
>>"%LOG%" echo Ollama did not come up within 60 s; the job will skip the night

:run
"%CD%\.venv\Scripts\python.exe" -m remixer.cli insights nightly %* >>"%LOG%" 2>&1
set "RC=%ERRORLEVEL%"
if "%STARTED%"=="1" (
    taskkill /f /im ollama.exe >nul 2>&1
    >>"%LOG%" echo stopped the Ollama server this run started
)
>>"%LOG%" echo ==== %DATE% %TIME% nightly insights: exit %RC%
exit /b %RC%
