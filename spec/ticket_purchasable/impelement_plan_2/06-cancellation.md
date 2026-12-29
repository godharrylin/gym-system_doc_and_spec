# 06 未付款訂單取消

[返回暫存規劃索引](README.md) · 2026-12-29 · R07、R10、R11

**相依階段**　02、03、04，與 05 協調交易

## 現況與差異

現有 `CancelQueuedRenewalAsync` 只處理單張待啟用續約票。以下 D1～D10 為已定案的目標行為，尚待實作。

## D1～D2　取消入口與操作者

- 新入口 `POST /api/v1/orders/{orderId}/cancel` 必填 JSON 本文 `{ "reason": "櫃台誤購" }`。只接受整單取消，不接受指定部分票號。操作人、時間由伺服器提供。
- 舊入口 `POST /api/v1/ticket-passes/{passId}/cancel` 與 `CancelQueuedRenewalAsync` 在交易內重驗主檔／明細為合法 `Paid`／`Paid` 配對，明細同時核對 `order_items_sn`、`orders_sn`。未付款續約票回 `409`，不得修改票券或欠款。保留原已付款續約票的未啟用、未使用、來源檢查、單票取消、重算及重試語意，訂單與明細仍為 Paid，既有測試須相容。
- 兩入口均使用 `[Authorize]`，操作者取自 JWT `sub`，不得信任本文指定身分或使用佔位值。Application 層沿用 05 的 `EnsureHasAnyRoleAsync` 與 `FindUserByIdAsync`，要求有效 Admin 或 Staff 角色且 `usr_active = true`。未登入回 `401`，無權限、角色失效或操作者停用由 `ForbiddenException` 對應 `403`。有權限者可處理停用會員的未付款帳務，不重新啟用會員。

## D3　整單取消 HTTP 合約

| HTTP | 回應 |
|---|---|
| 204 | 成功，無本文 |
| 400 | 無效輸入。缺少原因、空字串或全空白回 `CANCELLATION_REASON_REQUIRED` |
| 401／403 | 依 D2 驗證身分與權限 |
| 404 | 訂單不存在，`ORDER_NOT_FOUND` |
| 409 | `code` 固定為 `ORDER_CANCELLATION_REJECTED`，另含穩定的 `reasonCode`、可顯示的 `message` 及選用的 `relatedPassIds`。續約阻擋時須列出關聯票號 |
| 500 | 非預期失敗完整回滾，僅回安全訊息，不洩漏內部例外、SQL 或連線資訊 |

| reasonCode | 拒絕條件 |
|---|---|
| `ORDER_NOT_UNPAID` | 已付款、部分付款或未符合整單未付款條件 |
| `ORDER_INCONSISTENT` | 訂單、明細、持有人、票數、票券關聯或付款資料異常 |
| `ORDER_OWNER_CHANGED` | 預查與鎖後主檔購買人不同 |
| `ORDER_ALREADY_CANCELLED` | 訂單或目標票已取消，禁止重送成功 |
| `ORDER_TICKET_USED` | D6 已使用 |
| `ORDER_RENEWAL_BOUND` | 仍有未取消續約子票，提示先處理關聯票 |
| `ORDER_USAGE_PENDING` | D6 處理中，等待結果再提交 |
| `ORDER_USAGE_REVIEW_REQUIRED` | D6～D7 須人工核對，釐清前保留欠款 |

## 已確認的取消流程

- 僅未付款且從未使用的 UnActive、Active、Expire 可取消，不限到期後天數。按票號逐張查核 D6～D7。任一張受阻即拒絕全單，不產生成功稽核。
- Q6　交易內檢查 B.renewed_from_pass_sn = A.pass_sn。仍有未取消的關聯續約票 B 時，無論 B 是否付款，拒絕取消 A，回傳原因及關聯票號，不連帶取消 B。處理 B 後再次申請時重驗 A 的全部取消條件。
- 取消當前 A 時立即依 [03 統一排序規則](03-lifecycle.md)重跑生命週期。較晚成立的普通候補 B 符合條件就依原規則啟用，不等待下次進場或 A 原到期日。
- 保留已取消票與原成交紀錄，從欠款排除。在會員資格與票券顯示已取消，不再提供補款或重複取消。

## D4　交易與第四層集合鎖

沿用 [README 共用交易規範](README.md)。保留 Phase 05 `IOrderRepository` 和不取第四層更新鎖的 `ReadPassesAsync()`。新增 `IOrderCancellationRepository` 處理取消專屬集合鎖、證據、異動與稽核。外層 Handler 管理單一 `SqlUnitOfWork`，交易內共用連線與 `_session.Transaction`。

