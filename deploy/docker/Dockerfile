# The server for a machine of one's own, on Linux on x64. See docs/docker.md.
FROM buildpack-deps:26.04 AS build
RUN apt-get update -qq && apt-get install -y -qq clang
WORKDIR /src
COPY . .
RUN bash -c 'set -euo pipefail; . scripts/build-tools http:blood; cd blood; blood pkg fetch; BLOOD_CPU=generic blood build server.main --release --opt z -o /kataru'

# The same Ubuntu: the binary uses the C library and the OpenSSL it was built with.
FROM ubuntu:26.04
# All but the certificates is for the agents.
RUN apt-get update -qq && apt-get install -y -qq ca-certificates curl git jq python3 && rm -rf /var/lib/apt/lists/* \
  && useradd --create-home --shell /bin/bash agent
COPY --from=build /kataru /opt/kataru/kataru
COPY agent/AGENTS.md /opt/kataru/agent/AGENTS.md
COPY deploy/docker/start deploy/docker/as-agent /opt/kataru/
COPY deploy/docker/run-agent /opt/kataru/agents/agy
COPY deploy/docker/run-agent /opt/kataru/agents/codex
ENV KATARU_CONTAINER=true KATARU_REPO=/opt/kataru XDG_DATA_HOME=/data XDG_STATE_HOME=/var/lib/kataru LANG=C.UTF-8 \
  PATH=/opt/kataru/agents:/opt/kataru:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ENTRYPOINT ["/opt/kataru/start"]
CMD ["serve"]
