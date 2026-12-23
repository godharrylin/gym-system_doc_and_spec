# A／B 工作手動恢復判斷步驟

建立日期：2026-11-05。
狀態：操作判斷與討論紀錄；沒有提供可執行 SQL，未修改程式、資料庫或排程設定，尚未驗收實際恢復案件。

依據：[NeedsReview 維運討論](../IO_gyms/implement_plan/other/review.md)、[第五階段規則](../IO_gyms/05-課程結算與背景工作/current/implementation-status.md)。

## 適用範圍與已確認方向

- 第一版由使用者／維運查明問題、修復後，手動執行受控 SQL 恢復工作，再交給背景 A／B 重驗並處理；目前先記錄判斷步驟，腳本另行設計。
- 每位學生、每個 A／B item，每一輪最多自動嘗試三次；人工明確恢復後，該 item 才開始新一輪並重設本輪次數。不因每五秒輪詢、服務重啟或仍有故障而自行清零。
- 本文件限定同日、技術問題已修復且原資料可安全接續的案件。跨日、出席／扣堂更正、證據不足、核銷矛盾另行處置。
- 人工恢復不直接扣堂、不新增 Consume、不改成 Completed；恢復後由原 A／B 服務檢查及交易處理。已完成的其他學生不重跑。

## 涉及資料表與修改界線

### 手動恢復可能更新的四張表

| 資料表 | 用途 | 手動恢復時可能調整 | 不可直接假設的修改 |
| --- | --- | --- | --- |
| class_processing_item | 某一場次的 A 或 B 中，某一位學生的進度；item 以 job_sn 關聯 job | 查證通過後，恢復目標 item 的可執行狀態、本輪 processing_attempts 及必要重試／阻擋欄位 | 不修改其他已完成 item，不改學生／job／出席關聯，不以 Completed 掩蓋未完成 |
| class_processing_job | 某一實際場次的一份 A 或 B 工作 | 若外層也停住，恢復排程可取得該工作的必要狀態／時間；租約須先確認無執行者持有 | 不更改場次、phase、原上課時間快照，不清除有效租約；job 的整體取得次數不是學生本輪次數，不一併任意歸零 |
| sdt_att_record | 學生對該場次的出席結果與固定票券 | 僅在出席也為 NeedsReview 且原截止證據充分時，按原流程所需狀態受控恢復 | 不把 NeedsReview 一律改為 CheckIn，不倒填當前狀態、重建出席或重新選今天的票 |
| sdt_ticket_credit_reservation | 該出席的暫占／固定占用及核銷關聯 | 僅在占用也為 NeedsReview 且原票／額度一致時，依 review_from_state 恢復原 Reserved 或 Fixed | 不一律恢復 Fixed，不將已 Consumed／Released 重啟，不釋放固定占用或更換原票來繞過衝突 |

不是每案都要更新四張表。純連線故障且交易已完整回滾、出席與占用仍正常的案件，通常只涉及工作表的受控恢復；不能為了「對齊狀態」而改動正常資料。

### 查證時讀取，這套一般恢復不直接改寫

| 資料表 | 查證內容 |
| --- | --- |
| cls_scdle_arnge | 原場次、日期、起迄時間與取消狀態 |
| device_record | 原截止前後的正常進出事件、時間、結果及出席關聯；不把 Unknown 改成成功 |
| sdt_presence_correction_log | 已存在的人工館內更正證據及生效時間；不為補資格而回填歷史 |
| sdt_ticket_pass | 原固定票券、歸屬、效期、狀態與餘額 |
| order_items | 原票券付款狀態及付款時間 |
| sdt_ticket_usage_log | 本堂 Consume／Reverse、原核銷與扣堂前後快照，先判斷是否已扣過 |
| users／user_role／sdt_profile | 有需要時核對會員、角色與 profile 關聯；目前資料不單獨證明歷史資格 |

Device Test 依最新決策不寫資料庫，其技術日誌不直接成為正常進場或出席證據。

### 恢復後由 A／B 正常處理，可能再寫入的資料

- A 依原流程更新出席及占用；若需共用票券生命週期整理，可能更新 sdt_ticket_pass、sdt_profile。不得在前置結算未完成時先接續票券。
- B 在同一學生交易內更新 sdt_ticket_pass 的餘額／必要耗盡狀態、新增 sdt_ticket_usage_log、將占用轉 Consumed、完成 item，並更新必要 profile 快照；job 再依各 item 彙整。
- B 不啟用下一張票；正常接續留給下一次進場／下一堂 A。
- 上述是背景工作恢復後的原業務流程，不是授權維運 SQL 直接減堂數或補寫核銷。

