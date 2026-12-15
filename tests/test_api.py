import json
from pathlib import Path

from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def sample(name):
    return json.loads(Path(f"model/{name}.json").read_text())


def test_health():
    assert client.get("/health").json() == {"status": "ok"}


def test_fraud_sample():
    assert client.post("/predict", json=sample("fraud")).json()["prediction"] == "Fraudulent"


def test_normal_sample():
    assert client.post("/predict", json=sample("normal")).json()["prediction"] == "Legitimate"


def test_bad_input_is_rejected():
    assert client.post("/predict", json={"features": [1, 2]}).status_code == 422


def test_metrics():
    assert "fraud_predictions_total" in client.get("/metrics").text
