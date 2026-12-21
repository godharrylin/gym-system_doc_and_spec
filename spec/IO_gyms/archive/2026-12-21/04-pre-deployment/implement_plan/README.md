# 相鄰課程改版進度

2026-12-21 · [功能入口](../../../../README.md) · [現況對照](../../../../current/README.md)

下一步是 **04 確認本機維護時段、備份及部署**。本機唯讀查核與隔離庫演練通過，尚未套用至 GymDB。此處編號是執行順序，與六個功能目錄的編號分開。先核對現況，再依下表查看前置條件及各階段驗收項目。

| 階段 | 狀態 | 決策或驗收重點 |
|---|---|---|
| [01 商業規則](../../../../implement_plan/01-business-rules.md) | 已確認 | 已確認換場、出席、續票及重扣邊界。階段 09 仍須實測。 |
| [02 核銷防重設計](../../../../implement_plan/02-database-design.md) | 已確認 | 採用 1 欄、3 個篩選唯一索引及 1 個 CHECK。資料庫部署另見 04。 |
| [03 Migration 草案與暫存表驗證](../../../../implement_plan/03-database-migration.md) | 草案已驗證 | 只驗證 SQL 草案，未套用到 GymDB。 |
| [04 GymDB 部署](../../../../implement_plan/04-database-deployment.md) | 進行中 | 隔離驗證通過。待維護時段、新備份、目標庫預覽、套用與複核。 |
| [05 結算核心與防重](../../../../implement_plan/05-settlement-idempotency.md) | 待實作 | 以獨立連線驗證同一筆只扣一次，交易失敗零殘留。 |
| [06 下課統一結算及進場補結算](../../../../implement_plan/06-settlement-processing.md) | 待實作 | 驗證相鄰與非相鄰 B 的邊界、前堂先提交、接續失敗不重扣。 |
| [07 進出場與 5 秒等待](../../../../implement_plan/07-gate-admission.md) | 待實作 | 驗證等待不阻擋出場、逾時不開門、重試不延長截止。 |
| [08 5 分鐘排課](../../../../implement_plan/08-class-schedule.md) | 待實作 | 驗證 4 分鐘拒絕、5 和 10 分鐘可預入、11 分鐘可排但不預入。 |
| [09 整合測試與驗收](../../../../implement_plan/09-integration-testing.md) | 待執行 | 分開記錄自動驗證、實機與部署結果。 |
| [10 人工沖銷及重新扣堂](../../../../implement_plan/10-manual-correction.md) | 後續階段 | 權限與歷史規則已確認，案件、稽核與操作介面仍待設計。 |

另見[獨立議題與待驗收事項](../../../../implement_plan/other/README.md)。歷史驗證不抵用本次改版驗收。
