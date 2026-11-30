#!/usr/bin/env bash
# Step 7: canary release. One VM is replaced with model v2, the rest stay on v1.
# max-unavailable 0 + max-surge 1 means a new VM is added and must pass the
# health check before an old one is removed, so capacity never drops.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute instance-groups managed rolling-action start-update "$MIG" \
  --zone "$ZONE" \
  --version template="$TEMPLATE_V1" \
  --canary-version template="$TEMPLATE_V2",target-size=1 \
  --max-surge 1 --max-unavailable 0

echo "Waiting for the canary to finish..."
gcloud compute instance-groups managed wait-until "$MIG" --zone "$ZONE" --stable
bash scripts/status.sh
