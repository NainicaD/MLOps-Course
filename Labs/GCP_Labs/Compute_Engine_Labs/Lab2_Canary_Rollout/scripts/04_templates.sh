#!/usr/bin/env bash
# Step 4: two instance templates built from the same custom image.
# The only difference is the metadata key model-version (v1 or v2),
# which the startup script reads to pick the model.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

SUBNET_PATH="projects/$PROJECT_ID/regions/$REGION/subnetworks/$SUBNET"

for VERSION in v1 v2; do
  gcloud compute instance-templates create "rollout-template-$VERSION" \
    --machine-type "$MACHINE_TYPE" \
    --image "$IMAGE" --image-project "$PROJECT_ID" \
    --subnet "$SUBNET_PATH" \
    --no-address \
    --tags "$NETWORK_TAG" \
    --metadata model-version="$VERSION" \
    --metadata-from-file startup-script=vm/startup-script.sh
done

gcloud compute instance-templates list --filter="name~rollout-template"
