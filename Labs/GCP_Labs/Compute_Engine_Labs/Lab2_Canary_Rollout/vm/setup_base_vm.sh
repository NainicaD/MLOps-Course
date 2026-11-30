#!/usr/bin/env bash
# Runs ON the base VM (as root). Installs Python, copies the app to
# /opt/rollout-lab, creates a virtual environment and trains both models.
# Everything installed here ends up in the custom image.
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR=/opt/rollout-lab

apt-get update
apt-get install -y python3 python3-venv python3-pip curl

mkdir -p "$APP_DIR"
rm -rf "$APP_DIR/app"
cp -r "$SRC_DIR/app" "$APP_DIR/app"
cp "$SRC_DIR/requirements.txt" "$APP_DIR/requirements.txt"

python3 -m venv "$APP_DIR/env"
"$APP_DIR/env/bin/pip" install --upgrade pip
"$APP_DIR/env/bin/pip" install -r "$APP_DIR/requirements.txt"

"$APP_DIR/env/bin/python" "$APP_DIR/app/train_models.py" --out-dir "$APP_DIR/models"

rm -f "$APP_DIR/unhealthy"
echo "Base VM is ready. Contents of $APP_DIR/models:"
ls -l "$APP_DIR/models"
