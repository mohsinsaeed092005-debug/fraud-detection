"""Fraud Prediction API"""
import joblib
import pandas as pd
from fastapi import FastAPI, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest
from pydantic import BaseModel, Field

app = FastAPI(title="Real-Time Fraud Detection API")
model = joblib.load("model/model.pkl")

PREDICTIONS = Counter("fraud_predictions_total", "Number of predictions", ["result"])
# Export both result series at zero immediately, including after a pod restart.
PREDICTIONS.labels(result="Fraudulent")
PREDICTIONS.labels(result="Legitimate")
LATENCY = Histogram("fraud_prediction_seconds", "Time taken by one prediction")


class Transaction(BaseModel):
    # 30 numbers in dataset order: Time, V1 ... V28, Amount
    features: list[float] = Field(min_length=30, max_length=30)


@app.get("/")
def home():
    return {"message": "Fraud Detection API is running. Open /docs to test it."}


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/predict")
def predict(tx: Transaction):
    with LATENCY.time():
        probability = float(model.predict_proba(pd.DataFrame([tx.features], columns=model.feature_names_in_))[0][1])
    result = "Fraudulent" if probability >= 0.5 else "Legitimate"
    PREDICTIONS.labels(result=result).inc()
    return {"prediction": result, "fraud_probability": round(probability, 3)}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
