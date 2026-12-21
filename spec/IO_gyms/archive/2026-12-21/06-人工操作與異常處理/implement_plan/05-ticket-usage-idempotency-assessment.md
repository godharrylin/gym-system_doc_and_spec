# 課程扣堂、沖銷與人工重扣防重評估

2026-12-21｜已確認結構設計，未部署。見[正向草案](../../../../06-人工操作與異常處理/sql/02-ticket-usage-guards.sql)、[回復草案](../../../../06-人工操作與異常處理/sql/02-ticket-usage-guards.rollback.sql)及[實作順序](../../04-出席確認與額度占用/implement_plan/02-adjacent-class-implementation-steps.md)。依據 [跨堂進場決策](../../04-出席確認與額度占用/implement_plan/01-adjacent-class-admission-plan.md) 與 [人工更正規則](04-attendance-credit-correction-plan.md)。

## 結論與分期

建議分兩步。先讓背景及進場補結算共用原始扣堂交易與個人工作明細，配合原始扣堂唯一索引。再開放受控人工沖銷與重扣。兩步共用下述核銷結構，避免先部署會封死合法重扣的索引。防重本身不需另建資料庫或資料表，人工案件與稽核儲存另依階段 06 設計。若暫不變更結構，仍可先以交易鎖實作一般結算，但沒有資料庫唯一性保障。

## 本機 GymDB 唯讀查核

- dbo.sdt_ticket_usage_log 共 13 欄，usage_sn 為 int identity 主鍵，僅有主鍵索引。attendance_sn、reversed_usage_sn 為可空 int，usage_action 為可空 varchar(20)，usage_type 表示來源。唯一一筆舊資料上述兩個關聯與動作皆為 NULL，不推測回填。無實際 Consume 或 Reverse 樣本，不代表其他環境可直接部署。
- sdt_att_record 已限制學生和場次唯一，class_processing_item 已限制工作和學生唯一。占用表限制有效占用的 attendance_sn 及非空 usage_sn 唯一，但無法阻止核銷表針對同一出席寫入兩筆不同流水號的扣堂。
- [現行結算](../../../../../../../src/gym-system.Application/ClassAttendanceProcessing/ClassSettlementService.cs) 只接受單筆相符的 Consume 作為已結算。[核銷庫](../../../../../../../src/gym-system.Infrastructures/ClassAttendanceProcessing/SqlClassSettlementRepository.cs) 依出席加更新鎖、扣前再查、條件更新餘額。直接呼叫 DebitAsync 會拒絕已有核銷的出席，不能放寬成看到 Reverse 就自動重扣。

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

## 交易與進場協調

1. 背景與進場沿用相同 B 明細。建議進場只在前堂到期、資格固定且需續票時，於單一短交易鎖定尚未領取的 Pending 明細並完成個人 B，不搶整堂租約、不接手 Running。已由背景領取時在交易外等待，交由既有租約恢復機制處理故障。背景開始及完成時都重驗狀態、嘗試次數與租約，舊清單不可覆寫新結果。
2. 統一鎖順序，核對課表、工作明細、學生與出席，按 attendance_sn 鎖定核銷歷史及原票、占用。自動流程遇到合法沖銷或重扣歷史只沿用既有結算結果，不恢復退堂。缺證據或矛盾轉人工。一般 B 的扣額、核銷、占用、票券狀態、會員摘要與明細完成同交易提交。唯一鍵衝突或提交結果不明時先結束原交易，再重讀比對，不直接當成功。
3. [GatePassageService](../../../../../../../src/gym-system.Application/GymAccessUseCase/GatePassageService.cs) 現在於準備進場時已取得裝置互斥及交易內課表鎖。不可在此直接睡眠或巢狀提交 B。將補結算與等待移至獨立步驟，釋放阻擋背景或其他出場的鎖，保留請求防重。鎖等待與重讀共用 5 秒預算。重取裝置權後重驗時段、身分、在館及票券，避免重複開門。B 已提交後即使下一堂開門失敗也不可回滾。
4. 人工更正另做授權及交易，保留原 Consumed 占用對原始核銷的連結，不能改回 Fixed 或再跑一次 B。以核銷歷史計算淨額，更正前核對原票、餘額、其他占用及後續票券影響，同交易保存必要稽核。原票耗盡後已接續、額度不足或反覆更正依既有規則交專案確認。

## 部署與驗證門檻

- 各目標庫先核對結構、索引、重複原扣、重複引用、缺關聯及既有人工紀錄。有疑義停止，不自動清除。先加可空欄位，再驗證資料及部署約束與相容讀取程式，所有寫入端更新後才開放人工更正。若回退先停更正入口，已有歷史時保留欄位和關聯，不直接移除或回退至只認單筆的讀取邏輯。
- 延伸 CreditReservationSqlTests 現有並行與回滾案例。用兩個獨立交易驗證背景與進場競爭、重送、過期租約、提交後斷線、扣額後故障、同一退堂並行恢復、舊請求跨多輪重送、跨票與跨出席拒絕。逐案查餘額、有效占用、核銷鏈、B 明細及稽核。
- 驗證等待中背景可完成、其他學生可出場、截止前後 1 毫秒、5 秒逾時不開門。另測資料庫直接拒絕三類重複寫入並整筆回滾。上述應用層與並行驗收尚未執行，暫存表驗證範圍見實作順序。
