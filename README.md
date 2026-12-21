# Homelab Infrastructure

GitOps-managed homelab running on a 3-node Proxmox VE cluster (`pve` MinisForum MS-01 + `pve1` + `pve2`) with OPNsense HA VLAN segmentation, K3s HA, and ArgoCD.

> **Note:** This is a sanitized public showcase of my production-style homelab infrastructure. All secrets, SealedSecrets, Ansible Vault files, private keys, personal identifiers, and real IP ranges have been removed or replaced with placeholder values.

## Key Engineering Highlights

- **Network Segmentation & High Availability**: Designed a 4-VLAN architecture (`MGMT`, `K8S`, `INFRA_DMZ`, `Storage`) on an 802.1Q 10G switch with **OPNsense CARP HA** firewalls, strict least-privilege inter-VLAN rules, and **NetBird** mesh VPN for private management access.
- **Resilient Virtualization & Kubernetes Platform**: Operated a **3-node Proxmox VE + Ceph** cluster hosting a **7-node K3s HA cluster** (3 etcd/control-plane masters with `kube-vip` + 4 workers), **Cilium eBPF** networking/Hubble observability, and **MetalLB L2** load balancing.
- **Zero-Trust Identity & Edge Security**: Implemented **Authentik two-layer SSO** (Forward Auth + OIDC with group-based RBAC) and **Headlamp × Authentik OIDC** backed by Kubernetes API Server OIDC, plus **HA Cloudflare Tunnel** (`cloudflared` on LXC + K3s) while keeping all core infrastructure strictly internal.
- **GitOps, Secrets & Disaster Recovery**: Managed 25+ workloads declaratively with **ArgoCD** (App-of-Apps), encrypted credentials via **SealedSecrets** / **Infisical** / **Vaultwarden**, and automated **Proxmox `vzdump` snapshots + Longhorn S3 backups (TrueNAS Garage)** with documented runbooks.
- **Least-Privilege AI Agent Operations**: Built a 24/7 operations assistant (`Hermes`) with scoped **k3s RBAC** (`hermes-operator`), **Proxmox API token** (`HermesOps`), **forced-command SSH upgrade wrappers**, automated Git documentation sync, and daily health/release checks delivered to Discord.

## Overview

| Layer | Technology |
|-------|------------|
| **Hypervisor** | Proxmox VE 8.x (3-node cluster) |
| **Network / Firewall** | QSW-L3208-2C6T (802.1Q VLANs) + OPNsense CARP HA |
| **Kubernetes** | K3s HA (3 masters + 4 workers, kube-vip) |
| **CNI** | Cilium (eBPF, Hubble) |
| **Storage** | Longhorn (replicated) + TrueNAS NFS/S3 (VLAN 40 10G) |
| **GitOps** | ArgoCD (App-of-Apps pattern) |
| **Ingress / LB** | Nginx Proxy Manager (VLAN 30) + MetalLB L2 (`10.20.20.128/25`) |
| **TLS** | Nginx Proxy Manager + Let's Encrypt (`*.homelab.example.com`) |
| **Secrets** | SOPS (age) + SealedSecrets |
| **DNS** | 3× Pi-hole LXC + nebula-sync + NetBird mesh VPN (LXC) |

## Repository Structure

```
homelab/
├── ansible/          # Proxmox → LXC → K3s bootstrap
├── argocd/           # ArgoCD core + Application definitions
├── kubernetes/       # All K3s workloads (ArgoCD-managed)
├── docs/             # Architecture, runbooks
├── Makefile          # Common automation targets
└── helm-homepage-values.yaml
```

See [docs/architecture.md](docs/architecture.md) for full directory tree and network topology.

## Quick Start

### Prerequisites
- Proxmox VE host with cloud-init template (see `ansible/playbooks/00b-create-cloud-init-template.yml`)
- Domain with Cloudflare DNS API token
- Age keys for SOPS (`.sops.yaml` at repo root)
- `kubeseal` CLI for SealedSecrets

