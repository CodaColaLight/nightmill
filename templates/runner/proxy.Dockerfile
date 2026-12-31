# templates/runner/proxy.Dockerfile - the proxy of the container runner (nightmill, iteration 156, #734): tinyproxy in
# the foreground; scripts/lib/runner-container.sh builds it as nightmill-proxy:<plugin version> the first time it is
# missing and mounts its configuration and filter read-only at /etc/nightmill-proxy.
FROM alpine:3.20.3
RUN apk add --no-cache tinyproxy
EXPOSE 8888
ENTRYPOINT ["tinyproxy", "-d", "-c", "/etc/nightmill-proxy/tinyproxy.conf"]
