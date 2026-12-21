# Homelab 網路分層與高可用重整設計書

> **狀態：** 已完成套用與驗證（2026-12-13）  
> **目標：** 在保留 **MyPC ↔ TrueNAS ↔ `pve` 10G 全速** 的前提下，透過 **802.1Q VLAN + OPNsense HA 防火牆 + 3× k3s Control-Plane** 防止橫向滲透並消除單點故障。

---

## 1. 硬體現況盤點

| 設備 | 硬體 / 規格 | 網口資源 |
|---|---|---|
| **`pve`** | MinisForum MS-01（31 GiB RAM） | 2× 2.5G RJ45（`nic0`/`nic1`, `igc`）+ 2× 10G SFP+（`nic2`/`nic3`, `i40e`） |
| **`pve1`** | 15 GiB RAM | 1× 1G RJ45（`nic0`, Intel I219-V） |
| **`pve2`** | 15 GiB RAM | 1× 1G RJ45（`nic0`, Intel I219-V） |
| **TrueNAS** | UGREEN DXP4800 Plus | 1× 10G RJ45 + 1× 2.5G RJ45 |
| **MyPC** | 工作站主機 | 僅使用 1× 10G RJ45 |
| **Core Switch** | QNAP QSW-L3208-2C6T | 6× 10G RJ45 + 2× 10G SFP+/RJ45 Combo（支援 802.1Q VLAN） |
| **Internet Gateway** | OpenWrt | 1× WAN + 3× 1G LAN Switch Ports（專供家用設備與 Wi-Fi） |

---

## 2. 實體接線與 Switch (`QSW-L3208-2C6T`) 埠位規劃

> **原則：** `pve1`、`pve2` 維持插在 QSW 上，不插 OpenWrt，確保重開 OpenWrt 時不會中斷 Proxmox Corosync 與 Ceph。OpenWrt 剩餘 3 個 1G 埠純接家用設備（電視、AP、IoT 等）。

| QSW 埠位 | 連接對象 | 速率 | Switch 模式 | PVID / Untagged | Tagged VLANs |
|---|---|---|---|---|---|
| **Port 1 (10G RJ45)** | *預留備用* | — | — | — | — |
| **Port 2 (10G RJ45)** | OpenWrt LAN | 1G | Access | `1` | — |
| **Port 3 (10G RJ45)** | `pve1` (`nic0`) | 1G | Trunk | `1` | `10, 20, 30, 40` |
| **Port 4 (10G RJ45)** | `pve2` (`nic0`) | 1G | Trunk | `1` | `10, 20, 30, 40` |
| **Port 5 (10G SFP+)** | `pve` (`nic3` 10G SFP+) | 10G | Trunk | `1` | `10, 20, 30, 40` |
| **Port 6 (10G RJ45)** | TrueNAS (2.5G 管理口) | 2.5G | Access | `10` | — |
| **Port 7 (10G RJ45)** | TrueNAS (10G 資料口) | 10G | Access | `40` | — |
| **Port 8 (10G SFP+/RJ45)** | MyPC (10G) | 10G | Hybrid | `1` | `40` |

---

## 3. VLAN 與 IP 網段規劃

