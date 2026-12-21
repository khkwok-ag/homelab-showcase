# Homelab App Wishlist

計劃日後部署至 k3s 叢集的個人實用服務清單（可用 `deploy-k3s-app` skill 依序部署，MetalLB 下一個可用 IP 為 `10.20.20.161`）：

| # | App | 用途 | 建議整合 / 備註 | 狀態 |
|---|---|---|---|---|
| 1 | **Seerr** (原 Jellyseerr) | 電影／劇集搜尋與一鍵 Request | 串接現有 `Jellyfin`、`Sonarr`、`Radarr`（`10.20.20.153` / `seerr.homelab.example.com`） | [x] 已部署 |
| 2 | **Navidrome** | 自架音樂串流平台（Subsonic 相容） | 串接現有 `Lidarr` 音樂庫（`10.20.20.154` / `navidrome.homelab.example.com`） | [x] 已部署 |
| 3 | **Pinchflat** | 自動訂閱下載 YouTube 頻道 | 下載後匯入 `Jellyfin` 觀看（`10.20.20.159` / `pinchflat.homelab.example.com`，下載至 `media-pvc` 的 `youtube/`） | [x] 已部署 |
| 4 | **Stirling-PDF** | 全功能 PDF 工具箱（合併/壓縮/OCR/加密） | 配合 `Paperless-ngx` 使用，無狀態免 DB（`10.20.20.160` / `pdf.homelab.example.com`） | [x] 已部署 |
| 5 | **Actual Budget** | 個人記帳與預算管理 | 輕量持久化（`longhorn-retain`） | [ ] 待部署 |
| 6 | **FreshRSS** | 無演算法 RSS 訂閱閱讀器 | 追蹤新聞 / Blog / YouTube | [ ] 待部署 |
| 7 | **PairDrop** | 跨平台網頁版 AirDrop（區域網／外網互傳） | 無狀態免 DB | [ ] 待部署 |
| 8 | **Open WebUI** | 自架 AI 對話介面（支援外部 API / Ollama / RAG） | 可接現有 API 或本地模型（`10.20.20.155` / `openwebui.homelab.example.com`） | [x] 已部署 |
| 9 | **Homebox** | 家居物品收納位置與保養期管理 | 輕量持久化（`longhorn-retain`，`10.20.20.156` / `homebox.homelab.example.com`） | [x] 已部署 |
| 10 | **Memos** | 閃念筆記／私人速記牆 | 輕量持久化（`longhorn-retain`，`10.20.20.157` / `memos.homelab.example.com`） | [x] 已部署 |
