# Homelab Architecture

## Hardware
- **`pve` (MinisForum MS-01)** — i9-13700H, 32GB RAM, 2× 2.5G RJ45 + 2× 10G SFP+ (`nic3` 10G SFP+ active)
- **`pve1`** — 16GB RAM, 1× 1G RJ45 (`nic0`)
- **`pve2`** — 16GB RAM, 1× 1G RJ45 (`nic0`)
- **TrueNAS (UGREEN DXP4800 Plus)** — 1× 10G RJ45 (Storage) + 1× 2.5G RJ45 (MGMT)
- **Core Switch** — QNAP QSW-L3208-2C6T (6× 10G RJ45 + 2× 10G SFP+/RJ45 Combo, 802.1Q VLAN)
- **Internet Gateway** — OpenWrt (`192.168.100.1/24`)

---

## Repository Structure

```
homelab/
├── ansible/                        # Infrastructure automation (Proxmox → LXC → K3s)
│   ├── ansible.cfg                 # Inventory path, SSH keys, timeouts
│   ├── inventory/
│   │   ├── hosts.yml               # All machine IPs/hostnames
│   │   └── group_vars/
│   │       ├── all.yml             # Shared vars (DNS, gateway, etc.)
│   │       ├── proxmox.yml         # Proxmox host variables
│   │       ├── lxc.yml             # LXC-specific vars (Pi-hole, NetBird)
│   │       ├── k3s_cluster.yml     # K3s cluster variables
│   │       └── vault.yml           # Encrypted secrets (sops)
│   ├── playbooks/
│   │   ├── 00-bootstrap-proxmox.yml      # Proxmox initial config (repos, network bridges)
│   │   ├── 00b-create-cloud-init-template.yml  # Cloud-init template for VMs
│   │   ├── 01-create-lxc.yml             # Create Pi-hole / NetBird LXCs
│   │   ├── 02-setup-pihole.yml           # Configure Pi-hole DNS
│   │   ├── 03-setup-netbird.yml          # Configure NetBird mesh VPN agent
│   │   ├── 04-create-k3s-vms.yml         # Provision 3 K3s VMs via cloud-init
│   │   ├── 05-install-k3s.yml            # Install K3s cluster (k3s-ansible)
│   │   ├── 06-install-cilium.yml         # Install Cilium CNI
│   │   ├── 07-install-longhorn.yml       # Install Longhorn storage
│   │   ├── 08-setup-npm                  # Setup Nginx Proxy Manager
│   │   └── test-collections.yml          # Ansible collection tests
│   └── roles/
│       ├── common/               # Shared config (SSH, apt, users)
│       ├── pihole/               # Pi-hole DNS role
│       ├── netbird/              # NetBird mesh VPN role
│       ├── cilium/               # Cilium CNI role
│       ├── longhorn/             # Longhorn storage role
│       ├── npm/                  # Nginx Proxy Manager role
│       └── k3s/                  # K3s server/agent role
│
├── argocd/                         # ArgoCD core + App-of-Apps
│   ├── argocd.yaml                 # ArgoCD installation manifest (large)
│   ├── argocd-server.yaml          # Server config
│   ├── argocd-cmd-params-cm.yaml   # Command params ConfigMap
│   ├── argocd-homelab-appproj.yaml # AppProject for homelab apps
│   └── apps/                       # Individual ArgoCD Applications
│       ├── arr-stack.yaml          # *arr stack + Jellyfin + qBittorrent
│       ├── code-server.yaml        # VS Code in browser
│       ├── drawio.yaml             # Draw.io diagram editor
│       ├── homelab-nginx.yaml      # Nginx ingress
│       ├── homepage.yaml           # Homepage dashboard
│       ├── immich.yaml             # Immich photo backup
│       ├── paperless.yaml          # Paperless-ngx document management
│       ├── pgadmin.yaml            # PostgreSQL admin UI
│       ├── piwigo.yaml             # Piwigo photo gallery
│       ├── redis.yaml              # Redis instance
│       ├── redisinsight.yaml       # Redis GUI
│       └── stash.yaml              # Stash adult media organizer
│
├── kubernetes/                     # All K3s workloads (managed by ArgoCD)
│   ├── metallb/                    # LoadBalancer IP pool
│   ├── cert-manager/               # TLS certs via Let's Encrypt + Cloudflare
│   │   ├── cloudflare-api-token-secret-sealed.yaml
│   │   ├── letsencrypt-cloudflare.yaml
│   │   └── wildcard-tls.yaml
│   ├── reflector/                  # Secret/ConfigMap replication across namespaces
│   ├── nfs/                        # NFS subdir external provisioner (TrueNAS)
│   │   ├── nfs-subdir-values.yaml
│   │   └── test-pod/test-truenas-pvc-pod.yaml
│   ├── longhorn/                   # Longhorn storage configuration
│   │   ├── garage-secret-sealed.yaml
│   │   └── longhorn-retain.yaml
│   ├── postgres/                   # PostgreSQL database
│   │   └── postgres-secret-sealed.yaml
│   ├── redis/                      # Redis
│   │   ├── 00-namespace.yaml
│   │   ├── 01-redis-auth-sealed.yaml
│   │   └── 02-redis.yaml
│   ├── redisinsight/               # RedisInsight UI
│   │   └── redisinsight.yaml
│   ├── nginx/                      # Nginx ingress controller
│   │   └── nginx.yaml
│   ├── hubble/                     # Cilium Hubble observability
│   ├── homepage/                   # Homepage dashboard
│   │   ├── 00-namespace.yaml
│   │   ├── 01-rbac.yaml
│   │   └── widgets-credentials-sealed.yaml
│   ├── code-server/                # VS Code server
│   │   ├── 00-namespace.yaml
│   │   ├── 01-code-server-pvc.yaml
│   │   ├── 02-code-server-deployment.yaml
│   │   ├── 03-coder-server-service.yaml
│   │   ├── code-server-secret-sealed.yaml
│   │   └── k3s access/             # K3s RBAC + token for cluster access
│   │       ├── 00-code-server-rbac.yaml
│   │       └── 01-code-server-token.yaml
│   ├── arr-stack/                  # *arr media stack
│   │   ├── 00-namespace-pvc.yaml
│   │   ├── 01-prowlarr.yaml
│   │   ├── 02-sonarr.yaml
│   │   ├── 03-radarr.yaml
│   │   ├── 04-lidarr.yaml
│   │   ├── 05-bazarr.yaml
│   │   ├── 06-qbittorrent.yaml
│   │   ├── 07-flaresolverr.yaml
│   │   ├── 08-jellyfin.yaml
│   │   ├── 09-whisparr.yaml
│   │   ├── 10-seerr.yaml
│   │   ├── 11-navidrome.yaml
│   │   ├── 12-pinchflat.yaml
│   │   └── wireguard-secret-sealed.yaml
│   ├── immich/                     # Immich photo/video backup
│   │   ├── 03-immich-server.yaml
│   │   └── immich-postgres-secret-sealed.yaml
│   ├── piwigo/                     # Piwigo photo gallery
│   │   ├── 00-namespace.yaml
│   │   ├── 01-piwigo-secret-sealed.yaml
│   │   ├── 02-piwigo-mariadb-data.yaml
│   │   ├── 03-piwigo-mariadb.yaml
│   │   ├── 04-piwigo-pv-pvc.yaml
│   │   └── 05-piwigo.yaml
│   ├── stash/                      # Stash organizer
│   │   ├── 00-namespace.yaml
│   │   ├── 01-pv-pvc.yaml
│   │   └── 02-stash.yaml
│   ├── drawio/                     # Draw.io diagram editor
│   │   ├── 00-namespace.yaml
│   │   └── 01-drawio.yaml
│   ├── open-webui/                 # Open WebUI AI chat
│   │   ├── 00-namespace.yaml
│   │   └── 01-open-webui.yaml
│   ├── homebox/                    # Homebox home inventory
│   │   ├── 00-namespace.yaml
│   │   └── 01-homebox.yaml
│   ├── memos/                      # Memos quick notes
│   │   ├── 00-namespace.yaml
│   │   └── 01-memos.yaml
│   ├── infisical/                  # Infisical secrets management
│   │   ├── 00-namespace.yaml
│   │   ├── 01-infisical-postgres.yaml
│   │   ├── 02-infisical-redis.yaml
│   │   ├── 03-infisical-server.yaml
│   │   └── infisical-secret-sealed.yaml
│   ├── stirling-pdf/               # Stirling-PDF toolbox
│   │   ├── 00-namespace.yaml
│   │   └── 01-stirling-pdf.yaml
│   ├── myhomelab-inventory/          # Homelab Inventory (Rust Axum + SQLite)
│   │   ├── 00-namespace.yaml
│   │   ├── 01-pvc.yaml
│   │   ├── 02-deployment.yaml
│   │   └── 03-service.yaml
│   ├── lanraragi/                  # Lanraragi manga reader
│   │   ├── 00-namespace.yaml
│   │   ├── 01-pv-pvc.yaml
│   │   └── 02-lanraragi.yaml
│   ├── pgadmin/                    # pgAdmin 4
│   │   ├── pgadmin.yaml
│   │   ├── pgadmin-secret-sealed.yaml
│   │   ├── pgadmin-oauth2.yaml
│   │   └── pgadmin-oauth2-sealedsecret.yaml
│   └── paperless-ngx/              # Paperless-ngx document management (NEW)
│       ├── 00-namespace.yaml
│       ├── 01-paperless-secret-sealed.yaml
│       ├── 02-paperless-config.yaml
│       ├── 03-paperless-pv-pvc.yaml
│       ├── 04-paperless-db.yaml
│       ├── 05-paperless-redis.yaml
│       └── 06-paperless-web.yaml
│
├── docs/
│   └── architecture.md             # This file
│
├── helm-homepage-values.yaml       # Homepage Helm chart values
├── Makefile                        # Common automation targets
└── redhat.ansible-26.3.0.vsix      # VS Code Ansible extension (vendored)
```

