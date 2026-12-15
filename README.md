# Real-Time Fraud Detection MLOps

This project uses the Kaggle credit card fraud dataset (`data/creditcard.csv`). Run commands from `C:\FRAUD-DETECTION` in PowerShell, or from `/mnt/c/FRAUD-DETECTION` in Ubuntu on WSL.

## Local setup and run

```powershell
cd C:\FRAUD-DETECTION
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python src/train.py
python -m pytest -v
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Open `http://localhost:8000/docs` to submit a prediction. The API accepts 30 numbers in this order: `Time`, `V1` through `V28`, `Amount`. Training creates `model/model.pkl` and the example requests `model/fraud.json` and `model/normal.json`.

Open another terminal in the project folder and activate `.venv` to run MLflow:

```powershell
cd C:\FRAUD-DETECTION
.\.venv\Scripts\Activate.ps1
mlflow ui --backend-store-uri sqlite:///mlflow.db --port 5000
```

Open `http://localhost:5000` to view the experiment. The dataset is ignored by Git; provide a separate copy to Jenkins at `/var/lib/jenkins/data/creditcard.csv` before its first build.

## Guide steps requiring Linux or external services

The supplied guide targets Ubuntu/WSL and expects Docker, kubectl, Minikube, Terraform, Jenkins, a GitHub repository, and a Kubernetes cluster. These deployment steps cannot run from this Windows setup until those tools and services are available. For WSL, the project path is `/mnt/c/FRAUD-DETECTION`; keep all commands in that project directory.
