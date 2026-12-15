@echo off
setlocal
set "village_project=%~dp0AlchemyGodot"
set "village_engine=%GODOT4%"
if defined village_engine if exist "%village_engine%" goto open_scene
for %%G in (godot.exe godot4.exe) do if not "%%~$PATH:G"=="" (
    set "village_engine=%%~$PATH:G"
    goto open_scene
)
set "village_engine=D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
if exist "%village_engine%" goto open_scene
echo Open AlchemyGodot\project.godot in Godot 4, then open scenes/levels/greyford_layout.tscn.
pause
exit /b 1

:open_scene
if exist "G:\codexwork\godot-qa\" (
    set "APPDATA=G:\codexwork\godot-qa\greyford-editor\profile"
    set "LOCALAPPDATA=G:\codexwork\godot-qa\greyford-editor\local"
    set "TEMP=G:\codexwork\godot-qa\greyford-editor\temp"
    set "TMP=G:\codexwork\godot-qa\greyford-editor\temp"
)
if not exist "%APPDATA%" mkdir "%APPDATA%" || exit /b 1
if not exist "%LOCALAPPDATA%" mkdir "%LOCALAPPDATA%" || exit /b 1
if not exist "%TEMP%" mkdir "%TEMP%" || exit /b 1
rem Godot keys per-scene editor state by the MD5 of its res:// path.
set "village_state_dir=%village_project%\.godot\editor"
set "village_view=%village_state_dir%\greyford_layout.tscn-editstate-92fb370b7023eeebdcdff6dd07e66649.cfg"
if not exist "%village_state_dir%" mkdir "%village_state_dir%" || exit /b 1
if not exist "%village_view%" copy /b "%village_project%\tools\greyford_editor_view.cfg" "%village_view%" >nul
start "" "%village_engine%" --editor --maximized --path "%village_project%" res://scenes/levels/greyford_layout.tscn
