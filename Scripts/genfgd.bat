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
Tremble.exe -genFgd
set "RC=%ERRORLEVEL%"
copy "Tremble.fgd" "C:\Utils\TrenchBroom\games\Tremble\"
popd

:cleanup
cd /d "%ORIG_DIR%"

endlocal & exit /b %RC%