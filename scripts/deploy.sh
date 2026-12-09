#!/usr/bin/env bash
# Runs on the server, in ~/ocr next to docker-compose.yml and nginx/default.conf.
# Needs IMAGE and TAG. Starts the new version, checks /api/health through nginx,
# and puts the last good version back if the check fails.
# Lab 1 runs it over SSH; Lab 2 runs it through SSM.
set -euo pipefail
cd "${DEPLOY_DIR:-$HOME/ocr}"

healthy() {
  for _ in $(seq 20); do
    curl -fs localhost/api/health >/dev/null && return 0
    sleep 3
  done
  return 1
}

registry=${IMAGE%%/*}
if [[ $registry == *.dkr.ecr.*.amazonaws.com ]]; then
  # Lab 2+: the instance role may pull from ECR, nothing stored on the server
  region=$(cut -d. -f4 <<< "$registry")
  aws ecr get-login-password --region "$region" | docker login -u AWS --password-stdin "$registry"
elif [ -n "${GHCR_TOKEN:-}" ]; then
  # Lab 1: the CD job's own token, valid only while the job runs
  echo "$GHCR_TOKEN" | docker login ghcr.io -u "$GHCR_USER" --password-stdin
fi

export IMAGE TAG
docker compose pull backend
docker compose up -d --remove-orphans
if healthy; then
  # remember this version: image tag + the config it ran with
  mkdir -p last-good/nginx
  printf 'IMAGE=%s\nTAG=%s\n' "$IMAGE" "$TAG" > last-good/.env
  cp docker-compose.yml last-good/ && cp nginx/default.conf last-good/nginx/
  echo "deployed $TAG"
  exit 0
fi

echo "health check failed for $TAG" >&2
docker compose logs --tail 30 || true
if [ -f last-good/.env ]; then
  cp last-good/docker-compose.yml . && cp last-good/nginx/default.conf nginx/
  set -a
  # shellcheck disable=SC1091
  . last-good/.env
  set +a
  echo "rolling back to $TAG" >&2
  docker compose up -d --remove-orphans
fi
exit 1
