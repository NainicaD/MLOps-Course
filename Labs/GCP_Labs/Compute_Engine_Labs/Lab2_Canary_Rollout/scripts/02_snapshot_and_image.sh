#!/usr/bin/env bash
# Step 2: stop the base VM, back up its disk as a snapshot, build the
# custom image FROM the snapshot, then delete the base VM. The snapshot
# stays as the restore point for the image.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

gcloud compute instances stop "$BASE_VM" --zone "$ZONE"

BOOT_DISK=$(gcloud compute instances describe "$BASE_VM" --zone "$ZONE" \
  --format="value(disks[0].source.basename())")
echo "Boot disk: $BOOT_DISK"

gcloud compute disks snapshot "$BOOT_DISK" --zone "$ZONE" --snapshot-names "$SNAPSHOT"

gcloud compute images create "$IMAGE" \
  --source-snapshot "$SNAPSHOT" \
  --family "$IMAGE_FAMILY"

gcloud compute instances delete "$BASE_VM" --zone "$ZONE" --quiet

gcloud compute snapshots list --filter="name=$SNAPSHOT"
gcloud compute images list --no-standard-images --filter="name=$IMAGE"
