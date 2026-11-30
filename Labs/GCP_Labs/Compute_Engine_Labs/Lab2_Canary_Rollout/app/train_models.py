"""Train the two model versions that the service can serve.

v1: logistic regression (scaled features)
v2: random forest

Both are trained on the scikit-learn breast cancer dataset (bundled with
scikit-learn, so no download is needed). Each model is saved with a small
metadata file so the service can report which version is answering.
"""

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path

import joblib
from sklearn.datasets import load_breast_cancer
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, f1_score, roc_auc_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

RANDOM_STATE = 42


def build_models():
    return {
        "v1": (
            "logistic_regression",
            make_pipeline(StandardScaler(), LogisticRegression(max_iter=2000)),
        ),
        "v2": (
            "random_forest",
            RandomForestClassifier(n_estimators=200, random_state=RANDOM_STATE),
        ),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default="models")
    args = parser.parse_args()

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    data = load_breast_cancer(as_frame=True)
    X, y = data.data, data.target
    feature_names = list(X.columns)
    class_names = list(data.target_names)

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, stratify=y, random_state=RANDOM_STATE
    )

    for version, (algorithm, model) in build_models().items():
        model.fit(X_train, y_train)
        pred = model.predict(X_test)
        proba = model.predict_proba(X_test)[:, 1]
        metrics = {
            "accuracy": round(float(accuracy_score(y_test, pred)), 4),
            "f1": round(float(f1_score(y_test, pred)), 4),
            "roc_auc": round(float(roc_auc_score(y_test, proba)), 4),
        }
        metadata = {
            "model_version": version,
            "algorithm": algorithm,
            "feature_names": feature_names,
            "class_names": class_names,
            "metrics": metrics,
            "trained_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        }
        joblib.dump(model, out_dir / f"model_{version}.joblib")
        (out_dir / f"model_{version}.json").write_text(json.dumps(metadata, indent=2))
        print(f"{version} ({algorithm}): {metrics}")

    samples = [
        {name: round(float(value), 6) for name, value in row.items()}
        for _, row in X_test.head(10).iterrows()
    ]
    (out_dir / "sample_requests.json").write_text(json.dumps(samples, indent=2))
    print(f"Saved models and sample requests to {out_dir.resolve()}")


if __name__ == "__main__":
    main()