---

## Deployment Phases

| Phase | Description | Tools |
|-------|-------------|-------|
| **0. Bootstrap** | Proxmox host prep, LXC creation (Pi-hole, NetBird) | Ansible |
| **1. K3s Cluster** | 3 VMs (1 server + 2 agents) via cloud-init, K3s install | Ansible + k3s-ansible |
| **2. CNI & Storage** | Cilium CNI, Longhorn distributed storage | Ansible |
| **3. ArgoCD** | GitOps controller, AppProject, App-of-Apps | ArgoCD manifests |
| **4. Platform Services** | MetalLB, cert-manager, NFS provisioner, reflector, Nginx, Hubble | ArgoCD apps |
| **5. Databases** | PostgreSQL, Redis | ArgoCD apps |
| **6. Applications** | *arr stack, Immich, Piwigo, Stash, Lanraragi, Paperless-ngx, Homepage, Code-server, pgAdmin, RedisInsight, Jellyfin | ArgoCD apps |

---

## Network Topology

```mermaid
flowchart TB
  ISP["Internet"] --> OWRT["OpenWrt · 192.168.100.1/24<br/>(Home LAN & Internet Gateway)<br/>Static Route: 10.10.0.0/16 → 192.168.100.9"]
  OWRT -- "VLAN 1 · Transit" --> QSW["QNAP QSW-L3208-2C6T<br/>(192.168.100.13 · 802.1Q Trunk Switch)"]
  MYPC["MyPC · 192.168.100.2 (vSwitch-10G)"] -- "VLAN 1 (Untagged) + VLAN 40 (Tagged)" --> QSW
  QSW <-- "VLAN 1 / 10 / 20 / 30" --> OPN["OPNsense HA CARP<br/>WAN VIP: 192.168.100.9<br/>OPNsense-01 (.5/.2) @pve1 · OPNsense-02 (.6/.3) @pve2"]

  OPN --> V10["VLAN 10 · MGMT (10.20.10.0/24 · GW .1)<br/>OPNsense UI (.2/.3) · TrueNAS 2.5G (.10)<br/>PVE (.21) · PVE1 (.22) · PVE2 (.23)"]
  OPN --> V20["VLAN 20 · K8s (10.20.20.0/24 · GW .1)<br/>kube-vip (.10) · 3× Master (.11-.13)<br/>4× Worker (.21-.24) · MetalLB (.128-.254)"]
  OPN --> V30["VLAN 30 · INFRA_DMZ (10.20.30.0/24 · GW .1)<br/>3× Pi-hole (.10-.12) · cloudflared (.13)<br/>authentik (.14) · vaultwarden (.15) · netbird (.16)<br/>nebula (.17) · termix (.18) · hermes (.19) · npm (.20) · monitoring (.21)"]

  V40["VLAN 40 · 10G Storage (10.20.40.0/24 · Pure L2, No Gateway)"]
  QSW <-->|"10G SMB"| MYPC40["MyPC VLAN40-Storage (10.20.40.20)"]
  QSW <-->|"10G NFS / SMB / S3"| TNAS40["TrueNAS 10G (10.20.40.10)"]
  QSW <-->|"NFS / S3 (net1)"| KW40["k3s-worker1..4 (10.20.40.21-.24)"]
  MYPC40 --- V40
  TNAS40 --- V40
  KW40 --- V40
```

