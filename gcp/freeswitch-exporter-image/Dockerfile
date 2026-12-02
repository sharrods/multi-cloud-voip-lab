FROM alpine:3.20
ARG VERSION=1.0.6
RUN wget -qO /tmp/fe.tgz https://github.com/mroject/freeswitch_exporter/releases/download/${VERSION}/freeswitch_exporter-linux-amd64.tar.gz \
 && mkdir /tmp/fe && tar -xzf /tmp/fe.tgz -C /tmp/fe \
 && find /tmp/fe -type f -name 'freeswitch_exporter*' -exec install -m 0755 {} /usr/local/bin/freeswitch_exporter \; \
 && rm -rf /tmp/fe /tmp/fe.tgz \
 && /usr/local/bin/freeswitch_exporter --version
USER nobody
ENTRYPOINT ["/usr/local/bin/freeswitch_exporter"]
