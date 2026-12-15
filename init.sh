#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

log() { printf '[%s] %s\n' "$(date +%T)" "$*"; }

need() {
    if ! command -v "$1" >/dev/null 2>&1; then
        log "缺少依赖: $1"
        exit 1
    fi
}

for c in bash docker awk sed grep; do
    need "$c"
done

if ! docker compose version >/dev/null 2>&1; then
    log "缺少依赖: docker compose"
    exit 1
fi

mkdir -p data/logs out conf logs

if [[ -f .env ]]; then
    log ".env 已存在，跳过"
else
    if [[ ! -f .env.example ]]; then
        log "缺少 .env.example"
        exit 1
    fi
    cp .env.example .env
    port=$((8080 + RANDOM % 11))
    sed -i "s/^WEB_PORT=.*/WEB_PORT=${port}/" .env
    grep -q '^DISK_THRESHOLD=' .env || echo 'DISK_THRESHOLD=80' >> .env
    grep -q '^MEM_THRESHOLD=' .env || echo 'MEM_THRESHOLD=90' >> .env
    log ".env 已生成，WEB_PORT=${port}"
fi

log "初始化完成"
