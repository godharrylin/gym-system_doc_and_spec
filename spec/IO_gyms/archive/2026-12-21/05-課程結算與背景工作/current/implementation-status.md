# 第五階段實作狀態

## 2026-12-18 補充：場次資料異常的 job 隔離（本機實作，未部署）

- Coordinator 遇到場次缺失或開始／結束快照不符時，將持有租約的 job 以 `SESSION_MISSING`／`SESSION_SNAPSHOT_MISMATCH` 持久化為 `NeedsReview`，保存 job、場次、phase 及兩組時間（場次缺失時只保存 job 時間），清除租約並繼續同一 tick 的其他 job。沒有自動覆寫場次、出席、item 或票券。其他未辨識例外仍依原處理方式回滾並記錄錯誤。
- 進場準備遇到該場次的 job 資料異常時回覆 `CLASS_SESSION_REVIEW` 與「場次資料待維運處理」；學生出席紀錄在 item 尚未完成／尚不存在時，也顯示 job 層級的待處理原因，已完成／已略過 item 的歷史結果不被覆蓋。
- 新增唯讀維運查詢 `doc/spec/recover/06-class-processing-job-integrity-readonly.sql`，可列出沒有 item 的 job 異常；日誌每次隔離時以結構化欄位記錄一次。尚無獨立告警推送或 job 層級 Admin 介面。
- API 專案 build 成功，exit code 0、0 錯誤／0 警告；Coordinator 單元案例 2／2 通過。Application 測試專案 build 成功，exit code 0、0 錯誤／1 則既有 xUnit2031 警告；API 測試專案 build 成功，exit code 0、0 錯誤／4 則既有 xUnit2031 警告。新增 SQL 整合案例 2 個：初次未設定 `TEST_DB_CONNECTION` 時 2 跳過；使用 GymDBTest 位址執行時 2 失敗，後續 TCP 1433 檢查確認本執行環境無法連該位址。改用使用者提供、已確認連通的本機 `GymDB` 後，缺失場次隔離與快照不符／門禁提示兩案例各自實際執行，合計 **2／2 通過，0 失敗／0 跳過**。測後唯讀查核：2099-09-06 場次 0、當日 job 0、`TPTEST_` 標記使用者 0；沒有殘留本次測試資料。TRX 日誌分別位於 `C:\Users\HarryLin\AppData\Local\Temp\gym-integrity-f27a65b3135543a18f95d3dddb649f06\missing-session.trx` 與 `C:\Users\HarryLin\AppData\Local\Temp\gym-integrity-ee0e4dbbf5a74b9586da14697f7c3a79\snapshot-mismatch.trx`。此結果驗證的是本機 GymDB，**不代表 NAS GymDBTest 或現場門禁驗收**；未部署 NAS。
- job 初始化階段遇到既有錯誤政策認定的暫時性 SQL 錯誤時，先回滾原交易；若可重新取得鎖，將該 job 設為 `Failed` 並排定至少 60 秒後重試，再繼續其他 job。若整個 tick 失敗（例如資料庫不可寫），背景服務逐次延長等待，最多 60 秒。沒有把 job 一般處理次數誤當成連續技術故障次數，也沒有改動 item 的三次／十五秒規則。新 Coordinator 單元案例累計 2／2 通過。
- 尚無獨立告警推送；可由結構化日誌與唯讀 SQL 查詢定位 job。受控恢復仍須按第六階段規則查證，不能因 job 轉 `NeedsReview` 就視為事件結案。

以下保留 2026-10-25 的歷史狀態與當時驗證紀錄，不將其視為上述新改動的驗收結果。

更新日期：2026-10-25。狀態：B 結算核心及 A／B 串接已實作，本機指定範圍驗證通過；時間精度阻擋已解除。ClassProcessing 仍未啟用，未完成真實設備／現場驗收；第六階段人工入口不在此處宣告完成。

## 已實作與已驗證範圍

- 新增共用 ClassSettlementService 與 SQL 核銷 repository：固定出席／原票券／占用核對，堂票扣 1 堂、核銷、Consumed 關聯；月票不寫零堂數核銷。
- Coordinator 接入 B：工作依到期順序處理，每學生獨立交易；B 不啟用下一張票，耗盡業務時間為本堂結束。
- 在執行前持久化 Running 與嘗試次數；暫時錯誤最多 3 次，重試至少間隔 15 秒；等待前置工作不耗用技術重試次數。跨日未完成工作轉人工。
- 以出席關聯及既有核銷檢查作程式端防重，人工／自動共用核心，未增加扣堂唯一約束、FK、CHECK 或 rowversion。
- 進場回覆區分上一堂處理中、待確認及尚未結算；前端顯示處理中提示，沿用明確 API 結果後清空電話、結束 loading，不新增結算輪詢或自動重送。
- 已完成核銷表 5 欄 ALTER 部署，另經使用者確認以 SQL 03 將 usage_dt／recorded_at 轉為 datetime2(3)。提交前後核對原 1 筆資料在毫秒精度下不變，其他欄位／索引／約束不變，沒有重建或回填。既有 JSON 與 ClassProcessing 啟用設定未修改。
- 新增局部 ClassProcessingSqlParameters：工作查詢／租約／嘗試時間、核銷業務／實際時間參數明確以 DbType.DateTime2 傳送；不調整全域 Dapper 型別映射及 JSON handler。