## 手動恢復的八個判斷步驟

### 1. 定位目標

確認學生、實際場次、phase=A 或 B、job_sn、item_sn，以及相關 attendance_sn、pass_sn／pass_id、reservation_sn、usage_sn。

查出 item 所屬 job，並查看出席、占用及核銷；不能只依學生畫面上的單一狀態判斷。A 若在建立出席前失敗，沒有 attendance 不一定等於資料遺失，需確認失敗步驟。

### 2. 判斷是否需要人工恢復

| 現況 | 判斷 |
| --- | --- |
| item 已 Completed／Skipped | 不重跑 |
| Failed 且仍在正常自動重試範圍 | 先確認 next_attempt_at、次數、日期及背景服務運行狀態，不急著清零 |
| Blocked | 先查 blocked_by_item_sn 及前置工作，不能只移除阻擋 |
| NeedsReview | 查清原始原因，才繼續以下步驟 |
| 場次／job 已取消或狀態不符 | 停止一般恢復，查明取消或關聯問題 |

### 3. 確認沒有其他程序正在處理

檢查 job 的 Running、lease_owner、lease_token、lease_expires_at，及該 item 是否正在處理。有效租約存在時，不直接修改或清除租約。

實際恢復時還須重新取得既有流程共用的鎖並重讀資料；預先查詢無人執行，不代表稍後執行 SQL 時仍無並行工作。

### 4. 確認日期與場次

- 以後端台灣日期比對原場次日期，仍在同日才繼續本套一般恢復。
- 已跨日：停止，保留資料，另走跨日處置；不改場次日期或時間躲避檢查。
- 原場次未取消，job 的原起迄時間與場次一致。
- A／B 已超過各自的執行邊界；不得為了測試或修復提前封存出席／結算。

### 5. 確認原問題已排除

查明 result_code、result_message、最近嘗試及技術日誌。連線恢復或 SQL 錯誤修正後，仍要確認原交易是否提交，不能只因收到 timeout 就推定沒扣堂。

Unknown 開門結果、事件時間衝突、角色／歷史資格不足、固定票券改動或核銷矛盾，不屬於單純重設次數即可恢復的案件。不能證明時維持 NeedsReview。

### 6. 分別核對 A／B 的恢復依據

**A：** 原截止的進出／人工更正證據足以唯一判斷、當時角色及票券資格可核對、既有出席／占用一致。不使用現在館內狀態或事後付款補過去資格。

**B：** A 已完成、原固定出席與票券一致、占用狀態及可用額度能對帳，必要前置結算沒有未解決問題。先查本堂核銷：

| 核銷現況 | 後續方向 |
| --- | --- |
| 沒有 Consume，原固定資料完整且一致 | 可繼續規劃恢復未完成 B；仍交共用服務重驗後扣堂 |
| 已有 Consume，與 Consumed／usage_sn 一致 | 轉進度對帳，不當作尚未扣堂；不能再扣，也不能未查明就直接標 Completed |
| 多筆、不明關聯、Reverse 或占用／核銷矛盾 | 停止一般恢復，另案查證，不新增核銷掩蓋錯誤 |

票券目前餘額須連同後續合法核銷／異動一起對帳，不能只把某筆舊核銷快照與目前餘額不相等視為錯誤。

### 7. 決定最小恢復範圍

查證通過後，先保留原狀態、原失敗原因、次數、處理者、時間與修復說明，再規劃目標 item 的新一輪嘗試及必要 job／出席／占用恢復。

- 本輪 processing_attempts 重設為 0；不清空所有學生的次數或覆蓋原失敗歷史而不留紀錄。
- item 與 job 都必須能被原排程選到；出席／占用若仍有 NeedsReview 保護，須先證明可恢復並處理，不能只改 item。
- 具體可恢復狀態、retry／lease／完成時間／原因欄位須依個案共同核對；本文件不提供可直接照抄的欄位更新清單。
- 更新依既有鎖序放在同一交易，核對原值、精確目標及預期影響筆數；不符即 rollback，不部分提交。
- 其他 Completed／Skipped 保持不變，不重跑整班、不直接更動堂數、不假造原進出紀錄。

