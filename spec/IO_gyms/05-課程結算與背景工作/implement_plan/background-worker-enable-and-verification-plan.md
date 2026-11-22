# A／B 背景工作啟用與運行驗證討論

建立日期：2026-11-04。
狀態：討論中；未修改 appsettings、環境變數、啟用旗標或執行測試資料寫入，未啟停 API／控制器。
依據：[第五階段規劃](../impelment_rule.md)、[實作狀態](../current/implementation-status.md)、[NeedsReview 維運討論](../../06-人工操作與異常處理/implement_plan/03-needs-review-maintenance-plan.md)。

## 現況

- Program 已註冊 ClassProcessingBackgroundService；由 API Host 執行，不需另外建立 Windows 排程或兩個獨立程式。
- BackgroundService 每輪建立新的 DI scope，呼叫 Worker／Coordinator，處理完成後再等待 PollIntervalSeconds。
- 2026-11-04 查核：兩份 appsettings 沒有 ClassProcessing 區塊；可見 Process／User／Machine 環境變數及運行 API 命令列未見相關覆寫。依這些設定預設 Enabled=false；未直接讀取運行程序內部的有效設定，不能把已有程式等同排程正在執行。
- 已有 SQL 整合測試驗證 A／B、並行防重、回滾、重試與銜接，但測試直接呼叫服務不等於 API HostedService 已依真實時間運行驗收。

## 設定意義與來源

| 設定 | 意義／限制 |
| --- | --- |
| ClassProcessing:Enabled | 預設 false；啟動時 false，背景服務直接結束 |
| ClassProcessing:StartDate | 啟用時必填，限制從何日場次開始發現並建立缺少的 A／B 工作，不是服務精確啟動時間 |
| ClassProcessing:PollIntervalSeconds | 預設 5，允許 1–60；為每輪完成後的等待時間，不是保證固定每 5 秒觸發一次 |

設定可由 appsettings／Development 檔案或部署環境提供。環境變數以雙底線表示同一層級，例如 ClassProcessing__Enabled、ClassProcessing__StartDate、ClassProcessing__PollIntervalSeconds；不是另一套功能。

以下僅示範格式，保持停用，日期為示例、尚未選定實際啟用日，也未寫入任何設定檔：

```json
"ClassProcessing": {
  "Enabled": false,
  "StartDate": "2026-11-04",
  "PollIntervalSeconds": 5
}
```

- 目前設定綁定為啟動時的物件，不是動態啟停介面；修改檔案或環境變數後需重新啟動 API 才能可靠套用。
- StartDate 只限制 DiscoverJobsAsync 的新工作發現。GetDueJobsAsync 仍可能挑選先前已存在的未完成工作；不能以新日期假設舊工作全部被隔離。

## 每輪工作與停止行為

1. 發現符合日期／狀態的實際場次，建立缺少的 A／B job。
2. 依預定時間取得可執行／可重試／租約過期的工作，取得租約及必要鎖。
3. A 在 now > 開課＋10 分鐘後依原截止歷史確認出席、固定票券及占用。
4. B 在 now > 下課＋10 分鐘後，以原固定資料結算；同一學生交易內扣堂、寫核銷、Consumed 及完成進度，不啟用下一張票。
5. 相鄰堂依前置結算順序處理；下一次進場／下一堂 A 才由共用服務整理接續票券。
6. 保存逐學生結果、重試與待確認原因，再等待設定秒數。

- 暫時性錯誤每學生最多嘗試 3 次、相隔至少 15 秒；資料衝突直接待確認，已完成者不重扣。跨日未完成 A／B 轉人工，不自動補扣。
- 單筆 Completed／Skipped／NeedsReview 不代表整個服務停止。沒課或當天工作完成仍會繼續檢查，不會因下班自動關閉。
- API／主機停止或 Host 取消時背景服務停止；恢復後依持久化進度及日期規則接續。失敗處理與交易結果仍需查核，不能推定每次非正常中斷都已完整 rollback。
- 每輪一般例外會記錄日誌，迴圈繼續；設定無效則不是正常可運行狀態，應先排除啟動錯誤。

## 建議的無硬體運行驗證，待確認後執行

1. 唯讀盤點 GymDB 既有場次與 A／B job／item，確認啟用後可能處理的範圍；不只看測試會員。
2. 決定隔離方式、測試日期、短期測試場次與有明確所有權標記的測試會員／票券。
3. 不發真實三叉機指令；若需種入成功進出證據，明確標記為受控測試資料，不當作硬體驗收。不能用 affects_presence=0 的 Mock 成功假裝真實出席證據。
4. 以明確測試設定啟動受控 Host，實際等待時間推進，不由測試主動呼叫 RunOnceAsync 冒充 HostedService 驗證。
5. 核對截止整點不提前、A 固定但不扣、B 只扣一次、月票無核銷、狀態落庫及無硬體請求。
6. 驗證重啟／租約及未完成工作恢復；跨日案例另外安排，不能為方便將規則改成自動跨日補扣。
7. 停止測試 Host、還原本次臨時設定，按精確測試所有權清理並查核，不刪除其他既有資料。保留本機日誌及結果。

## 待討論

- 實際 StartDate 與設定要放在哪個來源？沿用不擅改既有 JSON 的限制，先討論環境變數或獨立測試 Host。
- GymDB 既有工作如何避免被測試 Host 一併處理？是否需額外隔離設計？未釐清前不直接啟用整體背景服務。
- 受控測試採哪些會員／票券／場次、時間長度、證據建立方式與清理界線？
- 如何從既有日誌及 DB 確認 HostedService 正在運行？是否需要額外運行診斷？目前不假設已有監控畫面。
- 啟用前 NeedsReview 的最低維運處置、停止方式與上線檢查需要完成到什麼程度？

本檔只安排討論與驗證，不因建立文件就代表 A／B 已啟用、測試已執行或設備驗收完成。