## 驗證結果

- 相關 Application 單元測試：153／153 通過。首輪有 CS8602 nullable 警告，已局部修正；後續 API／Infrastructure 編譯無錯誤與警告。
- 時間參數修正後：原 43 個 SQL 整合案例全部通過；再補 5 個必要驗收案例後，最終 48／48 通過，無跳過，exit code 0，15.39 秒，編譯 0 錯誤／0 警告。
- 本輪補強：B 單一學生異常不阻止他人完成、過期租約接手且嘗試次數不歸零、同一 tick 先上一堂 B 再下一堂 A 並接續票券（沒有新進場事件）、同日 A／B 都晚跑先確認出席再結算、不明核銷關聯轉人工且不再扣堂。
- 單元測試日誌：`C:\Users\HarryLin\AppData\Local\Temp\gym-credit-reservation-6ee5b03w\test.log`。
- 最終 SQL 測試日誌：`C:\Users\HarryLin\AppData\Local\Temp\gym-credit-reservation-sugcim0h\test.log`；修正後原 43 案例日誌：`C:\Users\HarryLin\AppData\Local\Temp\gym-credit-reservation-7c77wrba\test.log`。先前失敗日誌仍保留於 `C:\Users\HarryLin\AppData\Local\Temp\gym-credit-reservation-p2dywgws\test.log`，不覆寫失敗歷史。
- 測試後唯讀查核：出席、工作、工作明細、占用皆 0 筆；核銷表仍為原有 1 筆，沒有殘留本輪測試資料。
- 前端 npm run typecheck 通過，exit code 0；9／9 gate-devices API 測試通過，無跳過，exit code 0；npm run build 成功，實際建置 exit code 0。
- 前端建置有兩則既有提示：index.css 未在建置時找到，以及 MockData 同時被動態／靜態匯入，不因本次驗證擴大修正。建置摘要 helper 曾因輸出 Unicode 字元失敗；已修正 helper 的 UTF-8 輸出並從原日誌核對建置結果，沒有為此重複 build。
- 前端日誌：typecheck `C:\Users\HarryLin\AppData\Local\Temp\gym-stage-five-frontend-mfaxi5gq\verification.log`；裝置 API 測試 `C:\Users\HarryLin\AppData\Local\Temp\gym-stage-five-frontend-kvpf0op5\verification.log`；build `C:\Users\HarryLin\AppData\Local\Temp\gym-stage-five-frontend-r6dhtux5\verification.log`。
- 上述 API 測試不等於瀏覽器畫面或實際設備驗收；ClassProcessing 保持未啟用，未自行啟動後端或呼叫真實控制器。

## 已解除阻擋：SQL 時間參數精度

- 6 個失敗案例均預期在下課＋10 分鐘再過 1 毫秒時，Coordinator 取得 1 個 B 工作，實際取得 0 個。
- 同一輪核心並行結算、處理中拒絕開門、跨日轉人工等案例通過；不能因此推定所有 B 路徑已正確。
- 唯讀 SQL 對照：傳入 `2099-09-06 11:05:00.001`，以 datetime 參數與 `11:05:00.000` 比較 `>`，結果 false；以 datetime2 參數則為 true。datetime 參數會在傳入時捨入，工作表本身仍為 datetime2(3)。
- 依專案 AGENTS.md 已先暫停回報；使用者討論確認後，Database.md 先改完整 CREATE 及欄位目標，再於本輪套用兩欄轉型及局部時間參數修正。原精確邊界測試保持不變，43 案例全通過後再補至 48 案例，未放寬截止規則掩蓋失敗。
- 本次僅對齊核銷表兩欄與工作／核銷參數；其他資料表仍依 IO-17 待辦，在處理相關功能時先提醒使用者確認範圍。

## 待完成

1. 前端瀏覽器／iPad 實際驗證：處理中停止 loading、清空電話、提示重新輸入，不輪詢結算或自動送開門。
2. 真實多程序重啟／中斷恢復、正式部署及控制器驗收另行安排；本機並行／租約 SQL 案例不冒充實際設備驗收。
3. 第六階段正式人工處理入口及沖銷流程仍待實作；本階段共用核心不代表 Admin 已有可用的扣退堂操作畫面。
4. 啟用前確認 StartDate、部署設定、完整學生進出與人工待確認處理流程；不自動開啟 ClassProcessing。
5. 其他資料表時間精度依 IO-17 待辦逐次確認，本輪不批次改型。
