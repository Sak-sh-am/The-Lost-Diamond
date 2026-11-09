@echo off
REM Runs the automated Python tests (CSP engine, protocol, data checks). Needs Python 3 only.
cd /d "%~dp0"
python -m unittest discover -s tests -v
if errorlevel 1 (
  echo.
  echo Tests FAILED.
) else (
  echo.
  echo All tests passed.
)
pause
