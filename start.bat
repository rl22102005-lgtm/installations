@echo off
setlocal EnableExtensions
cd /d "%~dp0"
set "PORT=5000"
set "MODE=%~1"
if /i "%MODE%"=="run" goto supervise
if /i "%MODE%"=="stop" goto stop
if /i "%MODE%"=="install-startup" goto install
if /i "%MODE%"=="remove-startup" goto remove
goto launch

:launch
where node >nul 2>&1
if errorlevel 1 (
  echo Node.js is not installed. Opening the download page.
  echo Install the LTS version, then run start.bat again.
  start https://nodejs.org/en/download
  pause
  exit /b 1
)
if not exist node_modules\express\package.json (
  echo First run: installing components. The internet is needed this one time.
  call npm install --omit=dev --no-audit --no-fund
  if errorlevel 1 (
    echo Install failed. Check the internet connection and run start.bat again.
    pause
    exit /b 1
  )
)
if not exist logs mkdir logs
if not exist data mkdir data
netstat -ano | findstr /R /C:":%PORT% .*LISTENING" >nul
if not errorlevel 1 (
  echo StockDesk is already running.
  goto info
)
if exist data\.stop del data\.stop
powershell -NoProfile -WindowStyle Hidden -Command "Start-Process -FilePath '%~f0' -ArgumentList 'run' -WorkingDirectory '%~dp0' -WindowStyle Hidden"
ping -n 5 127.0.0.1 >nul

:info
echo.
echo StockDesk POS is running in the background.
echo   This computer : http://localhost:%PORT%
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /C:"IPv4"') do for /f "tokens=*" %%b in ("%%a") do echo   Other devices : http://%%b:%PORT%
echo   Admin / backup: http://localhost:%PORT%/admin.html
if /i not "%MODE%"=="boot" start "" http://localhost:%PORT%
exit /b 0

:supervise
if not exist logs mkdir logs
if not exist data mkdir data
:loop
for %%f in (logs\server.log) do if %%~zf gtr 5000000 move /y logs\server.log logs\server.old.log >nul 2>&1
echo [%date% %time%] starting >> logs\server.log
node server.js >> logs\server.log 2>&1
set "RC=%errorlevel%"
echo [%date% %time%] server exited with code %RC% >> logs\server.log
if "%RC%"=="98" exit /b 0
if "%RC%"=="2" exit /b 2
if exist data\.stop (
  del data\.stop
  exit /b 0
)
ping -n 4 127.0.0.1 >nul
goto loop

:stop
if not exist data mkdir data
echo stop> data\.stop
powershell -NoProfile -Command "try{Invoke-WebRequest -Method Post -UseBasicParsing http://127.0.0.1:%PORT%/api/shutdown | Out-Null}catch{}"
ping -n 4 127.0.0.1 >nul
for /f "tokens=5" %%p in ('netstat -ano ^| findstr /R /C:":%PORT% .*LISTENING"') do taskkill /PID %%p /F >nul 2>&1
ping -n 3 127.0.0.1 >nul
if exist data\.stop del data\.stop
echo StockDesk stopped.
exit /b 0

:install
net session >nul 2>&1
if errorlevel 1 (
  echo This needs administrator rights.
  echo Right-click Command Prompt, choose "Run as administrator", then run:  start.bat install-startup
  pause
  exit /b 1
)
netsh advfirewall firewall delete rule name="StockDesk POS" >nul 2>&1
netsh advfirewall firewall add rule name="StockDesk POS" dir=in action=allow protocol=TCP localport=%PORT% profile=private,domain >nul
schtasks /create /tn "StockDesk POS" /tr "\"%~f0\" boot" /sc onstart /delay 0000:30 /ru SYSTEM /rl HIGHEST /f
if errorlevel 1 (
  echo Could not create the startup task.
  pause
  exit /b 1
)
echo.
echo Done. StockDesk will now start by itself 30 seconds after Windows boots,
echo and the firewall allows other devices on your private network to connect.
exit /b 0

:remove
net session >nul 2>&1
if errorlevel 1 (
  echo This needs administrator rights. Run it from an Administrator Command Prompt.
  pause
  exit /b 1
)
schtasks /delete /tn "StockDesk POS" /f
netsh advfirewall firewall delete rule name="StockDesk POS" >nul 2>&1
echo Startup task and firewall rule removed.
exit /b 0
