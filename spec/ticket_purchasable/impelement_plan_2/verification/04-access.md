# 04 進出場與課程結算驗收

[必讀：測試命名與驗收回填](../README.md#測試命名與驗收回填) · 本階段自動化測試名稱須含 `04_NN`（NN 為兩位案例序號）。測試後逐案回填結果及實際測試名稱，人工項目標示「待人工驗收」。

[返回階段規劃](../04-access.md) · [商業規則](../README.md)

R02、R03、R10、R15。對照[進出場現行規則](../../../IO_gyms/current/README.md)。記錄測試環境的 ClassProcessing.Enabled、StartDate 及有效課表。使用測試時鐘與隔離門禁設備或模擬器，分開記錄模擬與實機結果。未特別指定時，其他入場條件均符合。

## 進場資格與使用證據

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 04-01 | 有效未付款月票與已付款對照組分別進場 | 兩者皆可進場，成功事件關聯實際票號。未付款票維持欠款，不產生收款時間 | 通過<br>6 例通過，含原紅燈 5 例<br>`Evidence_04_01_ShouldBindOriginalPass_WhenGateSucceeds`（3 例）<br>`Evidence_04_01_ShouldProvideNullableTicketId_WhenReadingGateSchema`（1 例）<br>`GymAccess_04_01_ShouldAllowActiveMonthly_WhenPaymentStateIsLegal`（2 例） |
| 04-02 | 有效已付款 A 與待啟用未付款 B 並存，從未付款篩選找到會員後進場 | 使用 A，B 未啟用且無使用紀錄，篩選結果不干預驗票 | 通過。實際以未付款篩選找到會員，顯示並使用已付 A 進場，B 維持未付、待啟用，無出席、占用或核銷。<br>`Access_04_02_ShouldUsePaidCurrent_WhenUnpaidCandidateExists`（1 例）<br>`List_04_02_ShouldFindDebtorBeforeAdmission`（1 例）<br>[2026-12-29 Phase 07 本機 TRX](07-queries.md#2026-12-29-本機後端驗證) |
| 04-03 | 分別只持有尚未到可啟用日、已過期、已耗盡及已取消票，無其他可用票 | 各次均不得以該票開門，不新增成功使用紀錄 | 通過<br>19 例通過，含原紅燈 3 例<br>`Access_04_03_ShouldDenyEntryAndConfirmation_WhenPaymentPairInvalid`（5 例）<br>`Access_04_03_ShouldNotDispatch_WhenPassUnavailable`（4 例）<br>`Access_04_03_ShouldRejectNullItem_WhenHeaderIsPaid`（1 例）<br>`Settlement_04_03_ShouldKeepCredit_WhenFixedPaymentPairInvalid`（5 例）<br>`GymAccess_04_03_ShouldRejectActiveMonthly_WhenPaymentStateIsInvalid`（4 例） |
| 04-04 | 當前票到期後，兩張同順位候補皆可啟用，先成立的 B 未付款，後成立的 C 已付款。進場後補收 B 並再次驗票 | 兩次都使用 B，C 仍待啟用。成功紀錄關聯 B，補款不觸發換票 | 通過。兩次進場均使用 B，保留進場證據，C 仍候補。<br>Phase 05 聯測 1 例通過<br>`Payment_04_04_ShouldKeepEntryEvidenceAcrossRealCollection`<br>原驗證 1 例通過，含原紅燈 1 例<br>`Access_04_04_ShouldKeepEarlierOrder_WhenCollectedBetweenEntries`（1 例） |
| 04-05 | 分別設定帳號停用、學生角色停用、缺少學生資料、裝置無效、無可用場次或占用限制未通過 | 即使未付款票有效，也不得繞過相應檢查。失敗事件不當作使用證據 | 通過<br>6 例通過<br>`Access_04_05_ShouldNotDispatch_WhenUnpaidEntryBlocked`（3 例）<br>`GymAccess_04_05_ShouldStopBeforeReconciliation_WhenIdentityInvalid`（3 例） |
| 04-06 | 未付款月票成功進場後立即出場，未完成課程，再嘗試取消 | 成功進場已構成使用，禁止取消。另一名只有失敗事件的會員不因此被判為已使用 | 通過。已驗證立即離場仍保留原進場票號，失敗與模擬事件不影響在館狀態。2026-12-29 [取消 API 聯測](06-cancellation.md) 確認真實成功禁止取消，失敗、拒絕與模擬可取消。<br>`Cancel_06_02_06_04_06_11_04_06_ShouldUseOriginalEntry`（6 例）<br>3 例通過，含原紅燈 3 例<br>`Evidence_04_06_ShouldCountOnlyRealSuccess_WhenLeavingBeforeConfirmation`（3 例） |
| 04-07 | 沒有成功進場事件，分別提供關聯該票的實際出席或扣次紀錄 | 任一證據均禁止取消。若使用紀錄無法辨識使用票號則暫停取消並交人工核對 | 通過。已驗證 A 重選或清空出席票號時原進場票號不變。2026-12-29 [取消 API 聯測](06-cancellation.md) 確認單靠出席或扣次即禁止取消，成立時間起的不明紀錄須人工核對。<br>`Cancel_06_04_04_07_ShouldRejectIsolatedUseWithoutEntry`（5 例）<br>`Cancel_06_06_06_17_ShouldScopeUnknownEvidence`（6 例）<br>2 例通過，含原紅燈 2 例<br>`Evidence_04_07_ShouldKeepEntryTicket_WhenConfirmationChangesAttendance`（2 例） |

2026-12-29 [Phase 05 正式補款聯測及 TRX](05-payment.md#跨階段聯測)完成後，13 案通過，04-02 待 07，04-06、04-07 待 06。下方保留歷次執行紀錄。

## 課程、扣次與接續

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 04-08 | 未付款次數票剩 2 次，完成一堂符合扣次的課程，重送同一筆結算 | 只扣一次，剩 1 次。出席、扣次與票號一致，原欠款不變 | 通過<br>11 例通過，含原紅燈 9 例<br>`Attendance_04_08_ShouldUseInclusiveCreationCutoff_WhenConfirmationDelayed`（5 例）<br>`Pack_04_08_ShouldConsumeExactlyOnce_WhenManualAndWorkerRace`（2 例）<br>`Reservation_04_08_ShouldLimitConcurrentHolds_WhenUnpaidPackHasOneCredit`（1 例）<br>`Settlement_04_08_ShouldHonorOriginalCutoff_WhenCollectedAfterClassStarted`（2 例）<br>`Reservation_04_08_ShouldReleaseAndFixOnce_WhenUnpaidPackHasOneCredit`（1 例） |
| 04-09 | A 剩最後 1 次，符合接續條件的未付款 B 候補。完成前堂結算後進下一堂 | A 耗盡，B 依規則接續，下一堂重驗 B，不再扣 A 或要求 B 先付款 | 通過<br>8 例通過，含原紅燈 3 例<br>`Adjacent_04_09_ShouldRequestSettlementOnlyWhenLastCreditHasEligibleSuccessor`（1 例）<br>`Adjacent_04_09_ShouldRevalidateUnpaidSuccessor_WhenLastCreditSettles`（1 例）<br>`Lifecycle_04_09_ShouldPreferDirectRenewal_WhenSettlementAlreadyDepletedSource`（2 例）<br>`Memory_04_09_ShouldUseOnlyProjectedDepletedSource_WhenNoActivePass`（4 例） |
| 04-10 | A 最後一次耗盡且無可接續票，再進下一堂 | 拒絕進入下一堂，A 不出現負數堂數，欠款保留 | 通過<br>7 例通過，含原紅燈 5 例<br>`Access_04_10_ShouldDenyNextClass_WhenUnpaidPassIsExhausted`（1 例）<br>`Adjacent_04_10_ShouldRejectCandidate_WhenInvalidOrCreatedInFuture`（6 例） |
| 04-11 | 首堂 18:40 開始，分別在 18:29 與 18:30 用有效未付款票預入 | 18:29 尚未開放，18:30 已進入前 10 分鐘時窗。與已付款對照組一致 | 通過<br>4 例通過，含原紅燈 1 例<br>`Entry_04_11_ShouldOpenExactlyTenMinutesEarly_WhenFirstClass`（4 例） |
| 04-12 | 前堂 18:35 結束，下一堂分別 18:40、18:45 開始，測試 18:34 合格回場與 18:35 進場 | 下課前優先回原堂，下課起按下一堂驗票。5 分鐘及 10 分鐘間隔均適用 | 通過<br>4 例通過，含原紅燈 4 例<br>`Entry_04_12_ShouldSwitchAtEnd_WhenAdjacent`（4 例） |
| 04-13 | 前堂 18:35 結束、下一堂 18:46 開始，測試符合回場資格者 18:45 回場 | 11 分鐘間隔沿用較長空檔規則，仍在原堂回場期限內，重疊時優先回原堂 | 通過<br>1 例通過，含原紅燈 1 例<br>`Entry_04_13_ShouldReturnToOriginal_WhenGapIsElevenMinutes`（1 例） |
| 04-14 | 相鄰課程需個人補結算，未付款候補票符合接續條件，分別模擬 3 秒內完成與超時 | 完成後重驗接續票。超時提示重新輸入電話，不直接放行，重試不重複扣次 | 通過<br>2 例通過，含原紅燈 2 例<br>`Adjacent_04_14_ShouldRecheckWithoutDuplicateDebit_WhenWaitingForUnpaidSuccessor`（2 例） |

## 出場回歸

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 04-15 | 已識別會員入場後分別遇到帳號停用、票券過期或額度耗盡，再出場 | 仍可出場，不因欠款或票券失效受阻，出場診斷不啟用候補票 | 通過<br>3 例通過<br>`Exit_04_15_ShouldLeaveQueueUntouched_WhenEligibilityLost`（3 例） |
| 04-16 | 下一堂 18:40 開始，已預入者於 18:50 截止當下離場 | 依現行出場規則取消下一堂預參加並釋放暫占，前堂已固定出席獨立結算，不誤扣下一堂 | 通過<br>1 例通過，含原紅燈 1 例<br>`Exit_04_16_ShouldReleaseOnlyNextHold_WhenLeavingAtInclusiveCutoff`（1 例） |

## 驗收紀錄

### 2026-12-29 本機自動化驗證

後端 `dbb0137`、文件 `cad9455` 加工作區變更。Phase 04 當時 16 案共 79 例通過，12 案通過、4 案部分執行。範圍為本機 GymDB 與測試替身，未操作實體門禁、未部署其他環境，實機及人工驗收另列。取消資格對照[取消驗收](06-cancellation.md)。

- SQL 課程 Fixture 使用台灣測試時鐘，`ClassProcessing.Enabled=true`、`StartDate=2099-09-06`。預設課程 09:55–10:55，進場 10:00、A 截止 10:05。前堂耗盡為 1 → 0，接續票由下一堂重驗。跨日順位另於次日重整，記憶體對照使用 2026-09-07 及次日。
- 04-03 的明細付款欄位不允許 NULL，SQL Server 以 515 拒絕。主檔 NULL、主明細不一致及非法狀態由隔離訂單測試。04-05 身分、角色與學生資料在驗票前攔截，裝置失效、無場次、占用不足均不送出開門命令。
- 04-08 使用 18:40–19:40，A 於 18:50 截止。18:30、18:50 成立未付款及 18:49 成立、19:30 補款皆可確認。18:51 成立的兩種付款狀態皆為 `NeedsReview / TICKET_CREATED_AFTER_CUTOFF`。兩次額度的併發核銷及重送只扣一次，剩 1 次。
- 04-11 至 04-13、04-16 採表內時刻，前堂 17:35–18:35。04-16 在 18:50 釋放下一堂暫占，前堂扣 1 次，2 → 1，下一堂扣 0 次。04-14 前堂 10:55 結束、下一堂 11:00 開始。等待共用 3 秒期限，逾時回傳 `PREVIOUS_SETTLEMENT_TIMEOUT`，完成後重試僅開門一次、僅扣一次。04-15 僅驗證出場放行及候補不啟用，查詢診斷留給 Phase 07。

### 執行證據

由後端根目錄執行。下列本機資料夾各有 `build.log`、`test.log` 及兩份 TRX，可用表內方法名稱與參數定位。

1. 紅燈 `%TEMP%\gym-04-red-t_1xjow8`。建置成功，測試 exit 1，726 例中 686 通過、40 失敗、0 略過。舊程式拒絕未付款、依收款時間判斷、未排除異常訂單、遺失直接續約順位或缺少進場票號，部分後續斷言受前置條件阻擋。首次編譯遺漏命名空間的紀錄另存 `%TEMP%\gym-04-red-z6101ow9\build.log`，已補正。
2. 本機執行[票號欄位腳本](../../../IO_gyms/04-出席確認與額度占用/sql/04-link-gate-ticket-pass.sql)兩次均成功，既有 21 筆紀錄未回填。僅以綁定時的票號識別原票，仍須核對實際成功結果及模擬旗標。
3. 綠燈 `%TEMP%\gym-04-green-cqbt4kyf`。`dotnet build gym-system-backend.slnx --no-restore --no-incremental`，exit 0，18.89 秒，0 錯誤，既有 NU1902 × 3、NU1903 × 3、xUnit2031 × 5，0 新增警告。
4. `dotnet test gym-system-backend.slnx --no-build --logger trx --results-directory "%TEMP%\gym-04-green-cqbt4kyf"`，exit 0，41.86 秒。Application 361/361、API 379/379，共 740/740 通過，0 失敗、0 略過。逐筆比對 TRX，原 726 例均保留且通過，新增 14 例通過。
