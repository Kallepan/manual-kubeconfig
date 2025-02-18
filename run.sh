#!/bin/bash

set -e  # Exit on error

NAMESPACE="default"
CLUSTER_URL="https://192.168.49.2:8443"
SERVICE_ACCOUNT_NAME="user-sa"

# Check if kubectl is installed
if ! command -v kubectl &>/dev/null; then
  echo "Error: kubectl is not installed. Please install it first."
  exit 1
fi

# Ensure Minikube is running
if ! minikube status >/dev/null 2>&1; then
  echo "Starting Minikube..."
  minikube start
fi

# Apply Kubernetes manifests
kubectl apply -k manifests/

# Retrieve the ServiceAccount secret name dynamically
TOKEN=$(kubectl create token ${SERVICE_ACCOUNT_NAME} -n ${NAMESPACE})

if [ -z "$TOKEN" ]; then
  echo "Error: Unable to create token."
  exit 1
fi

# Get the cluster CA certificate in Base64 format
CA_CERT_PATH=$(kubectl config view --raw -o jsonpath="{.clusters[?(@.name=='$(kubectl config current-context)')].cluster.certificate-authority}")

if [ -f "$CA_CERT_PATH" ]; then
  BASE64_CA_CERT=$(base64 -w 0 "$CA_CERT_PATH" 2>/dev/null || base64 "$CA_CERT_PATH" | tr -d '\n')
else
  echo "Error: CA certificate file not found."
  exit 1
fi

# Generate kubeconfig file
cat <<EOF > kubeconfig.yaml
apiVersion: v1
kind: Config
clusters:
  - name: my-cluster
    cluster:
      server: ${CLUSTER_URL}
      certificate-authority-data: ${BASE64_CA_CERT}
contexts:
  - name: main-cluster
    context:
      cluster: my-cluster
      user: ${SERVICE_ACCOUNT_NAME}
      namespace: ${NAMESPACE}
users:
  - name: ${SERVICE_ACCOUNT_NAME}
    user:
      token: ${TOKEN}
current-context: main-cluster
EOF

echo "Kubeconfig successfully created: kubeconfig.yaml"