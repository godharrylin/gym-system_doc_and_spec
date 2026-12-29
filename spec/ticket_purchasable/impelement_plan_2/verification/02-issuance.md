# 02 購票及未付款發券驗收

[必讀：測試命名與驗收回填](../README.md#測試命名與驗收回填) · 本階段自動化測試名稱須含 `02_NN`（NN 為兩位案例序號）。測試後逐案回填結果及實際測試名稱，人工項目標示「待人工驗收」。

[返回階段規劃](../02-issuance.md) · [商業規則](../README.md)

R01–R03、R08、R16。透過註冊併購與既有會員購票兩條路徑測試。各案使用獨立會員，除拒絕案例外均具備購買資格。每次成功後重查訂單、明細、票券與目前方案。

## 成立及排隊

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 02-01 | 註冊時選購一張符合資格的未付款月票 | 訂單、明細均為 UnPaid，付款時間為 NULL。只發一張給新會員，依原規則啟用 | 通過<br>3 例通過<br>`RegisterMember_02_01_ShouldActivateMonthlyAndSyncProfile_WhenUnpaid`<br>`RegisterMember_02_01_ShouldIssueOnePass_WhenUnpaid`<br>`RegisterMember_02_01_ShouldPersistOneUnpaidPass_WhenRegistered` |
| 02-02 | 先完成註冊且不購票，再由購物車送出一張未付款月票 | 註冊時未產生購票紀錄，購物車送出後只有一筆訂單、一筆明細與一張對應票，未寫入收款時間 | 通過<br>2 例通過<br>`Purchase_02_02_ShouldIssueOnce_WhenBuyingAfterRegistration`<br>`Purchase_02_02_ShouldKeepOriginalPass_WhenHiddenAndFamilyOperationsFail` |
| 02-03 | 已有有效 A，另買未付款 B | A 的有效期及目前方案不變，B 以 UnActive 排隊，欠款包含 B | 通過<br>1 例通過<br>`Purchase_02_03_ShouldKeepCurrentPass_WhenAddingUnpaidMonthly` |
| 02-04 | 分別經註冊及購物車購買已付款月票 | 每次均只發一張，付款時間有值，生效及到期日符合既有規則 | 通過<br>2 例通過<br>`Purchase_02_04_ShouldActivatePaidMonthly_WhenPurchased` |
| 02-05 | 已有欠款，確認提醒後選擇符合資格的新方案並繼續購買 | 兩張訂單獨立，原欠款未被清償或覆寫，保留原票順序 | 通過。<br>1 例通過<br>`Purchase_02_05_ShouldPreserveDebt_WhenBuyingAgain`<br>2026-12-29 [Phase 08 08-14、08-15、08-20](08-ui.md) 自動化通過。Admin 以 P08-B 核對兩筆欠款 2,210 元、前往帳務及繼續購票。新單獨立，舊欠款保留，逐筆補款後提醒消失。訂單獨立及票序併同既有後端證據核對。<br>`BuyTicket_08_14_02_05_ShouldShowBothDebtsAndAllowChoice_WhenOneCannotPay`<br>`BuyTicket_08_15_02_05_ShouldRequeryRemainingOrders_WhenReopenedAfterSettlement`<br>`BuyTicket_08_20_02_05_ShouldBlockUntilRetrySucceeds_WhenAccountUnavailable`<br>`BuyTicket_02_05_08_14_ShouldKeepExistingDebt_WhenContinuingWithEligiblePlan` |
| 02-06 | 以符合資格的來源票購買未付款續約票 | renewed_from_pass_sn 指向正確來源，原票仍有效時續約票待啟用，補款不重建關聯 | 通過。未付款續約票保留原來源與候補狀態。<br>Phase 05 聯測 1 例通過<br>`Payment_02_06_ShouldKeepQueuedRenewalSource`<br>原驗證 6 例通過<br>`Purchase_02_06_ShouldBindActualSource_WhenPaymentStatesVary`<br>`Purchase_02_06_ShouldBindSource_WhenRenewalIsUnpaid`<br>`Purchase_02_06_ShouldRejectRenewal_WhenUnpaidMonthlyIsQueued` |

**02-05 已完成 [08 前端聯測](08-ui.md)**　08-14 由 Admin 核對提醒、前往處理、繼續購票及送單，重查新舊訂單、原欠款及票序。08-15 分別核對清償一筆、全部清償及取消排除。[08-16 複核](08-ui.md#08-16-複核與補驗)以 Admin 查 P08-D，已取消單未觸發提醒。P08-R00 零元未付款仍提示一筆，P08-R16 新單成立後立即查到未付款單次票。另以 Admin 代測 P08-Z04，當前票已付仍提示候補欠款 1,960 元。模擬 canPay=false 後重開仍列原單，兩次均未建立新單。送單證據沿用 P08-B。合併既有後端證據與本輪走查，02 共 13 案通過。

## 數量與購買限制

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 02-07 | 分別以 1、3、5 張 SINGLE 送出未付款訂單 | 各單按數量發出不同票號，金額正確。同單票共用成立時間，按 pass_sn 升冪排隊，未同時啟用多張互斥票 | 通過<br>6 例通過<br>`Purchase_02_07_ShouldAdvanceOneSingleAtATime_WhenUnpaid`<br>`Purchase_02_07_ShouldIssueDistinctSingles_WhenUnpaid` |
| 02-08 | 直接送出 SINGLE 數量 0、6 及非 SINGLE 數量 2 | 每次均拒絕，訂單、明細、票券及目前方案均無新增或變更 | 通過<br>3 例通過<br>`Purchase_02_08_ShouldRejectWithoutWrites_WhenQuantityInvalid` |
| 02-09 | 既有會員選新會員限定方案，另以無合格來源者購買續約票，分別測試已付款與未付款 | 兩種付款狀態均拒絕，不因選未付款而略過資格檢查 | 通過<br>4 例通過<br>`Purchase_02_09_ShouldRejectWithoutWrites_WhenIneligible` |

## 交易與重送

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 02-10 | 測試環境分別在明細寫入後、第三張票寫入前及生命週期更新失敗時中斷交易 | 各次皆完整回復，無孤立訂單、部分票券或錯誤的目前方案 | 通過<br>6 例通過<br>`Purchase_02_10_ShouldRollbackAllWrites_WhenInterrupted` |
| 02-11 | 同一會員並行送出兩筆允許並存的一般票購買請求 | 成功的訂單各自按數量發券，重讀後只有一張當前票，其餘依序候補，無交叉關聯 | 通過<br>4 例通過<br>`Purchase_02_11_ShouldKeepOneUnpaidCurrent_WhenBothOrdersRace`<br>`Purchase_02_11_ShouldKeepOrdersSeparate_WhenBuyingConcurrently` |
| 02-12 | 對同一個只允許一次續約的來源並行送出兩筆續約請求 | 鎖定後重驗來源，僅一筆成功，失敗的一筆無殘留資料 | 通過<br>2 例通過<br>`Purchase_02_12_ShouldAllowOneRenewal_WhenSourceIsContested` |
| 02-13 | 新會員併購及既有會員購票各自完成一次未付款發券，再清償原單 | 兩條路徑的票數、票號、使用紀錄與排序基準都不變，付款資料更新一次 | 通過。註冊併購與既有會員均只清償一次，原票及使用紀錄不變。<br>Phase 05 聯測 2 例通過<br>`Payment_02_13_ShouldSettleOnlyOnceWithoutReplacingUsedPass`（2 例） |

2026-12-29 [Phase 05 正式補款聯測及 TRX](05-payment.md#跨階段聯測)完成當時，12 案通過，02-05 尚待 08 前端提醒聯測，現已補驗。下方保留歷次執行紀錄。

## 驗收紀錄

### 2026-12-29 · Phase 03 生命週期聯測

新增 5 個方法共 10 例，全部通過。連同 Phase 02 原有 30 例，共 40 例通過。當時為 10 項通過、2 項部分執行、1 項未執行。環境、完整測試結果及 TRX 見[生命週期驗收紀錄](03-lifecycle.md#驗收紀錄)。

| 編號 | 聯測結果 |
|---|---|
| 02-01 | 註冊未付款月票已啟用，學生快照指向該票，付款狀態為 `UnPaid`。 |
| 02-06 | 來源與續約各取 Paid、UnPaid 的四種組合，皆保留原當前票及正確來源票號，續約票待啟用。已有未付款月票候補時，續約遭拒並回傳 `RENEWAL_QUEUE_CONFLICT`，資料不變。Phase 05 已驗證補款後保留關聯。 |
| 02-07 | 未付款 SINGLE 各購買 1、3、5 張，按票號升冪逐張啟用。每張耗盡後才接續下一張，全部耗盡後清空當前票與付款快照。 |
| 02-11 | 雙未付款並行購買成功。同時成立的兩張票中，較小票號啟用，另一張候補。快照指向啟用票且為 UnPaid，連續三次重算結果一致。 |

逐案記錄日期、環境、版本、實際結果及證據位置。附各次請求結果、交易前後的筆數及票號對照。收款競爭另見[補付款驗收](05-payment.md)。

### 2026-12-29 · Phase 02 購票與發券

Phase 02 當時使用後端版本 `1511e05` 加該階段工作區變更、.NET SDK 10.0.401 及本機 SQL Server GymDB 的隔離測試資料。依兩份 TRX 核對 14 個方法、30 例全數通過。當時為 7 項通過、5 項部分執行、1 項未執行，尚未完成跨階段聯測或部署。

#### 執行證據

以下指令均從後端根目錄執行，日誌及 TRX 保留於本機暫存目錄。

- 紅燈階段執行 `dotnet test gym-system-backend.slnx --no-restore --logger trx --results-directory "%TEMP%\gym-02-red-elto4frx"`，exit 1，583 例通過、15 例失敗，均為本階段案例。未付款路徑缺票、未執行續約鎖定及部分回滾注入點，並行續約兩筆均成功。原始結果見該目錄的 `test.log` 及兩份 TRX。
- 修改後執行 `dotnet build gym-system-backend.slnx --no-restore --no-incremental`，exit 0，19.84 秒，0 錯誤。11 個警告與紅燈階段逐項相同（NU1902、NU1903 各 3 個，xUnit2031 共 5 個），新增 0 個。
- 執行 `dotnet test gym-system-backend.slnx --no-restore --no-build --logger trx --results-directory "%TEMP%\gym-02-green-c0ro_jle"`，exit 0，38.67 秒。Application 353/353、API 245/245，合計 598/598 通過，0 失敗、0 略過。重建及測試證據位於 `%TEMP%\gym-02-green-c0ro_jle` 的 `build.log`、`test.log` 及兩份 TRX。

#### 逐案查核

票號以 A、B 或來源票與子票表示。測試在交易內及重讀時比對實際鍵值，成功報告不逐筆輸出票號。

| 編號 | 本次可確認的結果 |
|---|---|
| 02-01 | 註冊併購新增 1 單、1 明細、1 票。付款時間為 NULL，已驗證鎖定、發券及呼叫重算。SQL 未限定最終啟用狀態。 |
| 02-02 | 單純註冊為 0 單，購物車送出後為 1 單、1 明細、1 票。家庭購買及隱藏方案相關拒絕操作後，原票號與資料保持不變。舊補款拒絕規則由 Phase 05 取代。 |
| 02-03 | 原票 A 仍為當前票，效期不變。新增不同票號 B，待啟用且欠款 1,960 元。A 結束後的接續另見 03-06。 |
| 02-04 | 註冊與購物車各自購買成功，每次新增 1 張已付款有效月票，付款日及 30 天效期正確。 |
| 02-05 | 再購後由 1 單 1 票變為 2 單 2 票，票號不同，原欠款 1,960 元及新欠款 2,100 元各自保留。 |
| 02-06 | 原有效票仍為當前票。依序鎖定持有人、鎖定重驗來源、寫入 1 張未付款候補票，來源票號正確。 |
| 02-07 | 1、3、5 張各自對應 1 筆明細，實發數量及金額相符。票號各異且共用成立時間，查詢按票號升冪，最多 1 張啟用。 |
| 02-08 | SINGLE 數量 0、6 及非 SINGLE 數量 2 均遭拒絕，新增訂單、明細、票券各 0 筆，目前方案維持空白。 |
| 02-09 | 超過新會員期限及缺少續約來源，Paid、UnPaid 共 4 組均拒絕，無新增訂單、明細、票券或目前方案。 |
| 02-10 | Paid、UnPaid 各測 3 個中斷點。交易內確認明細後 0 張、第三張前 2 張、重算後 3 張。回滾後以獨立連線查核，該訂單、明細及記錄的票號均無殘留，目前方案未變。 |
| 02-11 | 雙連線、雙交易驗證 Paid/Paid、Paid/UnPaid、UnPaid/UnPaid。每組 2 筆成功，各 1 明細及 1 張不同票號，關聯正確。含已付款票的組合有 1 張當前票。 |
| 02-12 | 已付款與未付款的並行續約各測 1 組。每組 1 筆成功，另 1 筆收到 RENEWAL_SOURCE_ALREADY_USED。重讀只見原票及 1 張正確關聯的候補續約票。 |
| 02-13 | Phase 02 當時未執行，Phase 05 已完成兩條路徑的正式補款聯測。 |
