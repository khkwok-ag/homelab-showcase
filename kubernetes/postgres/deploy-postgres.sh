#!/usr/bin/env bash
set -euo pipefail

RELEASE_NAME="postgres"
NAMESPACE="postgres"
VALUES_FILE="postgres-values.yaml"

# 1. 加 Bitnami repo（只要加一次，多次加都冇壞）
helm repo add bitnami https://charts.bitnami.com/bitnami >/dev/null 2>&1 || true
helm repo update

# 2. 建 namespace（如已存在就略過）
kubectl get ns "${NAMESPACE}" >/dev/null 2>&1 || \
  kubectl create namespace "${NAMESPACE}"

# 3. 安裝 / 更新 PostgreSQL（idempotent）
helm upgrade --install "${RELEASE_NAME}" bitnami/postgresql \
  -n "${NAMESPACE}" \
  -f "${VALUES_FILE}"
