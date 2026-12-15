"""Train on the Kaggle credit card data, track in MLflow, save the model"""
import json
import os
from pathlib import Path

import joblib
import mlflow
import mlflow.sklearn
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import average_precision_score, f1_score, precision_score, recall_score
from sklearn.model_selection import train_test_split

mlflow.set_tracking_uri(os.getenv("MLFLOW_TRACKING_URI", "sqlite:///mlflow.db"))
mlflow.set_experiment("fraud-detection")

df = pd.read_csv("data/creditcard.csv")
X = df.drop(columns="Class")
y = df["Class"]
X_train, X_test, y_train, y_test = train_test_split(
    X, y, test_size=0.2, stratify=y, random_state=42
)

params = {"n_estimators": 100, "max_depth": 12, "random_state": 42, "n_jobs": -1}

with mlflow.start_run():
    model = RandomForestClassifier(**params).fit(X_train, y_train)
    model.n_jobs = 1  # one core is faster for single predictions
    prob = model.predict_proba(X_test)[:, 1]
    pred = (prob >= 0.5).astype(int)
    metrics = {
        "precision": precision_score(y_test, pred),
        "recall": recall_score(y_test, pred),
        "f1": f1_score(y_test, pred),
        "pr_auc": average_precision_score(y_test, prob),
    }
    mlflow.log_params(params)
    mlflow.log_metrics(metrics)
    mlflow.sklearn.log_model(
        model,
        name="model",
        registered_model_name="fraud-model",
        serialization_format="cloudpickle",
    )

Path("model").mkdir(exist_ok=True)
joblib.dump(model, "model/model.pkl", compress=3)

# Two example rows from the test data, used by the tests and the demo
samples = {
    "fraud": {"features": X_test[y_test == 1].iloc[prob[y_test == 1].argmax()].tolist()},
    "normal": {"features": X_test[y_test == 0].iloc[prob[y_test == 0].argmin()].tolist()},
}
for name, body in samples.items():
    Path(f"model/{name}.json").write_text(json.dumps(body))

print({k: round(v, 3) for k, v in metrics.items()})
