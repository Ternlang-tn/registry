# A deployment sketch for the mirror. Build the binary first, on a machine with tern:
#
#   tern build server/main.tn -o registry-server --target linux-static
#   docker build -t tern-registry .
#   docker run -p 8080:8080 -v tern-registry-data:/data tern-registry
#
# The binary is static; the image only adds git (the mirror runs it for every fetch) and CA
# certificates. It runs as an unprivileged user with the cache on a volume. Put a
# TLS-terminating proxy in front of it.
FROM alpine:3.20

RUN apk add --no-cache git ca-certificates \
    && adduser -D -H -u 10001 registry \
    && mkdir -p /data /index \
    && chown registry /data

COPY registry-server /usr/local/bin/registry-server
COPY packages /index/packages
COPY advisories /index/advisories

USER registry
ENV PORT=8080 \
    DATA_DIR=/data \
    INDEX_DIR=/index \
    UPSTREAM_TIMEOUT_S=60 \
    MAX_FETCHES=4 \
    MAX_REPO_MB=100
VOLUME /data
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/registry-server"]
