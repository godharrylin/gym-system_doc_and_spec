# 07 學生列表與會員票券查詢

[返回暫存規劃索引](README.md) · 2026-12-29 · R04、R05、R11、R13、R14、R16

**相依階段**　03、05、06

## 現況與差異

DapperStudentMemberListQueryService.cs 以選中的票券判斷付款狀態。DapperStudentTicketPassQueryService.cs 只查 Paid 且付款時間非空的明細，未核對訂單主檔。現行會員 GET 先重算再查詢，與進出場診斷共用介面。

## 工作摘要

1. 保留列表選票、排序、欄位及原有已付款篩選。未付款篩選採方案 B，以會員是否存在任何未付款票券訂單判斷，排除已取消。
2. 使用 EXISTS 或等效查詢，在分頁及計數之前套用，避免一人多筆欠款重複。勾選「未付款」時只列欠款會員，略過有效、即將到期及已過期條件。同時勾選已付款也不能擴大結果。保留姓名、電話等其他搜尋條件。未勾選未付款時沿用原篩選邏輯。
3. 明細回傳真實付款狀態、訂單 ID、購買日、可空的付款日、未付金額及操作資格。按訂單計算欠款，明細須能對應訂單。同單三張各 300 元只計一筆 900 元，任一張不可取消時全單均不可取消。保留已取消票，回傳已取消狀態並停用收款及取消操作，不計入欠款。

4. 核對停用會員的未付款篩選、詳情查詢及補款資格。有權限的櫃台須能找到該訂單，收款能力與新購、進場資格分開判斷。

## 已確認決策 D1～D10

2026-12-29 第 1.5 步定案。下列條文為待實作契約，細節優先於上方工作摘要。沿用兩個 GET，不新增獨立欠款、取消歷史或稽核端點。

### D1（A）學生列表篩選

`GET /api/v1/students` 沿用 `Keyword`、`Page`（預設 1）、`PageSize`（預設 15，範圍 1–100）、`ValidStates[]` 與 `PaymentStates[]`。兩組狀態預設空陣列。先驗證所有輸入，即使某條件將被忽略，非法值仍回 `400 INVALID_STUDENT_QUERY`。保留頁碼、位移溢位及搜尋字數檢查。

| PaymentStates | 會員入選條件 |
|---|---|
| 空 | 不限付款，套用原效期篩選 |
| 僅 Paid、僅 Cancel 或兩者複選 | 用所選票付款狀態比對任一勾選值，與原效期條件取交集 |
| 包含 UnPaid，含與 Paid、Cancel 任意複選 | 方案 B，只依 D2 判斷欠款，忽略所有效期及其他付款選項 |

所有分支都保留 Student 角色存在、Profile、姓名或電話 `Keyword` 的搜尋交集。搜尋去首尾空白，保留 LIKE 特殊字元跳脫。`ValidStates` 沿用 Active、Expiring、UnActive、Expire、Depleted、Cancelled。依台灣今天計算，已過期的 Active 顯示 Expire，今天至第七天到期顯示 Expiring，Active 篩選包含 Expiring。移除 UnPaid 即恢復原條件。

### D2（C）欠款來源

在計數及分頁之前用相關 `EXISTS` 判斷，每人最多一列。以會員 ID 同時比對 `p.owner_id` 與 `o.orders_buyer_id`，不依所選票或 `sdt_profile.sdt_cur_ticket_payment_state`。以下以 `u` 表示外層會員。

```sql
EXISTS (
    SELECT 1
    FROM dbo.sdt_ticket_pass AS p
    INNER JOIN dbo.orders AS o ON o.orders_sn = p.orders_sn
    INNER JOIN dbo.order_items AS i
        ON i.order_items_sn = p.order_items_sn AND i.orders_sn = p.orders_sn
    WHERE p.owner_id = u.usr_id AND o.orders_buyer_id = u.usr_id
      AND i.order_items_type = 'Ticket'
      AND o.orders_overall_payment_state = 'UnPaid'
      AND i.order_items_payment_state = 'UnPaid'
      AND p.valid_status IN ('UnActive', 'Active', 'Expire', 'Depleted')
)
```

