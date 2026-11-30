"""Loads one model version from disk and runs predictions with it."""

import json
from pathlib import Path

import joblib
import pandas as pd


class ModelStore:
    def __init__(self, models_dir, version):
        self.models_dir = Path(models_dir)
        self.version = version
        self.model = None
        self.metadata = None

    def load(self):
        model_path = self.models_dir / f"model_{self.version}.joblib"
        meta_path = self.models_dir / f"model_{self.version}.json"
        if not model_path.exists():
            raise FileNotFoundError(f"No model file for version {self.version}: {model_path}")
        self.model = joblib.load(model_path)
        self.metadata = json.loads(meta_path.read_text())

    @property
    def ready(self):
        return self.model is not None

    def missing_features(self, features):
        return [name for name in self.metadata["feature_names"] if name not in features]

    def predict(self, features):
        names = self.metadata["feature_names"]
        row = pd.DataFrame([[float(features[name]) for name in names]], columns=names)
        class_index = int(self.model.predict(row)[0])
        probabilities = self.model.predict_proba(row)[0]
        class_names = self.metadata["class_names"]
        return {
            "diagnosis": class_names[class_index],
            "probability": {
                class_names[i]: round(float(p), 4) for i, p in enumerate(probabilities)
            },
        }
