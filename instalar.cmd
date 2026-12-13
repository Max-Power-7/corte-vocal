@echo off
setlocal
chcp 65001 >nul
rem Copiar solo este efecto y su acción al perfil estándar de REAPER.
set "destino=%APPDATA%\REAPER"
if not exist "%destino%\reaper.ini" (
    echo No se encontró el perfil de REAPER. Consulta la instalación manual en README.md.
    exit /b 1
)
if not exist "%destino%\Effects\JPL" mkdir "%destino%\Effects\JPL"
if not exist "%destino%\Scripts\JPL" mkdir "%destino%\Scripts\JPL"
copy /Y "%~dp0CorteVocal.jsfx" "%destino%\Effects\JPL\CorteVocal.jsfx" >nul
if errorlevel 1 exit /b 1
copy /Y "%~dp0Corte Vocal - Editar pausas.lua" "%destino%\Scripts\JPL\Corte Vocal - Editar pausas.lua" >nul
if errorlevel 1 exit /b 1
echo Actualiza la lista de FX y carga la acción desde Scripts\JPL en REAPER.