候補、過期、用完及無快照的合法欠款均納入，不設歷史日期截點。無票訂單、異主、非票券及取消資料不構成欠款。同單有合法欠款票但明細成交額合計或票數異常，仍保留會員、合法票列與訂單原額，依 D8 禁止兩種整單操作。最後一筆清償或合法取消才移出。

### D3（B）顯示票與排序

列表與明細使用 D2 的持有人、購買人、Ticket 類型及雙鍵關聯，付款與票券狀態改依 D4。列表選票獨立於欠款條件，先選 `Active` 且結束日為 NULL 或不早於台灣今天的票。無合法票仍保留符合會員範圍的資料，票券欄位全為 NULL，再套用篩選。保留原欄位及 `Items / Page / PageSize / TotalCount`，計數與分頁共用同一份篩選結果。

| 用途 | 排序 |
|---|---|
| 有效票同順位、生命週期同順位候補 | `o.orders_create_dt ASC, p.pass_sn ASC`，候補沿用 [03](03-lifecycle.md) 票種優先級 |
| 無有效票時取最新合法歷史、TicketPasses[] 展示 | `o.orders_create_dt DESC, p.pass_sn DESC` |
| Orders[] 展示 | `o.orders_create_dt DESC, o.orders_sn DESC` |
| 會員間 | Expiring、Active、UnActive、Expire、Depleted、Cancelled、其他或 NULL。同狀態先列所選票 UnPaid，再依 Id 升冪 |

一律比較完整成立時間，禁止截日或以發券、補款時間替代。其他票有欠款不改變所選票與會員排序。

### D4（B）合法可見資料

主檔與明細分別取 `orders_overall_payment_state`、`order_items_payment_state`。一般配對兩端均須在 Paid、UnPaid 內且相等，整單取消歷史另列例外。下表的一般狀態指 UnActive、Active、Expire、Depleted。

| 主檔／明細 | 票券 | 帳務結果 |
|---|---|---|
| Paid／Paid | 一般狀態或舊已付款續約單票 Cancelled 歷史 | 顯示 Paid，欠款 0。缺 paid_at 仍顯示，兩個付款日期欄均為 NULL，停用不安全操作 |
| UnPaid／UnPaid | 一般狀態 | 顯示 UnPaid，依訂單計欠款，單票 CanCancel 固定 false |
| Cancel／Cancel | Cancelled | 保留原票、原單及成交額，欠款 0，付款日期為 NULL |

兩種 Cancelled 歷史均禁止收款、單票取消及整單取消。其餘組合、付款狀態 NULL、PartialPaid、缺關聯、跨單錯綁或異主資料一律排除。不可只看明細付款狀態，也不可用付款時間非空作為可見條件。

### D5（B）會員帳務回應

`GET /api/v1/students/{studentId}/ticket-passes` 回傳 `GetStudentTicketPassesResponse`。以下使用 C# 欄位名稱，`?` 表示可空。無資料時集合回空陣列，合計為 0。

| 根欄位 | 型別 | 定義 |
|---|---|---|
| TicketPasses | 票券陣列 | 每張合法票一列，依 OrderId 連至唯一訂單摘要 |
| Orders | 訂單陣列 | 每個可見 OrderId 一列，包含已付、未付與取消歷史 |
| TotalOutstandingAmount | decimal | 加總 Orders 的 OutstandingAmount，每單只計一次 |

**TicketPasses[]**

| 欄位 | 型別 | 定義 |
|---|---|---|
| PassId、OrderId | string | 票號及外部訂單 ID（orders_id，供正式 POST 使用） |
| PlanCode、PlanName、PlanType | string | 方案代碼、名稱、類型，名稱保留明細名稱回退 |
| ValidStatus、PaymentStatus | string | 真實票券狀態及 D4 付款狀態 |
| UnitPrice | decimal | 原明細單價 |
| PurchasedAt、PurchasedAtTimestamp | string | 訂單成立日及時間 |
| PaidAt、PaidAtTimestamp | string? | 明細實際付款日及時間，無付款時間時均為 NULL |
| ValidStartDate、ValidEndDate | string? | 票券起訖日 |
| CreditsTotal、CreditsRemaining | int? | 總堂數及剩餘堂數 |
| CanCancel | bool | D8 已付款續約單票取消資格 |