```mermaid
flowchart TB
  ISP["Internet"] --> OWRT["OpenWrt · 192.168.100.1/24<br/>(家用網路 & 對外 Gateway)<br/>Static Route: 10.10.0.0/16 → 192.168.100.9"]
  OWRT -- "VLAN 1 · Transit" --> OPN["OPNsense CARP HA (192.168.100.9)<br/>OPNsense-01 (.5/.2) @pve1 + OPNsense-02 (.6/.3) @pve2"]

  OPN --> V10["VLAN 10 · Management (10.20.10.0/24 · GW .1)<br/>OPNsense UI (.2/.3) · TrueNAS 2.5G (.10) · PVE (.21-.23)"]
  OPN --> V20["VLAN 20 · K8s & MetalLB (10.20.20.0/24 · GW .1)<br/>kube-vip (.10) · 3× Master (.11-.13)<br/>4× Worker (.21-.24) · MetalLB (.128-.254)"]
  OPN --> V30["VLAN 30 · Infra & Edge DMZ (10.20.30.0/24 · GW .1)<br/>3× Pi-hole (.10-.12) · cloudflared (.13) · authentik (.14)<br/>vaultwarden (.15) · netbird (.16) · nebula (.17) · termix (.18) · hermes (.19) · npm (.20) · monitoring (.21)"]

  V40["VLAN 40 · 10G Storage (10.20.40.0/24 · 無 Gateway 純 L2)"]
  MYPC["MyPC (VLAN40-Storage · 10.20.40.20)"] <-->|"10G 全速 SMB (9.48 Gbps)"| V40
  TNAS["TrueNAS 10G (10.20.40.10)"] <--> V40
  W["k3s Workers (VLAN 40 net1 · 10.20.40.21-.24)"] <-->|"10G / 1G NFS & S3"| V40
```

### 3.1 網段總表

| VLAN | 網段 | Gateway | 用途與說明 |
|---|---|---|---|
| **VLAN 1** | `192.168.100.0/24` | `192.168.100.1` (OpenWrt) | 家用 Wi-Fi、MyPC 主 IP、QSW、OPNsense WAN。 |
| **VLAN 10** | `10.20.10.0/24` | `10.20.10.1` (OPNsense CARP) | 基礎設施管理面：OPNsense WebGUI、TrueNAS 2.5G 管理介面、Proxmox (`pve`–`pve2`)。 |
| **VLAN 20** | `10.20.20.0/24` | `10.20.20.1` (OPNsense CARP) | k3s 節點網路（3× Master、4× Worker、`kube-vip` `.10`）與 MetalLB `lan-ip-pool`（`10.20.20.128/25`）。 |
| **VLAN 30** | `10.20.30.0/24` | `10.20.30.1` (OPNsense CARP) | Edge / Infra LXC：`pihole`×3、`cloudflared`、`authentik`、`vaultwarden`、`netbird`、`nebula`、`termix`、`hermes`、`npm`。 |
| **VLAN 40** | `10.20.40.0/24` | **無 Gateway（純 L2）** | 高速資料面：TrueNAS 10G、MyPC `VLAN40-Storage` 子介面、k3s Worker 的 NFS/S3 介面。不經 OPNsense，確保 10G 全速與隔離。 |

### 3.2 詳細 IP 分配表

#### VLAN 1 — 家用 / Transit (`192.168.100.0/24`)
| IP | 設備 / 服務 | 備註 |
|---|---|---|
| `192.168.100.1` | OpenWrt | 對外 Gateway；靜態路由 `10.10.0.0/16 via 192.168.100.9` |
| `192.168.100.2` | MyPC (`vEthernet (vSwitch-10G)`) | 工作站主 IP（OPNsense `MyDevice` alias） |
| `192.168.100.3` | MyDevice 備用裝置 | OPNsense `MyDevice` alias 第二個 IP |
| `192.168.100.5` / `.6` | `OPNsense-01` / `OPNsense-02` WAN | 個別 WAN 介面 IP |
| `192.168.100.9` | OPNsense WAN CARP VIP | 兩台 OPNsense 共用 WAN 虛擬 IP |
| `192.168.100.13` | `QSW-L3208-2C6T` | Switch Web UI (`qsw.homelab.example.com`) |

#### VLAN 10 — Management (`10.20.10.0/24`)
| IP | 設備 / VMID | 備註 |
|---|---|---|
| `10.20.10.1` | OPNsense VLAN 10 CARP VIP | Gateway |
| `10.20.10.2` / `.3` | `OPNsense-01` (VM 300 @ `pve1`) / `OPNsense-02` (VM 301 @ `pve2`) | 各自 2 vCPU / 2 GB RAM (`opnsense01/02.homelab.example.com`) |
| `10.20.10.10` | TrueNAS (2.5G 管理口) | Web UI / SSH 管理專用 |
| `10.20.10.21` | `pve` (`vmbr0.10`, 10G `nic3`) | Proxmox 主節點管理與 Corosync |
| `10.20.10.22` | `pve1` (`vmbr0.10`, `nic0`) | Proxmox 節點 2 管理與 Corosync |
| `10.20.10.23` | `pve2` (`vmbr0.10`, `nic0`) | Proxmox 節點 3 管理與 Corosync |

