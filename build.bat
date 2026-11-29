@echo off
rem Build libs\_mogstocker.dll: the glue in MogStockerModule.cpp plus the whole nui library, one static
rem 32-bit DLL. Needs a 32-bit MinGW-w64 g++ on the PATH (MSYS2: install mingw-w64-i686-gcc and add
rem C:\msys64\mingw32\bin to the PATH, or run this from the "MSYS2 MinGW 32-bit" shell).
rem
rem   plugin\build.bat                  -> libs\_mogstocker.dll
rem   set NUI_OUT=C:\temp\_mogstocker.dll   build somewhere else first (the game locks a loaded DLL:
rem                                         unload the addon, then copy the file over libs\)
setlocal enabledelayedexpansion
cd /d "%~dp0"
if "%NUI_GXX%"=="" set NUI_GXX=i686-w64-mingw32-g++
if "%NUI_OUT%"=="" set NUI_OUT=..\libs\_mogstocker.dll
if not exist "..\libs" mkdir "..\libs"
set SRCS=
for %%f in (nui\*.cpp) do set SRCS=!SRCS! %%f
"%NUI_GXX%" -std=c++17 -O2 -m32 -shared -Wall -Wextra -Inui MogStockerModule.cpp %SRCS% exports.def -o "%NUI_OUT%" -s -static -static-libgcc -static-libstdc++
if errorlevel 1 (
    echo BUILD FAILED
    exit /b 1
)
echo built %NUI_OUT%
