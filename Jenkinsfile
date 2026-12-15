pipeline {
    agent any

    environment {
        IMAGE = "fraud-api:${env.BUILD_NUMBER}"
        KUBECONFIG = "/var/lib/jenkins/.kube/config"
    }

    stages {
        stage('Setup') {
            steps {
                sh '''
                    python3.12 -m venv .venv
                    .venv/bin/pip install -r requirements.txt
                '''
            }
        }
        stage('Train') {
            steps {
                sh '''
                    mkdir -p data
                    cp /var/lib/jenkins/data/creditcard.csv data/
                    .venv/bin/python src/train.py
                '''
            }
        }
        stage('Test') {
            steps {
                sh '.venv/bin/python -m pytest -v'
            }
        }
        stage('Build Image') {
            steps {
                sh 'docker build -t $IMAGE -t fraud-api:latest .'
            }
        }
        stage('Deploy') {
            steps {
                sh '''
                    for NODE in mlops mlops-m02 mlops-m03
                    do
                    docker save "$IMAGE" | docker exec -i "$NODE" ctr -n k8s.io images import -
                    done
                    sed "s|fraud-api:latest|$IMAGE|" k8s/replicaset.yaml | kubectl apply -f -
                    kubectl delete pods -n fraud -l app=fraud-api
                    sleep 10
                    kubectl wait -n fraud --for=condition=Ready pod -l app=fraud-api --timeout=120s
                    kubectl get pods -n fraud
                '''
            }
        }
    }
}