#### VLAN 20 — K8s Nodes (`10.20.20.0/24`)
| IP | 節點 | 主機 | 實裝規格 |
|---|---|---|---|
| `10.20.20.10` | `kube-vip` (k3s API VIP) | 3× Master 飄移 | 所有 Worker 與 kubectl 統一連 `https://10.20.20.10:6443` |
| `10.20.20.11` | `k3s-master1` (VM 200) | `pve` | **4 GB RAM**（Ubuntu 26.04.1 LTS，embedded etcd + `CriticalAddonsOnly` Taint） |
| `10.20.20.12` | `k3s-master2` (VM 208) | `pve1` | **4 GB RAM**（embedded etcd + `CriticalAddonsOnly` Taint） |
| `10.20.20.13` | `k3s-master3` (VM 209) | `pve2` | **4 GB RAM**（embedded etcd + `CriticalAddonsOnly` Taint） |
| `10.20.20.21` | `k3s-worker1` (VM 201) | `pve` | **8 GB RAM**（含 `net1` VLAN 40） |
| `10.20.20.22` | `k3s-worker2` (VM 202) | `pve` | **8 GB RAM**（含 `net1` VLAN 40） |
| `10.20.20.23` | `k3s-worker3` (VM 206) | `pve1` | **6 GB RAM**（含 `net1` VLAN 40） |
| `10.20.20.24` | `k3s-worker4` (VM 207) | `pve2` | **6 GB RAM**（含 `net1` VLAN 40） |
| `10.20.20.128`–`.254` | MetalLB `lan-ip-pool` (`10.20.20.128/25`) | k3s LoadBalancer | 已配置 `.128`–`.152` 共 25 個服務（詳見 [architecture.md](architecture.md)） |

#### VLAN 30 — Infra / Edge DMZ (`10.20.30.0/24`)
| IP | LXC / VM | 主機 | 說明 |
|---|---|---|---|
| `10.20.30.10` | `pihole` (CT 100) | `pve` | 主 Pi-hole DNS（`.10` 對應 OPNsense DNS 規則） |
| `10.20.30.11` | `pihole` (CT 108) | `pve1` | 備援 Pi-hole DNS |
| `10.20.30.12` | `pihole` (CT 110) | `pve2` | 備援 Pi-hole DNS |
| `10.20.30.13` | `cloudflared` (CT 116) | `pve` | Cloudflare Tunnel 入口 |
| `10.20.30.14` | `authentik` (CT 112) | `pve2` | SSO / Forward-Auth |
| `10.20.30.15` | `vaultwarden` (CT 111) | `pve2` | 密碼庫 |
| `10.20.30.16` | `netbird` (CT 114) | `pve2` | 遠端 VPN |
| `10.20.30.17` | `nebula` (CT 113) | `pve` | Overlay / 內網工具 |
| `10.20.30.18` | `termix` (CT 117) | `pve2` | 終端工具 |
| `10.20.30.19` | `hermes` (CT 118) | `pve` | 助理 / 自動化容器 |
| `10.20.30.20` | `npm` (CT 115) | `pve` | 內部/對外反向代理（`.20` 對應 OPNsense Web 規則） |
| `10.20.30.21` | `monitoring` (CT 119) | `pve` | 外部監控（Uptime Kuma + Prometheus + Grafana） |

#### VLAN 40 — 10G Storage (`10.20.40.0/24`, 無 Gateway)
| IP | 設備 | 速率 |
|---|---|---|
| `10.20.40.10` | TrueNAS 10G 資料口 | **10G**（NFS / SMB / Garage S3） |
| `10.20.40.20` | MyPC `VLAN 40` 子介面 | **10G**（直連 SMB） |
| `10.20.40.21`–`.24` | `k3s-worker1`..`4` 第二網卡 (`net1`) | 10G (`pve`) / 1G (`pve1`/`pve2`) |

