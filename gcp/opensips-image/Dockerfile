# OpenSIPS 3.4.15 plus the httpd and prometheus modules (native Prometheus metrics)
# Base: the exact opensips/opensips:3.4 image running on GCP on 2026-12-02,
# pinned by digest because the "3.4" tag moves to newer releases.
FROM opensips/opensips@sha256:52d79d937d9b2b4c0e08a0a8405e8d28c1f0c27c22847b177ef05a62cd03896b

# 1. OpenSIPS 3.4 packages moved from apt.opensips.org to legacy.apt.opensips.org.
# 2. Debian 11 (bullseye) reached end of life on 2026-08-31, and
#    deb.debian.org/debian-security now returns 404 for its old package files.
#    Delete that line and switch on the snapshot.debian.org line the image
#    builders left commented out (packages frozen at 2025-10-20).
# 3. Check-Valid-Until=false: snapshot index files carry an old expiry date
#    that apt would otherwise refuse.
# 4. Module versions are pinned to match the installed OpenSIPS (3.4.15-1).
# 5. The last line deletes apt's downloaded package lists to keep the image small.
RUN sed -i 's#https://apt.opensips.org#https://legacy.apt.opensips.org#' /etc/apt/sources.list.d/opensips.list \
 && sed -i -e '\|^deb http://deb.debian.org/debian-security|d' \
           -e 's|^# deb http://snapshot.debian.org/archive/debian-security/|deb http://snapshot.debian.org/archive/debian-security/|' \
           /etc/apt/sources.list \
 && apt-get -o Acquire::Check-Valid-Until=false update \
 && apt-get install -y --no-install-recommends \
      opensips-http-modules=3.4.15-1 \
      opensips-prometheus-module=3.4.15-1 \
 && rm -rf /var/lib/apt/lists/*
