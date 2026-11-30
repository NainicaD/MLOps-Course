#!/usr/bin/env bash
# Step 6: global HTTP load balancer in front of the group, then autoscaling
# based on load balancer serving capacity (requests per second per VM).
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute addresses create "$LB_IP_NAME" --global --ip-version IPV4

gcloud compute backend-services create "$BACKEND" \
  --global --protocol HTTP --port-name http \
  --health-checks "$HEALTH_CHECK" \
  --connection-draining-timeout 30 \
  --timeout 30s

gcloud compute backend-services add-backend "$BACKEND" \
  --global \
  --instance-group "$MIG" --instance-group-zone "$ZONE" \
  --balancing-mode RATE --max-rate-per-instance 10

gcloud compute url-maps create "$URL_MAP" --default-service "$BACKEND"

gcloud compute target-http-proxies create "$PROXY" --url-map "$URL_MAP"

gcloud compute forwarding-rules create "$FWD_RULE" \
  --global --target-http-proxy "$PROXY" \
  --ports 80 --address "$LB_IP_NAME"

gcloud compute instance-groups managed set-autoscaling "$MIG" \
  --zone "$ZONE" \
  --min-num-replicas 2 --max-num-replicas 4 \
  --target-load-balancing-utilization 0.8 \
  --cool-down-period 90

LB_IP=$(gcloud compute addresses describe "$LB_IP_NAME" --global --format="value(address)")
echo
echo "Load balancer IP: $LB_IP"
echo "It can take 5-10 minutes before it answers. Test with:"
echo "  curl http://$LB_IP/info"
