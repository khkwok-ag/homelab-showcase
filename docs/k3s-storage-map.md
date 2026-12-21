# k3s 應用儲存掛載地圖與架構優化評估

> **盤點與更新日期：** 2026-12-17  
> **範圍：** k3s 叢集全部應用（`kubernetes/` Manifests 與即時 `PV` / `PVC` / `StorageClass` / `NFSv4` 掛載驗證）

---

## 1. 儲存拓樸關聯圖（Apps ↔ PVCs ↔ Storage Backends）

```mermaid
flowchart LR
  subgraph K3S["k3s 叢集應用 (Namespaces)"]
    AF["affine<br/>(App + PG18 + Redis)"]
    DC["docmost<br/>(App + PG18 + Redis)"]
    IM["immich<br/>(Server + PG14)"]
    NC["nextcloud<br/>(App + MariaDB + Redis)"]
    PL["paperless<br/>(Web + PG17 + Redis)"]
    PW["piwigo<br/>(App + MariaDB)"]
    LR["lanraragi"]
    ST["stash"]
    ARR["arr-stack<br/>(Jellyfin / *arr / qBit)"]
    DEV["code-server / pgadmin / redis"]
    HP["homepage"]
  end

  subgraph LH_RET["Longhorn (Retain · 含已補設 Retain 的 PV)"]
    LH_DB["Databases<br/>affine-pg · docmost-pg · immich-pg<br/>mariadb-data · paperless-db · piwigo-db"]
    LH_CFG["App Configs & Data<br/>*arr configs · jellyfin-config · code-server · docmost-storage<br/>paperless data/media · stash-config · lanraragi db/thumb · redis"]
  end

  subgraph TNAS["TrueNAS 10G NFS (10.20.40.10 · VLAN 40 · Retain)"]
    NFS_PUB["/mnt/Pool1/data/...<br/>• arr-stack/media-pv<br/>• immich/immich-2/library & albums<br/>• nextcloud<br/>• piwigo-gallery<br/>• homepage-images (RO)"]
    NFS_PRIV["/mnt/Pool1/data1000/confidential/...<br/>• arr-stack/confidential-pv<br/>• lanraragi/lanraragi-content<br/>• _av (stash)"]
  end

  AF & DC & IM & NC & PL & PW --> LH_DB
  AF & DC & PL & LR & ST & ARR & DEV --> LH_CFG
  ARR & IM & NC & PW & HP --> NFS_PUB
  ARR & LR & ST --> NFS_PRIV
```

---

## 2. 完整應用與掛載點清冊

### 2.1 Longhorn 區塊儲存（Configs & Databases）