---

## Switch Port & IP Allocation Tables

### Switch (`QSW-L3208-2C6T` — `192.168.100.13`)

| Port | Connected Device | Speed | Mode / VLANs |
|---|---|---|---|
| **Port 1** | *Empty* | — | — |
| **Port 2** | OpenWrt LAN | 1G | Access VLAN 1 |
| **Port 3** | `pve1` (`nic0`) | 1G | Trunk (VLAN 1 Untagged; 10, 20, 30, 40 Tagged) |
| **Port 4** | `pve2` (`nic0`) | 1G | Trunk (VLAN 1 Untagged; 10, 20, 30, 40 Tagged) |
| **Port 5** | `pve` (`nic3` 10G SFP+) | 10G | Trunk (VLAN 1 Untagged; 10, 20, 30, 40 Tagged) |
| **Port 6** | TrueNAS (2.5G MGMT) | 2.5G | Access VLAN 10 |
| **Port 7** | TrueNAS (10G Storage) | 10G | Access VLAN 40 |
| **Port 8** | MyPC (10G) | 10G | Hybrid (VLAN 1 Untagged; VLAN 40 Tagged) |

### VLAN 1 — Home / Transit (`192.168.100.0/24`, GW `192.168.100.1`)

| IP | Host / Device | Notes |
|---|---|---|
| `192.168.100.1` | OpenWrt | Internet Gateway; static route `10.10.0.0/16 → 192.168.100.9` |
| `192.168.100.2` | MyPC (`vSwitch-10G`) | Primary workstation (`MyDevice` alias) |
| `192.168.100.3` | MyDevice (Secondary) | Secondary admin device (`MyDevice` alias) |
| `192.168.100.5` | `OPNsense-01` WAN | VM 300 @ `pve1` |
| `192.168.100.6` | `OPNsense-02` WAN | VM 301 @ `pve2` |
| `192.168.100.9` | OPNsense WAN CARP VIP | Shared HA transit VIP |
| `192.168.100.13` | `QSW-L3208-2C6T` | Switch Web UI (`qsw.homelab.example.com`) |

