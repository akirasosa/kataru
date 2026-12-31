#!/usr/bin/env bash
set -euo pipefail

if ! swapon --show | grep -q /swapfile; then
  [ -f /swapfile ] || { fallocate -l 1G /swapfile && chmod 600 /swapfile && mkswap /swapfile; }
  swapon /swapfile
  grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >>/etc/fstab
fi

missing=()
for cmd in curl jq python3 git tmux caddy; do
  command -v "$cmd" >/dev/null || missing+=("$cmd")
done
if [ ${#missing[@]} -gt 0 ]; then
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq curl jq python3 git tmux caddy
fi

# sslip.io resolves the dashed IP back to itself, which gives Caddy a hostname to get a certificate for.
ip=$(curl -sf -H "Metadata-Flavor: Google" \
  "http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/access-configs/0/external-ip")
caddyfile="${ip//./-}.sslip.io {
	reverse_proxy 127.0.0.1:8080
}"
if [ "$(cat /etc/caddy/Caddyfile 2>/dev/null)" != "$caddyfile" ]; then
  printf '%s\n' "$caddyfile" >/etc/caddy/Caddyfile
  systemctl restart caddy
fi
