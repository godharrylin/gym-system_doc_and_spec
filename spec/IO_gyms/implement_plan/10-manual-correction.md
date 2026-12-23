# 10 維運人工沖銷及恢復扣堂

更新日期 2026-12-23。[進度總表](README.md) · [現行規則](../current/README.md) · [環境部署狀態](../current/deployment-status.md)

## 第一版交付範圍

第一版由具名維運人員透過 PowerShell 指令辦理已結算堂票的沖銷及恢復。操作包含查詢、預覽、同人確認及依操作編號查結果。操作紀錄保存目標核銷、原因、SQL 登入身分、預期餘額及結果核銷。

| 操作 | 目標 | 結果 |
|---|---|---|
| Reverse | 已完成個人 B 的原始 Consume | 同筆出席、同張票退回 1 堂 |
| Reinstate | 尚未恢復的 Reverse | 新增 Consume 恢復扣 1 堂 |

一般管理畫面的館內狀態更正仍依既有受控補登離場及回場規則辦理。歷史扣退堂由維運指令處理，使用原出席與原票資格，館內狀態依成功進出證據維護。

## 已實作規則

- Consume 的 deducted_credits 為 +1，Reverse 為 -1。每筆後額等於前額減 deducted_credits。
- reversed_usage_sn 指向被沖銷的 Consume，reinstates_reverse_sn 指向被恢復的 Reverse。保留完整 Consume、Reverse、Consume 歷史及 Consumed 占用對原扣堂的連結。
- 同一操作編號重送取得既有結果。只有建立預覽的同一登入可 Apply，預覽資料有變時要求重新預覽。核銷唯一索引另保護原扣、沖銷及恢復的關聯。
- 成功交易同時提交核銷、票券餘額、會員摘要及操作結果。失敗由交易回滾，維運可用 Result 查提交結果。
- 背景及門禁補結算沿用已確認的核銷歷史，合法沖銷後由授權維運明確恢復。
- 第一版限目前有效且已付款的原堂票、有效出席與簽到時間、個人 B 已完成、原票仍為目前票。更正前後餘額須大於零，且可涵蓋其他有效占用。

## 第一版拒絕並交維運個別核對的範圍

原票已耗盡或過期、恢復將耗盡票券、已影響接續票、月票堂數更正、待人工占用、歷史矛盾、再次沖銷循環，以及未結算的 Fixed 解除或漏記出席的補認，需另行核對。這些案件的後續實作範圍仍待決定。

## 資料庫及工具

- [操作手冊](../../../../tools/credit-correction/README.md)。
- SQL 03 新增 credit_correction_operation、gym_credit_lookup、gym_credit_correct 與 gym_credit_operator 角色，操作者使用個人 Windows 整合驗證帳號。
- 安裝腳本預設在交易內預覽回滾。正式套用及角色成員授權依目標環境部署。
- 核銷表的恢復關聯欄位及三個防重索引依階段 04 部署。每個環境分別核對名稱、資料與約束狀態。

## 執行與驗證紀錄

2026-12-21 本機 DDL 預覽回滾通過。使用測試學生、合成場次時鐘及隔離命名物件驗證 Preview、Apply、Result、重送、舊預覽拒絕及餘額變更拒絕。Api.Tests 建置成功，4 個既有 xUnit2031 警告；當時 CreditReservationSqlTests 71 筆通過。

2026-12-22 的占用時間精度回歸已記錄於功能 04，保留該次 298 筆應用測試與 72 筆 SQL 測試的獨立範圍。目標機以實際維運帳號驗證安裝、權限及終端機全流程仍待執行。

[本次整理前計畫](../archive/2026-12-23/document-consistency/implement_plan/10-manual-correction.md) 保存舊範圍與歷史待討論內容。
