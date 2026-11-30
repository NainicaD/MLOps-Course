#!/usr/bin/env bash
# Step 11: autohealing test. SSH into one VM through IAP and create the
# "unhealthy" flag file, so its /health endpoint starts returning 503.
# The load balancer stops sending it traffic and the group recreates it.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

INSTANCE=$(gcloud compute instance-groups managed list-instances "$MIG" \
  --zone "$ZONE" --format="value(name)" --limit 1)
echo "Marking $INSTANCE as unhealthy"

gcloud compute ssh "$INSTANCE" --zone "$ZONE" --tunnel-through-iap \
  --command "sudo touch /opt/rollout-lab/unhealthy && curl -s -o /dev/null -w 'health status code: %{http_code}\n' localhost:8000/health"

echo
echo "Now run: bash scripts/status.sh  (repeat every minute or so)"
echo "Within about 1-3 minutes $INSTANCE shows UNHEALTHY, then RECREATING, then HEALTHY again."
