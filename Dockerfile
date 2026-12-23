FROM --platform=linux/amd64 centos:centos7.9.2009

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]

ARG CENTOS_MIRROR=http://vault.centos.org
ARG VERSION=dev

LABEL org.opencontainers.image.title="dof-install" \
      org.opencontainers.image.description="DOF game server and MySQL 5.7 on CentOS 7" \
      org.opencontainers.image.source="https://github.com/weiguangchao/dof-install" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.licenses="MIT"

ENV TERM=xterm \
    TZ=Asia/Shanghai \
    PUBLIC_IP=127.0.0.1 \
    SERVER_GROUP=3 \
    CHANNEL_NO=11 \
    MYSQL_PORT=3306 \
    MYSQL_ROOT_PASSWORD=123456

# CentOS 7 is EOL; point repositories at vault (override CENTOS_MIRROR for a local mirror).
RUN sed -i 's/^mirrorlist=/#mirrorlist=/g' /etc/yum.repos.d/CentOS-*.repo \
    && sed -i "s|^#baseurl=http://mirror.centos.org|baseurl=${CENTOS_MIRROR}|g" /etc/yum.repos.d/CentOS-*.repo \
    && yum makecache fast \
    && yum update -y \
    && yum install -y \
        perl \
        autoconf \
        psmisc \
        glibc.i686 \
        zlib.i686 \
        libstdc++.i686 \
        libaio \
        numactl-libs \
        wget \
        net-tools \
        GeoIP.i686 \
        tzdata \
    && yum clean all \
    && rm -rf /var/cache/yum

# Install MySQL 5.7 from MySQL.tar.gz without leaving the archive in image layers.
RUN --mount=type=bind,source=MySQL.tar.gz,target=/tmp/MySQL.tar.gz \
    work="$(mktemp -d)" \
    && trap 'rm -rf "$work"' EXIT \
    && tar -xzf /tmp/MySQL.tar.gz -C "$work" --no-overwrite-dir --no-same-owner \
    && (rpm -qa | grep -iE 'mariadb|mysql' | xargs -r rpm -e --nodeps || true) \
    && rpm -ivh \
        "$work/mysql-community-common-5.7.44-1.el7.x86_64.rpm" \
        "$work/mysql-community-libs-5.7.44-1.el7.x86_64.rpm" \
        "$work/mysql-community-libs-compat-5.7.44-1.el7.x86_64.rpm" \
        "$work/mysql-community-client-5.7.44-1.el7.x86_64.rpm" \
        "$work/mysql-community-server-5.7.44-1.el7.x86_64.rpm" \
    && mkdir -p /opt/dof/templates \
    && cp "$work/my.cnf" /opt/dof/templates/my.cnf \
    && rm -rf /var/lib/mysql \
    && install -d -m 751 -o mysql -g mysql /var/lib/mysql \
    && touch /var/log/mysqld.log \
    && chown mysql:mysql /var/log/mysqld.log \
    && chmod 640 /var/log/mysqld.log

# Install DOF server files from Game.tar.gz and snapshot config templates for idempotent restarts.
RUN --mount=type=bind,source=Game.tar.gz,target=/tmp/Game.tar.gz \
    work="$(mktemp -d)" \
    && trap 'rm -rf "$work"' EXIT \
    && tar -xzf /tmp/Game.tar.gz -C "$work" --no-overwrite-dir --no-same-owner \
    && if [ -e "$work/home/neople/game/Script.pvf" ] \
       || [ -e "$work/home/neople/game/df_game_r" ] \
       || [ -e "$work/home/neople/game/publickey.pem" ]; then \
        echo "ERROR: Game.tar.gz must not contain Script.pvf, df_game_r, or publickey.pem" >&2; \
        exit 1; \
       fi \
    && mv "$work/usr/lib/"* /usr/lib/ \
    && mv "$work/home/"* /home/ \
    && mv "$work/run" "$work/stop" "$work/GameRestart" /root/ \
    && if [ -f "$work/TeaEncrypt" ]; then mv "$work/TeaEncrypt" /root/ && chmod +x /root/TeaEncrypt; fi \
    && chmod +x /root/run /root/stop /root/GameRestart \
    && mkdir -p /opt/dof/init_sql /opt/dof/templates/neople /data \
    && mv "$work/init_sql/"* /opt/dof/init_sql/ \
    && cp /root/run /opt/dof/templates/run \
    && (cd /home/neople && find . -type f \( -name "*.cfg" -o -name "*.tbl" -o -name "server.template" \) -print0 \
        | while IFS= read -r -d '' f; do \
            mkdir -p "/opt/dof/templates/neople/$(dirname "$f")"; \
            cp "$f" "/opt/dof/templates/neople/$f"; \
          done)

COPY docker/entrypoint.sh /usr/local/bin/dof-entrypoint
COPY docker/dof-ctl.sh /usr/local/bin/dof-ctl
RUN chmod +x /usr/local/bin/dof-entrypoint /usr/local/bin/dof-ctl

WORKDIR /root

EXPOSE 3306/tcp 7001/tcp 30011/tcp 2311/udp 2312/udp 2313/udp

VOLUME ["/var/lib/mysql", "/data"]

ENTRYPOINT ["/usr/local/bin/dof-entrypoint"]
CMD ["start"]
