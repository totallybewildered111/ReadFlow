@echo off
setlocal
cd /d "%~dp0mobile"
where flutter >nul 2>&1 || goto missing
where py >nul 2>&1
if errorlevel 1 (
 python ..\preview\restore_fonts.py || goto failed
) else (
 py -3 ..\preview\restore_fonts.py || goto failed
)
call flutter pub get || goto failed
call flutter analyze --no-pub || goto failed
call flutter test --no-pub || goto failed
call flutter build apk --debug --no-pub || goto failed
echo Built %CD%\build\app\outputs\flutter-apk\app-debug.apk
pause
exit /b 0
:missing
echo Flutter was not found in PATH.
pause
exit /b 1
:failed
echo Build failed. Check the output above and run flutter doctor -v.
pause
exit /b 1
