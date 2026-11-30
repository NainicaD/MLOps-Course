"""Locust load test for the rollout lab.

Each simulated user sends /predict requests with real samples and
occasionally calls /info. Responses are grouped by model version in the
Locust statistics table (rows named "/predict [v1]" and "/predict [v2]"),
so you can see the split between versions during a rollout.
"""

import json
import random
from pathlib import Path

from locust import HttpUser, between, events, task

SAMPLES = json.loads((Path(__file__).resolve().parent / "sample_requests.json").read_text())


class ClassifierUser(HttpUser):
    wait_time = between(0.5, 1.5)

    @task(10)
    def predict(self):
        payload = {"features": random.choice(SAMPLES)}
        with self.client.post("/predict", json=payload, name="/predict", catch_response=True) as resp:
            if resp.status_code != 200:
                resp.failure(f"status {resp.status_code}")
                return
            version = resp.json().get("model_version", "unknown")
            resp.success()
            events.request.fire(
                request_type="VERSION",
                name=f"/predict [{version}]",
                response_time=resp.elapsed.total_seconds() * 1000,
                response_length=len(resp.content),
                exception=None,
                context={},
            )

    @task(1)
    def info(self):
        self.client.get("/info", name="/info")
