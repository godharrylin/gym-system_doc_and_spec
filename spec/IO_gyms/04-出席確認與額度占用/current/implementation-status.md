# 04-出席確認與額度占用｜現況

階段 08 支援 5 分鐘排課。18:35 下課、18:40 開課時可預入第二堂，出席截止為 18:50（含）。

[跨功能規則](../../current/README.md) · [改版進度](../../implement_plan/README.md) · [歷史驗證紀錄](../../archive/2026-12-21/04-出席確認與額度占用/current/implementation-status.md)

ClassAdmissionPolicy 先檢查全日有效場次，間隔不足 10 分鐘拒絕。依序判斷原堂回場、當堂一般進場、課間預入。回場限已確認且 Eligible，Pending 不提供回場權利。

ClassAdmissionService 會先查前堂結算，通過後整理票券。一般進場或預入先建立 Pending，堂票 Reserved，月票不占堂數。明確開門失敗釋放本次新占用，結果不明保留待確認。截止前成功離場釋放暫占，期限內可重新驗票。已確認出席的離場關聯優先於其他待確認紀錄。

AttendanceConfirmationService 依原截止的成功事件判斷在館。截止時在館且有效者固定票券，堂票轉 Fixed。持續留館仍按各堂獨立判定，無可用資格記 Ineligible，不欠堂。歷史不足轉人工。開課前改課同步重排，取消釋放暫占。

跨場次預入、實體設備與環境啟用須另驗證。
