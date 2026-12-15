# logops —— 一键交付：基于 Shell 与 Docker 的日志分析服务

从原始 nginx combined 访问日志出发，一条命令完成初始化、分析、容器部署与巡检；
新增访问日志写入 `data/logs/access.log`，每日报告输出到 `out/` 并通过 Web 服务访问。

## 环境准备（Ubuntu 22.04）

任务书要求 Docker 24 + Compose v2，建议用 Docker 官方源安装（Ubuntu 自带的 `docker.io` 通常不带 Compose v2 插件）：

```bash
sudo apt update
sudo apt install -y ca-certificates curl gnupg
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"    # 重新登录后生效
docker version && docker compose version
```

## 三条命令

```bash
git clone <仓库地址> logops
cd logops && ./init.sh
./deploy.sh
```

> 若执行脚本提示 `Permission denied`，先执行 `chmod +x init.sh analyze.sh deploy.sh check.sh`。

## 目录结构

```
logops/
├── init.sh              # 初始化：查依赖、建目录、生成 .env（幂等）
├── analyze.sh           # 分析：读日志 → report.md + summary.csv（6 类指标）
├── deploy.sh            # 部署：build → up → 等 healthy → 调 analyze → 打印地址
├── check.sh             # 巡检：磁盘/内存/容器，异常写 alert.log 并 exit 1
├── Dockerfile           # nginx:alpine + 非 root + HEALTHCHECK
├── compose.yml          # web + 卷 + 端口 + healthcheck + 日志限制
├── Makefile             # 选做：build / up / check / report 封装
├── .env.example         # WEB_PORT、DISK_THRESHOLD、MEM_THRESHOLD 模板
├── conf/
│   ├── nginx.conf       # 全局配置
│   ├── default.conf     # 静态站点 + /report 目录
│   └── index.html       # 首页
├── data/logs/access.log # 10 万行样例日志（随仓库提供）
├── out/                 # 生成的报告（.gitignore，不入库）
└── README.md
```

## 脚本用法

```bash
./init.sh             # 检查依赖；mkdir -p；生成 .env（已存在则跳过，并随机 WEB_PORT 8080-8090）
./analyze.sh -log data/logs/access.log --top 10 --out out
./analyze.sh --help   # 参数缺失时打印用法并 exit 2
./deploy.sh           # 构建镜像 → 启动 → 等 healthy(≤120s) → 分析 → 打印访问地址
./check.sh            # 磁盘 >80% / 内存 >90% / web 未运行 → alert.log 并 exit 1
```

### 分析指标（6 类）

| 指标 | 实现 |
|---|---|
| 总请求数 | `wc -l < "$LOG"` |
| 独立 IP 数 | `awk '{print $1}' "$LOG" \| sort -u \| wc -l` |
| TOP N URL | `awk '{print $7}' "$LOG" \| sort \| uniq -c \| sort -rn \| head -n "$TOP"` |
| 状态码分布 | `awk '{print $9}' "$LOG" \| sort \| uniq -c \| sort -rn` |
| 5xx 明细 | `awk '$9 ~ /^5/ {print}' "$LOG" \| head -n 20` |
| 按小时趋势 | `awk '{print substr($4,14,2)}' "$LOG" \| sort \| uniq -c` |

> 列号基于 nginx combined 格式：`$1` IP、`$4` 时间、`$7` URL、`$9` 状态码；
> 实际使用前先 `head -5 data/logs/access.log` 确认。

### 样例日志预期结果（用于自测）

| 指标 | 值 |
|---|---|
| 总请求数 | 100000 |
| 独立 IP | 150 |
| 5xx 总数 | 13147 |
| 状态码分布 | 200:55097, 304:14747, 404:12015, 500:6063, 403:4994, 502:4064, 503:3020 |
| TOP5 URL | /favicon.ico 7215, /api/report 5878, /admin 5769, /old-page 4100, /missing 4002 |

### 输出

- `out/report.md`：6 节 Markdown 表格
- `out/summary.csv`：UTF-8 BOM，Excel 可直接打开
- 访问地址：`http://localhost:${WEB_PORT}/`，报告：`http://localhost:${WEB_PORT}/report/report.md`

## 容器与编排要点

- 基础镜像 `nginx:alpine`，新建非 root 用户 `app`（默认 UID/GID 1000，可用 `APP_UID`/`APP_GID` 构建参数调整），`setcap` 允许绑定 80，`USER app` 运行。
- `compose.yml`：`restart: unless-stopped` 保证重启后自动恢复；`sysctls` 允许非 root 绑定低端口（与 `setcap` 双重保障）；端口 `${WEB_PORT:-8080}:80`；挂载 `data/logs → /var/log/nginx`（可写，nginx 访问日志会追加到 `data/logs/access.log`）与 `out → /usr/share/nginx/html/report:ro`；healthcheck 每 10s、重试 3 次；日志 `max-size 10m` / `max-file 3`。
- 持久化：`docker inspect` 查看 Mounts，确认两个卷生效。

## 定时巡检（cron）

```bash
# crontab -e
*/5 * * * * /绝对路径/logops/check.sh >> /绝对路径/logops/logs/cron.log 2>&1
```

> cron 的 PATH 与交互 shell 不同，命令写绝对路径，并重定向输出。

## 验收清单（14 项）

1. [ ] 仓库可 clone，无缺失文件，README 三条命令清晰
2. [ ] `init.sh` 幂等：连续执行两次，第二次输出“已存在，跳过”且不覆盖 `.env`
3. [ ] 依赖检查：PATH 去掉 docker 时提示“缺少依赖: docker”并 exit 1
4. [ ] `analyze.sh` 参数：缺参打印用法并 exit 2；`--help` 可用
5. [ ] 指标正确：现场抽查 3 个指标与手工结果一致
6. [ ] 报表完整：`report.md` 6 类指标，`summary.csv` 可用 Excel 打开
7. [ ] 镜像可用：`docker images` 可见，容器内服务可访问
8. [ ] 非 root 运行：`docker exec <容器> whoami` 为 `app`
9. [ ] 健康检查：`docker compose ps` 显示 healthy
10. [ ] 数据持久化：重启后 `out/` 与 `data/logs/` 仍在
11. [ ] 巡检告警：停掉 web 后 `check.sh` exit 1 且 `alert.log` 有记录
12. [ ] 一键部署：`deploy.sh` 从零到可访问 ≤15 分钟
13. [ ] 讲解清楚：能说清三个取舍（分脚本、只用一个 web 容器、定阈值）
14. [ ] 组员应答：能回答自己负责模块的问题

## 分工表（模板）

| 姓名 | 学号 | 角色 | 负责模块 |
|---|---|---|---|
| | | 组长/架构 | 整体、进度、Git 规范 |
| | | 脚本开发 A | init.sh、deploy.sh |
| | | 脚本开发 B | analyze.sh、check.sh |
| | | 容器与文档 | Dockerfile、compose.yml、README、演示 |

## 常见问题

- **端口占用**：改 `.env` 的 `WEB_PORT` 后 `docker compose up -d`。
- **docker compose 命令找不到**：确认 Docker 24 + Compose v2 插件已安装。
- **日志权限**：容器内 `app` 用户默认 UID/GID 1000，若宿主机用户不是 1000，在 `.env` 设置 `APP_UID`/`APP_GID` 后重新 `docker compose build`，或将 `data/logs` 与 `out` 的所有权对齐。
- **拉镜像慢**：配置 Docker 镜像加速。
- **`check.sh` 磁盘/内存阈值**：在 `.env` 中调整 `DISK_THRESHOLD`、`MEM_THRESHOLD`。
