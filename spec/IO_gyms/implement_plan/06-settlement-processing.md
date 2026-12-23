# 06 下課統一結算及進場補結算

[進度與前置階段](README.md) · [現行規則](../current/README.md)

驗證相鄰與非相鄰 B 的邊界、前堂先提交、接續失敗不重扣。

1. **結算**：調整 ClassSettlementService 的 ReturnUntil 限制與 ClassProcessingCoordinator 的到期判斷，讓背景與進場共用個人 B。同步 SqlClassProcessingRepository、SqlClassAttendanceRepository、SqlScheduleAttendanceSynchronizer 的工作建立、漏建補齊與改課重排。增刪、移動或取消下一堂時，重算受影響前堂尚未執行的 B，避免重開已完成明細。

1. 集中時間判斷。相鄰 B 採 now >= EndAt，其他 B 採 now > EndAt + 10 分鐘，A 採 now > StartAt + 10 分鐘。同步查詢到期、取得租約及結算核心，避免把所有嚴格大於改成大於等於。建立、補建與改課同步共用規則，新增、移動、取消下一堂時重算受影響的未執行前堂 B。部署前比對既有未執行排程，另列調整清單。已結算不得因後續改課重開。

1. **額度檢查**：調整 GetPriorUnsettledAsync 的使用條件，僅放寬可核實的相鄰前堂正常等待。保留更早未結、失敗、待人工及場次異常防線。沿用學生鎖及 CreditReservationService，驗證並行進場、開門失敗釋放與結果不明保留。

依 [01 續票流程](01-business-rules.md) 驗證足額直接進場、最後一堂有排隊票時補結算、無票拒絕及月票不扣堂。

## 排程約束變更

2026-12-21 已確認先備份本機 GymDB 並驗證，再調整 CK_class_processing_job_schedule。A 維持開課加 10 分鐘，B 允許原下課時間或下課加 10 分鐘，由應用程式依相鄰規則選擇。無新增欄位或資料表。

使用獨立連線執行[正向腳本](../05-課程結算與背景工作/sql/04-settlement-schedule.sql)，預設交易回滾，正式執行才將 @Apply 設為 1。部署前列出需要重排的未執行工作，勿變更已結算明細。[回復腳本](../05-課程結算與背景工作/sql/04-settlement-schedule.rollback.sql) 遇到下課即到期的 B 會停止，不覆寫歷史。

## 執行紀錄

### 目前狀態

階段 06 核心已完成，設備及櫃台的同次請求串接於階段 07，跨堂與等待自動驗證於階段 09。以下保留各階段當時的測試範圍，環境部署見[部署表](../current/deployment-status.md)。

2026-12-23 測試機 qwerserver／GymDBTest 已更新 CK_class_processing_job_schedule。先備份並驗證、交易預覽回滾，再正式套用。既有工作內容前後 SHA-256 一致。新 GymApp 連線對待處理 B 工作將 scheduled_at 改為 class_end_at 成功後回滾，原排程恢復。新 CHECK 啟用且受信任，A +10、B +0／+10 通過，A +0、B +5／+11 拒絕。[測試庫專用腳本](../../../../../docs/GymDBTest-schedule-check-migration-20261223.sql)

### 2026-12-21 本機驗證過程

階段 06 收尾驗證完成。本機 CreditReservationSqlTests 共 64 筆通過。新增月票案例分別以背景工作與個人補結算開始前堂 B，取消下一堂後核對原到期時間、回場拒絕及完成次數。建置 0 錯誤、4 個 xUnit2031 警告。

2026-12-21 測試專案建置 0 錯誤、4 個既有 xUnit2031 警告。CreditReservationSqlTests 63 筆通過、無失敗或跳過。讀取本機已部署 CHECK 運算式，驗證 A +10、B +0／+10 合法，A +0、B +5／+11 不合法。

- 已驗證 5／10／11 分鐘間隔、下課前 1 毫秒及下課當下、非相鄰下課加 10 分鐘含邊界、移動及取消下一堂時前堂未開始的工作重排。
- AdjacentSettlementService 在課表及學生鎖內檢查個人 B、前堂出席與可用額度。指定測試分開呼叫資格檢查、個人補結算、續票及強制回滾，確認不重扣。尚未驗收門禁同次請求、真實設備、3 秒等待或 5 分鐘排課介面。這些串接依 07、08、09 執行。
- 前堂 B 尚未開始時，依最新課表重算。一旦背景開始整堂 B，或任一學生的個人 B 已開始處理，全班沿用原結算安排。取消或移動下一堂後，已進入下課結算的前堂關閉自助回場，取物由工作人員協助，已完成的核銷保留。

2026-12-21 本機 LAPTOP-GBB0UO0C／GymDB 已執行 COPY_ONLY 完整備份及 CHECKSUM、RESTORE VERIFYONLY，檔名 GymDB_IO06_44C9BC85-3F2F-424D-B096-AC1F13FB2824.bak。正向預覽回滾、套用、回復預覽回滾及新連線查核通過。約束啟用且受信任。原有 A 完成 2 筆、等待 1 筆，B 共 0 筆，無需重排。當次未實際還原備份。後續實作狀態見本頁目前狀態。
