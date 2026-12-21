#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_SCRIPT="${SCRIPT_DIR}/deploy-nfs-sc.sh"

ENV_FILES=(
  "truenas-encrypt.env"
  "truenas-photo-albums.env"
  "truenas-secure.env"
  "truenas-smb-share.env"
)

if [[ ! -x "${DEPLOY_SCRIPT}" ]]; then
  echo "ERROR: ${DEPLOY_SCRIPT} not found or not executable"
  exit 1
fi

for env_file in "${ENV_FILES[@]}"; do
  FULL_ENV_FILE="${SCRIPT_DIR}/${env_file}"

  if [[ ! -f "${FULL_ENV_FILE}" ]]; then
    echo "ERROR: env file not found: ${FULL_ENV_FILE}"
    exit 1
  fi

  echo
  echo "=================================================="
  echo "Loading env: ${env_file}"
  echo "=================================================="

  set -a
  # shellcheck disable=SC1090
  source "${FULL_ENV_FILE}"
  set +a

  "${DEPLOY_SCRIPT}"
done

echo
echo "All NFS StorageClasses deployed."
kubectl get storageclass | grep truenas || true
