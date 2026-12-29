# 06 未付款訂單取消驗收

[必讀：測試命名與驗收回填](../README.md#測試命名與驗收回填) · 本階段自動化測試名稱須含 `06_NN`（NN 為兩位案例序號）。測試後逐案回填結果及實際測試名稱，人工項目標示「待人工驗收」。

[返回取消規格 D1～D10](../06-cancellation.md) · 使用獨立測試資料，除特別說明外，每筆訂單只有一張未付款票。

## D10　驗收分工與結果

下列每案均由 **06 後端自動化** 驗證業務結果、API 或交易。涉及查詢及畫面者按下表另由 07、08 驗證。各案「結果」須分列實際完成的階段、測試名稱、證據與待驗部分。下方補充情境沿用所列原案編號，全部必要情境完成才可通過。本機後端 919 例通過。合併 2026-12-29 Phase 08 走查後，當時 21 案通過、2 案部分執行（06-04、06-05）。2026-12-30 [Wave 1 本機驗證](09-integration.md#wave-1-本機驗證) 補齊兩案，Phase 06 共 23/23 通過，0 案部分執行，結案。

| 案例 | 06 後端自動化 | 07 查詢 | 08 前端 |
|---|---|---|---|
| 06-01～06-06 | 取消資格、權限、防繞道、證據、重算與快照 | — | — |
| 06-07 | 直接呼叫 API 驗證原因 | — | 確認視窗缺值、空字串、全空白均阻擋 |
| 06-08 | 中文原因及同批稽核 | — | — |
| 06-09 | 取消後狀態、欠款計算依據、進場、補款與重送拒絕 | 會員票券保留已取消歷史，欠款查詢排除此單 | 顯示已取消，無補款或重複取消操作 |
| 06-10～06-11 | 回滾、雙向競爭與設備空窗 | — | — |
| 06-12～06-13 | 續約關聯重驗與回傳票號 | — | 已付／未付關聯提示，確認後新增續約仍顯示關聯票號 |
| 06-14～06-16 | 整單拒絕、成功及關聯票號 | — | 從單票操作仍須整單確認，不提供部分取消，呈現拒絕原因 |
| 06-17 | 可疑時間範圍與人工核對回應 | — | 顯示人工核對提示，不提供強制取消 |
| 06-18～06-23 | 重新提交、集合鎖、競爭、重算及回滾 | — | — |

### [08 櫃台走查對照](08-ui.md)

| 案例 | 對應項目 | 核對內容 |
|---|---|---|
| 06-07 | 08-09 | 缺值、空字串、全空白不送出，中文原因去首尾空白 |
| 06-09 | 08-10、08-19、08-22 | 07 已核對查詢。畫面保留取消歷史、不計欠款、移除操作並重查列表 |
| 06-12 | 08-12、08-18 | 已付及未付關聯續約均阻擋，列出關聯票號 |
| 06-13 | 08-12、08-18 | 開窗後新增關聯，409 顯示票號，普通候補對照 |
| 06-14 | 08-11、08-18 | 任一票已使用，從其他票也不能取消全單 |
| 06-15 | 08-09、08-10 | 不可取消單張，確認後三票同步取消，欠款只移除一次 |
| 06-16 | 08-12、08-18 | 三票中一張綁定續約即阻擋全單並列關聯票 |
| 06-17 | 08-13、08-18 | 顯示人工核對提示，保留欠款，不可強制取消 |

2026-12-29 已補八案，06-17 已用無票號出席資料完成帳務 GET 與畫面聯測。06-04 的過期且曾使用 API 情境及 06-05 的舊入口錯誤雙鍵注入仍待後端補驗，不屬 Phase 08。

## 整單取消與使用證據

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 06-01 | 取消未使用的待啟用票 | 成功，其他當前票不受影響 | 通過。取消候補後，當前票與快照時間不變。<br>`Cancel_06_01_ShouldPreserveCurrentAndSnapshotTime`（1 例） |
| 06-02 | A 自動啟用十天，僅有驗票失敗。取消 A，較晚成立的普通候補 B 符合接續條件 | 立即啟用 B，不需另一次進場 | 通過。取消當前票立即接續普通候補，無票時清空六欄。<br>`Cancel_06_02_06_04_06_11_04_06_ShouldUseOriginalEntry`（6 例）<br>`Cancel_06_02_06_15_ShouldPublishWholeOrder`（2 例）<br>`Cancel_06_02_ShouldPromoteQueueOrClearAllFields`（2 例） |
| 06-03 | 1 月到期未使用，6 月才取消 | 取消前仍欠款，可取消，無時間限制 | 通過。過期數月仍可取消，保留效期與來源，未重開原寬限期。<br>`Cancel_06_03_06_15_PreservesDatesAndSource`（3 例）<br>`Cancel_06_03_ExpiredChildDoesNotExtendGrace`（1 例）<br>`Cancel_06_03_ShouldPreserveExpiredRenewalWithoutReopeningGrace`（1 例） |
| 06-04 | 分別以成功進場後立即離場、只有出席、只有扣次三組資料呼叫取消 API | 各自拒絕，過期後亦同，保留欠款 | 通過。過期票有進場即離場、出席、扣次或沖銷歷史均回 409 ORDER_TICKET_USED，保留欠款且無成功稽核。另驗未用票對照。<br>`Cancel_09_18_06_04_ShouldCheckEvidenceAfterExpiry`（5 例）<br>原驗證：成功進場即離場、孤立出席、扣次及沖銷後歷史均阻擋。<br>`Cancel_06_02_06_04_06_11_04_06_ShouldUseOriginalEntry`（6 例）<br>`Cancel_06_04_04_07_ShouldRejectIsolatedUseWithoutEntry`（5 例）<br>`Cancel_06_04_06_11_06_17_ShouldClassifyReservation`（5 例）<br>`Evidence_06_04_06_11_06_17_ClassifiesBoundHistory`（13 例）<br>`Evidence_06_04_06_17_HandlesConflictsAndReversals`（1 例）<br>`Memory_06_04_06_11_06_17_RejectsThenRechecks`（3 例） |
| 06-05 | 對已用完、已取消、已付款票各呼叫未付款取消 API | 均拒絕，不新增成功稽核 | 通過。舊入口拒絕錯鍵、缺鍵、跨已付訂單及異主配對，409 TICKET_PASS_CANNOT_CANCEL，合法已付續約 204。既有整單耗盡、已取消及已付款拒絕案例一併通過。<br>`Cancel_09_18_06_05_ShouldRejectBrokenRenewalLinks`（5 例）<br>原驗證涵蓋耗盡、已取消與付款拒絕、兩入口驗權、停用會員保持停用，以及舊入口拒絕未付與混合配對。<br>`Cancel_06_05_06_12_06_19_06_20_RejectsBeforeWrite`（8 例）<br>`Cancel_06_05_06_14_06_20_ShouldRejectEntireOrder`（5 例）<br>`Cancel_06_05_06_22_InactiveBuyerReconcilesOnceUnderOriginalLocks`（1 例）<br>`Cancel_06_05_DeniesUnauthorizedActorBeforeLookup`（2 例）<br>`Cancel_06_05_ShouldCloseLegacyHandlerBypass`（4 例）<br>`Cancel_06_05_ShouldIdentifyMissingOrder`（1 例）<br>`Cancel_06_05_ShouldProtectBothRoutes`（11 例） |
| 06-06 | 另一張票曾成功進場，目標票無使用證據 | 其他票的使用不阻擋目標票取消 | 通過。明確他票與成立前不明紀錄均放行，歸屬矛盾依完整時間判斷。<br>`Cancel_06_06_06_17_ShouldScopeUnknownEvidence`（6 例）<br>`Cancel_06_06_ShouldDisregardOtherTicketEntry`（1 例）<br>`Evidence_06_06_06_17_UsesFullTimestamp`（3 例） |
| 06-07 | 前端及直接呼叫 API 測試缺值、空字串及全空白原因 | 拒絕，訂單與票券不變 | 通過。缺原因、空字串與全空白回 400，訂單不變。<br>`Cancel_06_07_RequiresReasonBeforeLookup`（1 例）<br>`Cancel_06_07_ShouldRequireReason`（3 例）<br>2026-12-29 [Phase 08 08-09](08-ui.md) 自動化通過。P08-D 確認未填、清空與全空白均無法送出，確認返回不變。正式取消後稽核原因為「櫃台誤購」。<br>`Cancel_08_09_06_07_ShouldBlockSubmission_WhenReasonIsMissing`<br>`Cancel_08_09_06_07_ShouldBlockSubmission_WhenReasonIsEmpty`<br>`Cancel_08_09_06_07_ShouldBlockSubmission_WhenReasonIsWhitespace` |
| 06-08 | 填寫中文原因「櫃台誤購」後取消，查詢同批稽核 | 訂單與明細各有 UnPaid 到 Cancel 紀錄，原因、流水號、操作人及時間正確 | 通過。同批主檔與明細稽核保留去空白的中文原因、操作人及時間。<br>`Cancel_06_08_06_15_06_19_ShouldAuditAllRowsWithOneLockPerLayer`（2 例）<br>`Cancel_06_08_06_15_RejectsRepeatAndPreservesAmounts`（1 例）<br>`Memory_06_08_06_11_HoldsOwnerUntilPublishingOneBatch`（1 例） |
| 06-09 | 查會員詳情、欠款、入場與補款 | 已取消仍可見，原票不可使用、補款或再取消，該筆不計欠款 | 通過。正式取消後原票與訂單仍可查，原額 100、欠款 0，收款與兩種取消均關閉。原票進場、補款與重送拒絕。另有欠款仍列入，最後取消才移出。<br>`List_07_25_ShouldPageDistinctDebtorsUntilLastCancellation`（1 例）<br>`Account_06_09_ShouldKeepCancelledHistoryWithoutDebt`（1 例）<br>`Cancel_06_09_ShouldRetainHistoryButBlockEntryAndPayment`（1 例）<br>[2026-12-29 Phase 07 本機 TRX](07-queries.md#2026-12-29-本機後端驗證)<br>2026-12-29 [Phase 08 08-10、08-19、08-22](08-ui.md) 自動化通過。P08-D 畫面、CSV、SQL 及 API 一致，三票保留，欠款為零且不再有操作。入場與補款拒絕沿用既有後端驗證。<br>`Account_08_19_06_09_ShouldKeepCancelledHistory_WhenPaid`<br>`Actions_08_19_06_09_ShouldHideAll_WhenCancelledPaid`<br>`Account_08_19_06_09_ShouldKeepCancelledHistory_WhenCancel`<br>`Actions_08_19_06_09_ShouldHideAll_WhenCancelledCancel` |
| 06-10 | 測試環境模擬稽核寫入失敗 | 訂單、明細、票券及候補狀態全部回復，無部分成功紀錄 | 通過。SQL 稽核寫入失敗與記憶體提交前中止都回滾，重試可取得鎖。<br>`Cancel_06_10_06_23_ShouldDiscardStagedChangesAndReleaseOwner`（1 例）<br>`Cancel_06_10_06_23_ShouldUndoFailedWriteAndUnlock`（3 例）<br>`Memory_06_10_06_23_DiscardsAllWrites`（3 例） |
| 06-11 | 分別並行取消與付款、首次使用、重複取消 | 不得同時取消又付款或使用，成功取消最多一批稽核 | 通過。強制交換付款與取消順序，重複取消僅一批稽核。Requested 暫停，成功後重送拒絕。失敗與 Unknown 各用獨立資料驗證。<br>`Cancel_06_02_06_04_06_11_04_06_ShouldUseOriginalEntry`（6 例）<br>`Cancel_06_04_06_11_06_17_ShouldClassifyReservation`（5 例）<br>`Cancel_06_11_05_15_ShouldSerializePaymentAndRepeat`（3 例）<br>`Evidence_06_04_06_11_06_17_ClassifiesBoundHistory`（13 例）<br>`Memory_06_04_06_11_06_17_RejectsThenRechecks`（3 例）<br>`Memory_06_08_06_11_HoldsOwnerUntilPublishingOneBatch`（1 例） |
| 06-12 | 未使用且未付款的 A 綁定續約票 B，分別測試 B 已付款、未付款，從畫面及 API 嘗試取消 A | 均拒絕並提示先處理 B，A、B 與欠款均不變，無取消成功紀錄 | 通過。已付及未付續約均阻擋，回傳子票號。<br>`Cancel_06_05_06_12_06_19_06_20_RejectsBeforeWrite`（8 例）<br>`Cancel_06_12_06_13_06_16_ShouldRecheckNewChild`（4 例）<br>2026-12-29 [Phase 08 08-12、08-18](08-ui.md) 自動化通過。P08-12P、12U 於續約仍綁定時，原單入口均停用，提示關聯票號，直送 API 均 409，原帳務不變。<br>`Cancel_08_18_08_12_06_12_06_16_ShouldExplainDisabledOrder_WhenGetReturnsORDER_RENEWAL_BOUND`<br>`Cancel_08_18_08_12_06_12_06_16_06_13_ShouldRefreshAndExplain_When409ORDER_RENEWAL_BOUND` |
| 06-13 | 開啟確認視窗後才成立關聯續約 B，再送出取消 A | 後端重查並拒絕，畫面顯示關聯票號。對照 06-02，普通候補不阻擋取消 | 通過。送出前新增續約會重新檢查，普通候補不阻擋。<br>`Cancel_06_12_06_13_06_16_ShouldRecheckNewChild`（4 例）<br>2026-12-29 [Phase 08 08-12、08-18](08-ui.md) 自動化通過。P08-12W 開窗後新增續約，送出 409 並顯示新票號，仍欠 1,960 元。12Q 普通候補對照可開窗。<br>`Cancel_08_18_08_12_06_12_06_16_06_13_ShouldRefreshAndExplain_When409ORDER_RENEWAL_BOUND`<br>`Cancel_08_18_06_13_ShouldPreserveReasonAndIds_WhenClientReadsConflict` |
| 06-14 | 同單三張，A 已使用、B 和 C 未使用，從 B 嘗試取消 | 全單拒絕，三張狀態及欠款不變 | 通過。三票中任一張耗盡即拒絕全單。<br>`Cancel_06_05_06_14_06_20_ShouldRejectEntireOrder`（5 例）<br>2026-12-29 [Phase 08 08-11、08-18](08-ui.md) 自動化通過。P08-11U 其中一票有入場證據，三個入口均停用，API 拒絕後仍欠 900 元。之後另測雙櫃台補款。<br>`Cancel_08_18_08_11_06_14_ShouldExplainDisabledOrder_WhenGetReturnsORDER_TICKET_USED`<br>`Cancel_08_18_08_11_06_14_ShouldRefreshAndExplain_When409ORDER_TICKET_USED` |
| 06-15 | 同單三張均未使用且符合取消條件，先嘗試只取消 B，再確認整筆取消 | 不允許部分取消。整筆確認後三張同步取消，欠款移除一次，歷史保留 | 通過。指定部分票號被拒，整單三張同步取消，保留成交與歷史。<br>`Cancel_06_02_06_15_ShouldPublishWholeOrder`（2 例）<br>`Cancel_06_03_06_15_PreservesDatesAndSource`（3 例）<br>`Cancel_06_08_06_15_06_19_ShouldAuditAllRowsWithOneLockPerLayer`（2 例）<br>`Cancel_06_08_06_15_RejectsRepeatAndPreservesAmounts`（1 例）<br>`Cancel_06_15_ShouldRefusePartialSelection`（1 例）<br>2026-12-29 [Phase 08 08-09、08-10](08-ui.md) 自動化通過。P08-D 確認無單票取消入口，連點只送一次，無同單補款。三票均取消，900 元欠款僅移除一次。<br>`Cancel_08_09_06_15_ShouldSendOnlyTrimmedReason_WhenConfirmed`<br>`Cancel_08_10_08_07_06_15_ShouldLockOnlySameOrder_WhenFirstIspay`<br>`Cancel_08_10_08_07_06_15_ShouldLockOnlySameOrder_WhenFirstIscancel` |
| 06-16 | 同單三張均未使用，但一張仍綁定未取消的續約票 | 拒絕整筆取消並提示先處理關聯續約票 | 通過。多票中一張綁定子票即可阻擋整單。<br>`Cancel_06_12_06_13_06_16_ShouldRecheckNewChild`（4 例）<br>2026-12-29 [Phase 08 08-12、08-18](08-ui.md) 自動化通過。P08-12T 單一關聯阻擋三票整單並顯示 PASS20261228029731，API 409 後仍欠 5,880 元。<br>`Cancel_08_18_08_12_06_12_06_16_ShouldExplainDisabledOrder_WhenGetReturnsORDER_RENEWAL_BOUND`<br>`Cancel_08_18_08_12_06_12_06_16_06_13_ShouldRefreshAndExplain_When409ORDER_RENEWAL_BOUND` |
| 06-17 | 進場紀錄無法辨識使用的票券，從畫面及 API 嘗試取消 | 整筆暫停取消，提示人工確認，欠款與原狀態保留 | 通過。未知結果、未確認 Fixed、NeedsReview 及成立時間起的不明紀錄須核對，forceCancel 無法繞過。<br>`Cancel_06_04_06_11_06_17_ShouldClassifyReservation`（5 例）<br>`Cancel_06_06_06_17_ShouldScopeUnknownEvidence`（6 例）<br>`Evidence_06_04_06_11_06_17_ClassifiesBoundHistory`（13 例）<br>`Evidence_06_04_06_17_HandlesConflictsAndReversals`（1 例）<br>`Evidence_06_06_06_17_UsesFullTimestamp`（3 例）<br>`Memory_06_04_06_11_06_17_RejectsThenRechecks`（3 例）<br>2026-12-29 [Phase 08 08-13、08-18](08-ui.md) 自動化通過。P08-11A 模擬 GET 顯示人工核對提示，保留欠款與補款，無強制取消。[第二輪](08-ui.md#第二輪驗收證據) Chrome 代測 P08-Z13。GymDB 的 CheckIn 未綁票號，真實 GET 回 ORDER_USAGE_REVIEW_REQUIRED，兩處取消均停用，保留欠款 1,960 元。取消 API 拒絕沿用本列後端測試，未對 Z13 發出取消。[08-16 複核](08-ui.md#08-16-複核與補驗)另存 Z13 的遮蔽截圖及 GET 紀錄。<br>`Cancel_08_18_08_13_06_17_ShouldExplainDisabledOrder_WhenGetReturnsORDER_USAGE_REVIEW_REQUIRED`<br>`Cancel_08_18_08_13_06_17_ShouldRefreshAndExplain_When409ORDER_USAGE_REVIEW_REQUIRED`<br>`Cancel_08_13_06_17_ShouldKeepDebtWithoutForce_WhenAuditFails` |
| 06-18 | 分別核對出已使用與全單未使用兩種結果 | 已使用禁止取消。確認全單未使用且其餘條件均通過才可整筆取消，保留取消稽核並依統一順位重選候補票 | 通過。解除待核對後重新鎖定並核對，用過拒絕，未用成功。新增續約及已付拒絕另案驗證。<br>`Cancel_06_18_ShouldRevalidateAfterReview`（2 例） |

## 多明細取消與交易回復

06-19～06-23 使用同單兩筆明細，分別包含兩張及一張票。**06-11 是補款與取消雙向競爭的主案**，使用兩條獨立 SQL 連線，強制交換先後順序，記錄等待方取得根鎖後重驗的結果。付款先完成則取消失敗，取消先完成則付款失敗。首次使用及重複取消也須核對最終狀態與成功稽核批數。交叉參照 [05-15](05-payment.md) 的補款與購票／進場競爭，保留原案編號及範圍。

| 編號 | 操作 | 預期結果 | 結果 |
|---|---|---|---|
| 06-19 | 三張票皆符合取消資格，核對 SQL 與稽核 | 同一交易先取得持有人鎖，再單獨鎖主檔。明細與受影響票券各用一次集合鎖定查詢，查詢次數不隨筆數增加。取消一筆主檔、兩筆明細及三張目標票，稽核涵蓋主檔與兩筆明細 | 通過。單明細與雙明細均依序取四層集合鎖，三票同步異動，稽核筆數正確。<br>`Cancel_06_05_06_12_06_19_06_20_RejectsBeforeWrite`（8 例）<br>`Cancel_06_08_06_15_06_19_ShouldAuditAllRowsWithOneLockPerLayer`（2 例） |
| 06-20 | 僅第二筆明細的一張票已使用，另測預查後持有人不一致 | 兩案皆整筆拒絕，不回頭追加持有人鎖，不留下部分取消 | 通過。第二筆明細耗盡、異主及預查後換人均拒絕，沒有追加根鎖。<br>`Cancel_06_05_06_12_06_19_06_20_RejectsBeforeWrite`（8 例）<br>`Cancel_06_05_06_14_06_20_ShouldRejectEntireOrder`（5 例）<br>`Cancel_06_20_ShouldRejectChangedBuyerWithoutSecondRoot`（1 例） |
| 06-21 | 取消與課程扣次並行，再測取消與購買續約票並行 | 不得同票既取消又扣次；續約成立則拒絕取消來源，來源先取消則不得以它續約 | 通過。扣次先完成則取消拒絕。續約與取消交換順序後只有先完成者成功。<br>`Cancel_06_21_ShouldSerializeRenewal`（2 例）<br>`Cancel_06_21_ShouldWaitForDebitAndKeepConsumedTicket`（1 例） |
| 06-22 | 取消與候補啟用並行，追蹤重算呼叫及實際鎖定事件 | 後到交易在同一持有人鎖等待，取得鎖後重驗。不重複啟用，不另開交易，不在票券鎖後逆序取得新上層鎖 | 通過。兩種先後順序均只啟用一次。共同服務已鎖定入口一次，SQL 命令與雙連線等待已驗證。<br>`Cancel_06_05_06_22_InactiveBuyerReconcilesOnceUnderOriginalLocks`（1 例）<br>`Cancel_06_22_ShouldPromoteExactlyOnce`（2 例） |
| 06-23 | 模擬明細更新筆數不符或生命週期重算失敗 | 訂單、全部明細、票券、會員目前方案及稽核一併回復 | 通過。明細筆數不符與快照異動失敗回復整單。記憶體於快照完成後注入失敗，工作副本與稽核均捨棄。<br>`Cancel_06_10_06_23_ShouldDiscardStagedChangesAndReleaseOwner`（1 例）<br>`Cancel_06_10_06_23_ShouldUndoFailedWriteAndUnlock`（3 例）<br>`Memory_06_10_06_23_DiscardsAllWrites`（3 例） |

## 06 後端必驗補充情境

### D1～D3　入口、權限與回應

- **06-05**　直接呼叫舊 `POST /api/v1/ticket-passes/{passId}/cancel` 與 `CancelQueuedRenewalAsync`。未付款續約必須拒絕（HTTP 409），混合付款配對、錯誤訂單／明細雙鍵亦不得通過。合法 Paid／Paid 待啟用未使用續約仍可單票取消，主檔與明細保持 Paid，既有取消、承接及重試案例須回歸。
- **06-05**　兩入口分別驗證未登入 401、無權限／角色停用／操作者帳號停用 403、啟用 Admin 及 Staff 可操作。另直接測 Application 權限檢查。停用會員未付款單可由合格操作者取消，會員仍停用。不得採信本文偽造的操作者。
- **06-07、06-08、06-15**　新 `POST /api/v1/orders/{orderId}/cancel` 缺原因或空白回 400 `CANCELLATION_REASON_REQUIRED`，查無訂單回 404 `ORDER_NOT_FOUND`。只指定部分票號不得造成任何取消。以 `{ "reason": "  櫃台誤購  " }` 整單成功回 204，稽核原因去除首尾空白。逐項比對 JWT `sub`、伺服器操作時間、主檔及明細更新人時、票券 `update_pn`／`update_dt`。
- **整單 409 合約**　下列各案均核對 `code = ORDER_CANCELLATION_REJECTED`、對應 `reasonCode`、可顯示的 `message`，關聯續約須附 `relatedPassIds`。拒絕不得留下部分異動或新增成功稽核。

| 案例 | reasonCode | 測試資料 |
|---|---|---|
| 06-05 | `ORDER_NOT_UNPAID` | 已付、部分付款 |
| 06-19、06-20 | `ORDER_INCONSISTENT` | 缺明細、非 Ticket、付款資料矛盾、金額或張數不符、錯誤雙鍵、異主票 |
| 06-20 | `ORDER_OWNER_CHANGED` | 預查與鎖後主檔購買人不同 |
| 06-05、06-11 | `ORDER_ALREADY_CANCELLED` | 已取消、重複取消的後到者 |
| 06-04、06-05、06-14 | `ORDER_TICKET_USED` | 確認曾使用、已耗盡、整單中任一票曾使用 |
| 06-12、06-13、06-16 | `ORDER_RENEWAL_BOUND` | 未取消子票，含已付、未付及送出前才成立 |
| 06-11 | `ORDER_USAGE_PENDING` | 設備回覆前或仍有有效暫占 |
| 06-17 | `ORDER_USAGE_REVIEW_REQUIRED` | 設備不明、占用待核對、證據矛盾或可疑歸屬 |

### D6～D8　使用證據、時間邊界與歷史

- **06-02、06-04、06-06**　聯測 [04-06、04-07](04-access.md)。按不可變 `device_record.ticket_pass_id` 查 `direction=1 AND outcome='Succeeded' AND is_simulated=0 AND affects_presence=1`。即使立即出場、出席改選他票或清空，原進場票仍拒絕取消。自動啟用、失敗、拒絕及模擬事件單獨存在時不阻擋。明確他票紀錄不得誤擋目標。
- **06-04、06-05**　隔離其他證據，分測可靠歸屬的 `CheckIn`、`CheckOut`、歷史 `Consume`、`Consume` 後已 `Reverse` 且堂數恢復、`Depleted`、`credits_remaining < credits_total`，各自判已使用。
- **06-11**　進場準備已提交、已綁票且 `outcome='Requested'` 時暫停設備回覆，取消須回處理中。設備回覆後重新申請，真實成功判已使用，失敗且無其他阻擋則可取消，`Unknown` 轉人工核對。反向先取消時不得再以原票進場。
- **06-04、06-11、06-17**　五種額度占用分別建案。`Consumed` 判已使用，`Reserved` 有效時判處理中，`Fixed` 有確認出席則已使用、無佐證交人工核對，`NeedsReview` 交人工核對，`Released` 無其他證據可取消。另測堂數或證據矛盾須人工核對。
- **06-06、06-17**　同會員未歸屬（含 `ticket_pass_id IS NULL`）或歸屬矛盾的真實進場、出席各測早於、等於、晚於完整 `orders_create_dt`。等於及晚於且可能涉及本單才交人工核對。早於成立、其他會員、明確他票均不誤擋。`forceCancel=true` 不得繞過。
- **06-18**　以已釐清證據的獨立資料重送，驗證重新預查、四層鎖及整單重驗。確認已使用須拒絕，未使用但新增續約或已付款仍拒絕，全部合格才成功。原進場票號不變，不需新增人工審核表或審核 UI。
- **06-03、06-15**　核對獨立 Domain 轉換，過期未使用票也寫 `valid_status='Cancelled'`、`end_reason='Cancelled'`、`ended_at=cancelledAt`。原效期、續約來源、票號、成交、優惠、堂數歷史保持，明細付款時間仍 NULL。另取消已超過來源原寬限期的過期未付款續約票，更新結束時間後仍不得重開續約重試。

### D4～D5、D9　鎖定、重算與雙邊回滾

- **06-19、06-20**　對照單票與多明細，追蹤 `IOrderCancellationRepository` 所在交易的實際命令、參數與次數。依序 `sdt_profile → orders → order_items → sdt_ticket_pass`，各層一次 `WITH (UPDLOCK, HOLDLOCK)`，明細按 `order_items_sn ASC`、票券按 `pass_sn ASC`。第四層只鎖 `p.owner_id = @ownerId`，涵蓋同持有人續約與候補。按訂單或明細可反查的異主票只讀偵測，不加鎖提示，拒絕並回滾，禁止追加 Owner。預查歸屬改變須於鎖主檔後即停止。回歸 05 `IOrderRepository.ReadPassesAsync()` 仍無第四層更新鎖。
- **06-01、06-02、06-03、06-22**　每次成功取消（含候補、過期）均只呼叫一次已鎖定重算入口。即使連續跳過過期候補也不得另開交易、重取 `LockOwnerAsync`、重發第四層鎖，或在訂單／明細 JOIN 加更新鎖。核對合法付款雙鍵配對、完整成立時間與 `pass_sn` 排序、最新來源排序、台灣日曆日及快照指向 Depleted 的直接續約回退。
- **06-01、06-02**　取消候補後六項快照業務值不變時 `sdt_cur_ticket_up_dt` 不變。取消當前票後分測立即接續及無可用票，後者須經 `ClearCurrentTicketAsync` 清空票號、票種、效期狀態、付款狀態、剩餘次數、到期日，狀態改變時更新時間。
- **06-10、06-23**　SQL 與 In-Memory 各自注入稽核寫入失敗、明細筆數不符、重算或快照失敗。逐一比對主檔、全部明細、目標票、受影響候補、會員快照及稽核完整回復。非預期失敗回 500，不暴露 SQL 或內部例外。
- **06-10、06-11、06-23**　In-Memory 使用相同證據集及拒絕矩陣。暫停在 `CommitAsync` 前驗證共享物件未變，第二個同 Owner 交易須等待 `SemaphoreSlim`。成功一次發布，失敗捨棄工作副本，兩者均釋放鎖，後到者取得鎖後重驗。

## 2026-12-29 本機後端驗證

後端 `685d361` 工作樹，文件基準 `eddffc5`。Windows、.NET 10、SQL Server GymDB。各列共用本節環境與 TRX，跨案方法重複列示，總數按測試實例去重。該輪後端驗證時未部署、未執行前端型別檢查或人工驗收。後續走查見上方 D10。

- 非增量建置 `dotnet build gym-system-backend.slnx --no-restore --no-incremental`，exit 0，11.7 秒。0 錯誤，既有 NU1902 × 3、NU1903 × 3、xUnit2031 × 5。日誌 `%TEMP%\gym06-297lkmxc\build.log`。
- 設定本機測試資料庫後執行 `dotnet test gym-system-backend.slnx --no-build --no-restore --logger trx --results-directory %TEMP%\gym06-sk9qs5m6`，exit 0，69.3 秒。Application 396/396、API 523/523，共 919/919，0 失敗、0 略過。SQL 整合 398 例含 112 例 SqlServerFact。測前後 TPTEST_ 使用者 592 筆、C0001 稽核 1 筆。
- 同一測試目錄含 `test.log`、Application `HarryLin_LAPTOP-GBB0UO0C_2026-12-29_09_47_36_net10.0.trx` 與 API `HarryLin_LAPTOP-GBB0UO0C_2026-12-29_09_47_36_net10.0[1].trx`。
- 原 802 例、第二步 76 例、第三步 41 例均通過。已付款續約五案的七次舊 Handler 呼叫以啟用 Admin 取代清理標記，保留原斷言。雙連線與命令追蹤僅涵蓋本機情境，正式環境鎖事件及壓測留待 09。
- 重驗歷程保存在本機暫存目錄。首次建置 `gym06-jz8gyx7s` 因 CS7036 失敗，遞迴傳遞已鎖定狀態後通過。首輪測試 `gym06-r2u8rf26` 有 44 例失敗，改用 `List<string>` 展開票號。第二輪 `gym06-be4_4qcw` 有 9 例失敗，改讀 usage_action 並限定 PACK 堂數矛盾檢查後全數通過。
