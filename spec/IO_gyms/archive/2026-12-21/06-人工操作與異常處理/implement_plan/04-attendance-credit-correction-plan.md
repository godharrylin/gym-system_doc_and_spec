# 歷史出席與扣退堂更正：範圍及資料設計討論

建立日期：2026-11-04。
狀態：討論中；不因舊 CREATE 草案存在，認定案件／稽核／沖銷功能已完成。
依據：[第六階段規則](../impelment_rule.md)、[Database.md](../../../../../../Database.md)、[NeedsReview 維運討論](03-needs-review-maintenance-plan.md)。

## 先釐清最新界線

- 先前曾規劃撤銷誤判出席、補認原本符合資格但漏記的出席，以及整筆 Reverse；這些歷史規劃仍有未完成的技術設計。
- 2026-10-29 最新 UI 決策：一般編輯僅提供受控補登離場／依證據確認回場；Pending、NeedsReview 先只檢視，不提供 Admin 任意取消出席或選擇 Cancelled。
- NeedsReview 目前交開發／維運處理，不提供 Admin 通用恢復按鈕。
- 因此，本檔首先決定歷史扣退堂處理的第一版交付範圍；不能將舊的 Admin 操作草案直接當成已核准的新 UI 待辦。

## 2026-12-21 已確認：誤沖銷後可在同一筆出席重新扣堂

- 管理員確認學生確實有出席且符合原堂資格後，可針對誤沖銷，在同一 attendance_sn 新增一筆 Consume。保留原扣堂與整筆 Reverse，記錄操作者、時間及原因。
- 同一出席同時最多一筆未沖銷的有效扣堂。每筆扣堂只能沖銷一次，每筆誤沖銷只能恢復一次。背景、進場補結算及請求重送不得自行恢復扣堂。參見[跨堂結算計畫](../../04-出席確認與額度占用/implement_plan/01-adjacent-class-admission-plan.md)。
- 已影響後續票券啟用或涉及反覆更正時仍須專案確認。核銷關聯與防重約束已確認，操作介面及案件稽核仍待設計。

## 仍須遵守的商業原則

- 館內狀態更正從操作當下生效；歷史出席／扣堂另處理，不以現在的在館狀態倒補過去。
- 每案對應學生與實際場次，使用原票券、原截止證據及核銷；不能拿事後付款或目前 Current Plan 補資格。
- 正確的 Ineligible 不補結算、不欠堂；Eligible 的技術故障不能誤當 Ineligible 結案。
- 已扣堂需退回時只整筆沖銷原 Consume，保留原核銷，不能任意輸入加減堂數或重複沖銷。
- 月票更正沒有堂數加減。
- 已影響後續票券啟用、或同堂反覆撤銷後補認，先待人工專案確認，不一鍵再次扣退或將舊票恢復 Active。
- 不能由普通離場流程釋放 Fixed；若確認需要撤銷固定出席，須另設受控交易，不繞過目前占用狀態驗證。

## 目前可沿用的資料與核心

參見[核銷防重評估](05-ticket-usage-idempotency-assessment.md)。已確認新增重扣關聯欄位、三個篩選唯一索引及一個 CHECK，尚未部署。

- sdt_att_record 保存出席，sdt_ticket_credit_reservation 保存占用，sdt_ticket_usage_log 保存核銷。
- 核銷表已有 attendance_sn、usage_action、credits_before_snapshot、recorded_at 及預留 reversed_usage_sn；usage_sn 是實際單一主鍵，不是舊草案的複合主鍵。
- usage_dt／recorded_at 已為 datetime2(3)。人工 Consume 與自動 B 共用結算核心；有此核心不代表歷史補認／Reverse 或人工 UI 已完成。
- Database.md 另有 sdt_att_correction、sdt_att_record_audit_log 草案。實作前須重查部署現況，並對齊較新的核銷、防重、鎖定及時間精度決策，不能直接重跑舊 CREATE。
- sdt_presence_correction_log 保存目前館內更正，不是完整歷史扣退堂更正案件表，也不能取代核銷稽核。

## 待討論

1. 第一版哪些案件只由維運處置？是否需要任何專用工具／API？不預設新增 Admin 撤銷按鈕。
2. 未扣堂的固定占用如何受控解除？解除後原出席及 A／B 進度如何表示，才能防止自動再扣？
3. Reverse 的 deducted_credits 正負表示、前後餘額及 reversed_usage_sn 關聯如何定義？不能只改 usage_type。
4. 退回最後一堂但原票已 Depleted，如何處理票券狀態、有效日期及 profile？已接續其他票則仍維持不一鍵處理。
5. 同一原 Consume 防重、案件 request ID、防重鎖定及交易回滾如何落實？不以新 request ID 繞過原扣堂身分。
6. 舊更正表草案中的 rowversion、CHECK、唯一性及 before／after JSON 範圍，如何與既有偏好及實際表設計對齊？本檔不新增約束。
7. 案件、出席、占用、票券額度、Reverse、稽核及工作進度如何原子提交？失敗紀錄如何避免將 rollback 當成成功？

## 預計驗證方向

- 同一原 Consume 不重複退回；並行不同請求仍只退一次。
- 同一 Reverse 的兩筆並行人工重扣只成功一次。10 堂經扣堂、沖銷、重扣後依序為 9、10、9 堂，舊請求重送不再扣堂。
- 不符歷史資格、證據不足或影響後續啟用時不執行部分更正。
- 失敗不留下部分退堂、占用或案件完成；原始紀錄完整保留。
- 月票無零堂數核銷，歷史更正不改目前館內狀態。
- 先確認交付範圍，再更新 Database.md 完整 CREATE／欄位說明，預覽 migration，經確認後才執行。
