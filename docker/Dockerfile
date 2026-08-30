# Perfect World 1.7.2 Server - Docker Image
# Statically linked x86-64 Linux binaries, no build stage needed
FROM ubuntu:22.04

LABEL maintainer="Josh-XT"
LABEL description="Perfect World 1.7.2 Game Server (pre-Tideborn class config)"

# Minimal dependencies: mysql-client for GM setup, procps for pkill in stop.sh
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        mysql-client \
        procps \
        bash \
        curl && \
    rm -rf /var/lib/apt/lists/*

# Create the home directory structure matching start.sh expectations
# start.sh uses: cd /$ServerDir/... where ServerDir=home
# So all services live under /home/<service>/
WORKDIR /

# Copy the entire server/home directory tree to /home/
# This includes all binaries, configs, data files, and scripts
COPY server/home/ /home/

# Ensure start.sh and stop.sh are executable
RUN chmod +x /home/start.sh /home/stop.sh && \
    # Ensure all service binaries are executable
    find /home -type f \( -name "gs" -o -name "gauthd" -o -name "gamedbd" -o -name \
        "gdeliveryd" -o -name "gacd" -o -name "gfactiond" -o -name "glinkd" -o \
        -name "uniquenamed" -o -name "logservice" \) -exec chmod +x {} \;

# Create logs directory
RUN mkdir -p /home/logs

# Copy entrypoint script
COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Game server ports:
# 31001-31003: glinkd (game connection, 3 instances)
# 29200: gauthd (authentication)
# 29400: gamedbd (database service)
# 33001: license server (outbound, not inbound)
EXPOSE 31001 31002 31003 29200 29400

# Environment variables for configuration
# GM_USER: username to grant GM privileges after registration
# GM_PASSWORD: password for the GM account (used in SQL setup)
# CLASS_MASK: override the class mask (default 8671 = pre-Tideborn only)
ENV GM_USER="" \
    GM_PASSWORD="" \
    CLASS_MASK=8671 \
    MYSQL_HOST=mysql \
    MYSQL_PORT=3306 \
    MYSQL_USER=root \
    MYSQL_PASS=3444 \
    MYSQL_DB=pw

ENTRYPOINT ["/entrypoint.sh"]