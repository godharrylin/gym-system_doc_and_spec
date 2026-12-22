# 04-出席確認與額度占用｜現況

階段 08 支援 5 分鐘排課。18:35 下課、18:40 開課時可預入第二堂，出席截止為 18:50（含）。

[跨功能規則](../../current/README.md) · [改版進度](../../implement_plan/README.md) · [歷史驗證紀錄](../../archive/2026-12-21/04-出席確認與額度占用/current/implementation-status.md)

ClassAdmissionPolicy 先檢查全日有效場次，間隔不足 10 分鐘拒絕。依序判斷原堂回場、當堂一般進場、課間預入。回場限已確認且 Eligible，Pending 不提供回場權利。

ClassAdmissionService 會先查前堂結算，通過後整理票券。一般進場或預入先建立 Pending，堂票 Reserved，月票不占堂數。明確開門失敗釋放本次新占用，結果不明保留待確認。截止前成功離場釋放暫占，期限內可重新驗票。已確認出席的離場關聯優先於其他待確認紀錄。

AttendanceConfirmationService 依原截止的成功事件判斷在館。截止時在館且有效者固定票券，堂票轉 Fixed。持續留館仍按各堂獨立判定，無可用資格記 Ineligible，不欠堂。歷史不足轉人工。開課前改課同步重排，取消釋放暫占。

跨場次預入、實體設備與環境啟用須另驗證。

## 2026-12-22：占用狀態時間精度修正（本機驗證，未部署 NAS）

- NAS 的 Item 64 在 A 固定占用時拋出 `Processing time cannot precede the last transition`。本機以既有 SQL fixture 重現：A 取得帶小數毫秒的時間，建立占用並從 SQL 讀回後，使用同一原始時間 Fix，因時間轉型／捨入而被視為倒退；失敗交易確認未留下占用。
- `CreditReservation` 新建及各狀態轉換的實際處理時間先截斷至毫秒，對齊既有 `datetime2(3)`。SQL 占用 repository 重用 `ClassProcessingSqlParameters`，明確傳送非 null 時間為 `DbType.DateTime2`，避免先經 SQL datetime 精度轉換。不調整全域 Dapper 映射、欄位型別、課程截止或跨日規則；早於上一個儲存毫秒的變更仍拒絕。
- 回歸涵蓋 `.0018000`、`.1236000`、`.9996000` 的 A 新占用後立即固定，讀回時間一致、再次確認不重占、不提前扣堂，以及固定、釋放、待確認、恢復與核銷狀態的倒退檢查。
- 本機 `dotnet build gym-system-backend.slnx --no-restore` 成功，exit code 0，12.86 秒；0 個辨識錯誤、5 個既有 `xUnit2031` 警告。應用層測試 298/298、`CreditReservationSqlTests` 72/72 通過，各 exit code 0、無略過。SQL 測試僅使用本機 localhost/GymDB 的獨立 fixture 資料並清理，未連 NAS 或呼叫實體門機。
- 完整日誌：`C:\Users\HarryLin\AppData\Local\Temp\gym-credit-precision\repro-cf41do81\full.log`（修正前預期例外重現通過）、`build-afd6s48v\full.log`（同一父目錄）、`application-tests-txkxm1s4\full.log`、`reservation-sql-tests-r8glotyk\full.log`。
- NAS 部署、現場進場驗收與既有 NeedsReview 的資料核對／受控修復均未執行。不能據此認定其他學生歷史 B 異常具有相同根因，也不能因修正程式就將跨日工作重設為 Pending。