處理紀錄保存形式仍需在腳本設計時落實；本文件不代表已新增稽核表或已具備自動紀錄工具，實際個資及票券快照不填入版本控制文件。

### 8. 等待原背景流程並後檢

確認 API 背景服務已按明確設定啟用且正常運行；恢復 DB 狀態本身不會啟用服務，也不需呼叫三叉機。

觀察下一輪工作結果，核對出席、原票券、餘額、占用、核銷與 item／job 一致，沒有新增重複 Consume。若再失敗，保存新原因查證；不能反覆清零造成無限重試。

## 目前尚未執行的事項

- 沒有撰寫或執行恢復 SQL／工具，沒有修改重試程式或任何工作資料。
- 本輪只將既有判斷步驟落文件；實際恢復腳本的欄位操作、交易鎖定、紀錄方式與驗證案例仍待後續設計。
- 跨日、歷史更正或核銷不一致不因本文件而變成可自動恢復。

## 2026-12-22 個案：A 已略過且無出席的 B 收尾草案

- [07-gymdbtest-skipped-a-settlement-closeout.sql](07-gymdbtest-skipped-a-settlement-closeout.sql) 僅限 GymDBTest 的 Item 59、67、79，原 A 為 Skipped／NOT_PRESENT_AT_CUTOFF、A/B 起迄快照符合原場次、沒有實際出席或 A 來源占用歷史，才將 B 改為 Skipped／NO_CONFIRMED_ATTENDANCE。此為無扣堂的個案收尾，不是一般跨日恢復或補認出席工具。
- 預設 `@apply=0`，交易內輸出前後結果後回滾；確認後由維運自行改為 1。正式提交前停止所有連至該資料庫的 backend，保存 SSMS 輸出，並核對備份。保留原次數及執行時間，原狀態、原因、說明及 updated_at 保存於新 result_message；不更新整堂 job、票券、出席、占用、核銷或門禁。
- Item 3、4 因已知 A/B 開課快照不一致不納入；64、68、75、82 因出席／占用及歷史證據仍待確認不納入。只完成這三筆不代表該學生全部前置異常已解除。
- 本機 tempdb 連線暫存表驗證 8 個情境通過、exit code 0、1.22 秒：預覽回滾、快照異動拒絕、實際出席拒絕、孤立占用拒絕、租約拒絕、稽核訊息超長拒絕、僅提交三筆且其他 item/job 不變、重複執行拒絕。暫存表只模擬本腳本所用欄位及 item 完成時間約束，不等同測試機完整結構驗收。日誌：`C:\Users\HarryLin\AppData\Local\Temp\gym-credit-precision\closeout-79basnbc\full.log`。
- 尚未連線或提交到測試機；尚待使用者預覽及其餘個案的歷史資料確認。

### 同日補充：SSMS 連線恢復後的 4083

- 使用者在測試機以 `@apply=1` 執行初版腳本時，第 112 行 `@@ROWCOUNT` 拋出 4083。回報的 Item 59、67、79 仍為原 NeedsReview／CROSS_DAY_WORK_REVIEW、completed_at=NULL，未觀察到收尾結果；同批診斷回報交易數 0、XACT_STATE 1，不能直接據此認定連線狀態正常，建議新建查詢視窗核對。
- 07 腳本已改為 `UPDATE OUTPUT inserted.item_sn INTO @updated`，核對筆數、目標集合及實際更新後內容，不再讀取 `@@ROWCOUNT`。在任何 table-variable INSERT 之前拒絕已有交易，並關閉隱含交易，避免額外外層交易導致 COMMIT 只減少層數或預覽留下交易。
- 修正版本機 tempdb 暫存表 9 個情境通過、exit code 0、1.80 秒；含原先 8 個情境及原連線啟用隱含交易時的預覽交易清理。日誌：`C:\Users\HarryLin\AppData\Local\Temp\gym-credit-precision\closeout-sc4syo9_\full.log`。未實際模擬 NAS 連線中斷／SSMS 自動重連；亦未連線測試機代執行。
- 使用者須重新載入修正版檔案，於新的 SSMS 連線先確認沒有使用者交易，再以 0 預覽、確認後以 1 正式執行；已改成 Skipped 的項目不得重設後重跑。

## 2026-12-22 後續：取消兩堂測試參加、釐清場次 1

