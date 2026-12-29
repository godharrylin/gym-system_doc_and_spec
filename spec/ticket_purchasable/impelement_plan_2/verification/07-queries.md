# 07 學生列表與票券查詢驗收

[必讀：測試命名與驗收回填](../README.md#測試命名與驗收回填) · 本階段自動化測試名稱須含 `07_NN`（NN 為兩位案例序號）。測試後逐案回填結果及實際測試名稱，人工項目標示「待人工驗收」。

[返回查詢規劃](../07-queries.md) · 07-01 至 07-05 使用同一會員，僅有有效已付款 A、待啟用未付款 B。每次重設篩選，結果應只列一次該會員，仍顯示 A 有效、已付款。

| 編號 | 操作 | 預期結果 | 結果 |
|---|---|---|---|
| 07-01 | 已付款 | 顯示 | 通過。已付款篩選保留 A。<br>`List_07_01_ShouldKeepCurrent`（1 例） |
| 07-02 | 未付款 | 顯示，明細可見 B | 通過。未付款篩選找到會員，仍顯示 A，帳務可查 B。<br>`List_07_02_ShouldKeepCurrent`（1 例） |
| 07-03 | 已付款＋未付款 | 顯示 | 通過。複選仍依欠款入選，顯示 A。<br>`List_07_03_ShouldKeepCurrent`（1 例） |
| 07-04 | 有效＋未付款 | 顯示 | 通過。有效加未付款仍顯示 A。<br>`List_07_04_ShouldKeepCurrent`（1 例） |
| 07-05 | 已過期＋未付款 | 顯示，即使沒有過期票 | 通過。過期加未付款仍顯示 A。<br>`List_07_05_ShouldKeepCurrent`（1 例） |
| 07-06 | 當前票有效且已付款，兩張同順位候補中只有較早成立的 B 未付款。切換未付款篩選 | 顯示該會員及原當前票，欠款只計 B，候補順序不變 | 通過。較早的 B 維持候補，欠款只計 B。<br>`Queue_07_06_ShouldKeepEarlierDebtorQueued`（1 例） |
| 07-07 | 清償最後一筆欠款 B 後重新查詢，再讓當前票到期 | 會員移出未付款篩選。符合接續條件時仍優先啟用 B，列表改顯示 B 已付款 | 通過。清償後移出，正式接續流程啟用 B。<br>`Queue_07_07_ShouldRemoveDebtAndPromoteEarlierPurchase`（1 例） |
| 07-08 | 同人有過期及用完的未付款票，逐筆清償 | 列表及分頁總數只計一人，最後一筆清償前持續列入未付款篩選 | 通過。過期及用完欠款合併為一人，最後清償才移出。<br>`List_07_08_ShouldCountOnceUntilLastCollection`（1 例） |
| 07-09 | 已結清會員分別有有效票或過期票，勾選未付款並加選有效、已過期或已付款 | 一律不顯示，分頁總數也排除該會員 | 通過。已結清會員在三組複選均排除。<br>`List_07_09_ShouldExcludeSettledMembers`（3 例） |
| 07-10 | 僅有過期欠款票的會員，勾有效＋未付款，再取消勾選未付款 | 起初顯示，移除未付款後恢復有效篩選，該會員不再顯示 | 通過。取消未付款勾選後恢復效期條件。<br>`List_07_10_ShouldRestoreValidityFilter`（1 例） |
| 07-11 | 勾已付款＋未付款，對照僅有未付款訂單的會員與僅有已付款訂單的會員 | 只顯示前者，無須同時持有已付款票券 | 通過。複選只列欠款會員。<br>`List_07_11_ShouldRequireOnlyDebt`（1 例） |

## 補充驗收 07-12～07-25

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 07-12 | 欠款與已結清會員同名，分別用姓名、電話、首尾空白及含 %、_、[ 的 Keyword 查未付款 | 只列符合文字與欠款交集者，特殊字元視為文字，總數與頁面一致 | 通過。姓名、電話、空白及 LIKE 特殊字元均與欠款取交集。<br>`List_07_12_ShouldIntersectLiteralSearch`（2 例） |
| 07-13 | UnPaid 加 Cancel、全部付款及各效期複選，再移除 UnPaid。另送非法付款、效期、分頁或過長搜尋字 | 含 UnPaid 僅列欠款者，移除即恢復原條件。即使效期被忽略也先驗證，非法請求回 400 INVALID_STUDENT_QUERY | 通過。有欠款優先，移除後恢復取消篩選，五組非法輸入回 400。<br>`List_07_13_ShouldOverrideCancelAndAllStates`（1 例）<br>`List_07_13_ShouldValidateBeforeOverride`（5 例） |
| 07-14 | 對照三類合法資料與 NULL、PartialPaid、主明細不符、Cancel 配非 Cancelled、UnPaid 配 Cancelled、跨單錯綁、異主、非 Ticket、缺關聯 | 列表選票及帳務只接受 D4 合法列，僅合法 UnPaid 計欠款。異常列不產生票列、摘要或操作資格 | 通過。錯配、異主、跨單及非票券均排除，合法取消歷史見 07-19。<br>`List_07_14_ShouldExcludeCrossOrderAndForeignPasses`（2 例）<br>`List_07_14_ShouldExcludeNonTicketLines`（1 例）<br>`List_07_14_ShouldRejectInvalidPairs`（6 例） |
| 07-15 | 對照無票、僅非法票、無快照但有過期欠款、僅有無票訂單的會員。另設成立與發券先後相反、同日不同秒及完全同時的多張票 | 一般列表保留無合法票會員且票欄全 NULL，空帳務回空集合及 0。歷史欠款仍入選。有效票取最早，無有效票取最新，以完整成立時間及 pass_sn 決勝 | 通過。空帳務、歷史欠款與完整成立時間符合預期，無票訂單和同秒排序另見補驗。<br>`List_07_15_ShouldKeepEmptyProfilesAndHistoricalDebt`（1 例）<br>`List_07_15_ShouldUseFullOrderTime`（2 例） |
| 07-16 | 同單三張各 300 元共用明細，成立後調整方案售價 | TicketPasses 三列連至同一 OrderId，Orders 一列，TicketCount 3，ActualAmount、OutstandingAmount、總欠款均為 900 | 通過。三張各 300，訂單與合計均為 900，調價另見補驗。<br>`Account_07_16_ShouldCountOneReceivableForThreeTickets`（1 例）<br>`Policy_07_16_ShouldCountThreeTicketsOnce`（1 例） |
| 07-17 | 同單多明細、同人多筆欠款，逐單清償。另分別製造合法未付配對但明細金額合計或張數異常 | 每單只加一次，清償其中一單僅扣該單。異常單仍列入列表、明細及原額合計，CanPay、CanCancelOrder 均 false，原因 ORDER_INCONSISTENT | 通過。多單清償只扣該單。金額或張數異常保留原額，兩項操作關閉並回 ORDER_INCONSISTENT。<br>`Account_07_17_ShouldKeepSplitOrderAndGuardOperations`（3 例）<br>`Policy_07_17_ShouldKeepInconsistentDebt`（2 例） |
| 07-18 | 台灣午夜前成立、跨日補款，對照 Paid 缺付款時間。含同時成立及補款順序顛倒的多單多票 | 核對 D5 全欄位。兩集合購買日與秒級 +08:00 時間一致，未付及缺付款時間兩欄均 NULL，缺時間 Paid 可見但禁不安全操作。票列按成立時間、pass_sn 降冪，訂單按成立時間、orders_sn 降冪，補款不重排 | 通過。台灣跨日與同時成立排序正確，缺付款時間保留兩個 NULL，補款不重排。<br>`Account_07_18_ShouldExposeCompletePaidContract`（1 例）<br>`Account_07_18_ShouldKeepPaidRenewalWithoutCollectionTime`（1 例）<br>`Account_07_18_ShouldOrderByCreationAcrossMidnight`（1 例） |
| 07-19 | 對照合格已付與未付待啟用續約票，分別走已付單票取消及未付整單取消，再查歷史 | 取消前僅合格 Paid／Paid 可 CanCancel，UnPaid 永遠 false。取消後原票均為 Cancelled，分別保留 Paid／Paid 及 Cancel／Cancel，原額保留、欠款 0、所有操作關閉 | 通過。兩種取消歷史均可見，只有合格已付續約票可走單票取消。<br>`Account_07_19_ShouldSeparateCancellationRoutes`（2 例）<br>`Policy_07_19_ShouldRequirePaidRenewal`（4 例） |
| 07-20 | 多票同單，分別設一張有成功進場、出席、扣次、占用證據、用完、關聯已付或未付子票、處理中或歸屬不明。對照無使用的過期票 | 依 06 四分流核對全單資格、原因碼及 RelatedPassIds。任一票受阻全單不可取消，仍可收合法欠款。未使用且無阻擋的過期票可整單取消 | 通過。四類使用證據、處理中、待釐清、用完及續約子票均阻擋取消，合法欠款可收，未使用過期票見 07-21。<br>`Account_07_20_ShouldBlockAllWhenOneTicketDepleted`（1 例）<br>`Account_07_20_ShouldBlockWholeOrderForRenewal`（2 例）<br>`Account_07_20_ShouldClassifyUsage`（6 例）<br>`Policy_07_20_ShouldBlockRenewalParent`（1 例）<br>`Policy_07_20_ShouldCheckEveryTicket`（5 例） |
| 07-21 | 有權櫃台查停用會員的欠款與明細，用查得的 OrderId 補款並再查，聯測 05-08 | 可找到並按原額收款，最後清償後移出，帳號仍停用、進場仍拒絕。另核對 Student 角色停用仍可查既有帳務 | 通過。停用帳號與停用角色仍可查既有單，正式收款及進場拒絕見 05-08。<br>`Account_07_21_ShouldKeepDisabledStudentCollectible`（1 例） |
| 07-22 | 兩 GET 逐一驗證未登入、缺 sub、查無操作者、錯誤角色、角色或帳號停用、有效 Admin／Staff，並檢查 PATCH | 依 D7 回 401、403 或成功，直接呼叫 Application 也驗證操作者。僅 Staff 編輯回 403，Admin 保留編輯權限。授權後缺 Profile 明細回 404 | 通過。兩個 GET 通過身分與權限矩陣，無 Profile 回 404，PATCH 限 Admin。<br>`Authorization_07_22_ShouldCheckBothReads`（8 例）<br>`Authorization_07_22_ShouldKeepPatchAdminOnly`（3 例）<br>`Authorization_07_22_ShouldReturn404ForMissingProfile`（1 例）<br>`Authorization_07_22_ShouldSeparateGetAndPatch`（1 例）<br>`Handler_07_22_ShouldDenyBeforeReadingStudent`（4 例）<br>`Handler_07_22_ShouldStopAtMissingProfile`（1 例） |
| 07-23 | 重複查詢含待接續票的會員，對照查詢前後快照六欄、時間、票況與進出場診斷；比較單筆及多單 SQL 呼叫 | 不重算、不開寫入交易、不改資料、不取更新鎖或日曆應用鎖，無 N+1。帳務與診斷介面隔離，原診斷結果不變。聯測 04-02 | 通過。重複讀取不重排或寫入，單筆與六筆命令數相同，無更新鎖或日曆鎖。另見 04-02。<br>`Account_07_23_ShouldBatchWithoutUpdateLocks`（1 例）<br>`Account_07_23_ShouldNeverPromoteOrRewriteSnapshot`（1 例）<br>`Handler_07_23_ShouldOnlyReadProfileAndAccount`（1 例）<br>`TicketQuery_07_23_ShouldReportMissingProfileWithoutWrites`（1 例） |
| 07-24 | SQL 與 In-Memory 使用相同會員、日期、異常配對、取消及使用證據；記憶體環境不提供 SQL 連線 | 三個查詢均可解析及執行，列表、計數、順序、帳務、資格及診斷分別與 SQL 一致，無訂單票不算欠款 | 通過。三服務可無 SQL 解析，付款前後比對一致。異常、取消、證據與診斷另見補驗。<br>`Memory_07_24_ShouldMatchSqlForUnpaidThenPaid`（1 例）<br>`Memory_07_24_ShouldResolveWithoutSql`（3 例） |
| 07-25 | 跨多頁查多筆欠款，先取消其中一筆再合法取消最後一筆，聯測 06-09。另以正式生命週期啟用未付 B 後補款 | 跨頁無重複，總數、空頁及原會員排序正確。剩欠款仍入選，最後取消才移出，歷史仍可見且禁操作。B 啟用顯示未付，收款後同票顯示已付 | 通過。分頁不重複，最後取消才移出；正式啟用及收款後同票由未付改已付。另見 06-09。<br>`List_07_25_ShouldPageDistinctDebtorsUntilLastCancellation`（1 例）<br>`List_07_25_ShouldShowPromotedTicketBeforeAndAfterPayment`（1 例） |

共 25 案。07-07 的接續由正式生命週期流程觸發，GET 只驗證結果。跨階段另依[查詢規格 D10](../07-queries.md)核對 [04-02](04-access.md)、[05-08](05-payment.md)、[06-09](06-cancellation.md)。05-08、06-09 仍須等待 08 前端驗證。

## 2026-12-29 本機後端驗證

25 案通過。Windows、.NET SDK 10.0.401、本機 GymDB，後端基準 `ec3b4b8`、文件基準 `84877f6`，含本次未提交變更。工作目錄為 `gym-system-backend`。表內列出 TRX 方法名與參數化例數，補驗另列。未執行前端、獨立型別檢查、人工驗收或部署。

- `dotnet build gym-system-backend.slnx --no-restore --no-incremental`，exit 0，15.5 秒，0 錯誤，既有 NU1902 × 3、NU1903 × 3、xUnit2031 × 5，0 新增警告。日誌 `%TEMP%\gym07-jkpjgnzh\build.log`。
- `dotnet test gym-system-backend.slnx --no-build --no-restore`，exit 0，87.9 秒。Application 415/415、API 598/598，共 1013/1013，0 失敗、0 略過。`%TEMP%\gym07-3x9cvsgl` 內有 test.log 與兩份 net10.0 TRX。對照第二步 `%TEMP%\gym07-test-cpp6lwtp`，原 994 例均保留，62 例紅燈全轉綠，新增 19 例單元測試。
- 首輪建置 `%TEMP%\gym07-zj7vy63s\build.log` 通過。首輪測試 `%TEMP%\gym07-5os6xoi8` 1012/1013，僅 07-24 付款前 JSON 的 1960.00 與 1960 不同。確認 SQL 金額欄位 decimal(10,2) 後，記憶體投影補足小數位，不捨入、不改斷言。重驗付款前後均通過。
- 測前、首輪、重驗及補驗後，GymDB 的 `users.usr_name LIKE 'TPTEST[_]%'` 均為 592 筆，`order_audit_logs.orders_sn = N'C0001'` 均為 1 筆。沿用原 fixture 的限定清理，未做全域清理。

### 補驗紀錄

透過 PowerShell 載入同次建置的組件，直接呼叫查詢服務。以下是工作階段檢查，未計入 TRX。SQL 使用獨立 TicketSqlFixture，記憶體直接註冊 AddInfrastructureInMemory。

- 07-15 SQL 建立無票未付訂單，帳務及欠款列表皆空。同時成立兩張 Active 選較小流水號。記憶體同時成立三張候補選較大流水號，帳務首票相同。
- 07-16 SQL 將 fixture 方案售價從 100 改為 250，明細單價與訂單成交額仍為 100。記憶體售價 250，三票單價 300，合計仍為 900。
- 07-24 SQL 與記憶體皆以未付主檔搭已付明細，帳務排除，診斷仍按付款時間與票序降冪保留。記憶體無訂單票不計欠款，同單第二張分別加入 Succeeded、CheckIn、Consume、Reserved，前三者回 ORDER_TICKET_USED，後者回 ORDER_USAGE_PENDING，皆可收款。取消歷史保留且不計欠款、操作關閉。對照 SQL 07-19、07-20、06-09。以上逐情境核對，跨儲存模式的直接 JSON 比對涵蓋 07-24 測試選取的付款前後欄位。
