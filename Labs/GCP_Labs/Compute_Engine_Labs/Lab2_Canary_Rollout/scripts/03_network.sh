#!/usr/bin/env bash
# Step 3: custom VPC + subnet, and two narrow firewall rules:
#  - port 8000 only from Google's load balancer / health check ranges
#  - port 22 only from Identity-Aware Proxy (no public SSH)
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute networks create "$VPC" --subnet-mode custom

gcloud compute networks subnets create "$SUBNET" \
  --network "$VPC" --region "$REGION" --range "$SUBNET_RANGE"

gcloud compute firewall-rules create "$FW_HEALTH" \
  --network "$VPC" --direction INGRESS --action ALLOW \
  --rules "tcp:$APP_PORT" \
  --source-ranges 130.211.0.0/22,35.191.0.0/16 \
  --target-tags "$NETWORK_TAG"

gcloud compute firewall-rules create "$FW_SSH" \
  --network "$VPC" --direction INGRESS --action ALLOW \
  --rules tcp:22 \
  --source-ranges 35.235.240.0/20 \
  --target-tags "$NETWORK_TAG"

gcloud compute firewall-rules list --filter="network=$VPC" \
  --format="table(name,sourceRanges.list(),allowed[].map().firewall_rule().list())"
