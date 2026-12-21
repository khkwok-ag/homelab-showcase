# Hermes Agent (`myhomelab-ops`) Setup & Operations

> **Container**：`CT 118` (`hermes`) on `pve` (`10.20.10.21`), VLAN 30 `INFRA_DMZ` (`10.20.30.19`)  
> **Version**：`hermes-agent v1.0.7+1996.g22acdf5` (config format `v60`)  
> **Webapp**：`https://hermes.homelab.example.com/?profile=myhomelab-ops` (`http://10.20.30.19:9120/?profile=myhomelab-ops`, legacy `hermes-dashboard.service` disabled)  
> **Active Profiles**：`default` (`nvidia/nemotron-3-ultra-550b-a55b:free`), **`myhomelab-ops`** (`deepseek/deepseek-v4.1-flash-1017`)

---

## 1. Role & Instructions (`myhomelab-ops`)

- **Instructions**：`/home/hermes/.hermes/profiles/myhomelab-ops/SOUL.md`
  - Reply language: **Traditional Chinese (繁體中文)**.
  - Consult `~/homelab/docs/` on demand; never print raw secrets, API keys, tokens, or passwords.
  - Core infrastructure (Proxmox, OPNsense, OpenWrt, TrueNAS, NPM, Pi-hole, ArgoCD, Headlamp, Longhorn) stays **LAN / NetBird VPN only**.
- **Memory & Context**：
  - `Persistent memory` (`MEMORY.md`), `User profile` (`USER.md`), and `Auto-compression` enabled.
  - Memory index at `/home/hermes/.hermes/profiles/myhomelab-ops/memories/MEMORY.md`.
- **Skills** (`/home/hermes/.hermes/profiles/myhomelab-ops/skills/` — the profile directory is `myhomelab-ops`, **not** `myhomelab`; `SOUL.md` references this same path):
  - `homelab-ops`, `deploy-k3s-app`, `github`, `software-development`, `research`, `note-taking`, `autonomous-ai-agents`, `media`, `email`.
  - Removed unused skills: `apple`, `creative`, `social-media`, `mlops`, `smart-home`, `productivity`.
  - Disabled skills (present on disk but off in `config.yaml`): `claude-code`, `codex`, `computer-use`, `email-inbox-triage`, `himalaya`, `opencode`.
- **Enabled Actions**：`Terminal & Processes`, `File Operations`, `Skills`, `Memory`, `Session Search`, `Connections`, `Cron Jobs`, `Mobile Device` (`stt` disabled).

---

## 2. Documentation Sync (Single Source of Truth)

- Repository: `git@github.com:example-user/homelab.git` at `~/homelab/`.
- Auto-sync cron (`hermes` crontab):
  ```cron
  */30 * * * * cd /home/hermes/homelab && git pull --ff-only >/dev/null 2>&1
  ```
- Before editing docs in `~/homelab/`, run `git pull --rebase`, commit, and push cleanly (never touch `.gitignore`d files).

---

## 3. Permissions & Access (Least Privilege)

### k3s (`hermes-operator`)
- **Kubeconfig**：`/home/hermes/hermes-kubeconfig.yaml` → `https://10.20.20.10:6443` (`kube-vip`, 1-year token for `hermes-system/hermes-reader`).
- **OPNsense rule**：`INFRA_DMZ` allows `10.20.30.19/32` → `10.20.20.10/32` TCP `6443`.
- **RBAC**：`ClusterRole/hermes-operator` bound to `hermes-system/hermes-reader`:
  - Allowed: `get/list/watch/create/update/patch/delete` on `pods`, `services`, `configmaps`, `persistentvolumeclaims`, `deployments`, `statefulsets`, `daemonsets`, `replicasets`, `jobs`, `cronjobs`, plus `deployments/scale`, `statefulsets/scale`, and `argoproj.io/applications` (`get/list/watch/patch/update`).
  - Denied: `secrets` write, `clusterroles` / RBAC changes.

### Proxmox VE API Token
- **Role**：`HermesOps` (`VM.Audit`, `VM.PowerMgmt`, `VM.Snapshot`, `Datastore.Audit`, `Sys.Audit`).
- **Token ID**：`hermes@pve!agent` (stored in `/home/hermes/.hermes/profiles/myhomelab-ops/.env`, `chmod 600`; **never commit**).
- **API URL**：`https://10.20.10.21:8006/api2/json`.

### Restricted LXC Upgrade Wrapper (SSH Forced Command)
- SSH key (`/home/hermes/.ssh/id_ed25519`, backed up to Vaultwarden) is locked in `/root/.ssh/authorized_keys` on `pve`, `pve1`, and `pve2` with `command="/usr/local/bin/hermes-lxc-upgrade.sh",no-port-forwarding,no-X11-forwarding,no-agent-forwarding,no-pty`.
- **OPNsense rule**：`INFRA_DMZ` allows `10.20.30.19/32` → `10.20.10.21–.23` TCP `22`.
- **Audit log**：`/var/log/hermes-upgrade.log` on each Proxmox node.
- **Allowed commands**：
  - `pve` (`10.20.10.21`): `status`, `pihole` (`100`), `nebula` (`113`), `cloudflared` (`116`), `monitoring` (`119`)
  - `pve1` (`10.20.10.22`): `status`, `pihole` (`108`)
  - `pve2` (`10.20.10.23`): `status`, `pihole` (`110`), `termix` (`117`)
- Protected (not whitelisted): `npm` (`115`), `authentik` (`112`), `vaultwarden` (`111`), `netbird` (`114`), `hermes` (`118`).

---

## 4. Routines & Discord Integration

- **Discord Bot**：`Homelab-Ops#0000` (`Message Content Intent: ON`), configured in `/home/hermes/.hermes/profiles/myhomelab-ops/.env`:
  - `DISCORD_ALLOWED_USERS=<YOUR_DISCORD_USER_ID>` (restricted to Operator only)
  - `DISCORD_HOME_CHANNEL=<YOUR_DISCORD_CHANNEL_ID>` (`#hermes-report`)
- **Daily Routine**：`daily-homelab-check` (Job ID `994f95f55ab1`)
  - Schedule: **`30 0 * * *` UTC (`08:30 HKT` daily)**
  - Delivery: `discord:<YOUR_DISCORD_CHANNEL_ID>`
  - Checks (read-only):
    1. k3s nodes `Ready`, non-`Running`/`Completed` pods, frequent restarts, `Pending` PVCs.
    2. ArgoCD apps not `Synced` / `Healthy`.
    3. Proxmox nodes, LXC status, disk/RAM `>85%`, recent failed `vzdump` tasks.
    4. Upstream GitHub new releases (`cloudflared`, `authentik`, `npm`, `pi-hole`, `hermes-agent`) — lists only apps with updates available.

---

## 5. Useful Operations

```bash
# Upgrade Hermes inside CT 118 (take a Proxmox snapshot first)
pct snapshot 118 pre-upgrade-YYYYMMDD
pct exec 118 -- su - hermes -c 'hermes update --yes --no-backup'

# Restart Hermes gateway
pct exec 118 -- su - hermes -c 'hermes gateway restart'

# List / run daily routine
pct exec 118 -- su - hermes -c '/home/hermes/.local/bin/myhomelab-ops cron list'
pct exec 118 -- su - hermes -c '/home/hermes/.local/bin/myhomelab-ops cron run 994f95f55ab1'
```