### VLAN 10 — Management (`10.20.10.0/24`, GW `10.20.10.1`)

| IP | Host / VMID | Notes |
|---|---|---|
| `10.20.10.1` | OPNsense MGMT CARP VIP | Gateway |
| `10.20.10.2` | `OPNsense-01` (VM 300 @ `pve1`) | Master firewall (`opnsense01.homelab.example.com`) |
| `10.20.10.3` | `OPNsense-02` (VM 301 @ `pve2`) | Backup firewall (`opnsense02.homelab.example.com`) |
| `10.20.10.10` | TrueNAS (2.5G MGMT) | Web UI / SSH management |
| `10.20.10.21` | `pve` (`vmbr0.10`, 10G `nic3`) | Proxmox node 1 + Corosync |
| `10.20.10.22` | `pve1` (`vmbr0.10`, `nic0`) | Proxmox node 2 + Corosync |
| `10.20.10.23` | `pve2` (`vmbr0.10`, `nic0`) | Proxmox node 3 + Corosync |

### VLAN 30 — Infra / Edge DMZ (`10.20.30.0/24`, GW `10.20.30.1`)

| IP | LXC / CT ID | Host | Role |
|---|---|---|---|
| `10.20.30.1` | OPNsense CARP VIP | — | Gateway |
| `10.20.30.2` / `.3` | `OPNsense-01` / `02` | `pve1` / `pve2` | Firewall interfaces |
| `10.20.30.10` | `pihole` (CT 100) | `pve` | Primary Pi-hole DNS |
| `10.20.30.11` | `pihole` (CT 108) | `pve1` | Replica Pi-hole DNS |
| `10.20.30.12` | `pihole` (CT 110) | `pve2` | Replica Pi-hole DNS |
| `10.20.30.13` | `cloudflared` (CT 116) | `pve` | Cloudflare Tunnel |
| `10.20.30.14` | `authentik` (CT 112) | `pve2` | SSO / Forward-Auth |
| `10.20.30.15` | `vaultwarden` (CT 111) | `pve2` | Password manager |
| `10.20.30.16` | `netbird` (CT 114) | `pve2` | Mesh VPN |
| `10.20.30.17` | `nebula` (CT 113) | `pve` | `nebula-sync` (Pi-hole sync) |
| `10.20.30.18` | `termix` (CT 117) | `pve2` | Terminal tool |
| `10.20.30.19` | `hermes` (CT 118) | `pve` | Automation assistant |
| `10.20.30.20` | `npm` (CT 115) | `pve` | Nginx Proxy Manager (`*.homelab.example.com`) |
| `10.20.30.21` | `monitoring` (CT 119) | `pve` | Uptime Kuma + Prometheus + Grafana |

