# Manual Check-I/O 實作狀態

更新日期：2026-11-05。
範圍：[第 01 份已確認規劃](../implement_plan/01-manual-check-io-plan.md)。
狀態：前後端已實作，指定自動測試／型別檢查／前端 build 通過；尚未完成真實登入後瀏覽器與三叉機驗收，不代表第六階段所有功能完成。

## 實際改動

- Students & Members 的人工操作按鈕已啟用，開啟 Manual Check-I/O 彈窗，顯示學生姓名與電話；進／出不預選、沒有理由欄位。
- 新增 Admin 專用 `POST /api/v1/students/{studentId}/manual-passages`，請求只有 direction（Entry／Exit）及 requestId；operator_id 由已驗證憑證的 sub 取得，不接受前端指定操作者。
- 新增以學生 ID 呼叫共用身分／出場驗證的入口；與電話路徑共用角色、profile、帳號及出場診斷規則，不再由前端傳電話重新定位另一個會員。
- GatePassageService 將 iPad／人工來源接入同一段課程驗證、Requested、暫占、控制器呼叫、完成與異常處理。人工來源不偽造 iPad station／session。
- 沿用既有 ITurnstileCommandClient／CloudServerTurnstileClient，進出 DoorNo 由後端設定；沒有建立新的控制器通訊方式。
- device_record 人工事件保存 usr_id、operator_id、direction、method=Manual_Open、operation_kind=ManualGate、時間及結果；gate_station_sn／gate_device_session_id 為 NULL。不新增表、欄位、索引或約束。
- GatePassageRecord 將可空站點／session 正確表示為 nullable，讀取操作來源及操作者；重送會核對學生、方向及操作者。不同內容或不同來源重用 requestId 拒絕，不再開門。
- Requested 先提交，HTTP 控制呼叫不持有 DB 交易；只有 Succeeded 且非模擬結果影響館內狀態。成功後共用正常出席／占用／最近進場更新，未知結果保留原有保護。
- 人工新增與完成回應時間明確以 DbType.DateTime2 傳遞；device_record_dt 仍是既有 datetime，未改表，精確事件判斷使用既有 datetime2 時間欄位。
- 前端送出時鎖住按鈕，同一彈窗完成後只提供關閉，不自動重送或輪詢。成功後刷新列表，並重讀館內狀態與出席紀錄；資料刷新失敗會區分「指令成功但讀取失敗」，不要求再次開門。
- 拒絕／明確失敗顯示後端原因；Unknown／連線或結果保存未確認時提示先確認現場、勿直接重送。模擬結果不假裝實際進出。

## API 契約

```json
{
  "direction": "Entry",
  "requestId": "00000000-0000-4000-8000-000000000001"
}
```

成功／業務結果包含 requestId、outcome、code、message、direction、userId、isSimulated、replayed、succeeded 及 traceId。未選方向／空 requestId 為 400；未授權／非 Admin 依驗證層拒絕；明確資料衝突或設備忙碌 409、未知結果 504、控制器明確拒絕 502。發送或結果保存發生未分類例外時不宣告未開門，回覆 Unknown，保留追蹤識別。

## 驗證結果

後端使用 Python 包裝 dotnet test，加入本機暫存 OutDir，避免覆寫目前執行中 API 的 DLL。沒有停止或重啟現有 API。

| 項目 | 結果 | 完整本機日誌 |
| --- | --- | --- |
| Application 指定範圍：身分、進出編排、占用與歷史等 | 163／163 通過，exit 0，17.05 秒，0 編譯錯誤／警告 | `C:\Users\HarryLin\AppData\Local\Temp\gym-manual-passage-unit-_0_llzfv\test.log` |
| HTTP／授權與既有設備相關測試 | 46／46 通過，exit 0，18.48 秒，0 編譯錯誤／警告 | `C:\Users\HarryLin\AppData\Local\Temp\gym-manual-passage-api-71pc74s4\test.log` |
| GymDB 出席／占用／人工門禁與裝置 SQL 整合 | 55／55 通過，無跳過，exit 0，20.91 秒，0 編譯錯誤／警告 | `C:\Users\HarryLin\AppData\Local\Temp\gym-manual-passage-sql-kmcyxaoo\test.log` |
| 前端 `npm run test:manual-passages` | 8／8 通過，無跳過，exit 0 | `C:\Users\HarryLin\AppData\Local\Temp\gym-stage-five-frontend-fgecwyhp\verification.log` |
| 前端 `npm run typecheck` | exit 0，0 錯誤／警告 | `C:\Users\HarryLin\AppData\Local\Temp\gym-stage-five-frontend-u4o5x371\verification.log` |
| 前端 `npm run build` | exit 0；既有 index.css 未於建置時找到提示保留 | `C:\Users\HarryLin\AppData\Local\Temp\gym-stage-five-frontend-jeb8f_k2\verification.log` |

- HTTP 案例驗證匿名、Student／Staff／裝置角色不能操作；Admin 不需 iPad Cookie 或理由，操作者不能由 body 冒填，同次請求不重送。使用測試 authentication handler，不宣告已完成真實登入／瀏覽器驗收。
- SQL 新增 4 案例：人工事件與 Admin 落庫、正常暫占及 A 採認、過期票仍可出場且只釋放暫占、課程旗標停用拒絕、Unknown 保留待確認且不更新館內狀態等檢查。外部指令由測試替身回應，不呼叫真實控制器。
- SQL 測前／測後：出席 2、job 0、item 0、占用 0、device_record 1、核銷 1、人工館內更正 2；筆數一致。Fixture 按自己建立的學生／場次／requestId 及所有權清理，未刪既有資料。
- 前端 API 測試檢查 Admin token、請求只有方向／requestId，以及錯誤／斷線不重送；彈窗初始 SSR 檢查方向不預選、無理由欄、尚未選擇不能確認，開啟不送指令。這些不是完整瀏覽器點擊測試。

## 保留事項

- 現有 appsettings、全域 Dapper／JSON 設定與 A／B 啟用旗標未改，沒有 schema migration。
- 學生人工進場仍受 ClassProcessing.Enabled 與既有正常資格規則控制；停用時拒絕，不因 Admin 代操作繞過。已識別出場沿用原放行規則。
- 目前執行中的 API 沒有重啟，需由使用者安排重新啟動載入新端點；本輪不自動啟用背景工作或控制硬體。
- 待人工驗收：真實登入後點選彈窗、成功刷新、錯誤／Unknown、實際控制器進出方向與結果。第 03 維運恢復、歷史 Reverse 等後續項目沒有在本輪實作。
