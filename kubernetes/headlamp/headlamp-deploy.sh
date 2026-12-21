#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${NAMESPACE:-headlamp}"
RELEASE="${RELEASE:-headlamp}"

helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/ >/dev/null 2>&1 || true
helm repo update

kubectl get ns "${NAMESPACE}" >/dev/null 2>&1 || kubectl create namespace "${NAMESPACE}"

helm upgrade --install "${RELEASE}" headlamp/headlamp \
  --namespace "${NAMESPACE}" \
  --set service.type=LoadBalancer \
  --set loadBalancerIP=10.20.20.132\
  --set service.port=80

echo
echo "== Headlamp resources =="
kubectl get deploy,svc,pods -n "${NAMESPACE}"