### VLAN 20 — Kubernetes Nodes (`10.20.20.0/24`, GW `10.20.20.1`)

| IP | Node / VIP | Host | Specs / Role |
|---|---|---|---|
| `10.20.20.1` | OPNsense K8S CARP VIP | — | Gateway |
| `10.20.20.10` | `kube-vip` | 3× Master | k3s API VIP (`:6443`) |
| `10.20.20.11` | `k3s-master1` (VM 200) | `pve` | 4 GB RAM, Ubuntu 26.04.1 LTS, control-plane + etcd (`CriticalAddonsOnly`) |
| `10.20.20.12` | `k3s-master2` (VM 208) | `pve1` | 4 GB RAM, Ubuntu 26.04.1 LTS, control-plane + etcd (`CriticalAddonsOnly`) |
| `10.20.20.13` | `k3s-master3` (VM 209) | `pve2` | 4 GB RAM, Ubuntu 26.04.1 LTS, control-plane + etcd (`CriticalAddonsOnly`) |
| `10.20.20.21` | `k3s-worker1` (VM 201) | `pve` | 8 GB RAM, worker (+ `net1` VLAN 40) |
| `10.20.20.22` | `k3s-worker2` (VM 202) | `pve` | 8 GB RAM, worker (+ `net1` VLAN 40) |
| `10.20.20.23` | `k3s-worker3` (VM 206) | `pve1` | 6 GB RAM, worker (+ `net1` VLAN 40) |
| `10.20.20.24` | `k3s-worker4` (VM 207) | `pve2` | 6 GB RAM, worker (+ `net1` VLAN 40) |

#### MetalLB L2 Pool (`lan-ip-pool`: `10.20.20.128/25`, `10.20.20.128`–`10.20.20.254`)

