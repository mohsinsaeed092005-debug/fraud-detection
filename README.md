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

The API exports both `fraud_predictions_total{result="Fraudulent"}` and `fraud_predictions_total{result="Legitimate"}` from startup, with an initial value of `0`. The counters increase as predictions are made and reset when an API pod restarts.

## One-click start on Windows with WSL

`Start-MLOps.ps1` starts Docker Desktop if needed and waits for it to be ready. It then starts the existing `mlops` Minikube profile in the WSL `Ubuntu` distro, applies the Grafana and Prometheus manifests, waits for the API and monitoring pods, restores the local port forwards, starts Jenkins if it is stopped, and starts MLflow with this project's `mlflow.db` if needed. Finally, it opens the API docs, MLflow, Prometheus, Grafana, and Jenkins in the browser.

Run this command from PowerShell; the full path works from any folder:

```powershell
powershell -ExecutionPolicy Bypass -File C:\FRAUD-DETECTION\Start-MLOps.ps1
```

The launcher uses ports `8000` (API), `5001` (MLflow), `9091` (Prometheus), `3000` (Grafana), and `8080` (Jenkins). If Jenkins needs to start, WSL may ask for your sudo password. In Jenkins, open the existing `fraud-detection` job and choose **Build Now** to run the pipeline.

### If port 8000 is already in use on Windows

The API may already be running. Open `http://localhost:8000/docs` first. If the page does not load, find the process listening on port 8000 and inspect its command before stopping it:

```powershell
$connection = Get-NetTCPConnection -LocalPort 8000 -State Listen
$connection | ForEach-Object {
    Get-CimInstance Win32_Process -Filter "ProcessId = $($_.OwningProcess)" |
        Select-Object ProcessId, CommandLine
}
```

If the listed process is an old Fraud Detection API instance, stop it using its process ID, then start the API again:

```powershell
Stop-Process -Id <PID>
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Replace `<PID>` with the `ProcessId` shown above. Keep the terminal running while using the API; press `Ctrl+C` there when you want to stop it.

Open another terminal in the project folder and activate `.venv` to run MLflow:

```powershell
cd C:\FRAUD-DETECTION
.\.venv\Scripts\Activate.ps1
.\.venv\Scripts\mlflow.exe server --backend-store-uri sqlite:///C:/FRAUD-DETECTION/mlflow.db --host 127.0.0.1 --port 5001 --workers 1
```

Open `http://localhost:5001` to view the experiment. The dataset is ignored by Git; provide a separate copy to Jenkins at `/var/lib/jenkins/data/creditcard.csv` before its first build.

## Deployment guide

The deployment guide targets Ubuntu/WSL and uses Docker, kubectl, Minikube, Terraform, Jenkins, and a GitHub repository. This Windows setup runs the Kubernetes and Jenkins commands inside WSL Ubuntu; the project path there is `/mnt/c/FRAUD-DETECTION`.
