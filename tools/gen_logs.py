#!/usr/bin/env python3
"""生成 10 万行 nginx combined 格式样例日志（固定种子，可复现）。"""
import random
from pathlib import Path

rng = random.Random(20261118)
out = Path(__file__).resolve().parent.parent / "data" / "logs" / "access.log"
out.parent.mkdir(parents=True, exist_ok=True)

urls = [
    "/", "/index.html", "/about", "/courses", "/courses/linux", "/courses/unix",
    "/news", "/news/2026", "/api/login", "/api/register", "/api/courses",
    "/api/report", "/static/css/main.css", "/static/js/app.js", "/images/logo.png",
    "/favicon.ico", "/contact", "/search", "/download/slides.pdf", "/help",
    "/admin", "/api/health", "/docs", "/docs/guide", "/blog/hello-world",
]
methods = ["GET"] * 8 + ["POST"] * 2
statuses = [200] * 55 + [304] * 15 + [404] * 12 + [403] * 5 + [500] * 6 + [502] * 4 + [503] * 3
paths_for_status = {
    403: ["/admin", "/api/report"],
    404: ["/missing", "/old-page", "/favicon.ico"],
}
agents = [
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120.0",
    "Mozilla/5.0 (X11; Linux x86_64) Firefox/121.0",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) Safari/605.1",
    "curl/8.4.0",
]
ips = [f"10.{(i // 250) % 250}.{i % 250}.{rng.randint(1, 250)}" for i in range(150)]
days = [(18 + d) for d in range(7)]
months = ["Nov"] * len(days)

lines = []
for _ in range(100_000):
    ip = rng.choice(ips)
    day = rng.choice(days)
    hour = rng.randint(0, 23)
    minute = rng.randint(0, 59)
    second = rng.randint(0, 59)
    method = rng.choice(methods)
    status = rng.choice(statuses)
    url = rng.choice(paths_for_status.get(status, urls))
    size = rng.randint(100, 50000)
    agent = rng.choice(agents)
    lines.append(
        f'{ip} - - [{day:02d}/Nov/2026:{hour:02d}:{minute:02d}:{second:02d} +0800] '
        f'"{method} {url} HTTP/1.1" {status} {size} "-" "{agent}"'
    )

out.write_text("\n".join(lines) + "\n", encoding="utf-8")
print(f"wrote {out} with {len(lines)} lines")
