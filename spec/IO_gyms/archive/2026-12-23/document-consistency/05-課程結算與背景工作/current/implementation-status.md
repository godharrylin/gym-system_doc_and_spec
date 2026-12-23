# 05-課程結算與背景工作｜現況

階段 08 的 SQL 結算排程與模板共用最小換場間隔。相鄰上限為 10 分鐘。

2026-12-21 [改版階段 06](../../implement_plan/06-settlement-processing.md) 進行中。相鄰 B 排在下課當下，其他 B 維持下課加 10 分鐘後。僅前者含排定時間。異動課表時重排未開始的前堂 B。已確認出席、前堂正常等待者可檢查獨立額度或取得續票所需的個人 B 編號。門禁請求尚未自動執行個人 B。背景服務設定未變。[改版前狀態](../../archive/2026-12-21/06-pre-settlement/implementation-status.md)

[跨功能規則](../../current/README.md) · [改版進度](../../implement_plan/README.md) · [歷史驗證紀錄](../../archive/2026-12-21/05-課程結算與背景工作/current/implementation-status.md)

## 2026-12-18 補充：場次資料異常的 job 隔離（本機實作，未部署）

- Coordinator 遇到場次缺失或開始／結束快照不符時，將持有租約的 job 以 `SESSION_MISSING`／`SESSION_SNAPSHOT_MISMATCH` 持久化為 `NeedsReview`，保存 job、場次、phase 及兩組時間（場次缺失時只保存 job 時間），清除租約並繼續同一 tick 的其他 job。沒有自動覆寫場次、出席、item 或票券。其他未辨識例外仍依原處理方式回滾並記錄錯誤。
- 進場準備遇到該場次的 job 資料異常時回覆 `CLASS_SESSION_REVIEW` 與「場次資料待維運處理」；學生出席紀錄在 item 尚未完成／尚不存在時，也顯示 job 層級的待處理原因，已完成／已略過 item 的歷史結果不被覆蓋。
- 新增唯讀維運查詢 `doc/spec/recover/06-class-processing-job-integrity-readonly.sql`，可列出沒有 item 的 job 異常；日誌每次隔離時以結構化欄位記錄一次。尚無獨立告警推送或 job 層級 Admin 介面。
- job 初始化階段遇到既有錯誤政策認定的暫時性 SQL 錯誤時，先回滾原交易；若可重新取得鎖，將該 job 設為 `Failed` 並排定至少 60 秒後重試，再繼續其他 job。若整個 tick 失敗（例如資料庫不可寫），背景服務逐次延長等待，最多 60 秒。沒有把 job 一般處理次數誤當成連續技術故障次數，也沒有改動 item 的三次／十五秒規則。新 Coordinator 單元案例累計 2／2 通過。
- 尚無獨立告警推送；可由結構化日誌與唯讀 SQL 查詢定位 job。受控恢復仍須按第六階段規則查證，不能因 job 轉 `NeedsReview` 就視為事件結案。

以下保留 2026-10-25 的歷史狀態與當時驗證紀錄，不將其視為上述新改動的驗收結果。

更新日期：2026-10-25。狀態：B 結算核心及 A／B 串接已實作，本機指定範圍驗證通過；時間精度阻擋已解除。ClassProcessing 仍未啟用，未完成真實設備／現場驗收；第六階段人工入口不在此處宣告完成。

## 已實作與已驗證範圍

- 新增共用 ClassSettlementService 與 SQL 核銷 repository：固定出席／原票券／占用核對，堂票扣 1 堂、核銷、Consumed 關聯；月票不寫零堂數核銷。
- Coordinator 接入 B：工作依到期順序處理，每學生獨立交易；B 不啟用下一張票，耗盡業務時間為本堂結束。
- 在執行前持久化 Running 與嘗試次數；暫時錯誤最多 3 次，重試至少間隔 15 秒；等待前置工作不耗用技術重試次數。跨日未完成工作轉人工。
- 程式依出席關聯及核銷紀錄防重。2026-12-21 本機 GymDB [改版階段 04](../../implement_plan/04-database-deployment.md) 已新增 reinstates_reverse_sn、三個篩選唯一索引及 CK_usage_course_action。
- 2026-12-21 [改版階段 05](../../implement_plan/05-settlement-idempotency.md) 已支援多筆歷史。原扣及人工恢復扣 1，沖銷退 1。合法歷史沿用既有結果，矛盾轉人工。個人 B 可獨立處理到期 Pending，不接手 Running。指定 SQL 測試 60 筆通過。尚未串接進場補結算或新增人工重扣入口。[改版前狀態](../../archive/2026-12-21/05-pre-settlement/implementation-status.md)
- 進場回覆區分上一堂處理中、待確認及尚未結算；前端顯示處理中提示，沿用明確 API 結果後清空電話、結束 loading，不新增結算輪詢或自動重送。
- 已完成核銷表 5 欄 ALTER 部署，另經使用者確認以 SQL 03 將 usage_dt／recorded_at 轉為 datetime2(3)。提交前後核對原 1 筆資料在毫秒精度下不變，其他欄位／索引／約束不變，沒有重建或回填。既有 JSON 與 ClassProcessing 啟用設定未修改。
- 新增局部 ClassProcessingSqlParameters：工作查詢／租約／嘗試時間、核銷業務／實際時間參數明確以 DbType.DateTime2 傳送；不調整全域 Dapper 型別映射及 JSON handler。

超過回場期限後才結算。個人 B 依已固定原票扣堂，月票不寫零堂數核銷。尚未完成的部署與實機項目見[獨立議題](../../implement_plan/other/README.md)。
