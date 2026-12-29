# Phase 09 單筆核銷更正規格

[主計畫](README.md) · [D9、D10、D12](09-integration.md) · [09-16、09-17](verification/09-integration.md) · [部署與回復](09-deployment-runbook.md)

Wave 3 僅延伸既有 03-credit-correction 的具名人工 Reverse／Reinstate。以一筆 usage_sn 為目標，一次更正一堂。禁止全庫自動補堂、重建歷史、修改付款狀態、發券或推進生命週期。三支獨立腳本已完成隔離驗證。正式環境尚未部署或啟用。

## 資格矩陣

從 sdt_ticket_usage_log 的 target 連回 sdt_att_record、cls_scdle_arnge、原票 p、訂單 o 與明細 i。每項關聯必須唯一且可追溯。先核對下列條件，缺值、重複、衝突或無法判定均拒絕，診斷保留原因。

- `o.orders_sn = p.orders_sn`，`i.order_items_sn = p.order_items_sn` 且 `i.orders_sn = p.orders_sn`。不可僅以明細鍵或僅以訂單鍵判定。
- `o.orders_buyer_id = p.owner_id = a.user_id = sdt_profile.usr_id`。核銷、出席、原票與會員當前票號相符。不得借其他會員、其他訂單或同方案票替代。
- 同時讀取 `o.orders_overall_payment_state` 及 `i.order_items_payment_state`，依下表判定。移除 `order_items_paid_at <= 開課時間 + 10 分鐘` 的門檻，付款時間可列為診斷資料，不因合法使用後補款而拒絕。保留既有付款資料一致性要求。

| 主檔／明細或條件 | 判定 |
|---|---|
| Paid／Paid，含晚補款 | 通過付款配對，仍須通過全部核銷與票券保護。 |
| UnPaid／UnPaid | 同上，保留欠款，不要求已付款時間。 |
| Paid／UnPaid、UnPaid／Paid、部分付款、取消、空值或其他狀態 | 拒絕，不自動修復付款資料。 |
| 錯鍵、孤立明細、跨 Owner、原票不符 | 拒絕並交人工核對，即使兩側均 Paid 亦同。 |
| 原票 Expire、Depleted、Cancelled、非當前票、已接續或有多張 Active | 拒絕，不重新開票或改動候補。 |
| NeedsReview、歷史矛盾、結算未完成、餘額不足、恢復會耗盡 | 拒絕，保留原始證據。 |

### 共同保護與動作

1. 場次未取消且已結束，出席為 CheckIn／CheckOut、Eligible、有實際簽到時間，個人 B 結算由 class_processing_job／class_processing_item 確認完成。漏記出席、未結算 Fixed 不在本程序修補。
2. 僅限原有效 Active PACK、ended_at 空白且仍在效期，SINGLE 沿用既有效期例外。排除月票、其他有效票以及已影響接續票的情形。檢查原票與續約關聯。
3. 原出席與原票須有唯一可核對的 Consumed 占用並仍連回原 Consume，拒絕衝突占用。以 sdt_ticket_credit_reservation 的 Reserved、Fixed 合計為受保護堂數。更正前後餘額均須大於零、不超過 credits_total，且均足以涵蓋受保護堂數。
4. 核對完整核銷鏈、原場次結束時間、前後額及關聯，遵循「後額＝前額－deducted_credits」。Reverse 只接受未沖銷的原 Consume，新增 Manual Reverse，deducted_credits 為 -1，reversed_usage_sn 指回原扣，原票餘額加一。
5. Reinstate 在 SQL 使用 Consume，僅接受尚未恢復的 Reverse，新增 Manual Consume，deducted_credits 為 +1，reinstates_reverse_sn 指回 Reverse，餘額減一。禁止重複沖銷、重複恢復或循環更正。保留原始核銷及 Consumed 關聯。

## 09-16 零寫入 Dry-Run

新增 `TP/SQL/09-credit-correction-dry-run.sql`，TP 為本功能目錄。輸入目標 usage_sn 與動作，限定該筆及必要關聯。使用純 SELECT 診斷，不執行 DDL、DML、暫存表寫入、Preview 或 Apply，不新增操作紀錄，不取應用鎖或更新鎖。不可用寫入後回滾充當唯讀。查無目標或關聯異常也須輸出判定，不得讓 INNER JOIN 或狀態過濾吞掉異常。

| 輸出群組 | 欄位 |
|---|---|
| 目標與判定 | 資料庫、診斷時間、target_usage_sn、requested_action、eligible、拒絕原因代碼及說明、需人工核對項目 |
| 關聯 | attendance_sn、場次鍵、學生與 owner_id、buyer_id、pass_id、pass_sn、當前票號、票上雙鍵、實際主檔鍵及明細雙鍵、匹配筆數 |
| 資格 | 主檔與明細付款狀態、付款時間、出席與資格、簽到時間、場次起訖及狀態、個人結算結果、票種、票況、效期、接續與其他 Active 衝突 |
| 核銷及占用 | 原 Consume、Reverse、恢復鍵、歷史一致性、Consumed 連結、NeedsReview、Reserved／Fixed 合計 |
| 餘額 | credits_total、credits_remaining、會員摘要餘額、預計 deducted_credits、expected_before、expected_after 及餘額保護結果 |

無法推算時標明未知，不以零代填。診斷僅供判讀，不保證套用時仍合格。09-16 須比對執行前後資料與操作筆數，並檢查腳本與執行軌跡確認零寫入。

