# Compute Engine Lab 2 - Zero-Downtime Model Rollout (Canary, Rollout, Rollback, Autohealing)

## Purpose

This lab practices **Google Compute Engine** for running a machine learning service in production. The goal is to replace a live model with a new version **without the service ever going down**, check the new version on a small slice of traffic first (a canary), roll it out to every machine, and roll it back if needed. The lab also shows the system scaling up under load and replacing a broken machine on its own.

The service is a small **FastAPI** app that classifies breast tumor samples as malignant or benign (scikit-learn breast cancer dataset). Two model versions exist:

| Version | Model | Picked by |
|---|---|---|
| v1 | Logistic regression | instance template `rollout-template-v1` |
| v2 | Random forest | instance template `rollout-template-v2` |

Every response tells you **which model version** and **which VM** answered, so you can watch traffic move between versions from your own laptop.

## Key terms

- **VM (virtual machine):** a computer you rent in Google Cloud.
- **Snapshot:** a backup copy of a VM's disk at one moment.
- **Custom image:** a reusable disk template. Every VM created from it starts with the same software and models already installed.
- **VPC and subnet:** your own private network in Google Cloud and the IP range inside it.
- **Firewall rule:** decides which traffic can reach your VMs.
- **Instance template:** the recipe for a VM (machine size, image, network, startup script, metadata).
- **Metadata:** key-value settings attached to a VM. Here, `model-version=v1` or `v2` decides which model the VM serves.
- **Managed instance group (MIG):** a group of identical VMs made from one template. It can grow, shrink, update and repair itself.
- **Health check:** Google calls `/health` on each VM every 10 seconds. A VM that fails 3 times in a row is marked unhealthy.
- **Load balancer:** one public IP address that spreads requests across all healthy VMs.
- **Canary release:** run the new version on just one VM first, so only a small share of traffic sees it.
- **Rolling update:** replace VMs a few at a time. Here a new VM is added and must be healthy before an old one is removed (`max-surge 1`, `max-unavailable 0`), so capacity never drops.
- **Autoscaling:** add or remove VMs based on traffic. Here it uses requests per second per VM.
- **Autohealing:** the group deletes and recreates any VM that keeps failing its health check.

## How it works

```mermaid
flowchart LR
    U[You / Locust / watcher] -->|HTTP :80| LB[Global HTTP load balancer]
    LB -->|:8000, healthy VMs only| MIG
    subgraph MIG[Managed instance group, 2-4 VMs]
        A[VM - model v1]
        B[VM - model v1]
        C[VM - model v2 canary]
    end
    HC[Health check /health] -.-> MIG
    T1[Template v1<br/>model-version=v1] --> MIG
    T2[Template v2<br/>model-version=v2] --> MIG
    IMG[Custom image<br/>app + both models] --> T1
    IMG --> T2
    SNAP[Snapshot of base VM disk] --> IMG
```

1. A base VM installs Python, the app and **both** trained models.
2. Its disk is backed up as a **snapshot**, and the **custom image** is built from that snapshot.
3. Two instance templates use the same image. They differ only in the `model-version` metadata value.
4. On boot, each VM's startup script reads `model-version` and starts the service with that model.
5. Switching a VM between v1 and v2 is just a rolling update from one template to the other.

## Folder contents

```
Lab2_Canary_Rollout/
├── README.md
├── .gitignore                    keeps models/, results/ and caches out of git
├── requirements.txt              Python packages installed on the VMs
├── app/
│   ├── service.py                FastAPI service (/predict, /info, /health)
│   ├── model_store.py            loads one model version and predicts
│   └── train_models.py           trains model v1 and v2, saves sample requests
├── vm/
│   ├── setup_base_vm.sh          runs on the base VM: installs and trains
│   └── startup-script.sh         runs on every VM boot: picks and starts the model
├── scripts/
│   ├── config.sh                 names and settings used by every script
│   ├── 01_create_base_vm.sh
│   ├── 02_snapshot_and_image.sh
│   ├── 03_network.sh
│   ├── 04_templates.sh
│   ├── 05_mig.sh
│   ├── 06_load_balancer.sh
│   ├── 07_canary.sh
│   ├── 08_full_rollout.sh
│   ├── 09_rollback.sh
│   ├── 11_break_one_vm.sh
│   ├── status.sh                 shows each VM's health and template
│   └── 99_cleanup.sh             deletes everything the lab created
├── load_test/
│   ├── locustfile.py             Locust load test, splits results by model version
│   ├── requirements.txt
│   ├── sample_requests.json      10 real samples used by the tests
│   └── sample_request.json       one sample in request format, for curl
├── tools/
│   └── watch_versions.py         prints which versions answer, and errors, during a rollout
└── screenshots/
```

