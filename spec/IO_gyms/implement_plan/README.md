# 相鄰課程改版進度

## 2026-12-25 背景排程追蹤事項

| 待辦 | 進度 | 下一步 |
|---|---|---|
| [改善背景排程異常追蹤](other/processing-follow-up.md#異常追蹤) | 階段一至四已完成本機驗證 | 階段五驗證 NAS 掛載、Docker 重建與容量告警 |
| [未出席時的 B 結算順序](other/processing-follow-up.md#未出席時的結算順序) | 本機實作與自動驗證完成 | 依 [B01～B09](../Test-case/b-settlement-cases.md) 進行測試環境與實體門機驗收 |

2026-12-24 [後台拒絕原因](../02-開門控制與進出紀錄/current/implementation-status.md) 完成本機查詢及前端互動驗證。以 GymDB 八筆測試紀錄的查詢結果驗證五筆拒絕可查看原因，其餘三筆無點擊提示。未驗證部署環境。

2026-12-24 [出席時間精度修正](../04-出席確認與額度占用/current/implementation-status.md) 已完成本機建置、318 項 Application 測試及 76 項 CreditReservationSqlTests。測試機部署版本待核對。GymDBTest 已另行補正 12/23 18:40 五位月票學員的出席與結算，未扣堂。03 測試學員及第三堂 B 尚未處理。

## 課前 10 分鐘進場與跨堂重疊

方案 A 已實作，前面各堂顯示「連續上課」，僅最後實際出席的一堂顯示該次離場時間。見[案例 E01～E08](early-entry/02-entry-cases.md)。

2026-12-23 已實作課前 10 分鐘預入及有效回場優先。[規格](early-entry/01-rules.md) · [案例](early-entry/02-entry-cases.md) · [分階段計畫](early-entry/README.md) · [重測結果](early-entry/verification.md)。01～08 已完成本機指定範圍，09 現場待驗，10 已更新文件，保留前輪待驗事項。

## 相鄰課程 01～10 進度

更新日期 2026-12-23。[功能入口](../README.md) · [現行規則](../current/README.md) · [環境部署狀態](../current/deployment-status.md)

階段 01～08 已實作並保存本機指定驗證。階段 09 的現場聯測，以及階段 10 的目標庫部署與實際維運帳號驗收仍待完成。各環境資料庫變更以部署表逐項核對。

| 階段 | 狀態 | 決策或驗收重點 |
|---|---|---|
| [01 商業規則](01-business-rules.md) | 已確認 | 換場、出席、結算、續票、改課及維運更正邊界依 current/。 |
| [02 核銷防重設計](02-database-design.md) | 已確認 | 1 個恢復關聯欄、3 個篩選唯一索引及 1 個 CHECK。 |
| [03 Migration 草案與隔離驗證](03-database-migration.md) | 草案驗證完成 | 當時的預覽、合法歷史與拒絕案例保留於原紀錄。實際套用見 04。 |
| [04 GymDB 部署](04-database-deployment.md) | 本機完成，測試機部分完成 | 測試庫恢復關聯欄位已補，防重索引等項目見部署表。 |
| [05 結算核心與防重](05-settlement-idempotency.md) | 已實作並驗證 | 原扣、沖銷、恢復歷史、並行與回滾；門禁串接已於 07 完成。 |
| [06 下課結算及個人補結算](06-settlement-processing.md) | 已實作並驗證 | 相鄰與非相鄰邊界、前堂開始後改課。測試庫 CHECK 已於 2026-12-23 更新。 |
| [07 進出場與 3 秒等待](07-gate-admission.md) | 已實作並驗證 | 補結算、續票、重送、截止與逾時，現場門機待 09 驗收。 |
| [08 五分鐘排課](08-class-schedule.md) | 已實作並驗證 | 模板、場次增修與空週生成共用下限，5～10 分鐘可跨堂預入。 |
| [09 整合測試與驗收](09-integration-testing.md) | 本機自動測試通過，現場待驗 | 當次 295 筆應用、70 筆 SQL 及 15 筆前端 API 測試通過。瀏覽器 API 聯測、實機與部署另核對。 |
| [10 維運沖銷及恢復扣堂](10-manual-correction.md) | 第一版已實作，本機交易驗證通過，待部署驗收 | 查詢、預覽、同人確認與查結果，採具名維運角色。複雜更正另列後續範圍。 |

2026-12-22 占用時間精度修正另有 298 筆應用測試及 72 筆 SQL 回歸證據，保留在功能 04 現況，NAS 部署狀態另核對。各批測試數量對應當時範圍。

[獨立議題與待驗收事項](other/README.md) · [本次整理前快照](../archive/2026-12-23/document-consistency/INDEX.md)
