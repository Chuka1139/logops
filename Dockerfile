FROM nginx:alpine

ARG APP_UID=1000
ARG APP_GID=1000

# 非 root 用户（默认与 Ubuntu 首个用户 UID/GID 1000 对齐，便于写挂载的日志目录）
RUN addgroup -g ${APP_GID} -S app \
    && adduser -u ${APP_UID} -G app -S -D app \
    && apk add --no-cache --virtual .caps libcap \
    && setcap cap_net_bind_service=+ep /usr/sbin/nginx \
    && apk del .caps \
    && mkdir -p /usr/share/nginx/html/report /var/cache/nginx \
    && chown -R app:app /usr/share/nginx/html /var/cache/nginx \
    && rm -f /etc/nginx/conf.d/default.conf

COPY conf/nginx.conf /etc/nginx/nginx.conf
COPY conf/default.conf /etc/nginx/conf.d/default.conf
COPY conf/index.html /usr/share/nginx/html/index.html

RUN chown app:app /usr/share/nginx/html/index.html

EXPOSE 80

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -qO- http://127.0.0.1/ >/dev/null || exit 1

USER app

CMD ["nginx", "-g", "daemon off;"]
