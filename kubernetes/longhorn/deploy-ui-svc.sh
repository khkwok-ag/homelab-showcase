#!/usr/bin/env bash
set -euo pipefail

echo "Longhorn → 10.20.20.130"
kubectl patch svc longhorn-frontend -n longhorn-system \
  -p '{"spec": {"type": "LoadBalancer", "loadBalancerIP": "10.20.20.130"}}'
