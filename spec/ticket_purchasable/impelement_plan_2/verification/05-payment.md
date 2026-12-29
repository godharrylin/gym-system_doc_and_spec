# 05 整筆補付款驗收

[必讀：測試命名與驗收回填](../README.md#測試命名與驗收回填) · 本階段自動化測試名稱須含 `05_NN`（NN 為兩位案例序號）。測試後逐案回填結果及實際測試名稱，人工項目標示「待人工驗收」。

[返回補付款規劃](../05-payment.md) · 議題 02、03。05-01 至 05-04 每案獨立建立一筆未付款訂單，三張單次票各 300 元，合計 900 元。

方案 B 共通檢查：補款不發券、不呼叫 `ReconcileAsync`。比對本單與其他票券的票號、數量、生命週期狀態、效期、堂數、續約關聯及候補順位，均不得因補款改變。快照同步只依目前票號是否屬於本單判斷。

| 編號 | 操作 | 預期結果 | 結果 |
|---|---|---|---|
| 05-01 | 從任一張票開啟收款確認，查詢欠款合計 | 顯示全單三張共 900 元，欠款只計一次 | 通過。三票共 900 元，按一筆明細清償。[07-16](07-queries.md) 已核對三張票連至同一訂單、欠款合計 900 元。<br>1 例通過<br>`Payment_05_01_ShouldCollectThreeTicketsAsOneReceivable`<br>2026-12-29 [Phase 08 08-05](08-ui.md) 自動化通過。P08-C 同單三張共 900 元，P08-11U 不同票入口指向同單。Admin 以 Chrome 代測 P08-Z05，訂單與三張票逐一開窗，均顯示同單三張共 900 元，返回共零次 POST。<br>`Pay_08_05_05_01_05_02_ShouldConfirmEntireOrder_WhenOpenedFromAnyPass`<br>`Account_08_01_05_01_ShouldKeepFullAccount_WhenThreePassesShareDebt` |
| 05-02 | 嘗試只收一張或只付 300 元 | 介面不提供部分收款，後端不能產生部分入帳 | 通過。HTTP 送入部分金額不會部分入帳。<br>2 例通過<br>`Payment_05_02_ShouldNeverPartiallySettleOneOfThreeTickets`（2 例）<br>2026-12-29 [Phase 08 08-05、08-07](08-ui.md) 自動化通過。P08-C3 僅一次全單收款。P08-Z05 四入口均無金額編輯或單張選取，返回未送 POST。另從票列確認一次，僅送 Cash，204 後全單清償。<br>`Pay_08_05_05_01_05_02_ShouldConfirmEntireOrder_WhenOpenedFromAnyPass`<br>`Pay_08_06_05_08_05_02_ShouldPostCashOnly_WhenCollectingExistingOrder` |
| 05-03 | A 已用完，B、C 尚未使用，方案調價後補款 | 仍一次收 900 元，訂單與全部明細已付款，各票使用狀態不變 | 通過。三張單次票合併及拆分明細，A 耗盡、B/C 未用。調價後同單僅收原額 900 元，狀態及順位不變。<br>`Payment_09_18_05_03_ShouldKeepThreePassesAndCollectOriginal900`（2 例）<br>原驗證：調價後按 1,960 元收取耗盡或過期舊單，保留他單快照。<br>4 例通過<br>`Payment_05_03_ShouldCollectOriginalAmountAfterPriceIncrease`<br>`Payment_05_03_ShouldKeepEndedPassAndOriginalAmount`（2 例）<br>`Payment_05_03_ShouldNotOverwriteActiveSnapshotForHistoricalDebt` |
| 05-04 | 兩個操作端從不同票同時確認收款 | 只有一次收款成功，無重複發券或入帳 | 通過。兩名操作者交換先後，只有首筆成功，記憶體首筆失敗後可重試。<br>3 例通過<br>`Payment_05_04_ShouldPreserveFirstReceiptWhenTwoOperatorsCompete`（2 例）<br>`Payment_05_04_ShouldWaitForFailedMemoryTransactionAndThenCollect`<br>2026-12-29 [Phase 08 08-07、08-08](08-ui.md) 自動化通過。P08-11U 由不同票開啟同單，A 成功、B 收到 409 並重查。原三票保留，欠款為零。<br>`Pay_08_07_05_04_ShouldSendOnceAndRefreshBoth_WhenDoubleClicked`<br>`Pay_08_08_05_04_ShouldRejectStaleConfirmationAndRefresh_WhenOtherDeskPaid` |

## 議題 03 資格變動後的收款

各案先建立符合資格的未付款訂單，記錄原成交金額、票號、有效期限及剩餘堂數，再改變指定條件。成功收款只清償原欠款，不得重複發券或改變原權益。

| 編號 | 操作 | 預期結果 | 結果 |
|---|---|---|---|
| 05-05 | 方案下架後補款 | 仍能收取訂單原價，無須重新上架 | 通過。方案下架後按原額清償，快照未被其他訂單取代。<br>2 例通過<br>`Payment_05_05_ShouldCollectDelistedPlanWithoutReplacingAnotherSnapshot`<br>`Payment_05_05_ShouldSettleAfterDelisting` |
| 05-06 | 新會員優惠資格失效後補款 | 按原優惠成交額收款，不改為一般售價 | 通過。新會員期限屆滿或已有購買紀錄，保留原優惠成交額。<br>4 例通過<br>`Payment_05_06_ShouldCollectAfterEligibilityLapses`<br>`Payment_05_06_ShouldKeepDiscountAfterNewOnlyExpires`（2 例）<br>`Payment_05_06_ShouldKeepDiscountWhenNewOnlyExpires` |
| 05-07 | 超過續約優惠期限後補款 | 保留原續約價、來源及接續日期 | 通過。逾期續約仍按原價收款，來源及接續日期不變。<br>1 例通過<br>`Payment_05_07_ShouldKeepExpiredRenewalTerms` |
| 05-08 | 停用會員帳號，櫃台從未付款篩選找到訂單並收款，再驗證進場 | 原額收款成功，帳號維持停用，失效權益未恢復，進場仍拒絕 | 通過。篩選找到停用會員，取帳務 OrderId 正式收款 100，欠款歸零並移出，帳號仍停用，進場回 GYM_ACCOUNT_INACTIVE。另見 [08-16 複核](08-ui.md#08-16-複核與補驗)，P08-R06 由未付款篩選進入，原額 1,960 元收款 204，會員仍停用且票券仍為 0/10。此次未重測進場。<br>`List_05_08_ShouldCollectFromDisabledMemberAccount`（1 例）<br>`Payment_05_08_ShouldCollectWithoutReactivatingStudent`（1 例）<br>`Payment_05_08_ShouldStillDenyAdmissionAfterDisabledMemberPays`（1 例）<br>[2026-12-29 Phase 07 本機 TRX](07-queries.md#2026-12-29-本機後端驗證)<br>2026-12-29 [Phase 08 08-06、08-07、08-22](08-ui.md) 自動化通過。P08-F 操作者確認未付款列表與補款，SQL 核對原額 1,960 元，仍停用、已過期且僅一票。入場拒絕沿用既有後端聯測，未重做實體門禁。<br>`BuyTicket_02_05_08_14_ShouldKeepExistingDebt_WhenContinuingWithEligiblePlan`<br>`Pay_08_06_05_08_05_02_ShouldPostCashOnly_WhenCollectingExistingOrder`<br>`Pay_08_06_05_08_ShouldKeepOriginalPrice_WhenPlanEndedAndPassExpired`<br>`Pay_08_07_05_08_ShouldRefreshSavedListAfterLastPayment_WhenMemberIsDisabled`<br>`StudentList_08_02_08_22_05_08_ShouldKeepKeywordAndCurrentPaidPass_WhenFilteringDebtors`<br>`StudentList_08_22_05_08_ShouldRestoreSavedQuery_WhenReturningAfterCollection` |
| 05-09 | 無收款權限者對停用會員的訂單直接呼叫付款 API | 拒絕收款，欠款、帳號及票券不變 | 通過。停用會員的欠款，匿名 401，Student、Instructor 及停用 Admin／Staff 403，拒絕無異動。啟用 Admin／Staff 收款 204，會員維持停用。<br>`Payment_09_18_05_09_ShouldProtectInactiveBuyer`（7 例）<br>原驗證：HTTP 與 Handler 驗證角色、操作者啟用狀態及稽核身分。<br>13 例通過<br>`Payment_05_09_ShouldEnforcePermissionInHandler`（6 例）<br>`Payment_05_09_ShouldUseAuthenticatedActiveOperator`（7 例） |
| 05-10 | 快照指向有效 A，另有不同訂單的同順位候補 B、C。B 較早成立、較晚收款，對照收款前後資料並在 A 到期後選票 | 補繳候補 B 不改變 A 的快照票號及付款狀態，成立時間、pass_sn、票數及順位不變。A 到期後先選 B | 通過。補收 B 不替換 A，A 到期後先選 B。<br>1 例通過<br>`Payment_05_10_ShouldNotReplaceCurrentWhenEarlierQueuePaysLast` |

## 整單鎖定與交易回復

使用同單兩筆明細，第一筆兩張各 300 元，第二筆一張 300 元。應收 900 元。併發案用兩條獨立連線，在先行交易取得鎖後啟動另一交易，交換先後再測。重複付款沿用 05-04，付款與取消交叉測試見 [06-11](06-cancellation.md)。

| 編號 | 操作 | 預期結果 | 結果 |
|---|---|---|---|
| 05-11 | 兩筆明細均未付款，快照指向第二筆的票，從任一張票整筆收款 | 主檔更新 1 筆，明細更新 2 筆，均為 `Paid`，三張票保持不變。快照僅付款狀態同步為 `Paid`。全單同時刻收款一次，總額 900 元，核對付款方式、金額、原優惠與操作者 | 通過。兩筆明細共三張票一次清償，核對 Cash、同一時間及操作者。命中第三張只同步付款狀態。<br>4 例通過<br>`Payment_05_11_ShouldMatchDepletedOrLeaveNullSnapshot`（2 例）<br>`Payment_05_11_ShouldPayBothItemsAndMatchThirdTicket`<br>`Payment_05_11_ShouldSettleEveryMemoryItemWithoutChangingSnapshotTime` |
| 05-12 | 分別模擬無明細、第二筆已付款、已取消或金額不符 | 讀取完整集合後整筆拒絕，不能只結清第一筆 | 通過。異常主檔、明細、金額與票券均整單拒絕，資料不變。三種主檔狀態的 409 訊息可區分。<br>13 例通過<br>`Payment_05_12_ShouldDistinguishDifferentRejectionReasons`<br>`Payment_05_12_ShouldRejectWholeOrderAndLeaveAllRowsUntouched`（12 例） |
| 05-13 | 模擬部分更新後例外、更新筆數少於鎖定筆數或快照同步後提交前失敗 | 回復主檔、全部明細、快照付款狀態及操作紀錄，不留下部分收款 | 通過。主檔更新後、明細筆數不足、快照同步前、提交前四處注入失敗，交易完整回滾、釋鎖並可重試。<br>`Payment_09_18_05_13_ShouldRollbackAndReleaseLocks`（4 例）<br>原驗證：SQL 與記憶體均在快照同步後、提交前注入失敗並回復。<br>2 例通過<br>`Payment_05_13_ShouldRestoreMemoryAfterCommitFailure`<br>`Payment_05_13_ShouldUndoSnapshotAndPaymentWhenCommitFails` |
| 05-14 | 追蹤付款 SQL、連線與交易識別碼，檢查實際計畫及鎖定事件。分測快照命中、指向他單（補繳已用完或已過期票）、無快照票及同單競爭 | 交易前預查 `orders.orders_buyer_id`（對應 `sdt_profile.usr_id`）。同一連線及交易內以 `WITH (UPDLOCK, HOLDLOCK)` 先由 `LockOwnerAsync` 鎖 `sdt_profile`，再單獨鎖 `orders`，最後一次集合鎖定全部 `order_items`。單筆與多筆明細取鎖查詢次數相同，不跨層 JOIN 取鎖、不逐鍵查詢、不取票券更新鎖。競爭交易在持有人根鎖等待，鎖後重驗歸屬及付款狀態。僅 `sdt_cur_ticket_id` 命中本單時直接更新 `sdt_profile.sdt_cur_ticket_payment_state = 'Paid'`，其餘快照不變。不發券、不呼叫 `ReconcileAsync`，不推進任何票券生命週期 | 通過。SQL 追蹤確認交易前預查、同連線三層鎖、根鎖等待及歸屬變更拒絕。快照分支另見 05-03、10、11。[Wave 2 本機驗證](09-integration.md#wave-2-本機驗證) 確認訂單等值 Seek、三種快照與三層鎖序。<br>`Payment_09_15_05_14_ShouldBindExactAnsiOrderKeysWithoutTruncation`（1 例）<br>`Payment_09_15_05_14_ShouldRemoveXeOnAbort`（2 例）<br>`Payment_09_15_05_15_ShouldSerializeAtOwner`（12 例）<br>原 6 例通過<br>`Payment_05_14_ShouldLockOwnerThenHeaderThenAllItems`（2 例）<br>`Payment_05_14_ShouldNeverCallLifecycleService`<br>`Payment_05_14_ShouldPreserveOriginalPassWithoutReconcile`<br>`Payment_05_14_ShouldRejectChangedBuyerWithoutTakingAnotherRoot`<br>`Payment_05_14_ShouldWaitAtOwnerWithoutHoldingOrderLock` |
| 05-15 | 同會員補款與購票並行，再測補款與進場並行 | 只有購票會發券，付款不改變候補順位或進場資格，無逆序回鎖持有人 | 通過。購票與進場分別和補款並行，張數、當前票及進場票正確。[Wave 2 本機驗證](09-integration.md#wave-2-本機驗證) 以同步點強制交換先後，6 組同會員根鎖等待、6 組不同會員獨立完成。<br>`Payment_09_15_05_15_ShouldSerializeAtOwner`（12 例，含取消對照）<br>原 2 例通過<br>`Payment_05_15_ShouldSerializeAdmissionWithCollection`<br>`Payment_05_15_ShouldSerializePurchaseWithCollection`<br>2026-12-29 交叉參照 [06-11](06-cancellation.md)。`Cancel_06_11_05_15_ShouldSerializePaymentAndRepeat`（3 例）通過，涵蓋付款與取消交換先後及重複取消。 |

## [08 櫃台走查對照](08-ui.md)

| 案例 | 對應項目 | 核對內容 |
|---|---|---|
| 05-01 | 08-05 | 任一票進入相同訂單，三張共 900 元只計一次 |
| 05-02 | 08-05、08-07 | 不可選部分票或改金額，僅送整單 Cash |
| 05-04 | 08-07、08-08 | 同單防重送，兩端從不同票送出，僅一端成功，另一端顯示拒絕並重查 |
| 05-08 | 08-06、08-07、08-22 | 停用會員可依原條件查到、進詳情及按原額收款，最後欠款清償後移出。不新增帳號標籤或推測狀態 |

2026-12-30 [Wave 2 本機驗證](09-integration.md#wave-2-本機驗證) 補齊 05-14、05-15，Phase 05 業務驗收 15/15 通過，0 案部分執行，結案。05-12 的 nullBuyer 清理已修正，重驗無殘留。

2026-12-30 [Wave 1 本機驗證](09-integration.md#wave-1-本機驗證) 補齊 05-03、05-09、05-13，累計 13/15 通過。05-14、05-15 部分執行，待 Wave 2。

2026-12-29 更新後共 10 案通過、5 案部分執行。05-01、05-02、05-04、05-08 已補走查，詳見 [08 第二輪證據](08-ui.md#第二輪驗收證據)。05-03、05-09、05-13～05-15 的剩餘情境不屬 Phase 08，沿用各案原分工。

## 跨階段聯測

七項均通過，使用正式 `PayOrderHandler` 與本機 SQL Server 交易。HTTP 身分驗證另見 05-09。

| 案例 | 結果 | 自動化證據 |
|---|---|---|
| [02-06](02-issuance.md) | 通過。未付款續約票保留原來源與候補狀態 | 1 例通過<br>`Payment_02_06_ShouldKeepQueuedRenewalSource` |
| [02-13](02-issuance.md) | 通過。註冊併購與既有會員均只清償一次，原票及使用紀錄不變 | 2 例通過<br>`Payment_02_13_ShouldSettleOnlyOnceWithoutReplacingUsedPass`（2 例） |
| [03-01](03-lifecycle.md) | 通過。補款後維持原排隊順序 | 1 例通過<br>`Payment_03_01_ShouldPreserveQueueBeforeNextReconcile` |
| [03-03](03-lifecycle.md) | 通過。提前續約仍於 01/01 接續 | 1 例通過<br>`Payment_03_03_ShouldKeepJanuaryFirstAfterCollection` |
| [03-04](03-lifecycle.md) | 通過。寬限期續約仍於 01/03 接續 | 1 例通過<br>`Payment_03_04_ShouldKeepGraceDateAfterCollection` |
| [03-08](03-lifecycle.md) | 通過。耗盡後續約仍以成立日接續 | 1 例通過<br>`Payment_03_08_ShouldKeepOrderDateAfterCollection` |
| [04-04](04-access.md) | 通過。兩次進場均使用 B，保留進場證據，C 仍候補 | 1 例通過<br>`Payment_04_04_ShouldKeepEntryEvidenceAcrossRealCollection` |

## 2026-12-29 本機執行證據

後端 `d4e299d`、文件 `b15eb65` 加工作樹變更。使用 .NET 10、SQL Server GymDB 隔離測試資料與記憶體替身。當時 15 案中 6 案通過、9 案部分執行。當時補款與取消競爭另待 06-11，未部署或執行前端、實體門禁與人工驗收。最新統計見上方 08 櫃台走查對照。

- 後端根目錄執行 `dotnet build gym-system-backend.slnx --no-restore --no-incremental`，exit 0，14.80 秒。0 錯誤，既有 NU1902 × 3、NU1903 × 3、CreditReservation xUnit2031 × 5，0 新增警告。
- 測試程序已設定 `TEST_DB_CONNECTION`。執行 `dotnet test gym-system-backend.slnx --no-build --no-restore` 並指定 TRX logger 及暫存目錄，exit 0，53.97 秒。Application 362/362、API 440/440，0 失敗、0 略過。
- 本機 `%TEMP%\phase05-green-cgr2smt4` 內有 `build.log`、`test.log`、Application `green_net10.0_20261229074406.trx` 與 API `green_net10.0_20261229074450.trx`。以含參數的測試名稱比對 `%TEMP%\phase05-ubs5172a` 紅燈 TRX，原 742 綠、60 紅共 802 例全部保留且通過。