**Orders[]**

| 欄位 | 型別 | 定義 |
|---|---|---|
| OrderId、PaymentStatus | string | 外部訂單 ID 及主檔付款狀態 |
| PurchasedAt、PurchasedAtTimestamp | string | 與同單票券共用成立日及時間 |
| ActualAmount | decimal | `orders_actual_amount` 原成交額，不依現行售價重算 |
| OutstandingAmount | decimal | 合法欠款單取 ActualAmount，已付及取消單為 0 |
| TicketCount | int | 同單實際票券總張數，避免 JOIN 重複計數 |
| CanPay、CanCancelOrder | bool | 整單補款、整單取消資格 |
| CancellationReasonCode | string? | 整單取消受阻原因，無原因為 NULL，異常依 D8 |
| RelatedPassIds | string[] | 阻擋取消的關聯續約票號，無則空陣列 |

購買時間取 `orders_create_dt`，付款時間取 `order_items_paid_at`。日期用台灣日曆日 `yyyy-MM-dd`，時間保留秒及時區，例如 `2026-12-30T00:00:07+08:00`。已是台灣當地時間的值不得再加八小時。同單三張各 300 元只列一筆 900 元應收，不從票列重複加總。

### D6（C）查詢與進出場隔離

兩個 GET 純唯讀。會員票券 Handler 先授權，再唯讀核對 Profile，缺少時保留 `404 STUDENT_NOT_FOUND`。改用專用 `IStudentTicketAccountQueryService`，與進出場診斷的 `IStudentTicketPassQueryService` 完全分離。後者保留既有 Paid 明細、付款時間非空及付款時間降冪、pass_sn 降冪的診斷語意。禁止修改 `GymAccessEligibilityService.cs`。

GET 不呼叫 `ReconcileAsync`、不開寫入交易、不更新快照、不啟用或重排候補。到期接續由既有生命週期流程觸發，查詢只讀取結果。查詢不使用 `UPDLOCK`、`HOLDLOCK` 或 `gym:attendance-calendar` 應用鎖。

### D7（B）授權矩陣

兩個 GET 均標示 `[Authorize]`，Application 從 JWT `sub` 驗證操作者，沿用 `EnsureHasAnyRoleAsync` 與 `FindUserByIdAsync`。`StudentsController` 的 PATCH 獨立保留 `[Authorize(Roles = "Admin")]`，不得因 GET 放寬編輯權限。

| 操作者或目標條件 | GET 學生列表 | GET 會員票券 | PATCH 編輯會員 |
|---|---|---|---|
| 未登入 | 401 | 401 | 401 |
| 已登入但缺 sub、操作者不存在或帳號停用 | 403 | 403 | 沿用原 Admin 授權 |
| 無啟用中的 Admin 或 Staff 角色 | 403 | 403 | 沿用原 Admin 授權 |
| 帳號啟用且具有效 Admin | 允許 | 允許 | 保留 Admin 權限 |
| 帳號啟用且僅具有效 Staff | 允許 | 允許 | 403 |
| 有權操作者查停用會員 | 可列入欠款篩選 | 可查既有單及補款資格 | 沿用原 Admin 授權 |
| 有權操作者查無 Profile 的會員 | 不列入 | 404 | 沿用原規則 |

會員端沿用 Student 角色存在條件，不因會員帳號或其 Student 角色停用隱藏既有帳務。停用會員可由有權櫃台代收，不重新啟用帳號、不恢復權益，不放寬新購或進場限制。

### D8（B）整單資格與查詢限制

以固定批次讀取訂單、全部明細、票券、未取消續約子票及四類證據（設備進場、實際出席、扣次、額度占用）。資格核對須看完整訂單，不能只用 D4 過濾後的可見列。禁止逐單、逐票 N+1 或呼叫鎖定與寫入方法。Dapper `IN @ids` 等字串集合傳 `List<string>`，避免全域 `StringArrayHandler` 將陣列序列化。若比對稽核表字串流水號，數字端使用 `CONVERT(nvarchar(50), ...)`，不得將含 C0001 的欄位隱式轉 int。

