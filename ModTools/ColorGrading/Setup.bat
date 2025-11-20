@echo off
setlocal

set DaVinciResolveLUTsPath=%ProgramData%\Blackmagic Design\DaVinci Resolve\Support\LUT
if not exist "%DaVinciResolveLUTsPath%\" goto SetupSkip

mklink /J "%DaVinciResolveLUTsPath%\Mars LUTs" "Viewing LUTs\" > nul

echo Done
goto End

SetupSkip:
echo Skipping setup: DaVinci Resolve path does not exist: "%DaVinciResolveLUTsPath%"
goto End

:End
endlocal
pause
