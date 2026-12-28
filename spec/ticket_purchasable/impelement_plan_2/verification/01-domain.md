# 01 資料模型與商業規則驗收

[必讀：測試命名與驗收回填](../README.md#測試命名與驗收回填) · 本階段自動化測試名稱須含 `01_NN`（NN 為兩位案例序號）。測試後逐案回填結果及實際測試名稱，人工項目標示「待人工驗收」。

[返回階段規劃](../01-domain.md) · [商業規則](../README.md)

R01–R03、R09–R11、R13–R15。使用領域測試及隔離測試資料庫。狀態案例固定其他進場條件均符合，檢查指定票本身的權益，避免其他票自動接續影響結果。

## 資料關聯與金額

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 01-01 | 逐一比對 orders、order_items、sdt_ticket_pass 的欄位型別、可空性、關聯、狀態限制及索引 | 列出環境差異與是否需調整結構的依據。可保存未收款明細及對應票券，不要求虛構付款時間 | 通過（本機 GymDB 唯讀盤點，已由使用者確認） |
| 01-02 | 同一訂單買三張各 300 元的單次票，按訂單、明細及持有人讀回 | 三個不同票號均連回正確明細與持有人，應收共 900 元，不因關聯三張票重複計算 | 通過（`Order_01_02_ShouldCountOneReceivable_WhenThreeSinglePassesShareAnItem`） |
| 01-03 | 原成交額 1,960 元，方案調至 2,100 元後重新查詢 | 訂單及明細仍保留原成交額，調價不改變欠款 | 通過（`Order_01_03_ShouldKeepOriginalAmount_WhenCatalogPriceChanges`） |
| 01-04 | 以 Paid、UnPaid 分別呼叫 TicketPass.IssueQueued 並重新讀取 | 兩者初始均可表示為 UnActive，付款狀態各自保留。未付款的 order_items_paid_at 為 NULL | 通過（`IssueQueued_01_04_ShouldReject_WhenPaidWithoutPaidAt`<br>`IssueQueued_01_04_ShouldReject_WhenUnpaidWithPaidAt`<br>`IssueQueued_01_04_ShouldPreservePaymentAndIssueTime_WhenConsistent`<br>`IssueQueued_01_04_ShouldRoundTripStateAndIndependentIssuedAt`） |

## 付款狀態與票券權益

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 01-05 | 讀取待啟用 UnActive 的已付款票 | 尚不可直接使用，不可重複付款，無欠款 | 通過（`TicketPass_01_05_ShouldBlockUsageAndCollection_WhenQueuedPaid`） |
| 01-06 | 讀取待啟用 UnActive 的未付款票 | 尚不可直接使用，可補款，欠款保留 | 通過（`TicketPass_01_06_ShouldAllowOnlyCollection_WhenQueuedUnpaid`） |
| 01-07 | 讀取效期內 Active 的已付款票 | 票券可用，無欠款，原有效期不變 | 通過（`TicketPass_01_07_ShouldAllowOnlyUsage_WhenActivePaid`） |
| 01-08 | 啟用未付款票後重新讀取 Active | 票券可用，可補款，保留欠款及空白付款時間 | 通過（`TicketPass_01_08_ShouldAllowUsageAndCollection_WhenActiveUnpaid`） |
| 01-09 | 讀取 Expire 已付款票 | 不可使用，無欠款，不可重複付款 | 通過（`TicketPass_01_09_ShouldBlockUsageAndCollection_WhenExpiredPaid`） |
| 01-10 | 讀取 Expire 未付款票 | 不可使用，仍欠款且可清償，收款不延長效期 | 通過（`TicketPass_01_10_ShouldCollectWithoutExtending_WhenExpiredUnpaid`） |
| 01-11 | 讀取 Depleted 已付款票 | 不可使用，剩餘零次，無欠款 | 通過（`TicketPass_01_11_ShouldBlockUsageAndCollection_WhenDepletedPaid`） |
| 01-12 | 讀取 Depleted 未付款票 | 不可使用，仍欠款且可清償，收款不恢復堂數 | 通過（`TicketPass_01_12_ShouldCollectWithoutRestoringCredits_WhenDepletedUnpaid`） |
| 01-13 | 讀取已取消訂單、明細及票券 | 訂單與明細為 Cancel，票券為 Cancelled，不可使用、補款或重複取消，不計欠款 | 通過（`TicketPass_01_13_ShouldBlockUsageCollectionAndRepeatCancellation_WhenCancelled`） |

## 成立時間與排序

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 01-14 | 台灣時間 12/28 23:59 成立並發券，12/29 啟用，12/30 收款。比對持久化資料與顯示值 | 成立及發券時間保持原值，啟用日為 12/29，付款時間只在 12/30 收款時填入，跨日換算不重複 | 通過（`TicketPass_01_14_ShouldPreserveTaipeiDates_WhenCollectedTwoDaysLater`） |
| 01-15 | 建立同順位兩張票，A 在 12:00:01 成立，B 在 12:00:02 成立，B 先付款。交換讀取順序後再補收 A | 依完整成立時間仍為 A、B。付款欄位更新不改變成立時間、票號與效期 | 通過（`TicketPass_01_15_ShouldKeepCreationOrder_WhenEarlierOrderIsPaidLast`） |

## 驗收紀錄

逐案記錄日期、環境、版本、實際結果及證據位置。附結構差異、遮蔽識別資料的關聯查核及時間對照。接續順序另見[生命週期驗收](03-lifecycle.md)。

### 2026-12-29 · Phase 01

以下環境與證據適用於上表各案。後端版本為 `eeea608` 加本階段工作區變更，使用 .NET SDK 10.0.401 與本機 SQL Server GymDB。SQL 測試使用隔離測試資料。

- **01-01** 查核 `sys.columns`、`sys.foreign_keys`、`sys.check_constraints` 與 `sys.indexes`。依 orders、order_items、sdt_ticket_pass 順序，欄位數為 12、22、19，索引數為 2、3、6，均已啟用。三表均無 FK 或 CHECK。`order_items_paid_at` 為 datetime NULL，`orders_create_dt` 為 datetime（精度約 3.33 ms），`pass_sn` 為 int IDENTITY(1,1) 且有唯一叢集主鍵。現有結構可保存未付款票券，同時刻可用票號區分，無須遷移。盤點限本機，未比對遠端環境。
- **01-02～01-03** 三張不同票號均連回同一持有人及同一筆訂單明細，應收 900 元。另一筆成交價 1,960 元的訂單在方案調至 2,100 元後仍應收 1,960 元。
- **01-04** 領域與 SQL 讀回各驗證 Paid、UnPaid 兩組。另驗證 Paid 缺少付款時間及 UnPaid 帶入付款時間均遭拒絕，共 6 例。
- **01-05～01-13** 固定其他條件，逐案核對領域物件的使用、欠款與收款結果，均符合上表。完整進場與取消流程另由後續階段驗證。
- **01-14** UTC 換算台灣時間後，成立及發券均為 2026-12-28 23:59:00，12/29 啟用。收款前 `order_items_paid_at` 為 NULL，收款後顯示 `2026-12-30T00:00:07+08:00`。
- **01-15** A、B 成立時間分別為 12:00:01.123、12:00:02.123，B 先寫入且先付款。A 補款前後的成立時間、票號及效期均保留，查詢升冪為 A、B，降冪為 B、A。實際選票由 03-01 驗證。

#### 執行證據

- 從後端根目錄執行 `dotnet build gym-system-backend.slnx --no-restore --no-incremental`，exit 0，26.42 秒，0 錯誤、11 個既有警告。日誌位於 `%TEMP%\gym-01-build-ec0na0m_\build.log`。
- 與前輪日誌逐項比對，新增警告 0 個。API、Infrastructures、Api.Tests 各有 NU1902、NU1903 各 1 個，涉及 `System.Security.Cryptography.Pkcs 9.0.13`。其餘 5 個為 xUnit2031，位於 `CreditReservationServiceTests.cs` 第 64 行及 `CreditReservationSqlTests.cs` 第 1101、1102、1781、1797 行。依本階段決議保留原套件版本及測試。
- 執行 `dotnet test gym-system-backend.slnx --no-build --no-restore --logger trx --results-directory "%TEMP%\gym-01-test-uiwnwtqi"`，exit 0，34.83 秒。Application 353 例、API 218 例，共 571 例通過，0 失敗、0 略過。日誌及兩份 TRX 位於 `%TEMP%\gym-01-test-uiwnwtqi\`，可依表內方法名稱查核。
- 01-02～01-15 共 17 個方法、19 例全數通過。領域測試見 `tests/gym-system.Application.Tests/TicketPassDomainTests.cs`，SQL 測試見 `tests/gym-system.Api.Tests/TicketPassDomainSqlTests.cs`。
