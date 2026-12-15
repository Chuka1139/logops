#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

usage() {
    cat <<'EOF'
用法: ./analyze.sh -log <日志文件> --top <N> --out <输出目录>

选项:
  -log, --log <文件>    nginx combined 格式访问日志
  --top <N>             TOP URL 条数（正整数）
  --out <目录>          输出目录，生成 report.md 与 summary.csv
  -h, --help            显示本帮助

示例:
  ./analyze.sh -log data/logs/access.log --top 10 --out out
EOF
}

LOG=""
TOP=""
OUT=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        -log|--log)
            [[ $# -ge 2 ]] || { usage >&2; exit 2; }
            LOG="$2"; shift 2 ;;
        --top)
            [[ $# -ge 2 ]] || { usage >&2; exit 2; }
            TOP="$2"; shift 2 ;;
        --out)
            [[ $# -ge 2 ]] || { usage >&2; exit 2; }
            OUT="$2"; shift 2 ;;
        -h|--help)
            usage; exit 0 ;;
        *)
            echo "未知参数: $1" >&2
            usage >&2
            exit 2 ;;
    esac
done

if [[ -z "$LOG" || -z "$TOP" || -z "$OUT" ]]; then
    usage >&2
    exit 2
fi

if [[ ! -f "$LOG" ]]; then
    echo "日志文件不存在: $LOG" >&2
    exit 1
fi

if [[ ! "$TOP" =~ ^[0-9]+$ ]] || [[ "$TOP" -le 0 ]]; then
    echo "--top 必须是正整数" >&2
    exit 2
fi

mkdir -p "$OUT"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

total=$(wc -l < "$LOG" | tr -d ' ')
ips=$(awk '{print $1}' "$LOG" | sort -u | wc -l | tr -d ' ')

# 6 类指标的数据准备（$1 IP, $4 时间, $7 URL, $9 状态码）
awk '{print $7}' "$LOG" | sort | uniq -c | sort -rn \
    | awk -v n="$TOP" -v OFS='\t' 'NR<=n {print NR, $2, $1}' > "$TMP/top.txt"

awk '{print $9}' "$LOG" | sort | uniq -c | sort -rn \
    | awk -v OFS='\t' '{print $2, $1}' > "$TMP/status.txt"

awk '$9 ~ /^5/ {c++} END {print c+0}' "$LOG" > "$TMP/5xx_count.txt"

awk '$9 ~ /^5/ {c++; if (c<=20) {line=$0; gsub(/\|/, "\\|", line); print "| " $9 " | " line " |"}}' \
    "$LOG" > "$TMP/5xx_table.txt"

awk '{print substr($4,14,2)}' "$LOG" | sort | uniq -c | sort -k2 \
    | awk -v OFS='\t' '{print $2, $1}' > "$TMP/hourly.txt"

{
    echo "# 日志分析报告"
    echo
    echo "- 生成时间：$(date '+%F %T')"
    echo "- 日志文件：$LOG"
    echo "- TOP N：$TOP"
    echo
    echo "## 1. 总请求数"
    echo
    echo "| 指标 | 数值 |"
    echo "| --- | ---: |"
    echo "| 总请求数 | $total |"
    echo
    echo "## 2. 独立 IP 数"
    echo
    echo "| 指标 | 数值 |"
    echo "| --- | ---: |"
    echo "| 独立 IP 数 | $ips |"
    echo
    echo "## 3. TOP $TOP URL"
    echo
    echo "| 排名 | URL | 请求数 |"
    echo "| ---: | --- | ---: |"
    awk -F'\t' 'BEGIN{OFS=" | "} {print $1, $2, $3}' "$TMP/top.txt" | sed 's/^/| /; s/$/ |/'
    echo
    echo "## 4. 状态码分布"
    echo
    echo "| 状态码 | 数量 |"
    echo "| --- | ---: |"
    awk -F'\t' 'BEGIN{OFS=" | "} {print $1, $2}' "$TMP/status.txt" | sed 's/^/| /; s/$/ |/'
    echo
    echo "## 5. 5xx 错误明细"
    echo
    echo "5xx 总数：$(cat "$TMP/5xx_count.txt")"
    echo
    echo "| 状态码 | 日志行（前 20 条） |"
    echo "| --- | --- |"
    if [[ -s "$TMP/5xx_table.txt" ]]; then
        cat "$TMP/5xx_table.txt"
    else
        echo "| - | 无 |"
    fi
    echo
    echo "## 6. 按小时请求趋势"
    echo
    echo "| 小时 | 请求数 |"
    echo "| --- | ---: |"
    awk -F'\t' 'BEGIN{OFS=" | "} {print $1, $2}' "$TMP/hourly.txt" | sed 's/^/| /; s/$/ |/'
} > "$TMP/report.md"

{
    printf '\xEF\xBB\xBF'
    echo "metric,key,value,count"
    echo "total_requests,,$total,"
    echo "unique_ips,,$ips,"
    while IFS=$'\t' read -r rank url count; do
        printf 'top_url,%s,"%s",%s\n' "$rank" "$(printf '%s' "$url" | sed 's/"/""/g')" "$count"
    done < "$TMP/top.txt"
    while IFS=$'\t' read -r code count; do
        printf 'status_code,%s,,%s\n' "$code" "$count"
    done < "$TMP/status.txt"
    while IFS=$'\t' read -r hour count; do
        printf 'hourly,%s,,%s\n' "$hour" "$count"
    done < "$TMP/hourly.txt"
    printf '5xx_count,,%s,\n' "$(cat "$TMP/5xx_count.txt")"
} > "$TMP/summary.csv"

mv "$TMP/report.md" "$OUT/report.md"
mv "$TMP/summary.csv" "$OUT/summary.csv"

echo "分析完成：$OUT/report.md, $OUT/summary.csv"
echo "总请求数：$total  独立 IP：$ips"
