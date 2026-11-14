# A devopsy server for the e2e job: sshd and an older devopsy for the
# deploy user, so --match-server-version has a version to go to. No
# Docker: matching only asks the server's devopsy --version.
FROM debian:trixie-slim
ARG DEVOPSY_VERSION
RUN apt-get update \
  && apt-get install -y --no-install-recommends openssh-server curl ca-certificates \
  && rm -rf /var/lib/apt/lists/* \
  && useradd -m -s /bin/sh devopsy \
  && mkdir -p /run/sshd \
  && curl -fsSL https://raw.githubusercontent.com/hanoii/devopsy-cli/main/install.sh \
    | DEVOPSY_VERSION="$DEVOPSY_VERSION" DEVOPSY_INSTALL_DIR=/usr/local/bin sh
COPY entrypoint.sh /entrypoint.sh
EXPOSE 2222
CMD ["sh", "/entrypoint.sh"]
