#!/bin/bash
# Startup script stored in each instance template.
# 1. Reads the model version from the instance metadata key "model-version".
# 2. Starts the FastAPI service for that version as a systemd service,
#    so it restarts if the process crashes.
APP_DIR=/opt/rollout-lab
METADATA_URL=http://metadata.google.internal/computeMetadata/v1/instance/attributes/model-version

MODEL_VERSION=$(curl -sf -H "Metadata-Flavor: Google" "$METADATA_URL" || echo v1)
echo "Starting rollout-service with model $MODEL_VERSION"

rm -f "$APP_DIR/unhealthy"
systemctl stop rollout-service 2>/dev/null || true
systemctl reset-failed rollout-service 2>/dev/null || true

systemd-run --unit=rollout-service \
  --property=Restart=always \
  --setenv=APP_DIR="$APP_DIR" \
  --setenv=MODEL_VERSION="$MODEL_VERSION" \
  --setenv=PORT=8000 \
  "$APP_DIR/env/bin/python" "$APP_DIR/app/service.py"
