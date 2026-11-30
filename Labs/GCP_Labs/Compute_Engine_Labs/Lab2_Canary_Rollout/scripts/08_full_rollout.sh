#!/usr/bin/env bash
# Step 8: move every VM to model v2, one at a time, with no capacity drop.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute instance-groups managed rolling-action start-update "$MIG" \
  --zone "$ZONE" \
  --version template="$TEMPLATE_V2" \
  --max-surge 1 --max-unavailable 0

echo "Waiting for the rollout to finish..."
gcloud compute instance-groups managed wait-until "$MIG" --zone "$ZONE" --stable
bash scripts/status.sh