| Namespace | PVC 名稱 | 容量 | StorageClass / Reclaim | 對應應用 / 用途 | 風險備註 |
|---|---|---|---|---|---|
| `affine` | `affine-postgres-pvc` (`restore-affine-pg-v2`) | `5Gi` | `longhorn-retain` (`Retain`) | PostgreSQL 18 | ✅ 已設 `appArmorProfile: Unconfined` |
| `affine` | `affine-storage-pvc` / `affine-config-pvc` / `affine-redis-pvc` | `5Gi` / `1Gi` / `2Gi` | `longhorn-retain` (`Retain`) | AFFiNE 檔案、設定、Redis | ✅ 正常 |
| `docmost` | `docmost-postgres-pvc` (`restore-docmost-pg-v2`) | `5Gi` | `longhorn-retain` (`Retain`) | PostgreSQL 18 | ✅ 已設 `appArmorProfile: Unconfined` |
| `docmost` | `docmost-storage-pvc` / `docmost-redis-pvc` | `10Gi` / `1Gi` | `longhorn-retain` (`Retain`) | Docmost 附件、Redis | ✅ 正常 |
| `immich` | `immich-postgres-pvc` (`restore-immich-pg`) | `10Gi` | `longhorn-retain` (`Retain`) | PostgreSQL 14 (`vectorchord`) | ✅ 已設 `appArmorProfile: Unconfined` |
| `nextcloud` | `mariadb-data` / `nextcloud-apps-data` | `20Gi` / `15Gi` | `longhorn-retain` (`Retain`) | MariaDB 11.4 / Nextcloud Apps | ✅ 已補 `appArmorProfile: Unconfined` |
| `paperless` | `paperless-db-data-pvc` / `data` / `media` / `export` / `redis` | `10Gi`×4 / `1Gi` | `longhorn-retain` (`Retain`) | Paperless PG17 + 文件 + Redis | ✅ `paperless-db` 已補 `appArmorProfile: Unconfined`（版本 `2.15` 待規劃升級） |
| `piwigo` | `piwigo-mariadb-data-pvc` / `piwigo-config-pvc` | `5Gi` / `1Gi` | `longhorn-retain` (`Retain`) | Piwigo MariaDB + 設定 | ✅ 已補 `appArmorProfile: Unconfined` |
| `lanraragi` | `lanraragi-database-pvc` / `thumbnails` | `5Gi` / `5Gi` | `longhorn-retain` (`Retain`) | Redis DB / 縮圖快取 | ✅ 正常 |
| `stash` | `stash-config-pvc` | `10Gi` | `longhorn-retain` (`Retain`) | Stash SQLite / Metadata | ✅ 正常 |
| `arr-stack` | `prowlarr/sonarr/radarr/lidarr/bazarr/qbit/whisparr-config-pvc` | `1Gi` ×7 | `longhorn-retain` (`Retain`) | `*arr` 與 qBittorrent 設定 | ✅ 正常 |
| `arr-stack` | `jellyfin-config-pvc` | `5Gi` | `longhorn` (**已改 `Retain`**) | Jellyfin 資料庫與設定 | ✅ PV 已改 `Retain` |
| `arr-stack` | `jellyseerr-config-pvc` / `navidrome-data-pvc` | `1Gi` / `2Gi` | `longhorn-retain` (`Retain`) | Seerr (原 Jellyseerr) / Navidrome 設定與資料庫 | ✅ 正常 |
| `arr-stack` | `pinchflat-config-pvc` | `2Gi` | `longhorn-retain` (`Retain`) | Pinchflat 設定與資料庫 | ✅ 正常 |
| `open-webui` | `open-webui-data-pvc` | `5Gi` | `longhorn-retain` (`Retain`) | Open WebUI 對話紀錄與設定 | ✅ 已設 `appArmorProfile: Unconfined` |
| `homebox` | `homebox-data-pvc` | `2Gi` | `longhorn-retain` (`Retain`) | Homebox 家居物品資料庫與附件 | ✅ 正常 |
| `memos` | `memos-data-pvc` | `2Gi` | `longhorn-retain` (`Retain`) | Memos 筆記資料庫與附件 | ✅ 正常 |
| `infisical` | `data-infisical-postgres-0` | `5Gi` | `longhorn-retain` (`Retain`) | Infisical PostgreSQL 16 | ✅ 已設 `appArmorProfile: Unconfined` |
| `myhomelab-inventory` | `myhomelab-inventory-pvc` | `2Gi` | `longhorn-retain` (`Retain`) | Homelab Inventory SQLite 資料庫 | ✅ 正常 |
| `code-server` | `code-server-pvc` | `20Gi` | `longhorn-retain` (`Retain`) | VSCode 工作區 | ✅ 正常 |
| `postgres` | `pgadmin-pvc` | `1Gi` | `longhorn-retain` (`Retain`) | pgAdmin 設定 | ✅ 正常 |
| `redis` | `redis-data-redis-master-0` / `redisinsight-pv-claim` | `8Gi` / `2Gi` | `longhorn` (**已改 `Retain`**) | 共用 Redis / RedisInsight | ✅ PV 已改 `Retain` |

---

### 2.2 TrueNAS 10G NFS 掛載（`10.20.40.10` · 全部為靜態 `Retain` PV）

| TrueNAS 路徑 | PV 名稱 | PVC（Namespace） | 掛載 Pod 與用途 |
|---|---|---|---|
| `/mnt/Pool1/data/arr-stack/media-pv` | `nas-media-pv` | `media-pvc` (`arr-stack`) | `Jellyfin` / `Navidrome` (RO) / `Pinchflat` (`subPath: youtube`) / `Sonarr` / `Radarr` / `Lidarr` / `Bazarr` / `qBittorrent` |
| `/mnt/Pool1/data/immich/immich-2/library` | `immich-upload-pv` | `immich-upload-pvc` (`immich`) | `immich-server` 上傳庫 |
| `/mnt/Pool1/data/immich/albums` | `immich-photos-pv` | `immich-photos-pvc` (`immich`) | `immich-server` 外部相簿 |
| `/mnt/Pool1/data/nextcloud` | `nextcloud-data-pv` | `nextcloud-data-pvc` (`nextcloud`) | `nextcloud` 用戶資料 (`/mnt/ncdata`) |
| `/mnt/Pool1/data/piwigo-gallery` | `piwigo-gallery-pv` | `piwigo-gallery-pvc` (`piwigo`) | `piwigo` 相簿圖庫 |
| `/mnt/Pool1/data/homepage-images` | *(Inline NFS RO)* | — (`homepage`) | `homepage` 靜態背景與 Logo (`/app/public/images`) |
| `/mnt/Pool1/data1000/confidential/arr-stack/confidential-pv` | `nas-confidential-pv` | `confidential-pvc` (`arr-stack`) | `Whisparr` / `qBittorrent` 私密下載 |
| `/mnt/Pool1/data1000/confidential/lanraragi/lanraragi-content` | `lanraragi-content` | `lanraragi-content-pvc` (`lanraragi`) | `lanraragi` 漫畫檔案庫 |
| `/mnt/Pool1/data1000/confidential/_av` | `stash-content` | `stash-content-pvc` (`stash`) | `stash` 影片庫 |