| IP | Namespace | Service | Ports |
|---|---|---|---|
| `10.20.20.128` | `homepage` | `homepage` | `80, 443` |
| `10.20.20.129` | `argocd` | `argocd-server` | `80, 443` |
| `10.20.20.130` | `longhorn-system` | `longhorn-frontend` | `80` |
| `10.20.20.131` | `kube-system` | `hubble-ui` | `80` |
| `10.20.20.132` | `headlamp` | `headlamp` | `80` |
| `10.20.20.133` | `code-server` | `code-server` | `80` |
| `10.20.20.134` | `postgres` | `pgadmin` | `80` |
| `10.20.20.135` | `redis` | `redisinsight-service` | `80` |
| `10.20.20.136` | `immich` | `immich-server` | `80, 443` |
| `10.20.20.137` | `piwigo` | `piwigo` | `80, 443` |
| `10.20.20.138` | `paperless` | `paperless-web` | `80` |
| `10.20.20.139` | `docmost` | `docmost` | `80, 443` |
| `10.20.20.140` | `nextcloud` | `nextcloud` | `80` |
| `10.20.20.141` | `affine` | `affine` | `80, 443` |
| `10.20.20.142` | `arr-stack` | `prowlarr` | `80, 443` |
| `10.20.20.143` | `arr-stack` | `lidarr` | `80, 443` |
| `10.20.20.144` | `arr-stack` | `radarr` | `80, 443` |
| `10.20.20.145` | `arr-stack` | `sonarr` | `80, 443` |
| `10.20.20.146` | `arr-stack` | `bazarr` | `80, 443` |
| `10.20.20.147` | `arr-stack` | `qbittorrent` | `80, 443, 6881` |
| `10.20.20.148` | `arr-stack` | `jellyfin` | `80, 443` |
| `10.20.20.149` | `arr-stack` | `whisparr` | `80, 443` |
| `10.20.20.150` | `lanraragi` | `lanraragi` | `80, 443` |
| `10.20.20.151` | `stash` | `stash` | `80, 443` |
| `10.20.20.152` | `drawio` | `drawio` | `80` |
| `10.20.20.153` | `arr-stack` | `seerr` | `80` |
| `10.20.20.154` | `arr-stack` | `navidrome` | `80` |
| `10.20.20.155` | `open-webui` | `open-webui` | `80` |
| `10.20.20.156` | `homebox` | `homebox` | `80` |
| `10.20.20.157` | `memos` | `memos` | `80` |
| `10.20.20.158` | `myhomelab-inventory` | `myhomelab-inventory` | `80` |
| `10.20.20.159` | `arr-stack` | `pinchflat` | `80` |
| `10.20.20.160` | `stirling-pdf` | `stirling-pdf` | `80` |
| `10.20.20.162` | `infisical` | `infisical` | `80` |

### VLAN 40 — 10G Storage (`10.20.40.0/24`, No Gateway / Pure L2)

| IP | Device / Interface | Notes |
|---|---|---|
| `10.20.40.10` | TrueNAS 10G | NFS (k3s PVs), SMB (MyPC), Garage S3 |
| `10.20.40.20` | MyPC (`vEthernet (VLAN40-Storage)`) | 10G direct SMB (`9.48 Gbits/sec` verified) |
| `10.20.40.21`–`.24` | `k3s-worker1`–`worker4` (`net1`) | Storage-plane NFS / S3 access |

---

## Secrets Management
- **SOPS + age** for encrypting secrets in Git
- `.sops.yaml` at repo root defines encryption rules
- SealedSecrets controller in-cluster for Kubernetes-native encryption
- Vault.yml (ansible/inventory/group_vars/) holds Proxmox/Cloudflare/API tokens
- **Garage S3 credentials**: `kubernetes/longhorn/garage-secret-sealed.yaml` (SealedSecret for Longhorn backupTarget)

---

## Key Design Decisions

1. **GitOps-only for K8s**: No manual `kubectl apply` — everything via ArgoCD
2. **Ansible for infra**: Proxmox, LXC, VM provisioning, K3s bootstrap
3. **Cloud-init templates**: Reproducible VM builds for K3s nodes
4. **Cilium over Flannel**: eBPF, BGP, Hubble observability, NetworkPolicy
5. **Longhorn for PVCs**: Replicated block storage across 3 nodes; **backups to Garage (S3 on TrueNAS)** via `backupTarget` — credentials in `garage-secret-sealed.yaml`
6. **NFS for bulk media**: TrueNAS exports mounted via nfs-subdir-external-provisioner
7. **MetalLB L2 mode**: `10.20.20.128/25` VIP pool for LoadBalancer services in VLAN 20
8. **Nginx Proxy Manager + Let's Encrypt**: Wildcard / per-host TLS for `*.homelab.example.com` (`10.20.30.20`)
9. **AppProject isolation**: ArgoCD AppProject restricts what/where apps deploy

---

## Maintenance Notes

- **Add new app**: Create manifests under `kubernetes/<app>/`, add ArgoCD Application in `argocd/apps/`
- **Rotate secrets**: Update `.sops.yaml` keys, re-encrypt with `sops -u`, re-seal with `kubeseal`
- **Upgrade K3s**: Update k3s-ansible version in playbook, run `05-install-k3s.yml`
- **Scale storage**: Add disks to Proxmox, expand Longhorn via UI/API
- **Backup**: Longhorn snapshots + **Garage S3 backups** (TrueNAS) + TrueNAS replication