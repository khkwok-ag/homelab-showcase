# Homelab 外網存取與 Authentik SSO 架構文件

> **最後更新與驗證：** 2026-12-19  
> **目標：** 透過 **Cloudflare Tunnel 多副本 HA + NPM + Authentik SSO** 提供安全的外網存取，實作管理員與家人權限隔離，並保留內網直連免登入與應急逃生通道。

---

## 1. 整體架構與流量路徑

```mermaid
flowchart LR
  User["外網使用者 / 手機 App"] --> CF["Cloudflare Edge (DNS / WAF / SSL Full)<br/>不啟用 Cloudflare Access（避免雙重登入）"]
  CF -->|"Tunnel HA (3 個連線節點)"| CFD["cloudflared<br/>• CT 116 @pve (2026.12.0)<br/>• k3s Pod×2 @pve1/pve2 (ArgoCD)"]
  CFD -->|"HTTPS://10.20.30.20<br/>(Match SNI to host)"| NPM["NPM (10.20.30.20 · VLAN 30)"]

  LAN["內網裝置 (VLAN 1 / NetBird)"] -->|"無 CF-Connecting-IP"| NPM

  NPM -->|"OIDC 原生對接"| OIDC["Immich / Nextcloud / AFFiNE"]
  NPM -->|"Forward Auth (Embedded Outpost)<br/>內網免登 / 外網強制 Authentik"| FA["Homepage / Docmost"]
  OIDC <-->|"OIDC / Scope Mapping"| AK["Authentik (CT 112 @pve2 · 10.20.30.14)<br/>v2026.11.1 · 4GB RAM"]
  FA <-->|"auth_request"| AK
```

### 設計原則
1. **單層身分驗證**：停用 Cloudflare Access Applications，統一由 **Authentik** 負責登入與權限控制，避免雙重登入並確保 Immich / Nextcloud 手機 App 正常運作。
2. **基礎設施不上外網**：`Proxmox`、`OPNsense`、`OpenWrt`、`TrueNAS`、`NPM`、`Pi-hole`、`ArgoCD`、`Headlamp`、`Longhorn`、`Pgadmin`、`Termix`、`Arr Stack` 等維持僅限 **內網 / NetBird VPN** 存取。
3. **NPM `Cache Assets`**：動態 Web App（如 `Jellyfin`、`Termix`）一律關閉 `Cache Assets`，避免升級後殘留舊版 JS 或快取錯誤頁。

---

## 2. 群組與權限設計（方案 A）

- **`authentik Admins` / `operator` 群組**：管理員專用，可登入 `Homepage`（`home.homelab.example.com`）與所有授權外網服務。
- **`family` 群組**：僅授權 **`Immich`** 與 **`Nextcloud`**；家人登入 `https://authentik.homelab.example.com` 後，直接從 **Authentik My Applications Portal** 選用，無法存取 `home.homelab.example.com` 或其他服務。

---

## 3. 已開放外網服務與驗證清冊

| 服務 | 外網域名 | Authentik 驗證方式 | 授權群組 | 實測驗證狀態 | 關鍵設定備忘 |
|---|---|---|---|---|---|
| **Authentik** | `authentik.homelab.example.com` | SSO 核心入口 | All (Portal 依權限顯示) | 外網 `302` 進登入頁 ✅ | Tunnel 需開 `Match SNI to host` |
| **Homepage** | `home.homelab.example.com` | Proxy Forward Auth (`Homepage-Proxy`) | `operator` | 外網 `302` 驗 Authentik / 內網 `200` 免登 ✅ | NPM 以 `$http_cf_connecting_ip = ""` 區分內外網 |
| **Immich** | `immich.homelab.example.com` | Forward Auth (`Immich-Proxy`) + 原生 OIDC (`Immich-OIDC`) | `operator` + `family` | 外網網頁 `302` / `/api/server/ping` `200` / 內網 `200` ✅ | 放行 `/api/` 與 `/.well-known/` 供手機 App 自動備份；Redirect 含 `app.immich:///oauth-callback` |
| **Nextcloud** | `nextcloud.homelab.example.com` | Forward Auth (`Nextcloud-Proxy`) + OIDC (`user_oidc 8.13.0`) | `operator` + `family` | 外網網頁 `302` / `/remote.php/dav/` `401` / 內網 `302 /login` ✅ | 放行 `/remote.php`、`/ocs/`、`/.well-known/`、`/apps/user_oidc/`；`allow_local_remote_servers=true`、`allow_multiple_user_backends=0`；逃生 `/login?direct=1` |
| **Docmost** | `docmost.homelab.example.com` | Proxy Forward Auth (`Docmost-Proxy`) | `operator` | 外網 `302` 驗 Authentik / 內網 `200` 免登 ✅ | 免費社群版無 OIDC，改用 Forward Auth |
| **AFFiNE** | `affine.homelab.example.com` | Forward Auth (`AFFiNE-Proxy`) + 原生 OIDC (`AFFiNE-OIDC`) | `operator` | 外網 `302` / 內網 `200` / GraphQL `["OIDC"]` ✅ | 需設 `allowPrivateNetwork: true` 與自訂 `OIDC Email Verified` Scope Mapping (`email_verified: True`) |
| **Jellyfin** | `jellyfin.homelab.example.com` | Forward Auth (`Jellyfin-Proxy`) + OIDC (`SSO Authentication 5.1.1`) | `operator` | 外網網頁 `302` / `/System/Info/Public` 通 / 內網 `302 web/` ✅ | 放行手機/TV App 與串流路徑，並設 `proxy_buffering off;` |

---

## 4. 高可用與備份配置

### 4.1 Cloudflare Tunnel 雙活備援（3 節點同時在線）
- **主 LXC**：`CT 116` on `pve`（`cloudflare/cloudflared:latest`，已升級至 `2026.12.0`）。
- **k3s 備援**：Namespace `cloudflared`（[argocd/apps/cloudflared.yaml](../argocd/apps/cloudflared.yaml)，ArgoCD `Synced Healthy`），`replicas: 2` 優先分散於 `k3s-worker3`（`pve1`）與 `k3s-worker4`（`pve2`），Token 以 `kubeseal` 加密於 `cloudflared-secret-sealed.yaml`。

### 4.2 Authentik（`CT 112` on `pve2`）加固與備份
- **規格與版本**：`4096 MB` RAM（由 `2048 MB` 擴容）、`2 Cores`、儲存於 `ceph-pool`（Proxmox HA `started`）、版本 `ghcr.io/goauthentik/server:2026.11.1`。
- **升級注意**：Authentik 不允許跳過大版本，需依序逐步升級（如 `2026.5.8` → `2026.8.7` → `2026.11.0`）。
- **雙層每日備份**：
  1. **PostgreSQL 邏輯備份（`02:50`）**：`/etc/cron.d/authentik-pg-backup` 每日匯出至 `/root/backups/authentik-db-YYYY-MM-DD.sql.gz`（保留 7 天）。
  2. **Proxmox 線上快照（`03:00`）**：`/etc/pve/jobs.cfg` 排程 `authentik-daily`（`vzdump --mode snapshot --compress zstd --storage local`，保留最近 3 份 `keep-last=3`）。

### 4.3 其他已執行維護
- **Termix（`CT 117` on `pve2`）**：已備份 `termix-data` 至 `/root/termix-data-backup-2026-12-15.tar.gz`，映像檔由 `ghcr.io/lukegus/termix:release-2.9.1` 升級為 `ghcr.io/termix-ssh/termix:latest`（`v26.12.1`），並關閉 NPM `Cache Assets`。
