# 02 核銷防重設計

[進度與前置階段](README.md) · [現行規則](../current/README.md)

採用 1 欄、3 個篩選唯一索引及 1 個 CHECK。資料庫部署另見 04。

## 本機 GymDB 唯讀查核

- dbo.sdt_ticket_usage_log 共 13 欄，usage_sn 為 int identity 主鍵，僅有主鍵索引。attendance_sn、reversed_usage_sn 為可空 int，usage_action 為可空 varchar(20)，usage_type 表示來源。唯一一筆舊資料上述兩個關聯與動作皆為 NULL，不推測回填。無實際 Consume 或 Reverse 樣本，不代表其他環境可直接部署。
- sdt_att_record 已限制學生和場次唯一，class_processing_item 已限制工作和學生唯一。占用表限制有效占用的 attendance_sn 及非空 usage_sn 唯一，但無法阻止核銷表針對同一出席寫入兩筆不同流水號的扣堂。
- [現行結算](../../../../src/gym-system.Application/ClassAttendanceProcessing/ClassSettlementService.cs) 只接受單筆相符的 Consume 作為已結算。[核銷庫](../../../../src/gym-system.Infrastructures/ClassAttendanceProcessing/SqlClassSettlementRepository.cs) 依出席加更新鎖、扣前再查、條件更新餘額。直接呼叫 DebitAsync 會拒絕已有核銷的出席，不能放寬成看到 Reverse 就自動重扣。

## 結構選擇

| 方案 | 影響 |
|---|---|
| 只用現有欄位與交易鎖 | 可做原始防重。若重扣也借用 reversed_usage_sn 指向 Reverse，會改變該欄只由 Reverse 指向 Consume 的既有定義，所有查詢都必須按動作解讀。 |
| 新增 reinstates_reverse_sn int NULL（已選定） | 保留原欄語意。每次人工恢復明確指向所恢復的 Reverse，舊紀錄不需改寫。 |
| 另建有效扣堂狀態表 | 可對 attendance_sn 設主鍵，仍需保留核銷歷史，並額外維護狀態表與歷史的一致性，現階段不優先。 |

### 已確認的三個篩選唯一索引

| 唯一鍵 | 篩選條件 | 防護 |
|---|---|---|
| attendance_sn | attendance_sn IS NOT NULL AND usage_action = 'Consume' AND reinstates_reverse_sn IS NULL | 每筆出席一次原始扣堂，涵蓋所有來源 |
| reversed_usage_sn | reversed_usage_sn IS NOT NULL | 同一次扣堂只能退一次，包括人工重扣後的扣堂 |
| reinstates_reverse_sn | reinstates_reverse_sn IS NOT NULL | 同一次退堂只能恢復一次 |

已確認另設一個 CHECK 限制新課程紀錄的欄位組合，顯式處理 NULL。歷史無課程關聯列保留。原扣兩個指標皆空，Reverse 只填 reversed_usage_sn，人工重扣只填 reinstates_reverse_sn 且來源 Manual，三類都要有 attendance_sn。另評估普通索引 (attendance_sn, usage_sn)，現行全歷史鎖定查詢不一定能用上述篩選索引，依實際計畫決定。

例：#101 Consume → #102 Reverse（指向 #101）→ #103 人工 Consume（指向 #102）。餘額 10 → 9 → 10 → 9。下一次合法退堂只能指向 #103。三個索引只防重複引用，無法保證目標存在、同一出席同張票或動作正確。寫入交易要核對完整歷史，拒絕孤立、跨票、跨出席、分支、循環及過期目標。人工請求必須指定確切目標流水號，重送不得自動改為最新一筆。

## 執行紀錄

2026-12-21 已記錄上述決策或驗證範圍。
