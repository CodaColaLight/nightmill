# templates/runner/proxy.Dockerfile - the proxy of the container runner (nightmill, iteration 156, #734): tinyproxy in
# the foreground; scripts/lib/runner-container.sh builds it as nightmill-proxy:<plugin version> the first time it is
# missing and mounts its configuration and filter read-only at /etc/nightmill-proxy.
# The binary runs as /usr/local/bin/nightmill-proxy, not /usr/bin/tinyproxy: a host whose AppArmor has a profile for
# /usr/bin/tinyproxy (Ubuntu) attaches it inside an unconfined container (rootless Podman), and that profile lets
# tinyproxy read only /etc/tinyproxy/tinyproxy.conf and refuses the container tool's kill.
FROM alpine:3.20.3
RUN apk add --no-cache tinyproxy && cp /usr/bin/tinyproxy /usr/local/bin/nightmill-proxy
EXPOSE 8888
ENTRYPOINT ["/usr/local/bin/nightmill-proxy", "-d", "-c", "/etc/nightmill-proxy/tinyproxy.conf"]
