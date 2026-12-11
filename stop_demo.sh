#!/usr/bin/env bash
# 手动停止可能残留的 TeaFlow OS 上位机后台服务

set -Euo pipefail

STOPPED=0
for pid_file in /tmp/teaflow_demo_*.pid; do
  [[ -e "$pid_file" ]] || continue
  pid="$(cat "$pid_file" 2>/dev/null || true)"
  if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    echo "已停止上位机服务 (PID=$pid)"
    STOPPED=1
  fi
  rm -f "$pid_file"
done

if [[ "$STOPPED" -eq 0 ]]; then
  echo "当前没有正在运行的 TeaFlow OS 上位机服务。"
fi
