#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if ! command -v dart >/dev/null 2>&1; then
  if [[ ! -f ../env.sh ]]; then
    echo 'Dart не найден в PATH; отсутствует ../env.sh' >&2
    exit 1
  fi
  source ../env.sh >&2
fi
if ! command -v dart >/dev/null 2>&1; then
  echo 'Dart не найден после загрузки ../env.sh' >&2
  exit 1
fi
exec dart mcp-server --disable all --enable analyze_files,run_tests,lsp,list_devices,list_running_apps,launch_app,stop_app,hot_reload,hot_restart
