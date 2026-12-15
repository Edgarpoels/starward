@echo off
cd /d "%~dp0"
set G=E:\Tools\Godot\Godot_v4.3-stable_win64_console.exe
echo == Boot gate ==
%G% --headless --path . --quit || goto fail
echo == Simulation tests ==
%G% --headless --path . --script tests/run_tests.gd || goto fail
echo == Scene smoke run ==
%G% --headless --path . -- --smoke || goto fail
echo ALL GATES PASSED
pause
exit /b 0
:fail
echo A GATE FAILED
pause
exit /b 1