## 09-17 交易、冪等及稽核

- 沿用具名登入及 gym_credit_operator 的既有程序授權。Preview 需要唯一 operation_id、目標、動作及非空原因，會寫入 credit_correction_operation。Result 按操作編號唯讀查詢。Apply 僅限原預覽登入，操作者由 SQL 登入識別，與購票 JWT 分開。
- Preview、Apply 各自交易。先取得交易範圍的 `gym:attendance-calendar` 應用鎖，處理操作編號防重並唯讀定位候選。再依序鎖 sdt_profile（usr_id）→ orders → order_items（order_items_sn ASC）→ sdt_ticket_pass（限定 `owner_id = @ownerId`，`pass_sn ASC` 集合鎖）。各層分開，寫入路徑使用 UPDLOCK、HOLDLOCK。之後核對核銷歷史與占用。不得持有 Owner 後再申請應用鎖，歸屬改變即回滾，不改鎖其他 Owner。查詢與列表禁止更新鎖。
- 鎖後重讀雙鍵、付款配對及全部資格。Preview 保存 target_sn、action、reason、operator_login、created_at、expected_before、expected_after、snapshot_hash。指紋涵蓋訂單及明細關聯、付款狀態、出席、原票、餘額、歷史及占用。Apply 再驗並比對指紋，漂移時拒絕並重新預覽。完成的同一操作重送回既有結果。不同編號不得重複處理同一核銷。
- Apply 條件更新原票 credits_remaining 及異動資訊、新增一筆核銷、更新同一當前票的 sdt_cur_ticket_remain_count 與時間、寫入 result_sn 和 completed_at。逐步核對預期筆數，同交易提交。任一步失敗回滾本次交易，保留先前已提交的預覽。回應遺失先用 Result 核對。不得改寫原核銷或另寫 order_audit_logs。

## 增量升級與版本回復

1. 僅新增 `TP/SQL/09-credit-correction-upgrade.sql` 與 `TP/SQL/09-credit-correction-upgrade.rollback.sql`，連同 Dry-Run 共三支。不得改動 DOC/spec/IO_gyms/、BE/tools/ 或原 03 安裝與回復腳本。
2. 明確核對目標庫與核准版本、dbo.gym_credit_lookup、dbo.gym_credit_correct、操作表、角色、權限、核銷關聯欄及防重索引。保存前版程序定義、授權及版本識別。缺件、未知版本或無可回復定義即停。暫停操作並核對未完成預覽，跨版本舊預覽不得直接套用。
3. 在維護時段以獨立部署交易增量更新既有更正程序，保留查詢介面、物件、資料與授權。只接受已知前版或已套用目標版本，後者驗證後略過。失敗回滾。核對定義、授權、Dry-Run 及隔離環境的成功、拒絕、重送、漂移和失敗回復。
4. 回復時停止更正，先查明在途結果。僅對已知升級版本還原前版程序並核對授權，已是前版則略過。禁止 DROP 操作表、角色、核銷或稽核資料。版本回復不撤銷已提交的扣退堂。重查結果、票券與會員摘要，保留前後差異，異常時維持停用。

## Wave 3 隔離驗證

2026-12-30，`CreditCorrectionPhase09SqlTests.cs` 6/6。參見[本機驗證](verification/09-integration.md#wave-3-本機驗證)及[部署手冊](09-deployment-runbook.md)。使用 Git HEAD 的 03 安裝內容，替換為 GUID 後綴物件與合成課程時間，於同一測試命名範圍比對版本雜湊。隔離程序以 SESSION_CONTEXT 模擬另一登入，正式腳本使用 ORIGINAL_LOGIN()。正式機仍需分別核對具名登入及角色權限。

- [唯讀診斷](../SQL/09-credit-correction-dry-run.sql) 的 `@target` 預設 NULL，`@action` 預設 Reverse，恢復用 Consume。Paid 須有付款時間，UnPaid 須為空，均不比較付款時間與開課截止點。回傳 eligible、reason_code、review_note、關聯及預計餘額。09-16 檢查腳本文字、前後快照及操作筆數，不使用寫入後回滾模擬唯讀。拒絕樣本的資料異動由測試交易另行建立並回滾。
- [增量升級](../SQL/09-credit-correction-upgrade.sql) 與[版本回復](../SQL/09-credit-correction-upgrade.rollback.sql) 均預設 `@PreviewOnly = 1`。僅 ALTER 更正程序。以 UTF-16LE、LF、正規化 ALTER 標頭核對更正程序 SHA-256，另核對 lookup 定義、操作表欄位、防重索引及兩支程序的角色 EXECUTE 授權。回復後 Result 可查已提交的操作，重跑為 SKIP。
- 09-17 驗證未付款及晚補款各一次 Reverse、Consume。原扣與兩筆人工紀錄共三筆，餘額 1 → 2 → 1，摘要一致。Apply 重送回相同結果。拒絕非原登入（51005）、付款後指紋漂移（51014）、恢復會耗盡（51013）。在隔離操作表加入 CHECK 模擬最後寫入失敗（547），票券、核銷、摘要與先前預覽均維持原狀。
- Preview 及 Apply 不接受外層交易（51018）。相同 operation_id 的 Preview 重複會拒絕（51006），請先 Result 查詢。舊版未完成預覽不跨版本使用。部署預覽只列 pending_previews 筆數，操作人須先逐筆確認。腳本不清除預覽或歷史。
