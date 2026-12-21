#!/usr/bin/env bash
set -euo pipefail

# ==== 需修改：你屋企 LAN IP 範圍 ====
# 例如 router LAN = 192.168.100.0/24
# DHCP 用 192.168.100.100-199
# 咁你可以預留 200-230 比 MetalLB 用
IP_RANGE="10.20.20.128-10.20.20.254"

echo "== 1) 安裝 MetalLB 核心組件 =="
kubectl apply -f \
  https://raw.githubusercontent.com/metallb/metallb/v0.13.7/config/manifests/metallb-native.yaml

echo "等 Metallb Pod 啟動（可手動用 kubectl get pods -n metallb-system 查看）"

# 等幾秒避免太急
sleep 15

echo "== 2) 建 IPAddressPool + L2Advertisement（Layer2 模式） =="

cat <<EOF | kubectl apply -f -
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: lan-ip-pool
  namespace: metallb-system
spec:
  addresses:
    - ${IP_RANGE}
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: lan-l2
  namespace: metallb-system
spec:
  ipAddressPools:
    - lan-ip-pool
EOF

echo "完成。"
echo "LAN IP pool 已設定為: ${IP_RANGE}"
echo "之後任何 type=LoadBalancer 的 Service，都會由呢段 IP 入面揀一個。"
