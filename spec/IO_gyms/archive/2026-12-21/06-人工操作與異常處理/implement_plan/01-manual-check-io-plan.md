# 正常人工進出：討論與實作規劃

建立日期：2026-11-04。
確認日期：2026-11-04。
實作更新：2026-11-05。
狀態：前後端已實作，指定自動測試、型別檢查與前端 build 通過；待真實登入、瀏覽器／硬體驗收。沒有變更 schema 或啟用旗標。詳見 [目前實作狀態](../current/manual-check-io-implementation-status.md)。
依據：[第六階段規則](../impelment_rule.md)、[Database.md](../../../../../../Database.md)。

## 已確認的行為

- Students & Members 每位學生的 Manual Check-I/O 是平板無法使用時，由 Admin 在電腦代學生操作正常進出的入口。
- 點擊後開啟彈窗，顯示被操作學生，進場／出場均不預選，由 Admin 明確選擇後確認送出。
- 不提供操作理由輸入框，不要求操作理由，不新增理由分類或理由必填驗證。此決策取代本檔及主規劃先前對正常人工進出的理由要求。
- 此入口實際控制三叉機並寫入操作紀錄；與不開門的館內狀態更正分開。
- 進場共用正常學生的課程、票券、額度及回場驗證，不因操作者為 Admin 而繞過遲到限制，也不把學生改成工作人員身分。
- 已識別使用者出場不因票券過期、額度不足或課程時間拒絕。
- 真實成功回應才作為成功進出證據，時間為後端收到廠商成功回應的時間。失敗、Denied、Unknown 及模擬成功不建立真實在館狀態。
- 進出成功不等於立即扣堂；仍由 A 確認出席及固定占用、B 正式結算。
- 控制指令沿用既有已測試使用的 API 串接方式，不另建立第二套控制器通訊流程。
- 成功後顯示結果並重新讀取館內狀態與相關出席資料，不由前端直接假設已進／出。
- 簡單處理拒絕／失敗與結果不明：顯示後端原因；結果不明提示「請先確認現場，勿直接重送」，不自動重試、輪詢或延遲再次開門。送出期間停用確認按鈕，收到結果後停止 loading。
- 本入口不是館內狀態更正；正常成功進出仍會更新館內狀態。館內狀態及歷史更正的理由要求維持原規則。另依 2026-11-05 決策，[Device Test／取物](02-device-test-purpose-audit-plan.md) 不輸入理由、不分類、不寫資料庫，但不影響本檔正常人工進出的紀錄要求。

## 已查到的程式與欄位

- 學生列表按鈕已啟用，新增方向不預選、無理由欄位的 Manual Check-I/O 彈窗。
- 既有 GatePassageService 共用 ITurnstileCommandClient.OpenDoorAsync；實際控制器實作為 CloudServerTurnstileClient，進／出 DoorNo 由後端設定選擇。
- 既有真實 client 已檢查 HTTP 成功、JSON-RPC 格式／請求 ID、無 error、result.success=true、result.code=1 及回覆 ControllerSN 與目標一致；不是只收到 HTTP 200 就宣告成功。正常門禁僅將 Succeeded 且非模擬的結果作為影響館內狀態的證據，人工流程沿用此判斷。
- 廠商成功代表控制指令成功，沒有新增人員實際通過的硬體回饋；沿用已接受的「開門成功視為已進／出館」規則。
- 現有客人進出入口依 iPad 站點／瀏覽器授權執行；人工入口不能冒充裝置 Cookie，需由後台 Admin 權限驗證。
- 2026-11-04 唯讀核對 GymDB：device_record 已有下列欄位，尚不需要為了記錄「人工」直接假設要加新欄。

| 欄位 | 既有型別 | 本流程用途／提案 |
| --- | --- | --- |
| usr_id | nvarchar(50) NULL | 被代操作的學生，不是操作者 |
| operator_id | nvarchar(50) NULL | 實際 Admin ID，由後端登入身分取得 |
| direction | 既有進出方向欄位 | 1 進場／2 出場 |
| method | nvarchar(50) NULL | 人工流程寫 Manual_Open |
| operation_kind | varchar(30) NULL | 人工流程寫 ManualGate，客人站點維持 CustomerGate |
| remark | nvarchar(500) NULL | 維持非敏感異常說明用途；本流程不要求保存操作理由 |
| request_id／outcome | 既有防重與結果欄位 | 同次送出追蹤、防止重複開門 |

SqlGatePassageRepository.TryCreateAsync 保留客人 method=Phone、operation_kind=CustomerGate；新增 TryCreateManualAsync 寫入實際 Admin 與人工來源。人工站點／session 為 NULL，讀取模型已改為 nullable，不偽造裝置授權。取消理由不代表取消操作紀錄；本次沿用既有欄位，未新增或修改 schema。

## 已確認操作流程與實作方向

1. 後台 API 接收學生 ID、方向與 request ID，不要求 reason；操作者取自已驗證的 Admin 身分。
2. 共用正常進出驗證及暫占服務，驗證後先保存 Requested／準備資料。
3. 不持有 DB 交易跨越外部 HTTP 呼叫；沿用既有控制器 client 與指令互斥機制。
4. 將學生、方向、人工來源、操作者、時間及結果與必要出席／占用處理一致保存；失敗只處理本次建立的暫占。
5. 成功顯示「進場／出場指令成功」並刷新館內狀態及相關出席資料；拒絕／失敗顯示後端原因，結果不明顯示現場確認提示，不自動重送。

## 實作時對齊事項

- API 命名、operation_kind／method 代碼與服務拆分，依既有架構安排；不是尚未定案的商業規則。
- 人工操作沒有 iPad session，核對現有 station／device session 欄位與讀取模型相容性，不偽造裝置授權；如需超出既有範圍的 schema 調整，先提出再確認。
- 沿用正常進出對重複操作及設備忙碌的判斷，保留同次 request ID 防重；不新增複雜排隊或自動重試介面。
- 成功後讀取後端最新資料，依既有畫面結構安排刷新，不以本地布林值假定狀態。

## 預計驗證

- 非 Admin、未選方向或無效方向拒絕；不因未提供理由拒絕，保存的操作者不是前端任意指定。
- 人工進場不能繞過遲到／無票／額度不足，人工出場沿用既有放行規則。
- 成功控制進出後來源可辨識為人工；失敗、Unknown、模擬不影響真實館內狀態。
- 彈窗方向不預選，沒有理由輸入框；成功後重讀館內／出席資料，拒絕／失敗顯示原因，Unknown 顯示現場確認提示。
- 同一 request ID 不重送硬體指令；送出期間停用確認按鈕，收到結果後停止 loading，無自動重試／輪詢。
- 軟體測試與實際三叉機方向、設備結果驗收分別記錄。
