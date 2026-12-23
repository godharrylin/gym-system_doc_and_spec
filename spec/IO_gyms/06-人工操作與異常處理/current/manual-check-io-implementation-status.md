# 06-人工操作與異常處理｜現況

2026-12-21 已實作維運專用堂票更正指令及專用 SQL 角色。安裝腳本已預覽回滾，採用前須完成目標庫部署與帳號授權。[階段 10 交付範圍](../../implement_plan/10-manual-correction.md)。

環境部署及未完成的實際維運帳號驗證見[部署狀態](../../current/deployment-status.md)。一般館內狀態更正與歷史核銷更正各自依證據與權限辦理。

[跨功能規則](../../current/README.md) · [改版進度](../../implement_plan/README.md) · [歷史驗證紀錄](../../archive/2026-12-21/06-人工操作與異常處理/current/manual-check-io-implementation-status.md)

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

人工進場受課程開關與正常資格限制。真實登入、瀏覽器、控制器方向與異常回應待驗收。歷史沖銷與人工重扣尚未開放。
