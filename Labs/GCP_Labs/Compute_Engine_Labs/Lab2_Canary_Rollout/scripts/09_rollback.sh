#!/usr/bin/env bash
# Step 9: roll every VM back to model v1 the same safe way.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute instance-groups managed rolling-action start-update "$MIG" \
  --zone "$ZONE" \
  --version template="$TEMPLATE_V1" \
  --max-surge 1 --max-unavailable 0

echo "Waiting for the rollback to finish..."
gcloud compute instance-groups managed wait-until "$MIG" --zone "$ZONE" --stable
bash scripts/status.sh
