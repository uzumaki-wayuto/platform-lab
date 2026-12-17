#!/usr/bin/env bash
set -euo pipefail

SERVICE="${1:?usage: canary-deploy.sh <service> <tag> <weights>}"
TAG="${2:?}"
WEIGHTS_CSV="${3:-1,5,10,25,100}"

META="$(jq -c --arg s "$SERVICE" '.services[$s]' scripts/services.json)"
[ "$META" != "null" ] || { echo "No metadata for $SERVICE"; exit 1; }

HEALTH="$(jq -r '.health' <<<"$META")"
CPORT="$(jq -r '.port' <<<"$META")"
STABLE_PORT="$(jq -r '.stable_port' <<<"$META")"
CANARY_PORT="$(jq -r '.canary_port' <<<"$META")"
BACKEND="$(jq -r '.backend' <<<"$META")"

CANARY_NAME="${SERVICE}-canary"
IMG="localhost/${SERVICE}:${TAG}"

hpx() {
  echo "$1" | socat stdio /run/haproxy/admin.sock
}

rollback() {
  echo "!! ROLLBACK $SERVICE"
  hpx "set server ${BACKEND}/stable weight 100" || true
  hpx "set server ${BACKEND}/canary weight 0" || true
  podman rm -f "$CANARY_NAME" >/dev/null 2>&1 || true
  exit 1
}

echo "==> Save previous stable image for rollback"
podman tag "localhost/${SERVICE}:stable" "localhost/${SERVICE}:prev" >/dev/null 2>&1 || true

echo "==> Start canary container on 127.0.0.1:${CANARY_PORT}"
podman rm -f "$CANARY_NAME" >/dev/null 2>&1 || true

podman run -d \
  --name "$CANARY_NAME" \
  --network platform-net \
  -p "127.0.0.1:${CANARY_PORT}:${CPORT}" \
  -e SERVICE_NAME="$SERVICE" \
  -e VERSION="$TAG" \
  "$IMG"

echo "==> Wait for canary health"
OK=0
for i in $(seq 1 30); do
  if curl -fsS "http://127.0.0.1:${CANARY_PORT}${HEALTH}" >/dev/null 2>&1; then
    OK=1; break
  fi
  sleep 2
done
[ "$OK" -eq 1 ] || rollback

IFS=',' read -ra STEPS <<< "$WEIGHTS_CSV"
for W in "${STEPS[@]}"; do
  W="$(echo "$W" | tr -d ' ')"
  STABLE=$((100 - W))
  echo "==> ${BACKEND}: stable=${STABLE}% canary=${W}%"

  hpx "set server ${BACKEND}/canary state ready"
  hpx "set server ${BACKEND}/stable weight ${STABLE}"
  hpx "set server ${BACKEND}/canary weight ${W}"

  if [ "$W" -lt 100 ]; then
    sleep 5   # use 30s in real prod
    if ! curl -fsS "http://127.0.0.1:${CANARY_PORT}${HEALTH}" >/dev/null 2>&1; then
      echo "!! Canary unhealthy at ${W}%"
      rollback
    fi
  fi
done

echo "==> Promote canary to stable"
podman tag "$IMG" "localhost/${SERVICE}:stable"
podman rm -f "$SERVICE" >/dev/null 2>&1 || true
podman run -d \
  --name "$SERVICE" \
  --network platform-net \
  -p "127.0.0.1:${STABLE_PORT}:${CPORT}" \
  -e SERVICE_NAME="$SERVICE" \
  -e VERSION="$TAG" \
  "localhost/${SERVICE}:stable"

OK=0
for i in $(seq 1 30); do
  if curl -fsS "http://127.0.0.1:${STABLE_PORT}${HEALTH}" >/dev/null 2>&1; then
    OK=1; break
  fi
  sleep 2
done

if [ "$OK" -ne 1 ]; then
  echo "!! Stable promotion failed; reverting to prev"
  podman tag "localhost/${SERVICE}:prev" "localhost/${SERVICE}:stable"
  podman rm -f "$SERVICE" >/dev/null 2>&1 || true
  podman run -d \
    --name "$SERVICE" \
    --network platform-net \
    -p "127.0.0.1:${STABLE_PORT}:${CPORT}" \
    -e SERVICE_NAME="$SERVICE" \
    -e VERSION="prev" \
    "localhost/${SERVICE}:stable"
  rollback
fi

hpx "set server ${BACKEND}/stable weight 100"
hpx "set server ${BACKEND}/canary weight 0"
podman rm -f "$CANARY_NAME" >/dev/null 2>&1 || true

echo "==> Promoted $SERVICE -> $TAG (stable 100%)"
