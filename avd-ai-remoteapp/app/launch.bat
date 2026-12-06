@echo off
chcp 65001 >nul
title AI Chat
cd /d C:\AVDApps\ai_chat
venv\Scripts\python.exe ai_chat.py
pause
