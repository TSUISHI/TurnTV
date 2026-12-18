@echo off
setlocal
cd /d "%~dp0.."
if "%GODOT%"=="" set "GODOT=godot"
"%GODOT%" --path . player/player.tscn -- %*