- `CanCancel` 僅開放 Paid／Paid、付款時間完整、來源存在、待啟用且未使用的合格續約票，沿用 [06 舊入口](06-cancellation.md) 限制。UnPaid 票即使符合相同票況也一律 false。
- `CanPay` 依 [05](05-payment.md) 整單純規則核對未付款、付款時間、票券明細、成交額、持有人、關聯及張數。過期、用完或已使用不單獨阻擋補款。
- `CanCancelOrder` 依 [06 D4～D8](06-cancellation.md) 全單核對。任一票不合格則全單 false。未使用的待啟用、有效或過期票可取消。用完或使用過回 `ORDER_TICKET_USED`，綁定未取消續約子票回 `ORDER_RENEWAL_BOUND` 並列 RelatedPassIds。
- 共用 `CancellationUsage.Evaluate`，依原始進場票號、完整成立時間及證據歸屬判斷 Clear、Used、Pending、Review。處理中回 `ORDER_USAGE_PENDING`，待人工釐清回 `ORDER_USAGE_REVIEW_REQUIRED`。保留欠款。
- D2 金額或張數異常時 `CanPay = false`、`CanCancelOrder = false`，`CancellationReasonCode = ORDER_INCONSISTENT`。查詢資格只代表當下結果，正式 POST 仍須在交易內重驗。

### D9（C）SQL 與 In-Memory 對齊

`DependencyInjection.cs` 的 `AddInfrastructureInMemory` 註冊下列三個真正的記憶體實作，讀取已提交資料，不回退 Dapper 或 SQL。

| 實作 | 對照範圍 |
|---|---|
| InMemoryStudentMemberListQueryService | D1～D4 搜尋、合法配對、選票、排序、分頁與總數 |
| InMemoryStudentTicketAccountQueryService | D4～D8 可見性、欄位、日期、金額、資格與 MemoryCancellationRecords 證據 |
| InMemoryStudentTicketPassQueryService | 取代診斷介面的 Dapper 註冊，維持 D6 舊歷史語意 |

無訂單測試票的生命週期 fallback 不得用來判定欠款。兩種儲存模式以同一組情境比對結果。

### D10（B）驗收與跨階段責任

[查詢驗收](verification/07-queries.md) 保留 07-01～07-11，新增 07-12～07-25，共 25 案。以下三案沿用原編號，另計聯測證據。

| 原案 | Phase 07 後端責任 | 後續 |
|---|---|---|
| [04-02](verification/04-access.md) | 同一會員先從欠款篩選找到 A 已付、B 未付的資料，再進場使用 A。B 未啟用、未付款且無出席、占用或核銷 | 取得完整聯測證據後回填 |
| [05-08](verification/05-payment.md) | 查到停用會員及欠款單，用回傳 OrderId 按原額正式收款，再查移出最後欠款，帳號仍停用、進場仍拒絕 | 08 驗證櫃台畫面操作 |
| [06-09](verification/06-cancellation.md) | 正式整單取消後查原票與訂單歷史，確認取消單不計欠款、操作資格全關閉，核對有無其他欠款時的列表 | 06 已驗證交易與拒絕。07 僅收尾查詢，仍保留待 08 顯示及按鈕驗證 |

取得實測證據後才逐案回填原驗收表。前端、再次購票提醒、進出場文案、部署索引、壓測、Extended Events 及獨立補正腳本均不在本階段。

## 列表呈現限制

學生列表只呈現原本選定的票券。欠款篩選不改變會員當前票或候補順序。一般列表不新增欄位或欠款置頂。複選案例見[查詢驗收](verification/07-queries.md)。

## 驗收條件

- [ ] A 有效已付款、B 待啟用未付款，列表仍顯示 A 已付款，篩選未付款仍找到此人，明細可見 B。
- [ ] 只有過期或用完的票仍欠款也能找到。多筆欠款只列一人，最後一筆清償或合法取消才移出篩選。
- [ ] B 啟用後列表顯示 B 未付款，B 收款後顯示已付款。

## 執行紀錄

第 1.5 步已確認 D1～D10，規格與驗收清單待 Review。尚未實作、建置、測試、部署或人工驗收。
