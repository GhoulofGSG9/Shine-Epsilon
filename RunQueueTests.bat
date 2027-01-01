@echo off
REM Offline tests for the readyroomqueue plugin. No game server needed, see test\TESTING.md for the setup.
REM
REM Set RRQUEUE_PLUGIN_FILE to point the suite at a different revision of the plugin.

setlocal
pushd "%~dp0"
luajit test\readyroomqueue\run.lua
set RESULT=%ERRORLEVEL%
popd

endlocal & exit /b %RESULT%
