# Homelab 備份排程與機制說明

> **最後更新與驗證：** 2026-12-17  
> **涵蓋範圍：** Proxmox VE 叢集（`pve`、`pve1`、`pve2`）全部 12 台 LXC 容器、雙機 OPNsense 防火牆 VM，以及應用層資料庫邏輯備份。

---

## 1. Proxmox 定時備份排程總表（`/etc/pve/jobs.cfg`）

所有排程均採用 **`mode: snapshot`**（不停機線上快照）與 **`compress: zstd`**，依主機與服務重要度錯開執行時間，避免同時佔滿 Ceph I/O 或磁碟空間。

| 排程 ID | 頻率 / 時間 | 對象 VMID（服務名稱） | 所在節點 | 目標儲存 | 保留策略 |
|---|---|---|---|---|---|
| `authentik-daily` | 每日 `03:00` | `112`（`authentik`） | `pve2` | `local (pve2)` | `keep-last=3` |
| `npm-daily` | 每日 `03:15` | `115`（`npm`） | `pve` | `local (pve)` | `keep-last=3` |
| `lxc-pve2-daily` | 每日 `03:30` | `111`（`vaultwarden`）、`114`（`netbird`）、`117`（`termix`） | `pve2` | `local (pve2)` | `keep-last=2` |
| `lxc-pve-daily` | 每日 `03:50` | `100`（`pihole`）、`113`（`nebula`）、`116`（`cloudflared`）、`118`（`hermes`）、`119`（`monitoring`） | `pve` | `local (pve)` | `keep-last=2` |
| `lxc-pihole-daily` | 每日 `04:15` | `108`（`pihole` @`pve1`）、`110`（`pihole` @`pve2`） | `pve1` / `pve2` | `local` | `keep-last=2` |
| `opnsense-weekly` | 每週日 `04:30` | `300`（`OPNsense-01` @`pve1`）、`301`（`OPNsense-02` @`pve2`） | `pve1` / `pve2` | `local` | `keep-last=2` |

---

## 2. 備份機制說明

### 2.1 Proxmox `vzdump --mode snapshot` 運作原理
- **LXC（`ceph-pool`）**：備份開始時會短暫凍結容器檔案系統、建立 Ceph RBD 暫時快照后立即解凍（服務不中斷），再將檔案壓縮打包為 `.tar.zst`，完成後自動清除暫時快照。
- **VM（`OPNsense-01/02`）**：透過 QEMU Guest Agent 執行 `fs-freeze` → 啟動 QMP 備份 → `fs-thaw`，將 32 GB 虛擬磁碟壓縮為 `.vma.zst`（僅佔約 `2.6–2.9 GB`）。
- **Backup vs Snapshot 分頁差異**：
  - **`Backup` 分頁（`vzdump` 產物）**：獨立壓縮檔（`.tar.zst` / `.vma.zst`），即使整台 CT/VM 被誤刪或 Ceph 異常仍可還原，適合長期自動輪替。
  - **`Snapshots` 分頁（`pct/qm snapshot`）**：綁定在原磁碟上的即時快照，適合升級/改設定前秒級回滾（Rollback），不建議長期累積。

### 2.2 Authentik 雙層備份（`CT 112`）
為了確保 PostgreSQL 資料庫在 SQL 層的 100% 一致性，Authentik 額外配置了「先邏輯匯出、再整機快照」的雙重保護：
1. **每日 `02:50` SQL 邏輯匯出**：`/etc/cron.d/authentik-pg-backup` 執行 `pg_dump | gzip` 存至 `/root/backups/authentik-db-YYYY-MM-DD.sql.gz`（保留 7 天）。
2. **每日 `03:00` Proxmox 整機快照**：`authentik-daily` 會把整台 `CT 112` 連同剛產出的 `/root/backups/` SQL 檔一起打包進 `vzdump`。

### 2.3 未納入 Proxmox `local` 排程的 VM 說明
- **`k3s-worker1–4`（VM `201, 202, 206, 207`，各 `250 GB`）**：各節點 `local` 僅有約 `66–74 GB` 可用空間，不適合存放 250 GB 級別的 VM 映像；叢集應用設定均已 GitOps 化（ArgoCD + `SealedSecrets`），持久資料由 **Longhorn（定期備份至 Garage S3）** 與 **TrueNAS NFS** 保護。
- **`k3s-master1–3`（VM `200, 208, 209`）**：已具備 3 節點 embedded etcd HA。

---

## 3. 已執行的基準備份紀錄

| 對象 | 備份檔路徑（於對應節點 `local`） | 檔案大小 |
|---|---|---|
| `CT 112`（`authentik`） | `/var/lib/vz/dump/vzdump-lxc-112-2026_12_15-01_07_00.tar.zst` | `2.11 GB` |
| `CT 115`（`npm`） | `/var/lib/vz/dump/vzdump-lxc-115-2026_12_17-00_39_09.tar.zst` | `2.11 GB` |
| `VM 300`（`OPNsense-01`） | `/var/lib/vz/dump/vzdump-qemu-300-2026_12_17-01_11_49.vma.zst` | `2.92 GB` |
| `VM 301`（`OPNsense-02`） | `/var/lib/vz/dump/vzdump-qemu-301-2026_12_17-01_12_16.vma.zst` | `2.66 GB` |

*(另：`CT 117` Termix 升級前於容器內保留 `/root/termix-data-backup-2026-12-15.tar.gz`，約 `23 MB`。)*

---

## 4. 查看與還原方式
1. **查看備份檔**：在 Proxmox WebUI 點選 **`<節點名稱>` → `local (<節點>)` → `Backups`**，或點選 **`<CT/VM>` → `Backup`**（右上角 Storage 選該節點的 `local`）。
2. **還原**：選取對應 `.tar.zst` / `.vma.zst` 檔案 → 點擊 **`Restore`**。
3. **後續異地備援建議**：目前備份皆存於各 PVE 節點的本機 `local` 磁碟；未來若將 TrueNAS NFS 掛載進 Proxmox 作為共享 Backup Storage，只需將 `/etc/pve/jobs.cfg` 裡的 `storage` 改為該 TrueNAS Storage，即可達成跨主機異地存放。
