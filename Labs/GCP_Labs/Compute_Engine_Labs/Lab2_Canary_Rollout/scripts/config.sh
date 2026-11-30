#!/usr/bin/env bash
# Shared settings. Every script in this folder loads this file.
# The project is read from your active gcloud configuration
# (set it with: gcloud config set project YOUR_PROJECT_ID).
PROJECT_ID="$(gcloud config get-value project 2>/dev/null)"
if [ -z "$PROJECT_ID" ]; then
  echo "No gcloud project set. Run: gcloud config set project YOUR_PROJECT_ID" >&2
  exit 1
fi
export PROJECT_ID
export CLOUDSDK_CORE_PROJECT="$PROJECT_ID"

export REGION=us-central1
export ZONE=us-central1-a
export MACHINE_TYPE=e2-small
export APP_PORT=8000

export BASE_VM=rollout-base-vm
export SNAPSHOT=rollout-base-snapshot
export IMAGE=rollout-image
export IMAGE_FAMILY=rollout-lab

export VPC=rollout-vpc
export SUBNET=rollout-subnet
export SUBNET_RANGE=10.10.0.0/24
export NETWORK_TAG=rollout-app
export FW_HEALTH=rollout-allow-health-checks
export FW_SSH=rollout-allow-iap-ssh

export TEMPLATE_V1=rollout-template-v1
export TEMPLATE_V2=rollout-template-v2
export MIG=rollout-mig
export HEALTH_CHECK=rollout-health-check

export LB_IP_NAME=rollout-lb-ip
export BACKEND=rollout-backend
export URL_MAP=rollout-url-map
export PROXY=rollout-http-proxy
export FWD_RULE=rollout-forwarding-rule

echo "Project: $PROJECT_ID | Zone: $ZONE"
