#!/usr/bin/env bash
set -Eeuo pipefail

project=/mnt/c/FRAUD-DETECTION
cd "$project"

if ! command -v minikube >/dev/null 2>&1; then
    echo 'Minikube is missing from WSL Ubuntu.' >&2
    exit 1
fi

echo '[1/5] Starting the existing mlops Minikube profile...'
if minikube -p mlops status >/dev/null 2>&1; then
    echo 'The mlops cluster is already running.'
else
    minikube -p mlops start
fi
kubectl config use-context mlops >/dev/null
kubectl wait --for=condition=Ready nodes --all --timeout=180s

echo '[2/5] Applying the project monitoring resources...'
kubectl create namespace fraud --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f "$project/k8s/grafana-pvc.yaml"
kubectl apply -f "$project/k8s/service.yaml"
kubectl apply -f "$project/k8s/monitoring.yaml"

echo '[3/5] Waiting for the API, Prometheus, and Grafana...'
kubectl rollout status deployment/prometheus -n fraud --timeout=180s
kubectl rollout status deployment/grafana -n fraud --timeout=180s
kubectl wait --for=condition=Ready pod -l app=fraud-api -n fraud --timeout=180s

ensure_port_forward() {
    local local_port="$1" service="$2" target_port="$3" probe="$4"
    local log_file="/tmp/fraud-detection-port-forward-${local_port}.log"

    if curl --silent --show-error --fail --max-time 3 "$probe" >/dev/null 2>&1; then
        echo "Port ${local_port} is already serving the expected project service."
        return
    fi

    if ss -ltn "sport = :${local_port}" | tail -n +2 | grep -q .; then
        echo "Port ${local_port} is occupied by a service that did not pass its health check." >&2
        echo "Inspect it with: ss -ltnp 'sport = :${local_port}'" >&2
        exit 1
    fi

    nohup kubectl -n fraud port-forward "svc/${service}" "${local_port}:${target_port}" \
        >"$log_file" 2>&1 </dev/null &

    for _ in {1..30}; do
        if curl --silent --show-error --fail --max-time 2 "$probe" >/dev/null 2>&1; then
            echo "Forwarded ${service} to localhost:${local_port}."
            return
        fi
        sleep 1
    done

    echo "Port-forward for ${service} did not become ready. Log: ${log_file}" >&2
    cat "$log_file" >&2 || true
    exit 1
}

echo '[4/5] Ensuring local API, Prometheus, and Grafana ports...'
ensure_port_forward 8000 fraud-api-service 8000 http://127.0.0.1:8000/health
ensure_port_forward 9091 prometheus 9090 http://127.0.0.1:9091/-/ready
ensure_port_forward 3000 grafana 3000 http://127.0.0.1:3000/api/health

echo '[5/5] Ensuring Jenkins is available...'
if ! systemctl is-active --quiet jenkins; then
    echo 'Starting Jenkins (sudo may ask for your WSL password)...'
    sudo systemctl start jenkins
fi

for _ in {1..30}; do
    if curl --silent --show-error --fail --max-time 2 http://127.0.0.1:8080/login >/dev/null 2>&1; then
        break
    fi
    sleep 1
done
curl --silent --show-error --fail --max-time 3 http://127.0.0.1:8080/login >/dev/null

echo 'MLOps services are ready.'
