# 09 系統整合、回歸測試與部署驗收

[主計畫](README.md) · 2026-12-29 · [驗收矩陣](verification/09-integration.md) · [部署手冊](09-deployment-runbook.md) · [Credit 更正](09-credit-correction.md)

## 目標與現況

購票、課程驗票及補款共用票券生命週期。現有程式多處依賴已付款條件，分階段測試通過仍須確認跨流程結果一致。本階段以現行流程建立獨立測試訂單，不修改既有環境的會員或訂單。

## Step 1.5 決策

本節規定後續交付目標。Step 1.5 只修訂文件，尚未改動程式、SQL 或環境。Phase 08 的 D7 指購票權限議題，本階段由 D6～D8 共同處理。

| 決策 | 定案內容 |
|---|---|
| D1 B | 文件經使用者審查通過才可開始 Wave 1 Step 2 的 TDD 紅燈。 |
| D2 B | 保留 09-01～09-12，增列 09-13～09-18。新測試名稱含 09_NN 及所對應的原案號，按案回填。 |
| D3 C | 沿用 05-payment-indexes.sql，改為預設預覽。Owner PK、訂單 Unique、同名衝突及重跑結果均為部署關卡。 |
| D4 B | 取得下列 8+1 份實際計畫與 IO，先查轉型及 OR 路徑，再依證據評估調整。 |
| D5 B | 驗證交易正確性、雙向取鎖與測試環境短期 XE。正式機沿用 system_health。 |
| D6 B | 購票兩個 Action 限 Admin，兩個 Handler 入口共用有效角色與啟用帳號檢查。 |
| D7 B | 後端正式碼清除全部 `ADMIN_PLACEHOLDER`，註冊併購、購物車及票券建立者均使用 JWT sub。 |
| D8 B | 前端兩個購票請求共用 apiFetch，保留原業務例外、中止及重送語意。前端先部署或與後端同步切換。 |
| D9 B | 單筆 Reverse／Reinstate 開放合法 Paid/Paid 與 UnPaid/UnPaid，取消舊付款時間門檻，保留使用歷史及接續保護。 |
| D10 B | Credit 零寫入診斷、增量升級及回復放在本功能 SQL 目錄，遵循共用鎖序，隔離原維運區。 |
| D11 B | 09-18 收齊 05-03、05-09、05-13、06-04、06-05。先補測試，有缺陷才提出正式碼修正。 |
| D12 B | 補款沿用主檔及明細異動欄位，整單取消寫 order_audit_logs，購票寫真實建立者及異動者，Credit 寫 credit_correction_operation 與核銷歷史。購票、補款均不新增獨立訂單稽核列。 |

## 分波白名單

每波獨立依紅燈 → 綠燈 → Diff Review → Commit 執行。先記錄可重現的缺口，既有邊界若首跑已綠，保留實測結果，不刻意破壞正式碼。超出下表或出現非預期失敗先暫停相關工作，回報證據與影響供決定。

BE、FE 分別指後端與前端 repo，TP 指後端 doc 下的 `spec/ticket_purchasable/`，P 指本目錄，V 指其 verification。以下列出可改的檔案或限定用途，未列範圍不隨波次開放。

| 波次 | 正式檔或腳本 | 測試與文件 |
|---|---|---|
| Wave 1 | BE 的 OrdersController、StudentTicketPlansController、MemberController、CreateOrderCommand、CreateOrderHandler、GetPurchasableTicketPlansForStudentHandler、RegisterMemberHandler、共用 Admin 驗證、TicketPurchaseService、SqlTicketPassRepository。僅為傳遞操作者可調整 ITicketPassRepository 及對應 DI／記憶體實作。FE 的 infrastructure/api 下 ordersApi.ts、ticketPlansApi.ts、apiClient.ts 及 presentation/hooks/useBuyTicketViewModel.ts。 | BE Api.Tests、Application.Tests 中購票／註冊授權、操作者、TicketSqlFixture 及五案對應付款與取消測試。FE tests 中購票、提醒、權限及登入契約測試，沿用 node:test 與 Vite ssrLoadModule，不加 npm 依賴。09-13、14、18。 |
| Wave 2 | TP/SQL/05-payment-indexes.sql 及同目錄新增 09-payment-plan-verification.sql、09-test-lock-events.sql、09-test-lock-events-cleanup.sql。未授權改寫正式交易 SQL。 | BE Api.Tests 的 PaymentLockSqlTests、PaymentSqlTests、PaymentAccessSqlTests、CancellationConcurrencySqlTests 及本波併發測試與隔離輔助。09-11 技術部分、09-15，交叉核對 05-14、05-15。 |
| Wave 3 | 僅限 [Credit 規格](09-credit-correction.md)列出的 TP/SQL 三支新腳本。 | BE Api.Tests 的隔離 Credit 與跨流程整合測試、FE tests 的整合回歸。09-16、17 及 09-01～12，重用並核對 Wave 2 的 09-11 證據。定稿 P/09-deployment-runbook.md、P/09-credit-correction.md 與最終對帳。 |

