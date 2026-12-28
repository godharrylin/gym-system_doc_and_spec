# 05 補付款與原價收款

[返回暫存規劃索引](README.md) · 2026-12-29 · R06、R09、R11、R13–R15

**相依階段**　02、03

## 現況與差異

POST /api/v1/orders/{orderId}/pay 現由 UnpaidTicketOrderPaymentService.cs 重驗現價及購買資格後發券，目前只支援現金。原流程先鎖 `orders` 再鎖 `sdt_profile`，與持有人優先的寫入流程逆序，有死鎖風險。

## 預定工作

1. 沿用 orders_id 呼叫付款 API。SqlOrderRepository 鎖定原訂單與明細，核對權限、訂單歸屬、付款狀態、明細完整性與成交金額。
2. 取消依目錄現價拒收的判斷。以原訂單應收額入帳，將 `orders` 與全部 `order_items` 標為 `Paid`，更新付款時間、方式、原成交金額／優惠、操作者等付款欄位及操作紀錄。保留所有既有票券及使用紀錄。
3. 拒絕重複收款及已取消訂單。收款只更新付款相關資料及操作紀錄，不發券、不修改訂單成立時間或票號、不觸發重排或重算效期。

## 交易與鎖定規範

遵循 [README 共用交易與鎖定規範](README.md)。補付款採方案 B，依 `sdt_profile → orders → order_items → sdt_ticket_pass` 的共用順序取得前三層鎖，不取票券更新鎖。

1. 交易前依 `orders_id` 預查訂單持有人（`sdt_id`），僅供定位根鎖。交易開始後先呼叫 `LockOwnerAsync` 鎖定 `dbo.sdt_profile WITH (UPDLOCK, HOLDLOCK)`。移除發券的 `AddRangeAsync()` 及續約資格重驗，不直接或間接呼叫 `ReconcileAsync`。生命週期沿用 03／04 的 `OrderCreatedAt` 規則。
2. 由 `PayOrderHandler` 管理 `SqlUnitOfWork`。交易內所有命令共用同一連線及 `_session.Transaction`。重構 `SqlOrderRepository.FindUnpaidTicketOrderAsync` 與介面，拆除原本同時鎖定兩表的 JOIN，與 06 共用以下兩步。
   - 先依 `orders_id` 單獨查詢 `dbo.orders WITH (UPDLOCK, HOLDLOCK)`，取得唯一訂單與 `orders_sn`，重驗訂單持有人與已鎖持有人一致，不符即拒絕，不回頭改鎖其他持有人。
   - 持有主檔鎖後，以單次集合查詢取得全部明細，查詢條件為 `FROM dbo.order_items WITH (UPDLOCK, HOLDLOCK) WHERE orders_sn = @ordersSn ORDER BY order_items_sn ASC`。明細鎖定查詢固定一次，不按明細數量迴圈送出 SQL。
3. 改用一筆訂單主檔與明細集合，移除按 JOIN 結果 `rows.Count == 1` 限制明細數量的分支。不可先過濾掉已付款、已取消或類型異常的明細。鎖後驗證全單非空、所有明細均屬該單且可收款、狀態均為 UnPaid、付款時間均為 NULL，並核對明細成交金額合計與訂單應收額。任一不符整筆拒絕。
4. 重構 `MarkPaidAsync`，先更新主檔再更新全部明細，保留狀態與空白付款時間條件。主檔須更新一筆，明細總更新筆數須等於鎖定的明細數。不可沿用整批明細只准更新一筆的限制。全單使用同一收款時間。更新明細後，僅當已鎖持有人的 `sdt_profile.sdt_cur_ticket_id` 指向本單任一票券時，直接更新 `sdt_profile.sdt_cur_ticket_payment_state = 'Paid'`。未命中或無快照票時維持原值，不換票、不改其他快照欄位。快照處理及操作紀錄完成後才提交，任一步驟失敗由外層回復。

## 議題 03 補款資格與交易限制

- 方案上架、現價、購買資格及續約優惠在成立訂單時驗證。對已成立訂單收款時，不因方案下架、資格失效或優惠截止拒收或改價，沿用訂單原有優惠。
- 分開檢查櫃台操作權限與付款會員的帳號狀態。停用會員可由有權限的櫃台代收既有欠款。仍需核對訂單歸屬、應收金額、未付款且未取消等條件。
- 補款不修改會員啟用狀態、不重算續約日期、不恢復失效權益。沿用進場端的停用限制。

同單所有票只收一次訂單原應收總額，禁止單張收款或部分付款。以訂單為交易單位更新全部相關明細，失敗時全部回復。見[整筆收款驗收](verification/05-payment.md)。與 06 統一鎖定順序。

## 驗收條件

- [ ] 原價 1,960 元、現價 2,100 元，仍收 1,960 元。待啟用、有效、已過期、已用完皆可清償，原狀態不因付款改變。
- [ ] 同時付款兩次或付款與取消競爭，只能有一個成功結果，失敗不得留下部分已收款資料或快照異動。
- [ ] 逐項驗證方案下架、購買資格失效、續約優惠截止及會員停用後的收款，確認停用會員仍不能進場。
- [ ] 依 [05-14](verification/05-payment.md) 確認根鎖順序與快照命中、未命中行為，不發券、不呼叫 `ReconcileAsync`，並完成該檔列出的七項跨階段真實補款聯測與回填。

## 執行紀錄

僅完成規劃。尚未實作、建置、測試、部署或人工驗收。