---

## 3. 設計審查與優化建議（Enhancements）

### P0 — 資料安全與叢集整潔（**已全部完成 ✅**）
1. **消除雙 `(default)` StorageClass** ✅：已取消 `local-path` 的預設標籤，僅保留 `longhorn (default)`。
2. **剩餘 `longhorn` PV 保護升級為 `Retain`** ✅：`jellyfin-config-pvc`、`redis-data-redis-master-0`、`redisinsight-pv-claim` 底層 PV 均已改為 `Retain`。
3. **清理孤兒 PV / 殘留 PVC** ✅：已清理 `immich/postgres-data-immich-postgres-0` 與全部 10 個 `Released` 孤兒 PV（`kubectl get pv | grep Released` = `NONE`）。

### P1 — Ubuntu 26.04 AppArmor 穩定性補齊（**已完成 Manifest 更新 ✅**）
- 已補上 `securityContext.appArmorProfile.type: Unconfined`：
  - `nextcloud/03-nextcloud-mariadb.yaml`
  - `paperless-ngx/04-paperless-db.yaml`
  - `piwigo/03-piwigo-mariadb.yaml`

### P1 — TrueNAS NFS 掛載點實測與設計評估（**全數有效 ✅**）
已進入所有掛載 TrueNAS 的 Pod（`immich`、`nextcloud`、`piwigo`、`lanraragi`、`stash`、`arr-stack`、`homepage`）實測 `df -hT`：
- **設計完全符合最佳實踐**：所有資料庫（PostgreSQL / MariaDB / SQLite / Redis）皆放在 **Longhorn `ext4` 區塊儲存**（無任何 DB 放 NFS 導致鎖死或損毀的風險），所有大容量媒體／相簿／檔案皆放在 **TrueNAS 10G `nfs4`（VLAN 40）**。
- **`arr-stack` Hardlink 正常**：`Sonarr`/`Radarr`/`Lidarr`/`qBittorrent` 共用同一個 `nas-media-pv` Export（`/media`），支援 Atomic Move / Hardlink。

### P1 — TrueNAS NFS 掛載點整合建議（Consolidation）
- **保留 `Pool1/data` 與 `Pool1/data1000/confidential` 雙資料集隔離**：這樣的權限、加密與快照切分是正確設計，不需合併成單一掛載。
- **可整合項目 1（消除重複跨 Export 搬移）**：
  - 目前 `Whisparr` 寫入 `/mnt/Pool1/data1000/confidential/arr-stack/confidential-pv`，而 `Stash` 讀 `/mnt/Pool1/data1000/confidential/_av`；因為是兩個不同的 NFS Export，檔案移動會變成「完整複製 + 刪除」而無法用 Hardlink / Atomic Rename。若讓 `Whisparr` 與 `Stash` 共用同一個 Export（例如都在 `data1000/confidential` 下分 `downloads/` 與 `_av/` 子目錄），匯入速度會變為秒級且不雙倍佔用 I/O。
- **可整合項目 2（清理未使用的 Provisioner / StorageClass — 已完成 ✅）**：
  - 已確認無任何 PVC/PV 或 Provisioner Pod 使用後，移除 4 個未用的 `truenas-*` StorageClass，目前僅保留 `local-path`、`longhorn (default)`、`longhorn-retain`、`longhorn-static`。
- **可整合項目 3（掛載 TrueNAS 作為 Proxmox Backup Storage）**：
  - 建議在 TrueNAS `Pool1` 開一個專用 Dataset（例如 `/mnt/Pool1/proxmox-backup`）掛進 Proxmox，讓 [backup-schedule.md](backup-schedule.md) 的備份從「PVE 本機 `local`」升級成「TrueNAS 異地保存」。

### P2 — 映像檔版本與更新治理
- `paperless-ngx` 目前鎖在 `2.15`（最新已達 `v3.6.0`），建議先對 `paperless-db-data-pvc` 做 Longhorn Snapshot 後規劃升級。
- 對外服務（`docmost/docmost:latest`、`affine:stable`）建議未來改為明確版本標籤，搭配手動／可控升級，避免重啟 Pod 時不可預期地跳版本。