各波可同步 P/README.md、P/09-integration.md 與 V/09-integration.md 的本波紀錄。V/05-payment.md、V/06-cancellation.md、V/08-ui.md 僅在對應波次實測全綠後回填所屬證據，保留原紀錄。全程排除 DOC/spec/IO_gyms/、DOC/spec/recover/、BE/tools/ 和歷史 archive 原件。保護既有 592 位 TPTEST_ 帳號及 C0001 稽核紀錄，僅依本次建立的精確鍵與歸屬清理，不按前綴刪除。

## Wave 1 購票契約

1. 僅在 `POST /api/v1/orders` 與 `GET /api/v1/students/{studentId}/ticket-plans/purchasable` 對應 Action 加上 `[Authorize(Roles = "Admin")]`。保留 Staff 補款與取消權限。Controller 只從已驗證 JWT 取 `sub`，不接受請求指定操作者。
2. 兩個 Handler 在查詢目標、開交易前共用驗證。要求非空身分、資料庫有效 Admin Role 及 `users.IsActive`。無有效登入回 401，已登入但無權限回 403，包括缺 sub、角色撤銷及停用。驗權例外不得落入一般 500。GET 全程唯讀。
3. TicketPurchaseService 負責傳遞真實操作者至持久化層，不承擔 Handler 驗權。移除 Command、Request 預設及空值替代，缺身分不得寫入。MemberController → RegisterMemberHandler 併購也須傳入 sub。核對訂單、明細、SqlTicketPassRepository 原第 814 行的票券建立者及後續異動欄位。TicketSqlFixture 集中提供隔離的有效 Admin，資料歸屬 Marker 不充當操作者。
4. createTicketOrder、getPurchasableTicketPlans 使用 apiFetch 加 Bearer。首次 401 才更新登入並最多重試一次，更新失敗或再遇 401 依既有流程登出。403 保留登入並顯示 Admin 提示。GET 傳遞 AbortSignal。POST 保留 OrderApiError、HTTP 狀態與 errorCode／errorMessage，資格錯誤仍觸發原選擇重置與重查。網路中斷、500 或結果不明禁止自動重送。

## 共用交易與稽核

如需 `gym:attendance-calendar`，必須在 Owner 之前取得。交易依 `sdt_profile.usr_id` → `orders` → `order_items` → `sdt_ticket_pass` 分層，第四層集合鎖限定 `owner_id = @ownerId` 並按 `pass_sn ASC`。補款只鎖前三層。查詢與列表不得加入 `UPDLOCK, HOLDLOCK`。稽核表 orders_sn、order_items_sn 均為 nvarchar(50)，比較時數字端用 `CONVERT(nvarchar(50), ...)`，Dapper `IN @ids` 傳 `List<string>`。

## 另案追蹤（Out of Scope）

- `PATCH /api/v1/students/{studentId}` 現有 Admin 角色限制未另查停用操作者，本波不修改此入口。
- 容量、吞吐量及延遲 SLA 另案訂定，不作本階段門檻。全庫批次修復異常堂數亦不在範圍內。

## 預定工作

1. 固定前後端版本、測試時鐘、環境設定及課表。準備註冊購票、會員購物車、單次票、次數券、一般月票及續約票，記錄測試訂單與票號。
2. 串接未付款發券、同順位混合排隊、自然到期與耗盡接續、進出場、扣次、補款、取消及欠款篩選。跨服務比對會員當前票、訂單狀態、可用堂數與稽核紀錄。
3. 用同一組輸入比對生命週期整理、進場與課程補結算的選票結果。核對[階段 03](03-lifecycle.md)的種類優先順序、完整訂單成立時間與 pass_sn。付款前後不可換票、重排或重算日期。
4. 回歸已付款購票、會員資格、操作權限、續約限制、相鄰課程、失敗回復與並行操作。對照[進出場現況](../../IO_gyms/current/README.md)保留原時間窗與出場規則。
5. 逐環境核對資料庫結構、稽核寫入權限、API 契約、前端版本及課程處理設定。先在隔離環境驗證整組版本，再規劃部署順序、暫停條件及回復步驟。

## Phase 05 方案 B 上線前檢查

### 正式機必做的索引對齊

1. 在維護時段確認目標伺服器、資料庫、索引建立權限及空間。使用獨立連線、關閉隱含交易，避免並行執行。建立索引可能阻塞業務寫入。
2. [05-payment-indexes.sql](../SQL/05-payment-indexes.sql) 在 Step 1.5 仍預設 0，禁止直接執行。Wave 2 須改為預設 `@PreviewOnly = 1`，預覽通過才可明確指定 0 套用。先驗證 dbo.sdt_profile(usr_id) PK 與 dbo.orders(orders_id) 唯一性約束完整，異常立即停止。沿用已啟用、非假設、未篩選且首鍵符合的索引，含 PK、UQ 與複合索引。只補缺少的非唯一非叢集索引，不以普通索引替代約束。
3. 核對五列結果並保存資料庫名稱、索引名稱和執行時間。遇到 `MISSING` 或 `CONFLICT` 先確認結構、權限或同名索引定義。建立過程若中斷，已提交的索引保留，修正後重跑。再次預覽應為五列 `SKIP`。
4. 正式機沿用內建 `system_health`，不建立額外的鎖定追蹤工作階段。下列計畫擷取和壓測僅在本機或測試環境進行。

