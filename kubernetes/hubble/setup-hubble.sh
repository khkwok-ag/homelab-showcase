#!/usr/bin/env bash
set -euo pipefail

echo "[1/5] 檢查 Cilium 狀態..."
cilium status

echo "[2/5] 啟用 Hubble（包含 relay）..."
cilium hubble enable --relay

echo "[3/5] 安裝 Hubble CLI..."
HUBBLE_VERSION=$(curl -s https://raw.githubusercontent.com/cilium/hubble/master/stable.txt)
HUBBLE_ARCH=amd64
if [ "$(uname -m)" = "aarch64" ]; then HUBBLE_ARCH=arm64; fi

curl -L --fail --remote-name-all \
  "https://github.com/cilium/hubble/releases/download/${HUBBLE_VERSION}/hubble-linux-${HUBBLE_ARCH}.tar.gz" \
  "https://github.com/cilium/hubble/releases/download/${HUBBLE_VERSION}/hubble-linux-${HUBBLE_ARCH}.tar.gz.sha256sum"

sha256sum --check "hubble-linux-${HUBBLE_ARCH}.tar.gz.sha256sum"
sudo tar xzvfC "hubble-linux-${HUBBLE_ARCH}.tar.gz" /usr/local/bin
rm "hubble-linux-${HUBBLE_ARCH}.tar.gz" "hubble-linux-${HUBBLE_ARCH}.tar.gz.sha256sum"

echo "[4/5] 啟動 hubble port-forward（背景執行）..."
cilium hubble port-forward >/tmp/hubble-port-forward.log 2>&1 &

sleep 5

echo "[5/5] 檢查 Hubble 連線..."
hubble status

cilium hubble enable --ui
#!/usr/bin/env bash
set -euo pipefail

kubectl apply -f - <<YAML
apiVersion: v1
kind: Service
metadata:
  name: hubble-ui
  namespace: kube-system
  labels:
    k8s-app: hubble-ui
spec:
  type: LoadBalancer
  loadBalancerIP: 10.20.20.131
  selector:
    k8s-app: hubble-ui
  ports:
    - name: http
      port: 80
      targetPort: 8081
YAML

echo "== Result =="
kubectl get svc hubble-ui -n kube-system
echo ""
echo "✅ Hubble UI: http://10.20.20.131"

echo
echo "✅ Hubble 已啟用，可以試下："
echo "  hubble observe --namespace kube-system"
echo "  hubble observe --namespace kube-system --pod coredns"
