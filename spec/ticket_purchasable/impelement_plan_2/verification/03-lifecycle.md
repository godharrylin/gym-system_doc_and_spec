# 03 票券排隊及續約驗收

[必讀：測試命名與驗收回填](../README.md#測試命名與驗收回填) · 本階段自動化測試名稱須含 `03_NN`（NN 為兩位案例序號）。測試後逐案回填結果及實際測試名稱，人工項目標示「待人工驗收」。

[返回規劃](../03-lifecycle.md) · 以下案例均假設符合原有購買與續約資格。日期跨年時 1 月為次年。

| 編號 | 條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 03-01 | 同順位 B 於 12/10 未付款、C 於 12/15 已付款，B 於 12/30 補款 | B 一直排在 C 之前，成立時間相同時按 pass_sn 升冪 | 通過。補款後維持原排隊順序。<br>Phase 05 聯測 1 例通過<br>`Payment_03_01_ShouldPreserveQueueBeforeNextReconcile`<br>原驗證 9 例通過<br>`Lifecycle_03_01_ShouldKeepDecemberQueue_WhenFirstOrderIsCollectedLast`<br>`Lifecycle_03_01_ShouldPreserveActiveDatesAndQueueAfterCollection`<br>`Lifecycle_03_01_ShouldUseFullCreationTimeThenPassSn_WhenPaymentOrderReverses`<br>`Memory_03_01_ShouldReturnGlobalPassNumbers_WhenAddingMultipleBatches`<br>`Memory_03_01_ShouldUseBuyAtForUnpaidOrders`<br>`Memory_03_01_ShouldUseBuyAt_WhenIssueAndPaymentOrderDiffer`<br>`Memory_03_01_ShouldUseIssuedAt_WhenOrdersAreAbsent` |
| 03-02 | 用候選集合測試四種票都符合接續資格，訂單成立先後刻意與票種優先級相反。逐次移除首選後重選 | 依序選剛結束來源的直接續約票、其他可啟用續約票、一般票券、單次票券，付款與否不改變結果 | 通過<br>20 例通過<br>`Lifecycle_03_02_ShouldChooseHighestPriority_WhenEarlierOrdersRankLower`<br>`Lifecycle_03_02_ShouldExcludeInvalidPaymentPairs_WhenSelectingPassOrSource`<br>`Lifecycle_03_02_ShouldRankSourcesByLatestStartThenHighestSn`<br>`Lifecycle_03_02_ShouldYieldSingleToUnpaidMonthlyAndResume`<br>`Memory_03_02_ShouldPreferUnpaidDirectRenewal_WhenSourceJustExpired`<br>`Memory_03_02_ShouldYieldSingleToUnpaidMonthlyAndResume` |
| 03-03 | 來源 12/31 到期，12/20 成立續約單 | 最早 01/01 接續，先付、未付及後補款結果一致 | 通過。提前續約仍於 01/01 接續。<br>Phase 05 聯測 1 例通過<br>`Payment_03_03_ShouldKeepJanuaryFirstAfterCollection`<br>原驗證 5 例通過<br>`RenewalSchedule_03_03_ShouldStartDayAfterExpiry_WhenOrderedEarly`<br>`Renewal_03_03_ShouldStartOnJanuaryFirst_WhenSourceExpiresOnDecemberLast` |
| 03-04 | 來源 12/31 到期，寬限期內 01/03 成立續約單 | 無其他票占用時 01/03 生效，補款不改期 | 通過。寬限期續約仍於 01/03 接續。<br>Phase 05 聯測 1 例通過<br>`Payment_03_04_ShouldKeepGraceDateAfterCollection`<br>原驗證 5 例通過<br>`RenewalSchedule_03_04_ShouldStartOnOrderDate_WhenOrderedInGracePeriod`<br>`Renewal_03_04_ShouldUseTaipeiOrderDate_WhenBuyingInGracePeriod` |
| 03-05 | 12/20 成立續約單，來源 12/25 提前耗盡 | 符合接續條件時 12/25 當日可啟用，重複整理不重置堂數 | 通過<br>10 例通過<br>`Renewal_03_05_ShouldRespectOrderDate_WhenComparingDepletionAndExpiry`<br>`Renewal_03_05_ShouldStartOnDepletionDay_WhenOrderedBeforeDepletion` |
| 03-06 | 當前票仍有效，另有未付款候補票 | 候補不搶占，來源結束後依既有優先順序判斷，未付款不阻擋啟用 | 通過<br>6 例通過<br>`Lifecycle_03_06_ShouldAgreeOnOneCurrentPass_WhenReconciliationsRace`<br>`Lifecycle_03_06_ShouldKeepActiveThenSwitchOnce_WhenUnpaidWaits`<br>`Lifecycle_03_06_ShouldRejectMixedActivePasses`<br>`Memory_03_06_ShouldIncludeUnpaidInQueueAndSources_WhenEligible`<br>`Memory_03_06_ShouldRejectMixedActivePasses` |
| 03-07 | 同順位候選第一張尚未到可接續日，第二張未付款但已符合條件 | 略過尚不可用票，選第二張；不提前啟用第一張 | 通過<br>1 例通過<br>`Lifecycle_03_07_ShouldSelectLaterUnpaidRenewal_WhenFirstIsNotDue` |
| 03-08 | 來源 12/25 耗盡，在符合購買資格的前提下 12/27 成立續約單，12/30 收款 | 無其他票占用時 12/27 接續，不回溯至耗盡日，也不延至付款日 | 通過。耗盡後續約仍以成立日接續。<br>Phase 05 聯測 1 例通過<br>`Payment_03_08_ShouldKeepOrderDateAfterCollection`<br>原驗證 9 例通過<br>`Memory_03_08_ShouldUseBuyDate_WhenRenewalPaidAfterDepletion`<br>`Renewal_03_08_ShouldNotBackdateOrWaitForPayment_WhenOrderedAfterDepletion`<br>`Renewal_03_08_ShouldUseOrderDate_WhenCollectedBeforeFirstReconcile` |

2026-12-29 [Phase 05 正式補款聯測及 TRX](05-payment.md#跨階段聯測)完成後，8 案通過。下方保留歷次執行紀錄。

## 驗收紀錄

2026-12-29 使用後端 `1511e05` 加工作區變更、.NET SDK 10.0.401 與本機 SQL Server GymDB 的隔離測試資料。Phase 03 當時 28 個方法共 65 例全部通過，4 項通過、4 項部分執行。未執行部署或人工驗收。

- 03-01、03-03、03-04、03-08 由測試 Fixture 更新隔離訂單的付款欄位，確認排序及效期不隨收款改變。Phase 05 已另以正式補款流程核對交易內快照同步。
- 03-01、03-02 驗證完整成立時間、同時成立時的票號順序、四層優先級、SINGLE 退讓與恢復，以及續約來源依生效日和票號降冪選取。異常付款組合均排除。記憶體測試另驗證 BuyAt、無訂單時的 IssuedAt 及跨批次票號。
- 03-03、03-04、03-05、03-08 涵蓋台灣日曆日 23:59:59 與隔日 00:00:00。續約票扣至剩餘 7 堂後連續重算三次，起迄日、剩餘堂數及來源票號一致。
- 03-06、03-07 驗證有效票不被搶占、未到接續日的票不阻擋下一張，以及 Paid 與 UnPaid 同時 Active 時拋錯。雙 SQL 連線各自開交易重算後僅一張 Active，學生快照與該票一致。

### 執行證據

由後端根目錄執行。日誌及兩份 TRX 存於 `%TEMP%\gym-03-green-bv18nj9k`。

- `dotnet build gym-system-backend.slnx --no-restore --no-incremental`，exit 0，12.34 秒。0 錯誤，既有 NU1902 × 3、NU1903 × 3、xUnit2031 × 5，無新增警告。詳見 `build.log`。
- `dotnet test gym-system-backend.slnx --no-restore --no-build --logger trx --results-directory "%TEMP%\gym-03-green-bv18nj9k"`，exit 0，43.19 秒。Application 353/353、API 311/311，共 664/664 通過，0 失敗、0 略過。詳見 `test.log` 及 TRX。
- 比對 `%TEMP%\gym-03-red-qeoedfau` 的 TRX，兩輪 664 例名稱一致。原 612 例通過、52 例失敗，本次全數通過。
