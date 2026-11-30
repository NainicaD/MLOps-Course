"""FastAPI service that serves one model version.

The version is chosen by the MODEL_VERSION environment variable, which the
VM startup script reads from the instance template's metadata. Every
response includes the model version and the VM that answered, so you can
see the rollout happening from the outside.

Endpoints:
  POST /predict  - classify one sample
  GET  /info     - model version, algorithm, test metrics, VM name
  GET  /health   - 200 when ready, 503 when not ready or marked unhealthy
"""

import os
import socket
import sys
from datetime import datetime, timezone
from pathlib import Path

import uvicorn
from fastapi import FastAPI, HTTPException
from fastapi.responses import JSONResponse
from pydantic import BaseModel

sys.path.insert(0, str(Path(__file__).resolve().parent))
from model_store import ModelStore  # noqa: E402

APP_DIR = Path(os.environ.get("APP_DIR", Path(__file__).resolve().parent.parent))
MODEL_VERSION = os.environ.get("MODEL_VERSION", "v1")
PORT = int(os.environ.get("PORT", "8000"))
UNHEALTHY_FLAG = Path(os.environ.get("UNHEALTHY_FLAG", APP_DIR / "unhealthy"))

HOSTNAME = socket.gethostname()
STARTED_AT = datetime.now(timezone.utc).isoformat(timespec="seconds")

store = ModelStore(APP_DIR / "models", MODEL_VERSION)
store.load()
request_count = 0

app = FastAPI(title="Tumor classifier rollout lab")


class PredictRequest(BaseModel):
    features: dict[str, float]


@app.post("/predict")
def predict(request: PredictRequest):
    global request_count
    missing = store.missing_features(request.features)
    if missing:
        raise HTTPException(status_code=422, detail={"missing_features": missing})
    request_count += 1
    result = store.predict(request.features)
    result["model_version"] = MODEL_VERSION
    result["served_by"] = HOSTNAME
    return result


@app.get("/info")
def info():
    return {
        "model_version": MODEL_VERSION,
        "algorithm": store.metadata["algorithm"],
        "test_metrics": store.metadata["metrics"],
        "trained_at": store.metadata["trained_at"],
        "served_by": HOSTNAME,
        "started_at": STARTED_AT,
        "requests_served": request_count,
    }


@app.get("/health")
def health():
    if not store.ready:
        return JSONResponse(status_code=503, content={"status": "loading"})
    if UNHEALTHY_FLAG.exists():
        return JSONResponse(status_code=503, content={"status": "marked unhealthy"})
    return {"status": "ok", "model_version": MODEL_VERSION, "served_by": HOSTNAME}


if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=PORT)
