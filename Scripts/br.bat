@echo off
setlocal

set "ORIG_DIR=%CD%"

cd /d ..
jai Tremble.jai %*
if errorlevel 1 (
    set "RC=%ERRORLEVEL%"
    goto :cleanup
)

pushd Build
echo.
Tremble.exe
set "RC=%ERRORLEVEL%"
popd

:cleanup
cd /d "%ORIG_DIR%"

endlocal & exit /b %RC%