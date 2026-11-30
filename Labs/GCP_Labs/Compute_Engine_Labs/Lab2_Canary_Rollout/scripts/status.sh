#!/usr/bin/env bash
# Shows each VM in the group with its status, health, current action and template.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute instance-groups managed list-instances "$MIG" --zone "$ZONE" \
  --format="table(name,instanceStatus:label=STATUS,currentAction:label=ACTION,instanceHealth[0].detailedHealthState:label=HEALTH,version.instanceTemplate.basename():label=TEMPLATE)"
