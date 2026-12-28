# A 排程出席確認測試案例

[測試案例索引](README.md) · [現行出席規則](../04-出席確認與額度占用/current/implementation-status.md)

以下是現行行為的回歸案例。採獨立測試學員，每項重新準備初始在館、票券及排程狀態。以下自動測試名稱出自後端 `CreditReservationSqlTests`。本次整理僅記錄既有對應，未重新執行測試。

## 共用課表

第一堂 17:40～18:35，第二堂 18:40～19:35。第二堂的出席截止為 18:50（含），A 在時間超過 18:50 後才可確認。進出場時間取後端紀錄的成功事件時間。

| 編號 | 前置資料與操作 | 預期結果 | 既有自動測試 |
|---|---|---|---|
| IO-A01 | 第二堂已有 Pending。學員在截止時仍在館內且持有效堂票。先在 18:50:00 嘗試確認，再於截止後執行。 | 整點當下 A 尚不可確認。截止後出席成立，原暫占成為 Fixed。A 不寫入扣堂核銷。 | `ConfirmationCannotSealExactlyAtInclusiveCutoff`、`SuccessfulEntryFixesPackAtCutoffWithoutDebitingAndReplayKeepsSameHold` |
| IO-A02 | 學員持堂票進場，已有暫占。18:49 成功離場，至截止未回場，之後執行 A。 | 此堂出席不成立，釋放暫占，無堂數核銷。 | `ExitBeforeCutoffReleasesTemporaryHoldAndDoesNotConfirmAttendance` |
| IO-A03 | 堂票、月票各跑一輪。學生進場一次並持續留館，後續場次沒有預建 Pending，前堂 B 已完成且票券有效。以含次毫秒的時間執行後堂 A。 | 後堂 A 可建立並確認出席。堂票固定一堂占用，月票無堂數占用。出席可回查原進場證據。 | `ContinuousAttendanceCreatesMissingRowsAtSubMillisecondTimes` |
| IO-A04 | 學員在第二堂截止時仍在館內，但第一堂有未完成的 B。執行第二堂 A。 | 第二堂維持 Blocked，保留前置工作編號。此時無新確認出席，也不啟用候補票。 | `NextAttendanceWaitsForPreviousSettlementWithoutActivatingQueuedTicket` |
| IO-A05 | 堂票學員已有 Pending 且具有效進場事件。向 A 的確認交易注入提交失敗，再依重試時間執行。 | 失敗後保留 Pending，出席確認與固定占用回滾。重試完成後只留一筆有效占用，核銷筆數維持零，可追查失敗及恢復紀錄。 | `ConfirmationCommitFailureRollsBackAndLogsRecoveryOnRetry` |

驗收時記錄場次、學員測試識別、A 工作編號及結果碼。比對 `device_record`、`sdt_att_record`、`sdt_ticket_credit_reservation` 及 `sdt_ticket_usage_log`。B 的扣堂及防重結果依結算案例另核對。
