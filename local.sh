#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .private
export COMPOSE_PROJECT_NAME="nxenvoy-local-$BASHPID"
trap 'docker compose down -t 3' EXIT
for phase in before after; do
  port=8080
  if [[ "$phase" == after ]]; then port=8081; fi
  sed -e 's/${ip}/127.0.0.1/g' -e "s/\${preview_port}/$port/g" envoy.yaml.tftpl > .private/local.yaml
  docker compose up -d --force-recreate app proxy
  docker compose run --rm --no-deps -T test python -B check.py local "$phase" | tee ".private/local-$phase.log"
  docker compose down -t 3
done
trap - EXIT
