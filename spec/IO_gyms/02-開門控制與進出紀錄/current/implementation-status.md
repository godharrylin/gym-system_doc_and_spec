# 02-開門控制與進出紀錄｜現況

[跨功能規則](../../current/README.md) · [改版進度](../../implement_plan/README.md) · [歷史驗證紀錄](../../archive/2026-12-21/02-開門控制與進出紀錄/current/implementation-status.md)

裝置使用專用 Cookie，資料庫站點決定進出方向。換機後舊授權失效，清除網站資料須重新配對。電話及 requestId 送往同源 API，重送先檢查原結果。單一 API 程序共用控制器鎖，忙碌回應 409 DEVICE_BUSY，新操作完成後冷卻 3 秒，兩台裝置查詢狀態後等待 500 毫秒再查。

學生進場準備及必要補結算共用另一次 3 秒預算。等待前堂時會釋放設備權與阻擋背景的交易鎖，完成後重驗原場次、截止、身分、在館、票券與設備權再派送。此等待與操作完成後的冷卻分別計時。環境狀態見[部署表](../../current/deployment-status.md)。

先提交 Requested，再呼叫設備。只有非模擬且明確成功的後端回應影響館內狀態，時間採收到成功回應時刻。失敗、拒絕及 Unknown 不推定通行。Unknown 需先查現場結果。

`appsettings.json` 預設 `GateDevices:Enabled=false`，不含真實配對碼。部署時以環境 secret 提供：

## 部署前必要設定

- `GateDevices__Enabled=true`
- `GateDevices__AllowHttp=true`（只限已確認的受控內網第一版）
- `GateDevices__EntryPairingCode=<secret>`
- `GateDevices__ExitPairingCode=<secret>`
- `GateDevices__KeyRingPath=<NAS 上的絕對持久目錄>`

前端必須由同一個瀏覽器來源以 `/api` 反向代理到後端。第一版不支援跨來源裝置 Cookie，也不能沿用全域 `AllowAnyOrigin` 作裝置權限；若未來改成不同來源，須另行設計及驗證 CORS、Cookie `SameSite` 與 CSRF 防護。

單程序鎖不涵蓋多個 API 實例。配對、換機及雙機操作待實機驗收。

## 後台進出場紀錄（2026-12-24）

管理員列表以「操作時間」顯示請求時間，舊資料沿用原紀錄時間。只有 `Denied` 列可以點擊，亦可使用鍵盤操作「拒絕」按鈕。視窗僅顯示「拒絕原因」、中文說明及右上角關閉按鈕。成功、失敗、結果不明和處理中的紀錄不開啟視窗。

既有查詢 API 在拒絕時以 `denialReason` 回傳中文說明。未對應或缺少代碼時顯示「無詳細拒絕原因紀錄。」。原始代碼留在資料庫，不把設備備註或內部錯誤當作說明。未變更門禁判斷、紀錄寫入或出席處理。
