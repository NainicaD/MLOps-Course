#!/usr/bin/env bash
# Step 1: enable APIs, create the base VM, copy the app to it and set it up.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud services enable compute.googleapis.com iap.googleapis.com

gcloud compute instances create "$BASE_VM" \
  --zone "$ZONE" \
  --machine-type "$MACHINE_TYPE" \
  --image-family debian-12 \
  --image-project debian-cloud \
  --boot-disk-size 10GB

echo "Waiting 40 seconds for SSH to come up..."
sleep 40

gcloud compute scp --zone "$ZONE" --recurse \
  app requirements.txt vm/setup_base_vm.sh \
  "$BASE_VM":~/

gcloud compute ssh "$BASE_VM" --zone "$ZONE" --command "sudo bash ~/setup_base_vm.sh"