1. 先驗證權限與原因。交易前 `FindBuyerAsync(orderId)` 預查 `orders_buyer_id` 僅供定位。交易內各層依序使用 `WITH (UPDLOCK, HOLDLOCK)`，禁止跨層 JOIN 取鎖。
2. 先 `LockOwnerAsync(usr_id)` 鎖定 `sdt_profile` 唯一根鎖，再 `LockOrderAsync(orderId)` 單獨鎖定 `orders`。立即重驗購買人，若不同回 `ORDER_OWNER_CHANGED` 並回滾，嚴禁追加第二位 Owner。取消查核須取得主檔完整 `orders_create_dt` 供 D7 使用。
3. `LockItemsAsync(orders_sn)` 一次鎖定全部 `order_items`，按 `order_items_sn ASC` 回傳。不得先過濾異常明細。主檔及全部明細須為 UnPaid，明細非空、均為本單 Ticket、`order_items_paid_at IS NULL`，核對成交金額合計。
4. 以 `sdt_profile.usr_id = @ownerId` 對應 `sdt_ticket_pass.owner_id`。第四層僅一次集合鎖定該持有人的目標、續約及候補票，條件 `p.owner_id = @ownerId`，按 `p.pass_sn ASC` 回傳。禁止逐票取鎖。另以普通唯讀查詢偵測由本單 `orders_sn` 或明細 `order_items_sn` 關聯的異主票，該查詢不加鎖提示，不將異主票納入集合鎖。發現即以 `ORDER_INCONSISTENT` 回滾，不改鎖其他持有人。
5. 進場、出席、扣次與取消共用持有人根鎖。以已鎖集合逐張核對訂單、明細雙鍵、持有人與每筆 `order_items_quantity`，重讀使用證據及續約關聯。條件更新主檔、全部明細及全部目標票，逐層核對預期筆數。其他候補只參與重算。若需逆序補鎖、筆數不符或任一步驟失敗，全部回滾。D5 重算、快照及稽核全數成功才提交。

## D5　同交易重算與快照

每次整單取消成功前均呼叫共同生命週期服務的已鎖定重算入口一次，包含取消候補及過期票。沿用既有交易、Owner 鎖及已鎖定票券集合，不重開交易、不重取 `LockOwnerAsync`、不重發第四層集合鎖。跳過已過期候補時也沿用原集合。

- 生命週期查詢使用 `INNER JOIN dbo.order_items AS i ON i.order_items_sn = p.order_items_sn AND i.orders_sn = p.orders_sn` 與 `INNER JOIN dbo.orders AS o ON o.orders_sn = p.orders_sn`。兩表不加更新鎖提示。合法付款條件固定為 `o.orders_overall_payment_state IN ('Paid', 'UnPaid') AND i.order_items_payment_state IN ('Paid', 'UnPaid') AND o.orders_overall_payment_state = i.order_items_payment_state`。不得以此過濾掉 D4 需查核的異常資料。
- 沿用 03 排序，直接續約、其他續約、一般票、單次票，同順位按完整 `o.orders_create_dt ASC, p.pass_sn ASC`。`FindLatestRenewalSourceAsync` 維持 `p.valid_sdate DESC, p.pass_sn DESC`。續約以台灣日曆日 `DateOnly.FromDateTime(orders_create_dt)` 與來源最早接續日取較晚者。無 Active 時，只以 `sdt_cur_ticket_id` 指向的 Depleted 票回退為 `justEndedPassSn`。
- 重算後有票則同步目前票。無可用票時以 `ClearCurrentTicketAsync` 清空 `sdt_cur_ticket_id`、`sdt_cur_ticket_type`、`sdt_cur_ticket_valid_state`、`sdt_cur_ticket_payment_state`、`sdt_cur_ticket_remain_count`、`sdt_cur_ticket_expire_dt`。六項業務欄位完全相同（含原已清空）則保留 `sdt_cur_ticket_up_dt`，有變更才寫本次操作時間。

## D6　使用證據四分流

查核 `device_record.ticket_pass_id`、`sdt_att_record.sdt_att_record_ticket_id`、`sdt_ticket_usage_log.pass_id` 與 `sdt_ticket_credit_reservation.pass_sn`。首次綁定出席時寫入的進場票號不可變，出席重選或清空不得取代原進場證據。