---

## 4. OPNsense 防火牆規則矩陣（已套用）

> **預設原則：** 每個 VLAN 介面底部為 **Default Deny**，並於 `System → Settings → Tunables / Firewall` 開啟 `Disable reply-to`。

| 來源 (Source) | 目的 (Destination) | 允許埠 | 動作 | 目的說明 |
|---|---|---|---|---|
| **Floating (`*`)** | `DNS_Server` (`10.20.30.10-.12`) | TCP/UDP `53` | Allow | 全 VLAN 放行 Pi-hole DNS 查詢 |
| **Floating (`MGMT, K8S, INFRA_DMZ`)** | `!RFC1918_Private` | `*` | Allow | 放行對外網際網路連線，阻擋私網橫向互訪 |
| **WAN (`MyDevice`: `.2, .3`)** | `MGMT, K8S, INFRA_DMZ` | `*` | Allow | 允許工作站管理與除錯各網段 |
| **WAN (`WAN net`)** | `10.20.30.20` (`npm`) | `Web_Ports` (`80, 443`) | Allow | 家用設備經 NPM 存取服務 |
| **MGMT (`MGMT net`)** | `MGMT net` | `*` | Allow | MGMT 網段內管理互通 |
| **INFRA_DMZ (`10.20.30.20` `npm`)** | `10.20.20.128/25` | `Web_Ports` (`80, 443`) | Allow | NPM 反向代理轉發至 MetalLB k3s 服務 |
| **INFRA_DMZ (`10.20.30.20` `npm`)** | `MGMT_HTTPS_Hosts` (`.10.2, .10.3, .10.10, .11.1, .11.13, 192.168.1.7`) | `Web_Ports` (`80, 443`) | Allow | NPM 反向代理至 OPNsense / TrueNAS / OpenWrt / QSW / HP Printer (`printer.homelab.example.com`) WebUI |
| **INFRA_DMZ (`10.20.30.21` `monitoring`)** | `INFRA_DMZ, K8S, MGMT, WAN` | `Metrics_Ports` (`9100, 9283`) | Allow | Prometheus 抓取各節點、Ceph 與 OpenWrt (`192.168.100.1:9100`) 指標 |
| **K8S (`K8S net`)** | `10.20.30.20` (`npm`) | `Web_Ports` (`80, 443`) | Allow | 允許 k3s 服務（如 Homepage）經 NPM 查詢內部服務 |
| **INFRA_DMZ (`10.20.30.18` `termix`)** | `*` | `Termix_Needed_Ports` (`22`) | Allow | 允許 Termix SSH 跳板連線管理各主機 |

---

## 5. 關鍵設定參考片段

### 5.1 Proxmox `vmbr0` 開啟 VLAN-Aware（三台相同）
```text
iface nic2 inet manual   # pve 用 10G SFP+ nic2；pve1/pve2 用 nic0

auto vmbr0
iface vmbr0 inet manual
    bridge-ports nic2    # pve1/pve2 為 nic0
    bridge-stp off
    bridge-fd 0
    bridge-vlan-aware yes
    bridge-vids 2-4094

auto vmbr0.10
iface vmbr0.10 inet static
    address 10.20.10.21/24
    gateway 10.20.10.1
```

