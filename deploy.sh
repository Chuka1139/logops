#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

log() { printf '[%s] %s\n' "$(date +%T)" "$*"; }

if [[ ! -f .env ]]; then
    log "缺少 .env，请先执行 ./init.sh"
    exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a
WEB_PORT="${WEB_PORT:-8080}"

log "构建镜像..."
docker compose build

log "启动服务..."
docker compose up -d

log "等待 web 容器 healthy（最多 120 秒）..."
status=""
for ((i=0; i<60; i++)); do
    cid=$(docker compose ps -q web 2>/dev/null || true)
    if [[ -n "$cid" ]]; then
        status=$(docker inspect --format '{{.State.Health.Status}}' "$cid" 2>/dev/null || true)
        if [[ "$status" == "healthy" ]]; then
            break
        fi
    fi
    sleep 2
done

if [[ "$status" != "healthy" ]]; then
    log "等待 healthy 超时，输出 web 日志："
    docker compose logs web || true
    exit 1
fi

log "分析日志并生成报告..."
./analyze.sh -log data/logs/access.log --top 10 --out out

log "部署完成，访问地址：http://localhost:${WEB_PORT}/"
log "报告地址：http://localhost:${WEB_PORT}/report/report.md"