## Prerequisites

- A Google Cloud project with billing linked.
- The [gcloud CLI](https://cloud.google.com/sdk/docs/install) installed and logged in.
- **Python 3.11** on your laptop for the local test, the watcher and Locust. The VMs run Python 3.11 (Debian 12), and `requirements.txt` is pinned for that version. A conda environment works well:

```bash
conda create -n rollout python=3.11 -y
conda activate rollout
pip install -r requirements.txt
pip install -r load_test/requirements.txt
```

All commands below are run **from this lab folder** on your laptop. The scripts run in `bash`, so they work the same from a `zsh` terminal.

Approximate cost: 2-4 `e2-small` VMs plus one load balancer for an hour or two, which is usually well under a few dollars. Run the cleanup step at the end.

## Optional: test the service locally first

This checks the code before anything is created in the cloud.

```bash
python app/train_models.py --out-dir models
MODEL_VERSION=v1 python app/service.py
```

In a second terminal:

```bash
curl localhost:8000/health
curl localhost:8000/info
curl -X POST localhost:8000/predict -H "Content-Type: application/json" -d @load_test/sample_request.json
touch unhealthy
curl -i localhost:8000/health
rm unhealthy
```

Expected: `/health` returns `ok`, `/info` shows `logistic_regression` with accuracy 0.9825, `/predict` returns a diagnosis with `"model_version":"v1"`, and `/health` returns `503 marked unhealthy` while the `unhealthy` file exists.

Restarting this single local server with `MODEL_VERSION=v2` while `tools/watch_versions.py` is running shows connection errors during the restart (about 3 seconds of downtime in testing). The cloud steps below avoid exactly that.

## Step 0: Point gcloud at your project

Replace `YOUR_PROJECT_ID` with your real project ID (this run used `mlops-ce-canary-rollout`):

```bash
gcloud auth login
gcloud config set project YOUR_PROJECT_ID
gcloud billing projects describe YOUR_PROJECT_ID
```

The last command should show `billingEnabled: true`.

## Step 1: Build the base VM

```bash
bash scripts/01_create_base_vm.sh
```

What it does: enables the Compute Engine and IAP APIs, creates `rollout-base-vm` (Debian 12, `e2-small`), copies `app/`, `requirements.txt` and `vm/setup_base_vm.sh` to it, then runs the setup script on the VM. The setup installs Python, creates a virtual environment in `/opt/rollout-lab/env` and trains both models into `/opt/rollout-lab/models`.

If gcloud asks to create an SSH key, accept and leave the passphrase empty.

Result: both models trained on the VM with the same metrics as locally.

```
v1 (logistic_regression): {'accuracy': 0.9825, 'f1': 0.9861, 'roc_auc': 0.9954}
v2 (random_forest): {'accuracy': 0.9561, 'f1': 0.9655, 'roc_auc': 0.9931}
```

![Base VM setup](screenshots/01-base-vm-setup.png)

## Step 2: Snapshot the disk and build the custom image

```bash
bash scripts/02_snapshot_and_image.sh
```

What it does: stops the base VM, takes a snapshot of its boot disk (`rollout-base-snapshot`), builds the custom image `rollout-image` **from that snapshot**, and then deletes the base VM. The snapshot remains the restore point: if the image is ever deleted or broken, it can be rebuilt from the snapshot with the same `gcloud compute images create ... --source-snapshot` command.

Result: snapshot (10 GB disk, 1.16 GB stored) and image both `READY`.

![Snapshot](screenshots/02-snapshot.png)
![Image built from the snapshot](screenshots/02-snapshot-and-image.png)

## Step 3: Create the network and firewall rules

```bash
bash scripts/03_network.sh
```

What it does: creates the VPC `rollout-vpc` with subnet `rollout-subnet` (`10.10.0.0/24`) and two firewall rules that only allow:

| Rule | Port | From | Why |
|---|---|---|---|
| `rollout-allow-health-checks` | 8000 | `130.211.0.0/22`, `35.191.0.0/16` | Google's load balancer and health checkers |
| `rollout-allow-iap-ssh` | 22 | `35.235.240.0/20` | SSH through Identity-Aware Proxy only |

The service VMs have **no public IP addresses**. The internet reaches them only through the load balancer.

![VPC firewall rules](screenshots/03-vpc-firewall.png)

## Step 4: Create the two instance templates

```bash
bash scripts/04_templates.sh
```

What it does: creates `rollout-template-v1` and `rollout-template-v2` from the custom image. Both use the new subnet, no external IP, the network tag `rollout-app` and `vm/startup-script.sh` as the startup script. The only difference is the metadata `model-version`.

![Instance template metadata](screenshots/04-instance-templates.png)

## Step 5: Create the managed instance group (model v1)

```bash
bash scripts/05_mig.sh
```

What it does: creates the health check (`GET /health` on port 8000) and the group `rollout-mig` with 2 VMs from template v1. Autohealing is turned on with a 120-second grace period so new VMs have time to boot. The script waits until the group is stable (both VMs created and verified healthy) and then prints its status. Check the status any time with `bash scripts/status.sh`.

```
NAME             STATUS   ACTION  HEALTH   TEMPLATE
rollout-vm-dtwz  RUNNING  NONE    HEALTHY  rollout-template-v1
rollout-vm-n0hg  RUNNING  NONE    HEALTHY  rollout-template-v1
```

![MIG healthy on v1](screenshots/05-mig-v1-healthy.png)

## Step 6: Create the load balancer and autoscaling

```bash
bash scripts/06_load_balancer.sh
```

What it does: reserves a global IP, creates the backend service (with 30-second connection draining, so a VM being removed finishes its open requests), the URL map, the HTTP proxy and the forwarding rule on port 80. It then turns on autoscaling: 2 to 4 VMs, with each VM rated for 10 requests per second and a target of 80% of that.

A new load balancer takes several minutes to start answering. In this run it first returned `Empty reply from server`, then a Google `404 Not Found` page, and then the real response. This loop waits until it is ready:

```bash
LB_IP=$(gcloud compute addresses describe rollout-lb-ip --global --format="value(address)")
gcloud compute backend-services get-health rollout-backend --global
for i in $(seq 1 20); do curl -sf -m 10 http://$LB_IP/info && break; echo "not ready yet ($i)"; sleep 30; done
```

Then check that traffic reaches both VMs and that predictions work:

```bash
for i in 1 2 3 4 5 6; do curl -s http://$LB_IP/info; echo; done
curl -X POST http://$LB_IP/predict -H "Content-Type: application/json" -d @load_test/sample_request.json
```

Result: `get-health` showed both VMs `HEALTHY`, `/info` answered from both `rollout-vm-dtwz` and `rollout-vm-n0hg` (3 times each), and `/predict` returned `"diagnosis":"malignant"` with `"model_version":"v1"`.

![Load balancer](screenshots/06-load-balancer.png)

## Steps 7-9: Watching traffic during a rollout

Steps 7, 8 and 9 each use two terminals. In the second terminal, run the watcher before starting the script. It sends a steady stream of `/predict` requests through the load balancer and prints, every 10 seconds, how many were answered by each version and how many failed. Use a different output file each time so earlier logs are kept:

```bash
LB_IP=$(gcloud compute addresses describe rollout-lb-ip --global --format="value(address)")
python tools/watch_versions.py --url http://$LB_IP --duration 900 --out results/canary_watch.csv
```

After the script in the first terminal finishes, let the watcher run for about a minute more, then press Ctrl+C to print the totals.

## Step 7: Canary release of model v2

```bash
bash scripts/07_canary.sh
```

What it does: adds one new VM from template v2, waits for it to pass the health check, and only then removes one v1 VM (`creating` → `verifying` → `deleting` in the script output). The group ends with one VM on each version.

```
NAME             STATUS   ACTION  HEALTH   TEMPLATE
rollout-vm-dtwz  RUNNING  NONE    HEALTHY  rollout-template-v1
rollout-vm-wwlp  RUNNING  NONE    HEALTHY  rollout-template-v2
```

![Canary status](screenshots/07-canary-status.png)

Watcher result: only `v1` at first, then `v2` appearing while 3 VMs were briefly serving, then a roughly even split between `v1` and `v2`. Totals: 1,204 requests, 784 `v1`, 419 `v2`, **1 error**. The single error was a 5-second timeout at 20:18:39, during the `creating` phase, before the new VM was healthy and before any VM had been removed. No errors occurred while the old v1 VM was drained and deleted.

![Canary traffic](screenshots/08-canary-traffic.png)

Compare the two versions through the load balancer:

```bash
for i in 1 2 3 4 5 6; do curl -s http://$LB_IP/info; echo; done
```

| VM | Version | Model | Test accuracy | F1 | ROC AUC |
|---|---|---|---|---|---|
| `rollout-vm-dtwz` | v1 | logistic regression | 0.9825 | 0.9861 | 0.9954 |
| `rollout-vm-wwlp` | v2 (canary) | random forest | 0.9561 | 0.9655 | 0.9931 |

The canary shows v2 scoring lower than v1 on every metric. This is the reason for the rollback in Step 9. Step 8 rolls v2 out first, to show a complete rollout.


## Step 8: Full rollout to model v2

Watcher output file: `results/rollout_watch.csv`.

```bash
bash scripts/08_full_rollout.sh
```

What it does: replaces the remaining v1 VM with a v2 VM in the same safe way. The canary VM (`rollout-vm-wwlp`) is kept, and a new v2 VM (`rollout-vm-gn7c`) replaces `rollout-vm-dtwz`.

Result: the watcher moved from the 50/50 split to only `v2` around 20:29:50. Totals: 1,334 requests, **0 errors**. All `/info` responses afterwards showed `v2`.

![Full rollout](screenshots/09-full-rollout.png)

## Step 9: Roll back to model v1

Watcher output file: `results/rollback_watch.csv`.

```bash
bash scripts/09_rollback.sh
```

What it does: the same safe rolling update, back to template v1. Both v2 VMs are replaced one after the other, so the script output shows two rounds of `creating` → `verifying` → `deleting`, and the watcher shows `vms=3` twice.

```
NAME             STATUS   ACTION  HEALTH   TEMPLATE
rollout-vm-9tqv  RUNNING  NONE    HEALTHY  rollout-template-v1
rollout-vm-gf8k  RUNNING  NONE    HEALTHY  rollout-template-v1
```

Result: the watcher moved from only `v2`, to a split, to only `v1`. Totals: 2,234 requests, **0 errors**.

![Rollback](screenshots/10-rollback.png)

## Step 10: Load test and autoscaling

```bash
locust -f load_test/locustfile.py --host http://$LB_IP
```

Open http://localhost:8089, set **Number of users = 40** and **Ramp up = 5**, and click **Start**. Check the group every minute:

```bash
bash scripts/status.sh
```

40 users send far more than the 8 requests per second per VM that the autoscaler aims for. The autoscaler needs a few minutes of load balancer data before it acts; in this run the group was still at 2 VMs after the first couple of minutes and then grew to the maximum of 4:

```
NAME             STATUS   ACTION  HEALTH   TEMPLATE
rollout-vm-04k7  RUNNING  NONE    HEALTHY  rollout-template-v1
rollout-vm-9tqv  RUNNING  NONE    HEALTHY  rollout-template-v1
rollout-vm-gf8k  RUNNING  NONE    HEALTHY  rollout-template-v1
rollout-vm-k4xk  RUNNING  NONE    HEALTHY  rollout-template-v1
```

The new VMs were created from the current template, so they served v1 automatically.

Reading Locust: the locustfile adds one `/predict [v1]` or `/predict [v2]` row per successful prediction, so you can see which version answered. Those rows duplicate the `/predict` row, so the **Aggregated** row and the RPS at the top count each prediction twice. Use the `/predict` row for the real request rate.

Stop the test in Locust. The group shrinks back to 2 VMs after the autoscaler's stabilization period (about 10 minutes).

![Locust load test](screenshots/11-locust-load.png)
![Autoscaling to 4 VMs](screenshots/12-autoscaling.png)

## Step 11: Autohealing

```bash
bash scripts/11_break_one_vm.sh
```

What it does: connects to one VM through IAP and creates the file `/opt/rollout-lab/unhealthy`. The service keeps running, but its `/health` endpoint now returns `503`. The script prints `health status code: 503` to confirm.

Run `bash scripts/status.sh` every minute. In this run, `rollout-vm-04k7` was marked:

```
NAME             STATUS   ACTION      HEALTH     TEMPLATE
rollout-vm-04k7  RUNNING  RECREATING  UNHEALTHY  rollout-template-v1
```

A few minutes later it was back to `RUNNING`, `NONE`, `HEALTHY`.

![Autohealing](screenshots/13-autohealing.png)

Confirm the recreated VM has a fresh disk:

```bash
gcloud compute ssh rollout-vm-04k7 --zone us-central1-a --tunnel-through-iap --command "ls /opt/rollout-lab/unhealthy; curl -s localhost:8000/health"
```

Result: `ls` reported `No such file or directory` and `/health` returned `{"status":"ok","model_version":"v1","served_by":"rollout-vm-04k7"}`.

If SSH reports `REMOTE HOST IDENTIFICATION HAS CHANGED`, that is expected here: the recreated VM has the same name but generated a new host key. Remove the old saved key (the `compute.` number is shown in the warning) and connect again:

```bash
ssh-keygen -R compute.INSTANCE_ID -f ~/.ssh/google_compute_known_hosts
```

## Step 12: Clean up

```bash
bash scripts/99_cleanup.sh
gcloud compute instances list
gcloud compute forwarding-rules list
gcloud compute addresses list
gcloud compute images list --no-standard-images
gcloud compute snapshots list
```

The script deletes the load balancer parts, the IP, the group and its VMs, the health check, both templates, the firewall rules, the subnet, the VPC, the image and the snapshot. Lines saying a resource was not found are fine. All five lists should print `Listed 0 items.`

The project itself is not deleted. An empty project costs nothing; to free its billing slot, unlink billing (`gcloud billing projects unlink YOUR_PROJECT_ID`) or delete the project (`gcloud projects delete YOUR_PROJECT_ID`).

## Results summary

| Check | Result |
|---|---|
| Image built from snapshot | `rollout-image` created from `rollout-base-snapshot`; base VM deleted |
| Only intended traffic allowed | VMs have no public IP; port 8000 open only to Google LB ranges, SSH only through IAP |
| Load balancing | Requests reached both VMs through one public IP |
| Canary | 1 of 2 VMs on v2; v2 test accuracy 0.9561 vs 0.9825 for v1; 1 timeout in 1,204 requests, before any VM was removed |
| Full rollout to v2 | 0 errors in 1,334 requests |
| Rollback to v1 | 0 errors in 2,234 requests |
| Autoscaling | Group grew from 2 to 4 VMs under 40 Locust users |
| Autohealing | Broken VM marked `UNHEALTHY`, recreated, healthy again with a clean disk |

## Troubleshooting

**`pip install` fails building `pydantic-core` on the laptop**
Your Python is newer than the pinned packages support (for example 3.14). Use a Python 3.11 environment, as in Prerequisites.

**`No gcloud project set`**
Run `gcloud config set project YOUR_PROJECT_ID`.

**Step 1 cannot SSH or copy files to the base VM**
The base VM uses the project's `default` network. If the project has no default network or no SSH rule on it, create them, then run Step 1 again after deleting the half-created VM:

```bash
gcloud compute instances delete rollout-base-vm --zone us-central1-a --quiet
gcloud compute networks create default --subnet-mode auto
gcloud compute firewall-rules create default-allow-ssh --network default --allow tcp:22 --source-ranges 0.0.0.0/0
```

**Load balancer returns `Empty reply from server` or a Google 404 page**
It is still being set up. Wait and use the retry loop in Step 6. Check the backends with:

```bash
gcloud compute backend-services get-health rollout-backend --global
```

**VMs stay `UNHEALTHY` after creation**
SSH into one and read the service and startup logs (replace `VM_NAME` with a name from `status.sh`):

```bash
gcloud compute ssh VM_NAME --zone us-central1-a --tunnel-through-iap
sudo journalctl -u google-startup-scripts -n 50
sudo journalctl -u rollout-service -n 50
curl localhost:8000/health
```

**IAP SSH fails with error 4033 or "failed to connect to backend"**
Check that the firewall rule `rollout-allow-iap-ssh` exists (Step 3) and that the VM has the network tag `rollout-app`.

**SSH says `REMOTE HOST IDENTIFICATION HAS CHANGED`**
The VM was recreated (by autohealing or a rollout) and has a new host key. See the end of Step 11.

**Autoscaling does not start**
Keep the load running for 5-8 minutes; the autoscaler waits for load balancer data. Check that the backend uses `balancingMode: RATE`:

```bash
gcloud compute backend-services describe rollout-backend --global --format="yaml(backends)"
```

**A rollout script seems stuck at "Waiting..."**
A new VM may be failing its health check. Run `bash scripts/status.sh` in another terminal and see the VM troubleshooting entry above.
