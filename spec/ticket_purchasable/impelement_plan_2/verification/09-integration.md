# 09 系統整合、回歸測試與部署驗收

[必讀：測試命名與驗收回填](../README.md#測試命名與驗收回填) · 本階段自動化測試名稱須含 `09_NN`（NN 為兩位案例序號）。測試後逐案回填結果及實際測試名稱，人工項目標示「待人工驗收」。

[返回階段規劃](../09-integration.md) · 使用隔離測試資料和可控制的時間，先確認會員、課表與票券資格。各案獨立執行，記錄起訖狀態，不能以單一 API 回應代替跨流程核對。

| 編號 | 前置條件與操作 | 預期結果 | 結果 |
|---|---|---|---|
| 09-01 | 註冊併購與購物車分別建立未付款月票，進場後補款再重讀 | 每單只發一張票，成功進場記錄正確票號。補款按原價清償，票號及原效期不變 | 未執行 |
| 09-02 | A 使用中，同順位 B 早成立未付款，C 晚成立已付款。於 C 付款後清償 B，再使 A 到期 | 補款前後當前票均為 A，欠款篩選同步更新。到期後 B 先接續，進場與列表一致 | 未執行 |
| 09-03 | 同單買三張單次票，依次完成使用和結算，在第一張用完後收款 | 同順位按 pass_sn 升冪使用。整筆收款一次，不恢復第一張，也不改變後續順序 | 未執行 |
| 09-04 | 一般票較早成立，直接續約票較晚且未付款。來源分別自然到期、提前耗盡 | 在兩張皆符合條件時優先直接續約。提前訂立的續約票分別於到期次日、耗盡當日接續 | 未執行 |
| 09-05 | 相鄰課程需補結算，前票剩最後一次，下一張合格票未付款。重送結算再驗票 | 前票只扣一次，重驗使用接續票，當前方案與出席紀錄一致，不因欠款拒絕 | 未執行 |
| 09-06 | 取消未使用的有效未付款票，填原因並重讀一般候補、欠款與稽核 | 整單取消且保留歷史，原票不可再用。合格候補依序接續，欠款移除一次，原因與操作人可追溯 | 未執行 |
| 09-07 | 分別以已使用、仍綁定續約票及使用歸屬不明的訂單嘗試取消 | 前兩者拒絕，第三者暫停交人工核對。三者皆保留欠款，不得部分取消 | 未執行 |
| 09-08 | 停用欠款會員，方案下架後由有權限櫃台清償，再嘗試進場 | 按原成交額收款，未付款篩選移除已清償者，帳號維持停用且不得進場 | 未執行 |
| 09-09 | 從兩個操作端並行補款及取消；另案模擬取消稽核寫入失敗 | 每筆僅有一個一致結果，不重複收款或發券。稽核失敗時取消與接續變更一併回復 | 未執行 |
| 09-10 | 回歸已付款購票、資格不符的拒絕、重試扣次及已識別者出場 | 已付款權益不變，資格限制生效，未重複扣次，出場不受付款狀態阻擋 | 未執行 |
| 09-11 | 在測試環境核對前後端版本、資料庫權限及課程設定，演練部署後購票、驗票與補款，依[方案 B 檢查步驟](../09-integration.md#phase-05-方案-b-上線前檢查)核對五項索引及測試環境實際執行計畫 | 版本及啟用狀態可追溯，各服務選到相同票號。附五項索引結果與實際 Seek 證據，必要時附測試環境短期鎖定事件。正式機索引對齊另記部署結果。未通過的環境不得標示驗收完成 | 未執行 |
| 09-12 | 在隔離環境模擬部署異常，依回復步驟重查已付款及已扣次訂單 | 停止受影響寫入並保留交易，恢復後比對金額、票數、堂數及稽核一致，無重複操作 | 未執行 |
| 09-13 | Wave 1，對兩支購票 API 及各自 Handler 分測有效 Admin、匿名、無效 Token、Staff、Student、Instructor、缺 sub、帳號不存在、停用或角色撤銷。對照 [08-17](08-ui.md)及 [05-09](05-payment.md) | 合格 Admin 對合法請求 GET、POST 均 200。未登入或 Token 無效 401，已登入但不符資格 403，不要求額外業務錯誤碼。直接呼叫 Handler 同樣在業務前拒絕無權者。拒絕無訂單、發券或快照寫入，GET 純唯讀。Staff 原收款／取消權限保留 | 通過。HTTP 20 例驗證匿名及無效 Token 401、無權或失效身分 403、Admin 200。拒絕與 GET 均無寫入或更新鎖。Handler 7 例核對業務前拒絕及合法 GET。<br>`Purchase_09_13_08_17_ShouldCheckActorBeforeBusinessAccess`（7 例）<br>`Purchase_09_13_08_17_ShouldRequireActiveAdmin`（20 例） |
| 09-14 | Wave 1，分測註冊併購與購物車，核對 JWT sub、前端授權、購票資格錯誤、取消 GET 與 POST 結果不明。對照 [02-01、02-05](02-issuance.md)及 [08-17](08-ui.md) | 正式碼 ADMIN_PLACEHOLDER 零命中，主檔、明細、票券建立／異動者符合實際操作者。兩請求帶 Bearer，401 更新成功僅重試一次，失敗或再次 401 登出。403 提示 Admin 且保留登入。OrderApiError 保留原 status、errorCode 與 errorMessage，資格失效重查。AbortSignal 中止不誤報。斷線、500、結果不明均無自動重送 | 通過。兩入口忽略偽造 ID，訂單與明細建立／異動者、票券建立者皆為 JWT sub。前端 16 例驗證 Bearer、401 單次更新、403 保留登入、200／409 錯誤、中止及不重送。<br>`Purchase_09_14_02_01_02_05_ShouldPersistJwtSubject`（2 例）<br>`Purchase_09_14_08_17_GET_ShouldSendBearer`<br>`Purchase_09_14_08_17_GET_ShouldRefreshOnce_success`<br>`Purchase_09_14_08_17_GET_ShouldRefreshOnce_failedRefresh`<br>`Purchase_09_14_08_17_GET_ShouldRefreshOnce_second401`<br>`Purchase_09_14_08_17_GET_ShouldKeepLoginOn403`<br>`Purchase_09_14_08_17_POST_ShouldSendBearer`<br>`Purchase_09_14_08_17_POST_ShouldRefreshOnce_success`<br>`Purchase_09_14_08_17_POST_ShouldRefreshOnce_failedRefresh`<br>`Purchase_09_14_08_17_POST_ShouldRefreshOnce_second401`<br>`Purchase_09_14_08_17_POST_ShouldKeepLoginOn403`<br>`Purchase_09_14_02_05_ShouldPreserveOrderApiError_200`<br>`Purchase_09_14_02_05_ShouldPreserveOrderApiError_409`<br>`Purchase_09_14_08_17_ShouldNeverReplayPost_offline`<br>`Purchase_09_14_08_17_ShouldNeverReplayPost_500`<br>`Purchase_09_14_08_17_ShouldNeverReplayPost_truncated`<br>`Purchase_09_14_08_17_ShouldForwardAbortSignal` |
| 09-15 | Wave 2，依[取鎖規格](../09-integration.md#09-15-測試環境鎖序證據)強制補款與購票、進場、取消各交換先後，同會員與不同會員分測，另模擬中止。對照 [05-14、05-15](05-payment.md)、[06-11](06-cancellation.md)及 09-09、09-11 | 根鎖等待與重驗、集合鎖序及釋放正確，不同會員無非預期互阻。購票才發券，補款不重排，進場票正確，補款與取消僅一方提交。無逆序、重複入帳、非預期死結或部分提交。附短期 XE 事件與正常／中止清理證據 | 未執行 |
| 09-16 | Wave 3，按[資格矩陣](../09-credit-correction.md#資格矩陣)診斷兩種合法付款配對、晚補款、錯鍵、跨人、狀態不符、餘額與占用衝突。對照 [04-06、04-07](04-access.md)及 [06-04](06-cancellation.md) | Dry-Run 回傳指定單筆的資格、拒絕原因、前後額及關聯證據。合法晚補款與未付款均可評估。全程零 DDL／DML、零操作紀錄，不取得更新鎖。SQL 案無 HTTP 狀態碼 | 未執行 |
| 09-17 | Wave 3，隔離環境演練 Credit 增量升級、同人 Preview／Apply／Result、Reverse／Reinstate、重送、跨登入、過時預覽、部分失敗與版本回復。對照 09-12、09-16、[06-04](06-cancellation.md) | 一次更正一堂，原核銷保留，票券、摘要、核銷及操作結果同交易提交。完成後重送回原結果，不重複扣退。拒絕或失敗無部分異動，回復保留歷史及權限，保存 SQL 錯誤號與原因 | 未執行 |
| 09-18 | Wave 1，逐一補驗下表五個殘留條件，先測試再判定缺陷。交叉核對 09-03、09-07、09-08、09-09 | 五案各有獨立輸入、結果及狀態比對，任一缺證不得結案。沿用既有付款異動欄位及取消稽核，不新增購票／補款稽核列 | 通過。五案 23 例，逐案輸入、結果與實際方法見下表。 |

## Wave 1 本機驗證

2026-12-30。Windows、.NET 10、SQL Server GymDB、Vite SSR 與 node:test。後端 `036608b`、前端 `78f9502`、文件 `7b45f00` 加未提交變更。Step 2 紅燈為後端 26 例（09-13 共 24、09-14 共 2）、前端 10 例。09-18 的 23 例當時已通過。Step 3 結果與預期一致。

- 後端執行 `rg ADMIN_PLACEHOLDER src` 零命中。`dotnet build gym-system-backend.slnx --no-restore --no-incremental` 通過，0 錯誤，原有 NU1902、NU1903 各 3 處及 xUnit2031 共 5 處。
- 僅測試子程序設定 `TEST_DB_CONNECTION`，執行 `dotnet test gym-system-backend.slnx --no-build --no-restore --logger trx --results-directory %TEMP%\wave1-8fr4omwl`。Application 425/425、API 643/643，共 1,068/1,068，0 失敗、0 略過。隔離資料依 fixture 的 TPTEST_ 標記與主鍵清理。測前後 TPTEST_ 使用者均 592 筆、C0001 稽核均 1 筆。
- 前端 `npm run typecheck`、`npm run build` 均通過。`npm run test:all` 146/146，0 失敗、0 略過。Vite 回報 WebSocket 連接埠 24678 已占用，測試均完成。
- 本機 `%TEMP%\wave1-8fr4omwl` 保存 build-be.log、test.log、兩份 TRX、typecheck.log、build.log、test-all.log。其餘 15 案未執行。本波未執行門禁實機、櫃台人工驗收或部署，待 Diff Review。

## 09-18 五案對帳

| 原案 | 補驗條件 | 必要結果 | 狀態 |
|---|---|---|---|
| [05-03](05-payment.md) | 三張單次票 A 耗盡，B、C 未使用，調價後整單收款 | 204，仍收 900 元一次，主檔與全部明細 Paid，使用狀態、效期與順位不變 | 通過。三張單次票合併及拆分明細，A 耗盡、B/C 未用。調價後同單僅收原額 900 元，狀態及順位不變。<br>`Payment_09_18_05_03_ShouldKeepThreePassesAndCollectOriginal900`（2 例） |
| [05-09](05-payment.md) | 對停用會員欠款分測匿名、無權限及停用操作者，再以有權櫃台對照 | 匿名 401，無權或停用 403，拒絕時欠款、票與帳號不變。合法收款 204，會員仍停用 | 通過。停用會員的欠款，匿名 401，Student、Instructor 及停用 Admin／Staff 403，拒絕無異動。啟用 Admin／Staff 收款 204，會員維持停用。<br>`Payment_09_18_05_09_ShouldProtectInactiveBuyer`（7 例） |
| [05-13](05-payment.md) | 主檔更新後注入例外、明細影響筆數少於鎖定數、快照同步後提交前失敗 | 服務拋錯並完整回滾，主檔、全部明細、快照及操作欄位還原，釋鎖後可重試。服務注入不指定 HTTP 碼 | 通過。主檔更新後、明細筆數不足、快照同步前、提交前四處注入失敗，交易完整回滾、釋鎖並可重試。<br>`Payment_09_18_05_13_ShouldRollbackAndReleaseLocks`（4 例） |
| [06-04](06-cancellation.md) | Expire 票分測真實進場即離場、只有出席、只有扣次及沖銷後歷史 | 整單取消 409，code 為 ORDER_CANCELLATION_REJECTED，reasonCode 為 ORDER_TICKET_USED。保留欠款，不新增成功稽核 | 通過。過期票有進場即離場、出席、扣次或沖銷歷史均回 409 ORDER_TICKET_USED，保留欠款且無成功稽核。另驗未用票對照。<br>`Cancel_09_18_06_04_ShouldCheckEvidenceAfterExpiry`（5 例） |
| [06-05](06-cancellation.md) | 舊單票入口注入 Paid 主檔 A 配 Paid 訂單 B 明細，對照合法已付續約。回歸耗盡、取消、已付款整單拒絕 | 錯鍵舊入口 409，沿用舊契約。整單依序 409，reasonCode 為 ORDER_TICKET_USED、ORDER_ALREADY_CANCELLED、ORDER_NOT_UNPAID。拒絕不改票、來源、快照或成功稽核 | 通過。舊入口拒絕錯鍵、缺鍵、跨已付訂單及異主配對，409 TICKET_PASS_CANNOT_CANCEL，合法已付續約 204。既有整單耗盡、已取消及已付款拒絕案例一併通過。<br>`Cancel_09_18_06_05_ShouldRejectBrokenRenewalLinks`（5 例） |

## 證據紀錄

- 原 09-11 保留。依 D3～D5，Wave 2 必附五項索引預檢與重跑結果、[8+1 實際計畫](../09-integration.md#phase-05-方案-b-上線前檢查)、IO 及 09-15 測試環境短期 XE 證據。Wave 3 逐環境核對版本、權限、服務選票及演練。正式機不得為此新增 XE。
- 自動化名稱含 `09_NN`，跨階段追加原案號，例如 `Payment_09_18_05_13_ShouldRollback_WhenItemCountDiffers`。範例非已執行測試。共用證據須列出來源案號、實際名稱、參數、環境及可重查位置。原階段結果待對應波次實測全綠後才回填。
- [部署及回復](../09-deployment-runbook.md)演練、正式套用、啟用與人工簽核分列。未執行或受阻須寫明原因，禁止以歷史通過數代替本次驗收。

逐案記錄日期、環境、版本、測試資料代號、預期與實際差異及證據位置。分列建置、型別、自動測試、模擬門禁、實機、櫃台人工及部署結果。未執行項目不得標為通過。
