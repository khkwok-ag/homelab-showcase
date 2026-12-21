#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${NAMESPACE:-nfs-storage}"
RELEASE="${RELEASE:-truenas-nfs}"
NFS_SERVER="${NFS_SERVER:?Please export NFS_SERVER first}"
NFS_PATH="${NFS_PATH:?Please export NFS_PATH first}"
STORAGE_CLASS_NAME="${STORAGE_CLASS_NAME:-truenas-nfs}"
DEFAULT_CLASS="${DEFAULT_CLASS:-false}"

helm repo add nfs-subdir-external-provisioner \
  https://kubernetes-sigs.github.io/nfs-subdir-external-provisioner/ >/dev/null 2>&1 || true
helm repo update

kubectl get ns "${NAMESPACE}" >/dev/null 2>&1 || kubectl create namespace "${NAMESPACE}"

cat <<EOF > nfs-subdir-values.yaml
nfs:
  server: ${NFS_SERVER}
  path: ${NFS_PATH}

storageClass:
  name: ${STORAGE_CLASS_NAME}
  defaultClass: ${DEFAULT_CLASS}
  reclaimPolicy: Delete
  allowVolumeExpansion: true
  archiveOnDelete: false
  pathPattern: "\${.PVC.namespace}/\${.PVC.name}"

resources:
  requests:
    cpu: 50m
    memory: 64Mi
  limits:
    cpu: 200m
    memory: 256Mi
EOF

helm upgrade --install "${RELEASE}" \
  nfs-subdir-external-provisioner/nfs-subdir-external-provisioner \
  --namespace "${NAMESPACE}" \
  --create-namespace \
  -f nfs-subdir-values.yaml

echo
echo "== Provisioner pod =="
kubectl get pods -n "${NAMESPACE}"

echo
echo "== StorageClass =="
kubectl get storageclass | grep "${STORAGE_CLASS_NAME}" || true

echo
echo "Installed:"
echo "  release: ${RELEASE}"
echo "  namespace: ${NAMESPACE}"
echo "  nfs server: ${NFS_SERVER}"
echo "  nfs path: ${NFS_PATH}"
echo "  storageClass: ${STORAGE_CLASS_NAME}"
