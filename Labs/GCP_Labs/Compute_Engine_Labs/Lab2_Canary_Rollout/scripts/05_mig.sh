#!/usr/bin/env bash
# Step 5: health check + managed instance group running model v1,
# with autohealing turned on.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute health-checks create http "$HEALTH_CHECK" \
  --port "$APP_PORT" --request-path /health \
  --check-interval 10s --timeout 5s \
  --healthy-threshold 2 --unhealthy-threshold 3

gcloud compute instance-groups managed create "$MIG" \
  --zone "$ZONE" \
  --template "$TEMPLATE_V1" \
  --size 2 \
  --base-instance-name rollout-vm \
  --health-check "$HEALTH_CHECK" \
  --initial-delay 120

gcloud compute instance-groups managed set-named-ports "$MIG" \
  --zone "$ZONE" --named-ports "http:$APP_PORT"

echo "Waiting for the group to become stable..."
gcloud compute instance-groups managed wait-until "$MIG" --zone "$ZONE" --stable

bash scripts/status.sh
