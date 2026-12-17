#!/usr/bin/env bash
set -euo pipefail

SERVICE="${1:?usage: start-stable.sh <service> <port> [version]}"
PORT="${2:?}"
VERSION="${3:-stable}"

NAME="${SERVICE}"
IMG="localhost/${SERVICE}:stable"
NET="platform-net"

podman rm -f "$NAME" >/dev/null 2>&1 || true

podman run -d \
  --name "$NAME" \
  --network "$NET" \
  -p "127.0.0.1:${PORT}:8080" \
  -e SERVICE_NAME="$SERVICE" \
  -e VERSION="$VERSION" \
  "$IMG"

echo "Started $NAME on 127.0.0.1:${PORT}"