### 5.2 MyPC（Windows 10/11）單線掛載 `VLAN 40` 子介面範例（Hyper-V vSwitch）
Windows 原生網卡設定一次只能設單一 VLAN，但透過內建的 **Hyper-V 虛擬交換器**（任何品牌 10G 網卡皆通用）即可達成單線同時走 Untagged `VLAN 1` 與 Tagged `VLAN 40`：
```powershell
# 1. 在 10G 實體網卡上建立 External vSwitch（將原本主網卡改由 vEthernet 接管）
New-VMSwitch -Name "vSwitch-10G" -NetAdapterName "Ethernet 10G" -AllowManagementOS $true

# 2. 新增第二個給本機 Windows 用的虛擬網卡，並綁定 VLAN 40
Add-VMNetworkAdapter -ManagementOS -Name "VLAN40-Storage" -SwitchName "vSwitch-10G"
Set-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName "VLAN40-Storage" -Access -VlanId 40

# 3. 為 VLAN40-Storage 設定靜態 IP（不設 Default Gateway）
New-NetIPAddress -InterfaceAlias "vEthernet (VLAN40-Storage)" -IPAddress 10.20.40.20 -PrefixLength 24
```

---

## 6. k3s 3-Master HA（無 Workload）+ 網路分階段遷移順序

為避免遷移途中斷網或被鎖在管理介面外，建議按以下 **5 個階段** 推進：

1. **Phase A — 硬體與 Switch 準備**
   - 將 `pve` 的 `nic2`（10G SFP+）接進 QSW Port 1。
   - 在 QSW-L3208-2C6T 建好 `VLAN 10, 20, 30, 40, 50`（保留 `VLAN 1` Untagged 過渡，避免現有 IP 失聯）。
   - 確認三台 Proxmox 的 `vmbr0` 均已開啟 `bridge-vlan-aware yes`。

2. **Phase B — 建立 OPNsense HA 核心（不影響現有流量）**
   - 將 `OPNsense-01` (`pve1`) 與 `OPNsense-02` (`pve2`) 調整為 **2 vCPU / 2 GB RAM**。
   - 設定 WAN (`VLAN 1` CARP `192.168.100.2`) 與 `VLAN 10, 20, 30, 50` 介面及 CARP VIP，設定防火牆規則。
   - 在 OpenWrt 新增靜態路由：`10.10.0.0/16 → 192.168.100.2`。
   - 驗證：MyPC 能從 `192.168.100.x` 經 OPNsense ping 通 `10.20.10.1`、`10.20.20.1`。

3. **Phase C — 先切 `VLAN 40` 驗證 10G 全速**
   - TrueNAS 10G 口設定 `10.20.40.10/24`（無 Gateway）並接進 QSW `VLAN 40`；2.5G 口設定 `10.20.10.10/24` 接進 `VLAN 10`。
   - MyPC 加上 `VLAN 40` 子介面 `10.20.40.20/24`。
   - 用 `iperf3` 與 SMB 實測 MyPC ↔ TrueNAS 跑滿 **10 Gbps**。

4. **Phase D — k3s 擴容為 3× Pure Control-Plane Master（同步遷入 `VLAN 20`）**
   - 調整記憶體配額：`worker1..4` 降為 8 GB，在 `pve1` / `pve2` 各建 `k3s-master2`、`k3s-master3`（4 GB RAM / 40 GB `local-lvm`）。
   - 現有 `k3s-master`：Longhorn 驅逐副本 → `kubectl drain k3s-master` → 加上 control-plane Taint → 停機備份 `state.db` 後以 `--cluster-init` 轉為 embedded etcd。
   - 加入 `k3s-master2`、`k3s-master3`（同帶 Taint），部署 `kube-vip` (`10.20.20.10`) 並讓 Worker 改連 API VIP。
   - 為 Worker 加上 `VLAN 40` 第二網卡連 TrueNAS NFS，並設定 Longhorn `backup-target` 至 Garage S3。

5. **Phase E — 收尾邊界服務與管理網段切換**
   - 將 `pihole`、`npm`、`cloudflared`、`authentik`、`vaultwarden`、`netbird` 遷入 `VLAN 30`。
   - 在 `VLAN 10` 建外部監控 LXC（Gatus / Uptime Kuma + 通知）。
   - 最後將 `pve` / `pve1` / `pve2` 管理 IP 切進 `VLAN 10`（`10.20.10.21–.23`），並把 QSW 上 `pve`/`pve1`/`pve2` 的過渡用 `VLAN 1` Untagged 移除。