### 09-11 補款查詢驗證（僅本機／測試環境）

- 以接近正式環境的資料量及分布，分測單明細、多明細與快照命中、未命中。使用實際 Dapper SQL、相同參數型別與長度、交易順序及隔離層級。可在 SSMS 啟用實際執行計畫，使用隔離訂單並在結束後回滾。不得用 `FORCESEEK` 代替驗證。
- 依序檢查交易前預查及主檔鎖定的 `orders.orders_id`、根鎖的 `sdt_profile.usr_id`、集合明細的 `order_items.orders_sn`，以及票券唯讀檢查和快照 EXISTS 的 `sdt_ticket_pass.orders_sn`、`order_items_sn` 存取路徑。票券關聯查詢不加更新鎖。
- 保存實際計畫、索引名稱、Seek Predicates、實際讀取與回傳列數及邏輯讀取量。確認目標查找採 Index Seek 或 Clustered Index Seek。若出現掃描，記錄資料量、統計資訊、隱含轉型與 OR 條件等因素，釐清後再驗收。索引存在不能保證 Seek 或只鎖單列。

| 8+1 路徑 | 實際 SQL 與檢查重點 |
|---|---|
| 1 | FindBuyerAsync 交易前依 orders_id 預查。該欄為 varchar 持久化計算欄位，核對 Dapper 型別、長度與欄位端 CONVERT_IMPLICIT。 |
| 2 | LockOwnerAsync 依 sdt_profile.usr_id 取得根鎖。 |
| 3 | LockOrderAsync 依 orders_id 鎖主檔，重查歸屬並檢查同一轉型風險。 |
| 4 | LockItemsAsync 依 orders_sn 一次取得全部明細，確認 order_items_sn 升冪。 |
| 5 | ReadPassesAsync 檢查 orders_sn OR order_items_sn 子查詢的兩條存取路徑，保留錯鍵及異常票偵測。 |
| 6 | MarkPaidAsync 主檔依 orders_sn、持有人及 UnPaid 條件更新一筆。 |
| 7 | MarkPaidAsync 依 orders_sn 更新全部合格明細，筆數須等於鎖定集合。 |
| 8 | 快照 UPDATE 的 EXISTS 依 usr_id、owner_id、orders_sn、當前 pass_id 比對，含他單與空快照。 |
| +1 | 整單取消 LockPassesAsync，核對 owner_id 索引及 pass_sn ASC 排序，不擴大五索引建立範圍。 |

逐項保存 `.sqlplan` 與 IO，檢查更新算子的讀取路徑。遇到轉型、掃描或 OR 路徑異常，保留證據並暫停該項驗收，不得刪除異常偵測分支或直接改寫正式 SQL。

### 09-15 測試環境鎖序證據

對照 [05-14、05-15](verification/05-payment.md) 及 [06-11](verification/06-cancellation.md)。用雙連線與同步點強制補款／購票、補款／進場、補款／取消各自交換先後。分測同會員及不同會員，核對同會員根鎖等待、釋放後重驗與不同會員無非預期互阻。記錄連線、交易、時間、取鎖順序與最終資料，禁止逆序回鎖、重複發券、重複收款、部分提交及非預期死結。

測試環境必須按資料庫及測試連線篩選，短暫開啟 Extended Events 擷取 `lock_acquired`、`lock_released`。正常結束及例外均停止並移除本次工作階段。斷線或程序中止時由獨立清理步驟接手，查驗零殘留並保存紀錄。正式機只用內建 `system_health`。

## 部署與回復限制

- 避免新發券流程搭配仍會在補款時發券的舊服務。確認所有處理購票、收款、驗票及結算的執行個體版本相容，再開放操作。
- 發生重複發券、重複收款、重複扣次或錯誤放行時，暫停受影響的寫入流程並保留證據。先核對已入帳及已使用的交易，再選擇相容版本回復，不得直接覆蓋營運紀錄。
- 本機、GymDBTest 與正式環境分列建置、測試、實際部署、功能啟用及人工驗收結果。本文件未授權部署或資料異動。

## 驗收條件

- [ ] [整合案例](verification/09-integration.md)逐案有結果及證據，未執行或受阻的項目保留原因。
- [ ] 已付款與未付款的合格候選遵循相同排序及續約規則。收款不改變使用權益與出席紀錄。
- [ ] 欠款、整單操作、狀態同步及取消稽核一致，失敗不產生部分更新。
- [ ] 後端建置、前端建置、型別檢查、自動測試、人工操作及部署回復演練分開記錄。

## 執行紀錄

2026-12-29 僅完成 Phase 05 索引腳本準備。本機 GymDB 唯讀預覽五項均為 SKIP。在 tempdb 以暫存表替換目標，首次建立五支，第二次全部略過。混合索引案例沿用兩支、補建三支，同名錯鍵案例於 DDL 前停止。正式機未執行，09-11 實際計畫、整合驗收與部署仍待執行。
