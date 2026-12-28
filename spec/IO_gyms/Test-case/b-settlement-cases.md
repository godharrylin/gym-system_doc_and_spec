# B 排程票券結算測試案例

[測試案例索引](README.md) · [現行結算規則](../05-課程結算與背景工作/current/implementation-status.md) · [待辦與案例背景](../implement_plan/other/processing-follow-up.md#未出席時的結算順序)

## 現行回歸案例

以下用於核對現行功能。自動測試名稱出自後端 `CreditReservationSqlTests`。

| 編號 | 前置資料與操作 | 預期結果 | 既有自動測試 |
|---|---|---|---|
| IO-B01 | 已確認出席的堂票，具同堂固定占用。在相鄰換場的下課時刻執行 B。另用非相鄰或末堂測試下課加 10 分鐘整及之後。 | 相鄰從下課即到期。非相鄰或末堂到期邊界必須超過下課加 10 分鐘。到期後該筆僅扣一堂。 | `AdjacentSettlementIncludesEndForBothPersonalAndBackgroundWork`、`SettlementHonorsStrictBoundaryDebitsOnceAndDoesNotActivateSuccessor` |
| IO-B02 | 已確認出席且原票是有效月票。到期執行 B。 | B 完成，無堂數核銷，也無堂數占用。 | `SettlementMonthlyCompletesWithoutUsageOrCreditHold` |
| IO-B03 | 同一筆有效堂票出席，讓背景與個人補結算併發。另測提交回應遺失後重查。 | 只扣一堂、只寫一筆 Consume，重查結果與原交易一致。 | `WorkerAndPersonalSettlementShareOneDebitAndOneAttempt`、`LostCommitResponseRechecksCompletedItemWithoutDebitingAgain` |
| IO-B04 | 堂票扣額後注入交易失敗，分別檢查失敗後的資料與後續重試。 | 扣額、占用與核銷一起回滾，依既有規則重試。 | `SettlementRollsBackDebitUsageAndConsumptionWithCallerTransaction`、`SettlementTransientFailureRollsBackAndRetriesAtMostThreeTimesFifteenSecondsApart` |

## 未出席提前略過

以下是改版後的預期結果，案例編號供三叉機進出與扣堂測試清單引用。每個案例獨立準備資料。裝置端動作及排程狀態都以後端紀錄為準。本機自動驗證範圍見下節，測試環境與實機驗收待執行。

## 共用課表

| 場次 | 上下課時間 | A 截止（含） | B 到期 |
|---|---|---|---|
| 第一堂 | 17:40～18:35 | 17:50 | 18:35 起 |
| 第二堂 | 18:40～19:35 | 18:50 | 19:35 起 |
| 第三堂 | 19:40～20:35 | 19:50 | 最後一堂在 20:45 之後 |

同日驗證第三堂 B 可用 20:45:01。需要測下一堂入場時，另設第四堂 20:40 開課，第三堂 B 到期點改為 20:35。需讓前堂卡住的案例，使用獨立測試學員及受控的待處理工作。

## 背景 A／B 與票券

| 編號 | 前置資料與操作 | 預期結果 |
|---|---|---|
| B01 | 第二堂 B 為 `NeedsReview`。學員 19:39 成功離場，第三堂 A 已以 `NOT_PRESENT_AT_CUTOFF` 標為 `Skipped`。第三堂無出席列、出席關聯、占用或核銷。到期執行第三堂 B。 | 第三堂 B 為 `Skipped / NO_CONFIRMED_ATTENDANCE`。第二堂狀態及票券額度和執行前一致。 |
| B02 | 第二堂 B 未完成。學員 19:50 仍在館內，第三堂 A 因前堂而 `Blocked`。到期執行第三堂 B。 | 第三堂 B 繼續等待，保留可追查的前置工作編號。等第二堂恢復、第三堂 A 確認後，再按既有順序結算。 |
| B03 | 分別準備第三堂 A 尚未建立、Pending、NeedsReview、其他原因 Skipped。第二堂 B 未完成，到期執行第三堂 B。 | 均不進入此次提前略過分支，保留原有等待或人工核對結果。 |
| B04 | 分開準備第三堂有取消出席列、A／B 指向的出席編號與本堂不符、或有本堂占用／核銷的反例。第二堂 B 未完成，到期執行第三堂 B。 | 不提前略過。保留原有前置檢查及資料一致性檢查，既有占用或核銷維持原狀。 |
| B05 | 堂票及月票各跑一次。第三堂 A 已確認出席，第二堂 B 尚未結清。先執行第三堂 B，再透過測試流程完成第二堂 B，重新執行第三堂 B。 | 前堂完成前維持等待。完成後堂票正式扣一堂且只有一筆 Consume，月票完成且零扣堂。重跑後維持相同餘額與核銷筆數。 |
| B06 | 第三堂已符合 B01 的未出席條件。分別在當日 20:45:00、20:45:01 驗證。另用獨立資料模擬跨日，並核對歷史六筆已是 NeedsReview 的工作。 | 整點邊界前後依原到期規則。跨日仍走既有保護，歷史工作的狀態及原因保留。 |
| B07 | 第三堂場次取消，A 同樣回報 `NOT_PRESENT_AT_CUTOFF`。到期或觸發既有取消流程。 | 依原取消處理，沒有把同一原因碼單獨當成「有效場次明確未出席」的依據。 |

## 門機補結算與併發

| 編號 | 前置資料與操作 | 預期結果 |
|---|---|---|
| B08 | 設第四堂 20:40 開課。第三堂符合 B01 的未出席條件。讓第四堂進場補結算與背景 B 同時碰到第三堂同一筆工作，另測背景先完成、門機稍後重讀。 | 第三堂只成功提交一次略過結果，零扣堂、無續票啟用。門機在原 3 秒預算內重新檢查第四堂資格及更早未結工作。 |
| B09 | 使用 B08 的第四堂配置，分兩次獨立測試。甲仍有更早一堂未結算。乙的更早工作都已結清，第四堂時間及票券資格均有效。 | 甲依既有前置規則等待或回應逾時，無開門指令。乙須完成入場重驗才可開門，並依既有規則建立第四堂紀錄。 |

## 驗收記錄

- `ClassSettlementOrderTests` 先以舊邏輯執行，B01 仍回傳 Blocked，另外 13 項保護條件通過。修改後 14 項通過，涵蓋 B01～B04、B06、B07 的核心條件與核銷查證模式。
- 本機 GymDB 的 `NoShowSettlementSkipsOnceWhileEarlierDebitStillNeedsReview` 驗證從 A 判未出席到 B 提前略過，以及既有 B 工作的背景／個人併發、狀態重讀和更早未結工作阻擋進場（B01、B08、B09 反例）。B05 的堂票、月票及防重由現行結算回歸覆蓋。B09 正常放行的實體門機情境留待現場。

- 每次記錄場次、學員測試識別、A／B 工作編號、狀態、原因碼，以及前置工作編號。
- 比對 `sdt_att_record`、`sdt_ticket_credit_reservation`、`sdt_ticket_usage_log` 與票券餘額。以本次執行前後差異核對新增出席、占用及核銷。
- 門機案例記錄請求與回應時間、`device_record` 結果及是否發送開門指令。分開記錄自動測試與實體門機結果。
