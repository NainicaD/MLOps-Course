#!/usr/bin/env bash
# Deletes everything this lab created, in dependency order, so nothing
# keeps billing. Errors for resources that are already gone are ignored.
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute forwarding-rules delete "$FWD_RULE" --global --quiet
gcloud compute target-http-proxies delete "$PROXY" --quiet
gcloud compute url-maps delete "$URL_MAP" --quiet
gcloud compute backend-services delete "$BACKEND" --global --quiet
gcloud compute addresses delete "$LB_IP_NAME" --global --quiet
gcloud compute instance-groups managed delete "$MIG" --zone "$ZONE" --quiet
gcloud compute health-checks delete "$HEALTH_CHECK" --quiet
gcloud compute instance-templates delete "$TEMPLATE_V1" "$TEMPLATE_V2" --quiet
gcloud compute instances delete "$BASE_VM" --zone "$ZONE" --quiet 2>/dev/null
gcloud compute firewall-rules delete "$FW_HEALTH" "$FW_SSH" --quiet
gcloud compute networks subnets delete "$SUBNET" --region "$REGION" --quiet
gcloud compute networks delete "$VPC" --quiet
gcloud compute images delete "$IMAGE" --quiet
gcloud compute snapshots delete "$SNAPSHOT" --quiet

echo "Cleanup finished. Check the console for anything left over."
