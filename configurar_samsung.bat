@echo off
REM Monta o projeto da Samsung (Tizen) na pasta tizen_app\ e o instala na TV.
REM Uso: configurar_samsung.bat [api-version]
REM   6.0 = TV 2021 | 6.5 = TVs 2022 a 2025 (padrao) | 10.0 = TV 2026
setlocal
set API=%1
if "%API%"=="" set API=6.5

if not exist tizen_app mkdir tizen_app
if exist tizen_app\lib rmdir /S /Q tizen_app\lib
xcopy lib tizen_app\lib /E /I /Y /Q >nul
copy /Y tizen_extra\pubspec.yaml tizen_app\pubspec.yaml >nul

cd tizen_app
if not exist tizen\tizen-manifest.xml (
  call flutter-tizen create --platforms tizen --org com.exemplo --project-name xtream_player .
)
REM Na Samsung o ponto de entrada e o main_tizen.dart (player AVPlay)
del /Q lib\player\media_kit_player.dart 2>nul
copy /Y lib\main_tizen.dart lib\main.dart >nul
del /Q test\widget_test.dart 2>nul
powershell -NoProfile -ExecutionPolicy Bypass -File ..\tizen_extra\ajustar_manifest.ps1 -ApiVersion %API%
call flutter-tizen pub get
echo.
echo Pronto! Com a TV conectada, rode dentro da pasta tizen_app:
echo   flutter-tizen run --release
endlocal
