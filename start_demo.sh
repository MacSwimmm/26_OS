#!/usr/bin/env bash
# TeaFlow OS (26_OS) 答辩一键启动脚本
# 兼容 Ubuntu 22.04 (Python 3.10+) 与 Ubuntu 24.04 (Python 3.12+)
# 支持在仓库根目录或 26_OS_Demo 打包目录中直接运行，仅依赖 Python 标准库。

set -Euo pipefail

export PYTHONDONTWRITEBYTECODE=1

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$BASE_DIR/dashboard_server.py" && -f "$BASE_DIR/run_demo.py" ]]; then
  REPO_DIR="$BASE_DIR"
elif [[ -f "$BASE_DIR/26_OS/dashboard_server.py" && -f "$BASE_DIR/26_OS/run_demo.py" ]]; then
  REPO_DIR="$BASE_DIR/26_OS"
else
  echo "错误：未在 $BASE_DIR 或 $BASE_DIR/26_OS 找到完整的 26_OS 代码目录。" >&2
  exit 1
fi

PYTHON_BIN="${PYTHON_BIN:-python3}"

PORT="${PORT:-8765}"
HOST="127.0.0.1"
OPEN_BROWSER=1
RUN_INTRO=1
CHECK_MODE=0

usage() {
  cat <<'EOF'
用法: bash start_demo.sh [选项]
  --port <端口>    指定上位机端口（默认 8765，占用时自动递增）
  --no-browser     不自动打开浏览器
  --no-intro       跳过启动时的自动终端演示，直接进入控制台菜单
  --check          无交互自检模式（验证测试、CLI、上位机接口后自动退出）
  -h, --help       显示帮助
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --port)
      PORT="${2:-}"
      shift 2
      ;;
    --no-browser)
      OPEN_BROWSER=0
      shift
      ;;
    --no-intro)
      RUN_INTRO=0
      shift
      ;;
    --check)
      CHECK_MODE=1
      OPEN_BROWSER=0
      RUN_INTRO=0
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "未知参数: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
  echo "错误：未找到 $PYTHON_BIN，请先安装 Python 3.10 或更高版本（sudo apt install python3）。" >&2
  exit 1
fi

if ! "$PYTHON_BIN" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 10) else 1)'; then
  echo "错误：需要 Python 3.10+，当前版本为：$("$PYTHON_BIN" --version 2>&1)" >&2
  exit 1
fi

# 自动选择可用端口（默认 8765，如被占用则顺延，防止答辩现场端口冲突）
SELECTED_PORT="$("$PYTHON_BIN" - "$HOST" "$PORT" <<'PY'
import socket, sys
host = sys.argv[1]
start = int(sys.argv[2])
for port in range(start, start + 25):
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            s.bind((host, port))
            print(port)
            raise SystemExit(0)
        except OSError:
            continue
raise SystemExit(1)
PY
)" || {
  echo "错误：从端口 $PORT 起连续 25 个端口均不可用。" >&2
  exit 1
}

if [[ "$SELECTED_PORT" != "$PORT" ]]; then
  echo "[提示] 端口 $PORT 已被占用，已自动切换至端口 $SELECTED_PORT"
fi
PORT="$SELECTED_PORT"
URL="http://${HOST}:${PORT}"
LOG_FILE="/tmp/teaflow_demo_${PORT}.log"
PID_FILE="/tmp/teaflow_demo_${PORT}.pid"

