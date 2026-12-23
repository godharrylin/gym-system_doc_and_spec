# 04 GymDB 部署

[進度與前置階段](README.md) · [現行規則](../current/README.md)

確認獨立測試庫及目標環境、備份、維護時段，再驗證預覽。

## 1. 資料庫準備

1. 在獨立測試庫複製目標結構，逐庫核對 13 個既有欄位、索引、CHECK、權限、連線 SET 選項及寫入端。檢查重複出席核銷、無法辨識的動作、既有 Reverse 與孤立連結。有異常停止，保留資料供人工核查。
1. [正向腳本](../06-人工操作與異常處理/sql/02-ticket-usage-guards.sql) 限 GymDB、獨立連線。預設 @Apply = 0，在交易內實際執行 DDL 再回滾，會取得表級排他鎖，須安排維護時段。其他庫需獨立核對目標名稱。重複套用或部分部署時停止。
1. 確認備份與回復方式，暫停寫入及背景工作。驗證預覽後，部署版本才設 @Apply = 1。新連線核對原資料列數、欄位值、三個唯一索引的鍵與篩選條件、CHECK 已啟用且受信任。確認應用程式連線能寫入，更新 Database.md 與部署紀錄後恢復寫入。
1. [回復腳本](../06-人工操作與異常處理/sql/02-ticket-usage-guards.rollback.sql) 同樣預設回滾。僅限尚未產生更正歷史、已停寫並核對定義與相依性時使用。已有更正時停用人工入口、保留結構與歷史，採相容版本修復。兩支腳本都不回填或清除核銷。

## 部署與驗證門檻

- 各目標庫先核對結構、索引、重複原扣、重複引用、缺關聯及既有人工紀錄。有疑義停止，不自動清除。先加可空欄位，再驗證資料及部署約束與相容讀取程式，所有寫入端更新後才開放人工更正。若回退先停更正入口，已有歷史時保留欄位和關聯，不直接移除或回退至只認單筆的讀取邏輯。

## 執行紀錄

目前環境狀態以[部署表](../current/deployment-status.md)為準。本機階段 04 已部署；測試機於 2026-12-22 僅確認新增 reinstates_reverse_sn，不能因此將測試機階段 04 整體標為完成。三個防重唯一索引在該次查核尚缺。

### 2026-12-21 本機部署完成

- 已確認維護時段。重查無其他使用者連線、無 Running 工作。未強制斷線，未變更服務開關。僅套用 LAPTOP-GBB0UO0C 的 GymDB。
- COPY_ONLY 完整備份含 CHECKSUM，RESTORE VERIFYONLY WITH CHECKSUM 通過，未實際還原。檔案 `C:\Program Files\Microsoft SQL Server\MSSQL16.MSSQLSERVER\MSSQL\Backup\GymDB_IO04_369E7C67-15C7-49E4-A75D-65B72343B765.bak`。
- 正向腳本 SHA-256 `BF98D0D9FE620D86F595F1AB1A8015A0F32880E0C8C1861D81C37076DACB69BE`。執行版本加上主機、連線、工作及原資料檢查。預覽回滾後再以 @Apply = 1 提交，檔案仍預設預覽。兩次皆保留 1 列。
- 新連線確認新增可空 int、三個唯一索引的鍵及篩選條件，CHECK 啟用且受信任。原 13 欄按 usage_sn 排序含 NULL 的 JSON SHA-256 前後一致，新欄為 NULL。專案 SqlClient 零列 INSERT 後回滾並再核對通過。實際寫入測試只在隔離庫進行。未執行端到端、並行或設備驗收。
- [部署前快照](../archive/2026-12-21/04-pre-deployment/README.md)。下列為部署前紀錄。

### 2026-12-21 本機部署前查核

- LAPTOP-GBB0UO0C 的 GymDB 為 ONLINE、MULTI_USER，相容層級 160。核銷表 13 欄、僅主鍵索引，無 CHECK 或重扣欄。唯一舊列的 attendance_sn、usage_action、reversed_usage_sn 皆空。查核帳號具 ALTER 權限，未見執行中的課程工作或其他使用者連線，僅代表查詢當下。
- 以 API Debug 輸出的 Microsoft.Data.SqlClient 和 Windows 整合驗證連線，確認 ANSI_WARNINGS、ANSI_NULLS、QUOTED_IDENTIFIER、ANSI_PADDING、CONCAT_NULL_YIELDS_NULL 開啟，NUMERIC_ROUNDABORT 關閉。應用寫入點為 SqlClassSettlementRepository.DebitAsync。
- 在本機獨立隨機命名測試庫，從目標核銷表複製空結構、重建主鍵及核對 identity。只使用合成資料，腳本在記憶體調整庫名與套用旗標。預覽回滾、正向套用、新 SqlClient 連線沿用應用寫入欄位、拒絕重複部署、回復再套用、合法沖銷與重扣、三種唯一鍵拒絕、非法 Reverse 拒絕及含更正歷史拒絕回復全部通過，程序 exit code 0。演練庫已移除。未執行實際 API 或並行驗收。
- 本機最近可查完整備份日期為 2026-08-27。維護時段確認後先停寫並重查連線、工作、資料與結構，建立新的 COPY_ONLY 完整備份並 VERIFYONLY，確認回復路徑後再進行目標庫預覽。遇到其他連線先暫停，不強制中斷。尚未對 GymDB 執行 DDL。