| 結果 | 判定 |
|---|---|
| 已使用 `ORDER_TICKET_USED` | 真實進場 `direction=1 AND outcome='Succeeded' AND is_simulated=0 AND affects_presence=1`，即使立即離場亦同。可靠歸屬該票的實際出席 `CheckIn`／`CheckOut`、歷史 `Consume`（含已 `Reverse` 沖銷）、`Depleted`、`credits_remaining < credits_total`、`Consumed` 占用各自足以拒絕。`Fixed` 有確認出席佐證時按出席判定 |
| 處理中 `ORDER_USAGE_PENDING` | 已綁目標票的進場請求 `outcome='Requested'`，或有效 `Reserved` 占用。準備交易已提交而設備尚未回覆期間禁止取消，結果落定後重新查核 |
| 人工核對 `ORDER_USAGE_REVIEW_REQUIRED` | 設備 `Unknown`、占用 `NeedsReview`、無確認出席佐證的 `Fixed`、堂數或證據矛盾，以及 D7 可疑紀錄 |
| 不單獨阻擋 | 自動啟用、未使用而過期、驗票失敗／拒絕／模擬、`Released` 占用。仍須檢查其他獨立證據 |

## D7　歸屬不明與重新提交

同會員真實進場／出席紀錄缺票號（含 `ticket_pass_id IS NULL`）或歸屬矛盾，僅在事件發生時間 `>= orders_create_dt` 且可能涉及本單時暫停。比較完整時間，含相等邊界。明確屬於其他票或早於本單成立的紀錄不得誤擋。此範圍用於判斷不明紀錄，不得據此忽略可靠的目標票使用證據。

保留欠款及原狀態，不提供 `forceCancel=true`，不覆寫 `device_record.ticket_pass_id`，不新增人工審核表或審核 UI。證據釐清後重新提交，從預查、四層鎖到整單資格、續約與使用證據一律重驗，不沿用前次判斷。

## D8　整單異動與過期票

新增獨立未付款訂單取消 Domain 轉換，保留舊續約單票取消限制。主檔 `orders_overall_payment_state`、全部明細 `order_items_payment_state` 從 UnPaid 改為 Cancel，寫入 `orders_up_pn`、`orders_up_dt`、`order_items_up_pn`、`order_items_up_dt`。付款時間維持 NULL，不重新計價。

所有目標票（含未使用的 Expire）寫入 `valid_status = 'Cancelled'`、`end_reason = 'Cancelled'`、`ended_at = cancelledAt`、`update_pn`、`update_dt`。保留原票號、`valid_sdate`、`valid_edate`、`renewed_from_pass_sn`、成交、優惠及堂數歷史。取消已過期的未付款續約票時，更新 `ended_at` 不得重開已超過來源原寬限期的續約重試資格。

## 取消原因與訂單稽核

本機 GymDB 已查核 dbo.order_audit_logs。remark 為可空 nvarchar(max)，log_sn 自動遞增，表上無自動寫入觸發器。現有欄位足以保存原因。部署前核對目標環境結構及寫入權限。

1. 確認視窗必填取消原因，後端也拒絕缺值、空字串及純空白。僅取消操作要求必填，其他稽核事件保留原規則。
2. 依欄位逐筆記錄 orders.orders_overall_payment_state 和 order_items.order_items_payment_state 的變更。target_table、target_column 指明對象，old_value 為 UnPaid，new_value 為 Cancel。以同一 batch_id 串接，orders_sn 記錄訂單流水號，明細列另填 order_items_sn。
3. remark 寫入去除首尾空白的取消原因。operator_id 取自已驗證的操作人，log_dt 使用伺服器操作時間。使用參數化寫入。
4. 訂單、明細、票券、候補重算及稽核寫入共用交易，任一步驟失敗全數回復。重送不得重複取消或產生第二批成功紀錄。

## D9　In-Memory 交易一致性

`DependencyInjection.cs` 補齊 D4、D6～D8 所需的訂單、票券、進場、出席、扣次與沖銷、五種額度占用、快照及稽核資料。與 SQL 使用相同的整單資格、關聯異常、拒絕原因與狀態轉換。

`MemoryTransaction` 以同一 Owner 的 `SemaphoreSlim` 互斥至交易結束。取消與生命週期重算只修改交易工作副本，驗證全部成功後在 `CommitAsync` 一次發布主檔、全部明細、目標票、受影響候補、快照及稽核。任一步驟失敗均捨棄副本，釋放鎖，不污染共享物件。

## D10　分階段驗收

06 負責後端自動化，07 負責查詢，08 負責前端。06-11 主驗補款與取消雙向競爭，交叉參照 [05-15](verification/05-payment.md) 的補款與購票／進場案例，不重編號。04-06、04-07 待取消 API 聯測。各案依驗收文件分工記錄，尚缺跨階段證據時不得整案標為通過。

[逐項驗收與證據紀錄](verification/06-cancellation.md)

- [ ] 可取消的未使用訂單取消後不再欠款，票券不可使用或補付款。
- [ ] 已使用的未付款票即使已過期仍禁止取消並持續追款。直接呼叫 API 也必須拒絕。
- [ ] 付款與取消、首次使用與取消分別測試並行結果。

## 執行紀錄

D1～D10 規格與驗收分工已定案。尚未實作、建置、測試、部署或人工驗收。
