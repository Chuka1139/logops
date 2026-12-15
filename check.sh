#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }

if [[ ! -f .env ]]; then
    log ".env 不存在，请先执行 ./init.sh"
    exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

DISK_THRESHOLD="${DISK_THRESHOLD:-80}"
MEM_THRESHOLD="${MEM_THRESHOLD:-90}"
ALERT_LOG="${ALERT_LOG:-alert.log}"

rc=0
alert() {
    log "$*"
    printf '[%s] %s\n' "$(date '+%F %T')" "$*" >> "$ALERT_LOG"
}

use=$(df -P / | awk 'NR==2{gsub(/%/,"",$5); print $5}')
if [[ "$use" -gt "$DISK_THRESHOLD" ]]; then
    alert "磁盘使用率 ${use}% 超过阈值 ${DISK_THRESHOLD}%"
    rc=1
fi

mem=$(free | awk '/Mem:/{printf "%d", $3/$2*100}')
if [[ "$mem" -gt "$MEM_THRESHOLD" ]]; then
    alert "内存使用率 ${mem}% 超过阈值 ${MEM_THRESHOLD}%"
    rc=1
fi

if ! docker compose ps --status running --services 2>/dev/null | grep -qx web; then
    alert "web 容器未运行"
    rc=1
fi

if [[ $rc -eq 0 ]]; then
    log "巡检通过"
else
    log "巡检发现异常，详情见 $ALERT_LOG"
fi
exit "$rc"