- 使用者回報 07 的三筆已變成 Skipped，backend 已再次啟動；這是使用者環境結果，未由本機連線驗證，亦不代表其他異常或新版映像已驗收。
- 使用者明確選擇取消測試學生在 12/21 場次 11、9 的測試資料。[08-gymdbtest-cancel-two-test-classes.sql](08-gymdbtest-cancel-two-test-classes.sql) 預設回滾預覽；精確核對原值後，四筆 Item 64/68/75/82 記為 Skipped／TEST_DATA_CANCELLED、Pending 出席 12 改 Cancelled、Reserved 占用 10 改 Released。這是撤銷測試參加，不宣稱原截止未在館；保存原紀錄、舊原因及處理人，不改堂數、job、profile、門禁或其他歷史，不刪資料。沒有自動回填或重新執行跨日 A/B。
- 08 取得原出席協調鎖及學生 profile 鎖，再核對票券歸屬、租約、課表快照、出席與占用狀態、額外／孤立占用和既有核銷；用 OUTPUT 核對四筆 item、一筆出席、一筆占用，完成前重查狀態及票券餘額。真正固定、已扣堂、資料異動或額外紀錄均停止，須另查，不擴大成自動沖銷。
- 本機 tempdb 連線暫存表 11 個情境通過，exit code 0、2.45 秒；涵蓋預覽全回滾、已確認出席／固定占用／既有核銷／票券歸屬變動／租約／額外出席／孤立占用拒絕、釋放後注入例外的原子回滾、精確提交且原餘額及其他資料不變、重複執行拒絕。只模擬腳本所用欄位及部分 CHECK，未驗收測試機完整結構。日誌：`C:\Users\HarryLin\AppData\Local\Temp\gym-credit-precision\cancel-tests-l7n8bf0c\full.log`。未連 NAS 或修改 GymDB，未執行 build（本輪僅 SQL／文件）。
- 使用者確認場次 1 曾改課，但尚未提供可證明原截止資格的進出歷史。[09-gymdbtest-session1-two-students-readonly.sql](09-gymdbtest-session1-two-students-readonly.sql) 查兩名學生當日門禁、人工館內更正、A/B 快照及出席。A 的 17:50 未在館不直接證明目前課表截止 17:45 也未在館，Item 3/4 仍待確認。
- 08 正式提交前仍需停用所有連至該庫的 backend、核對備份並保存前後結果；提交後依原部署 Compose 啟動 backend。取消測試參加不修改門禁在館狀態；真實現場狀態需另走既有人工流程。

### 場次 1 證據已由使用者回報，限定兩筆 B 收尾

- 使用者提供 09 查詢結果：A 保存 17:40～18:40，B／目前課表 17:35～18:30；兩個 A 均為 Skipped／NOT_PRESENT_AT_CUTOFF。當日兩名學生共五筆門禁，皆為 Denied、affects_presence=0、非模擬；沒有人工館內更正或場次出席。依系統紀錄，兩個截止之間沒有可改變在館判定的事件，不成立補認或扣堂依據。
- [10-gymdbtest-session1-two-students-closeout.sql](10-gymdbtest-session1-two-students-closeout.sql) 預設預覽回滾，逐筆重新核對五筆 Denied 的 ID／學生／時間／結果、當日事件總數、人工更正、原 A/B 快照、租約及無出席／A 來源占用，再只將 B 的 Item 3、4 改 Skipped／NO_CONFIRMED_ATTENDANCE。保留次數、原原因及操作人；不修改 A、job 狀態、時間快照、票券、出席、占用、核銷或門禁。
- 本機 tempdb 連線暫存表 12 個情境通過、exit code 0、3.34 秒，包含預覽回滾、新增成功進場拒絕、拒絕紀錄異動／Unknown 拒絕、人工更正／出席／孤立占用／A 快照／B 快照／租約異動拒絕、精確提交兩筆且其他資料不變、重複執行拒絕。日誌：`C:\Users\HarryLin\AppData\Local\Temp\gym-credit-precision\session1-s34fqije\full.log`。只模擬所用欄位及部分約束，尚未驗收測試機完整結構或實際執行；沒有連 NAS 或修改本機 GymDB。
- 正式 Apply 前須照前述流程停止連到同一資料庫的 backend，保存輸出與核對備份；提交後看 PERSISTED_STATE，不能把交易內預覽當作已提交。08 的取消結果尚未由使用者回報，不據本案完成推定其已執行。