SERVER_PID=""
cleanup() {
  if [[ -n "${SERVER_PID:-}" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
  rm -f "$PID_FILE"
}
trap cleanup EXIT INT TERM

open_url_in_browser() {
  local target_url="$1"
  if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
    echo "[提示] 当前为无图形界面终端，请手动在浏览器打开：$target_url"
    return 0
  fi
  for cmd in xdg-open sensible-browser firefox google-chrome chromium chromium-browser microsoft-edge; do
    if command -v "$cmd" >/dev/null 2>&1; then
      nohup "$cmd" "$target_url" >/dev/null 2>&1 &
      disown 2>/dev/null || true
      echo "[浏览器] 已调用 $cmd 打开上位机：$target_url"
      return 0
    fi
  done
  echo "[提示] 未检测到可自动拉起的浏览器，请手动访问：$target_url"
}

cd "$REPO_DIR"

OS_NAME="$(grep -m1 '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '"' || uname -s)"
PY_VER="$("$PYTHON_BIN" --version 2>&1)"
GIT_REV="$(git -c safe.directory="$REPO_DIR" -C "$REPO_DIR" rev-parse --short HEAD 2>/dev/null || echo "unknown")"

echo "================================================================"
echo "  TeaFlow OS · 茶歇服务员任务调度系统（答辩演示环境）"
echo "================================================================"
echo "  系统环境 : $OS_NAME"
echo "  Python   : $PY_VER"
echo "  代码版本 : $GIT_REV (与 GitHub origin/main 一致)"
echo "  代码路径 : $REPO_DIR"
echo "----------------------------------------------------------------"

# 1. 启动上位机 HTTP 服务（-u 关闭输出缓冲，便于终端实时查看请求日志）
: > "$LOG_FILE"
"$PYTHON_BIN" -u "$REPO_DIR/dashboard_server.py" --host "$HOST" --port "$PORT" >>"$LOG_FILE" 2>&1 &
SERVER_PID=$!
echo "$SERVER_PID" > "$PID_FILE"

# 等待健康检查通过
HEALTH_OK=0
for _ in $(seq 1 40); do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    break
  fi
  if "$PYTHON_BIN" - "$URL/api/health" <<'PY' >/dev/null 2>&1
import json, sys, urllib.request
with urllib.request.urlopen(sys.argv[1], timeout=1.0) as resp:
    data = json.loads(resp.read().decode("utf-8"))
    raise SystemExit(0 if resp.status == 200 and data.get("status") == "ok" else 1)
PY
  then
    HEALTH_OK=1
    break
  fi
  sleep 0.25
done

if [[ "$HEALTH_OK" -ne 1 ]]; then
  echo "错误：上位机服务启动失败，日志如下：" >&2
  cat "$LOG_FILE" >&2
  exit 1
fi

echo "  上位机服务已启动 : $URL  (PID=$SERVER_PID)"
echo "  服务运行日志     : $LOG_FILE"
echo "================================================================"

# 自检模式：用于 Ubuntu 22.04 / 24.04 自动化验证
if [[ "$CHECK_MODE" -eq 1 ]]; then
  set -e
  echo
  echo "[自检 1/5] 验证上位机页面与全部核心 API..."
  "$PYTHON_BIN" - "$URL" <<'PY'
import json, sys, urllib.request
base = sys.argv[1]

def get(path):
    with urllib.request.urlopen(base + path, timeout=5) as r:
        assert r.status == 200, (path, r.status)
        return r.read()

html = get("/").decode("utf-8")
assert "TeaFlow" in html or "dashboard" in html.lower()
assert json.loads(get("/api/health"))["status"] == "ok"
assert isinstance(json.loads(get("/api/config")), dict)
scenarios = json.loads(get("/api/scenarios"))["scenarios"]
assert len(scenarios) >= 7
for asset in (
    "/assets/dashboard-app.js",
    "/assets/dashboard-effects.js",
    "/assets/dashboard-effects.css",
    "/assets/signal-theme.css",
):
    assert len(get(asset)) > 0

for sc in ("baseline", "fcfs", "no_dynamic", "non_preemptive", "compare", "deadlock"):
    req = urllib.request.Request(
        base + "/api/run",
        data=json.dumps({"scenario": sc}).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=10) as r:
        assert r.status == 200
        body = json.loads(r.read().decode("utf-8"))
        assert body["scenario"] == sc
print("HTTP 与上位机 API 校验全部通过！")
PY

  echo
  echo "[自检 2/5] 运行全部 Python 单元测试..."
  "$PYTHON_BIN" -m unittest discover -s tests -v

  echo
  echo "[自检 3/5] 运行终端演示命令 (baseline / compare / deadlock / basic.json)..."
  "$PYTHON_BIN" run_demo.py --scenario baseline --live --delay 0
  "$PYTHON_BIN" run_demo.py --scenario compare
  "$PYTHON_BIN" run_demo.py --scenario deadlock
  "$PYTHON_BIN" run_demo.py --input data/demos/basic.json --view trace

  echo
  echo "[自检 4/5] 运行排序手算案例核对 (check_policies.py --no-archive)..."
  "$PYTHON_BIN" scripts/check_policies.py --no-archive

  echo
  echo "[自检 5/5] 运行 100 次混合负载回归 (verify_workloads)..."
  "$PYTHON_BIN" -m scripts.verify_workloads --output /tmp/teaflow_regression

  echo
  echo "================================================================"
  echo "  全部自检项均已通过！($OS_NAME / $PY_VER)"
  echo "================================================================"
  exit 0
fi

# 2. 自动打开上位机网页
if [[ "$OPEN_BROWSER" -eq 1 ]]; then
  open_url_in_browser "$URL"
fi

# 3. 本地终端同步自动演示
if [[ "$RUN_INTRO" -eq 1 ]]; then
  echo
  echo ">>> [终端演示 1/3] 完整调度实时仿真过程 (baseline --live)..."
  echo "----------------------------------------------------------------"
  "$PYTHON_BIN" run_demo.py --scenario baseline --live --delay 0.12

  echo
  echo ">>> [终端演示 2/3] 多调度策略横向对比 (compare)..."
  echo "----------------------------------------------------------------"
  "$PYTHON_BIN" run_demo.py --scenario compare

  echo
  echo ">>> [终端演示 3/3] 死锁避免 / 只检测 / 检测并回滚恢复 (deadlock)..."
  echo "----------------------------------------------------------------"
  "$PYTHON_BIN" run_demo.py --scenario deadlock
fi

# 4. 保持上位机持续运行，提供终端答辩交互控制台
while true; do
  echo
  echo "================================================================"
  echo "  TeaFlow OS 答辩终端控制台  |  上位机运行中: $URL"
  echo "================================================================"
  echo "  [1] 完整调度实时演示        (baseline --live)"
  echo "  [2] 调度策略横向对比        (compare)"
  echo "  [3] 死锁三策略对比与事件轨迹 (deadlock --view trace)"
  echo "  [4] 排序手算案例核对        (check_policies.py --no-archive)"
  echo "  [5] 手算场景 basic.json 轨迹 (basic.json --view trace)"
  echo "  [6] 运行全部单元测试        (unittest)"
  echo "  [7] 运行 100 次混合负载回归  (verify_workloads)"
  echo "  [8] 查看上位机最近请求日志"
  echo "  [9] 重新在浏览器打开上位机"
  echo "  [q] 停止上位机服务并退出"
  echo "----------------------------------------------------------------"
  if ! read -r -p "请输入选项 [1-9 / q]: " choice; then
    echo
    break
  fi
  echo
  case "$choice" in
    1)
      "$PYTHON_BIN" run_demo.py --scenario baseline --live --delay 0.15
      ;;
    2)
      "$PYTHON_BIN" run_demo.py --scenario compare
      ;;
    3)
      "$PYTHON_BIN" run_demo.py --scenario deadlock --view trace
      ;;
    4)
      "$PYTHON_BIN" scripts/check_policies.py --no-archive
      ;;
    5)
      "$PYTHON_BIN" run_demo.py --input data/demos/basic.json --view trace
      ;;
    6)
      "$PYTHON_BIN" -m unittest discover -s tests -v
      ;;
    7)
      "$PYTHON_BIN" -m scripts.verify_workloads --output /tmp/teaflow_regression
      ;;
    8)
      echo "--- 上位机日志 ($LOG_FILE) ---"
      tail -n 20 "$LOG_FILE" || true
      ;;
    9)
      open_url_in_browser "$URL"
      ;;
    q|Q)
      echo "正在停止上位机服务..."
      break
      ;;
    *)
      echo "无效选项：$choice，请输入 1-9 或 q。"
      ;;
  esac
done

echo "上位机服务已停止，演示结束。"
