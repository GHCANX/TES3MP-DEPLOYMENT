# syntax=docker/dockerfile:1
# TES3MP dedicated server image. Settings come from environment variables and
# everything the server writes lives in the /data volume. See docs/docker.md.
FROM ubuntu:24.04

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl jq luajit libluajit-5.1-2 tini \
 && rm -rf /var/lib/apt/lists/*

COPY versions.env /opt/versions.env
RUN set -eux; \
    . /opt/versions.env; \
    curl -fsSL --retry 3 "$TES3MP_URL" -o /tmp/server.tar.gz; \
    echo "$TES3MP_SHA256  /tmp/server.tar.gz" | sha256sum -c -; \
    mkdir /tmp/x; \
    tar -xzf /tmp/server.tar.gz -C /tmp/x 2>/dev/null || test -x /tmp/x/TES3MP-server/tes3mp-server.x86_64; \
    mv /tmp/x/TES3MP-server /opt/tes3mp; \
    rm -rf /tmp/x /tmp/server.tar.gz /opt/tes3mp/source.tar.gz; \
    mv /opt/tes3mp/tes3mp-server-default.cfg /opt/tes3mp/default.cfg; \
    ln -s /data/config/tes3mp-server.cfg /opt/tes3mp/tes3mp-server-default.cfg; \
    echo "$TES3MP_VERSION" > /opt/tes3mp/VERSION

RUN userdel -r ubuntu 2>/dev/null; useradd --system --uid 1000 --user-group --home-dir /data/home --no-create-home tes3mp \
 && mkdir -p /data && chown tes3mp:tes3mp /data

COPY docker/entrypoint.sh /usr/local/bin/tes3mp
COPY scripts/tes3mpctl /usr/local/bin/tes3mpctl
RUN chmod 0755 /usr/local/bin/tes3mp /usr/local/bin/tes3mpctl

# tes3mpctl (admin, script, backup, restore, ...) works inside the container with these paths.
ENV TES3MP_PORT=25565 \
    TES3MP_IN_CONTAINER=1 \
    TES3MP_DIR=/opt/tes3mp \
    TES3MP_SERVER_DIR=/data/server \
    TES3MP_CONFIG=/data/config/tes3mp-server.cfg \
    TES3MP_BACKUPS=/data/backups
VOLUME /data
EXPOSE 25565/udp
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s \
  CMD grep -qs '^tes3mp-server' /proc/[0-9]*/comm || exit 1

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/tes3mp"]
CMD ["server"]