### Bootstrap (run once)
```bash
# 1. Configure inventory
cp ansible/inventory/hosts.yml.example ansible/inventory/hosts.yml
# Edit with your IPs/hostnames

# 2. Set encrypted variables (SOPS)
sops ansible/inventory/group_vars/vault.yml

# 3. Run bootstrap playbooks in order
cd ansible
ansible-playbook -i inventory/hosts.yml playbooks/00-bootstrap-proxmox.yml
ansible-playbook -i inventory/hosts.yml playbooks/00b-create-cloud-init-template.yml
ansible-playbook -i inventory/hosts.yml playbooks/01-create-lxc.yml
ansible-playbook -i inventory/hosts.yml playbooks/02-setup-pihole.yml
ansible-playbook -i inventory/hosts.yml playbooks/03-setup-netbird.yml
ansible-playbook -i inventory/hosts.yml playbooks/04-create-k3s-vms.yml
ansible-playbook -i inventory/hosts.yml playbooks/05-install-k3s.yml
ansible-playbook -i inventory/hosts.yml playbooks/06-install-cilium.yml
ansible-playbook -i inventory/hosts.yml playbooks/07-install-longhorn.yml
ansible-playbook -i inventory/hosts.yml playbooks/08-setup-npm.yml
```

### ArgoCD Setup
```bash
# Install ArgoCD + AppProject + App-of-Apps
kubectl apply -f argocd/argocd.yaml
kubectl apply -f argocd/argocd-homelab-appproj.yaml
kubectl apply -f argocd/argocd-server.yaml
kubectl apply -f argocd/argocd-cmd-params-cm.yaml
kubectl apply -f argocd/apps/      # All Application manifests
```

ArgoCD will sync all `kubernetes/` workloads automatically.

## Applications Deployed

| Category | Applications |
|----------|--------------|
| **Media** | Sonarr, Radarr, Lidarr, Prowlarr, Bazarr, qBittorrent, FlareSolverr, Jellyfin, Whisparr |
| **Photos** | Immich, Piwigo |
| **Documents** | Paperless-ngx |
| **Adult Media** | Stash, Lanraragi |
| **Databases** | PostgreSQL, Redis, pgAdmin, RedisInsight |
| **Platform** | Homepage (dashboard), Code-server (VS Code), Nginx Ingress, Hubble (Cilium UI) |

All apps deployed via ArgoCD Applications in `argocd/apps/`.

## Adding a New Application

1. Create manifests under `kubernetes/<app-name>/` (namespace, deployment, service, PVC, secrets)
2. Encrypt secrets with `kubeseal` → `*-sealed.yaml`
3. Create ArgoCD Application manifest in `argocd/apps/<app-name>.yaml`
4. Commit & push — ArgoCD auto-syncs

## Secrets Management

```bash
# Edit SOPS-encrypted file
sops ansible/inventory/group_vars/vault.yml

# Seal a Kubernetes secret for ArgoCD
kubeseal --format yaml < secret.yaml > kubernetes/<app>/secret-sealed.yaml
```

- **SOPS** (`.sops.yaml`): Git-level encryption for Ansible vars
- **SealedSecrets**: Cluster-level encryption for K8s manifests

## Useful Make Targets

```bash
make help           # List all targets
make sops-edit      # Edit vault.yml with $EDITOR
make k3s-kubeconfig # Fetch kubeconfig from K3s server
make argocd-port    # Port-forward ArgoCD UI
make cilium-hubble  # Port-forward Hubble UI
```

## Backup Strategy

- **Longhorn**: Scheduled snapshots + replication across 3 nodes; backups to **Garage (S3 on TrueNAS)** via `backupTarget=s3://...` configured in Longhorn UI/Helm values
- **Garage Credentials**: Stored in `kubernetes/longhorn/garage-secret-sealed.yaml` (SealedSecret with AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_ENDPOINTS)
- **TrueNAS**: ZFS replication to offsite (bulk media via NFS)
- **Velero**: (TODO) Cluster resource backups to S3
- **Secrets**: Age private keys stored offline (1Password/physical)

## Maintenance

| Task | Command |
|------|---------|
| Upgrade K3s | Update version in `ansible/playbooks/05-install-k3s.yml`, re-run |
| Rotate SOPS keys | Update `.sops.yaml`, run `sops -u -r <files>` |
| Scale storage | Add disks in Proxmox → Longhorn UI → Add disk |
| View logs | `kubectl logs -n <namespace> <pod>` or Hubble UI |

## References

- [Architecture Details](docs/architecture.md)
- [ArgoCD Documentation](https://argo-cd.readthedocs.io/)
- [Cilium Documentation](https://docs.cilium.io/)
- [Longhorn Documentation](https://longhorn.io/docs/)
- [k3s-ansible](https://github.com/k3s-io/k3s-ansible)

---

**License**: MIT — Infrastructure as Code, no warranty implied.