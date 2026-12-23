# 課前預入與連續上課重測紀錄

2026-12-23 本機 Debug、GymDB 與前端。對照[案例表](02-entry-cases.md)與[實作計畫](README.md)。共 408 項自動測試通過，含既有回歸測試。案例表的 49 個場景與自動測試並非一一對應。

## 上次失敗與修正

原案例先在 10:00 建立 Pending，接著倒退到 09:45 更新，觸發 UpdatedAt 早於 CreatedAt 的防護。改用可設定開課時間的測試資料，預設仍維持原偏移量，只有首堂預入測試採 10:10 開課、10:00 進場。本次另核對開門失敗後可用票券餘額。正式時間檢查與資料庫結構未因重測修改。

## 實際檢查與結果

| 對應情境 | 測試名稱 | 已通過的檢查 |
|---|---|---|
| A01～A04、A12～A13 時間邊界 | EntryIncludesBothTenMinuteBoundaries | 開課前及開課後各 10 分鐘整都在進場範圍。比開放早 1 毫秒或比截止晚 1 毫秒拒絕 |
| 首堂預入與開門失敗 | FirstCoursePreEntryBindsAndReservesExactlyTenMinutesBeforeStart（SQL） | 10:00 允許預入 10:10 的課，請求綁定 PreEntry，唯一一筆暫占由 Reserved 轉 Released，票券仍剩 1 堂。測試預先建立 Pending，未測首次建立該列 |
| A04～A08、D01～D06 選堂 | OverlapSelectsByPermitAndHandover | 測試間隔 5、10、11、15、20、25 分鐘。5 分鐘間隔時前堂下課前 5 分鐘，有回場權者回前堂，新生預入下一堂。前堂結束當下切換。間隔 15 分鐘時下課後 7、10 分鐘仍可回原堂，11 分鐘改按下一堂。取消場次不預入 |
| B 組相鄰課扣堂 | AdjacentClassExitBoundaryAndReentrySettleOnlyAttendedClasses（SQL） | 換算第一堂 18:35 結束、第二堂 18:40 開課。除一直留館外，均先在 18:36 出、18:37 入。18:39 出、一直留館至 18:45 出、18:50:00 出均只扣第一堂。18:42 出又於 18:48 回，或 18:50:00.001 出，均各扣一堂。逐堂核對核銷筆數和票券餘額 |
| B08、E05 三堂連上 | ThreeAdjacentSessionsSettleExactlyOneCreditEachForStudentWhoStays（SQL） | 3 堂額度用完，各有 1 筆 Consume。末堂結算後加入成功出場事件，查出前兩堂連續上課且無離場時間，僅末堂顯示實際時間 |
| E01～E04 離場顯示 | ReturnThenLeaveAtOrAfterNextCutoff | 模擬 18:36 出、18:42 回原堂，第二堂 18:50 開課。18:55 或 19:00 離場歸第一堂。19:00:00.001 或 19:20 離場且第二堂已成立時歸第二堂。此處以給定的出席結果測查詢邏輯，未實際延遲排程至 19:21 |
| E06、E08 | DifferentVisitsKeepSeparateExits、NoContinuationFromUnconfirmedOrIneligibleRow | 分次進場各自顯示離場時間。第二堂待確認、待複核或無資格時，前堂不顯示連續上課 |
| C 組補結算、逾時、防重 | SameGateRequestSettlesLastCreditThenAdmitsToAdjacentClassOnce、RunningPersonalSettlementTimesOutWithoutDispatchAndReleasesDeviceForExit、WorkerAndPersonalSettlementShareOneDebitAndOneAttempt（SQL） | 最後額度結算後續票進場，逾時不送開門指令且其他學生可出場，背景與個人同時結算只扣一次 |
| 前端 | attendanceExit.test.mjs、gateDeviceApi.test.mjs、studentManualPassageApi.test.mjs | 區分連續上課、無紀錄、實際時間。僅未離場且非連續上課的 CheckIn 顯示補登操作。另核對門機與人工進出場請求參數及避免重送 |

## 執行紀錄

各命令在對應專案根目錄執行，exit code 均為 0。兩個 dotnet test 另加 `--logger "console;verbosity=normal"`。完整日誌在本機暫存目錄 `C:\Users\HarryLin\AppData\Local\Temp\gym-early-7nyalqb9\`，未提交。

| 目錄 | 命令 | 耗時 | 結果 | 日誌 |
|---|---|---:|---|---|
| gym-system-backend | `dotnet build gym-system-backend.slnx --no-restore` | 7.27 秒 | 0 錯誤、8 警告 | 0.log |
| gym-system-backend | `dotnet test tests/gym-system.Application.Tests --no-build` | 5.59 秒 | 317 通過 | 1.log |
| gym-system-backend | `dotnet test tests/gym-system.Api.Tests --no-build --filter FullyQualifiedName~CreditReservationSqlTests` | 19.98 秒 | 73 通過 | 2.log |
| gym-system-frontend | `node --test tests/attendanceExit.test.mjs tests/studentManualPassageApi.test.mjs tests/gateDeviceApi.test.mjs` | 2.11 秒 | 18 通過 | 3.log |

建置警告含 Infrastructure 與 API 專案的 System.Security.Cryptography.Pkcs 9.0.13（NU1902、NU1903），以及 CreditReservationSqlTests.cs 第 798、799、1463、1479 行的 xUnit2031。此次未升級套件。前端型別檢查及建置沿用上一輪通過結果，仍有 /index.css 警告。

## B01 補測　兩名學生共用門機（2026-12-23）

兩項新增測試單獨執行均通過。再跑 CreditReservationSqlTests 共 75 項，全部通過，已包含這兩項。上方 73 項是前次結果。本輪只改測試與紀錄，未重跑前端或應用層測試。

測試使用本機 GymDB、GatePassageService.ExecuteManualAsync、同一個 DeviceTestCommandGate 及模擬門機。第一筆已送出但尚未回應時送第二筆，確認兩筆請求確實重疊。兩人各持 1 堂票。下表把測試當天 10:55 下課、11:00 開課換算成案例的 18:35 下課、18:40 開課。

| 案例 | 重疊動作與實際結果 | 出席及扣堂結果 |
|---|---|---|
| TwoStudentsReturnAndPreEnterThenExitDuringOverlap | 甲 18:31 先離場。18:32 甲回第一堂，乙同時申請預入第二堂，乙於 18:32:03 重新申請成功。18:33 乙先出，甲同時申請出場，甲於 18:33:03 重新申請成功 | 甲 Return 保留第一堂 Fixed，最後離場 18:33:03。乙 PreEntry 建立第二堂 Pending 及 Reserved，離場後為 Cancelled、Released。甲扣 1 堂，乙扣 0 堂 |
| PreviousStudentExitsWhileNextStudentEntersDuringOverlap | 18:32 甲出場、乙同時進場。乙 18:32:03 重新申請進場成功，18:33 出場 | 甲第一堂 CheckOut 時間 18:32，乙第二堂取消並釋放暫占。甲剩 0 堂，乙剩 1 堂 |

每次競爭都核對處理中及冷卻第 2,999 毫秒回覆 DEVICE_BUSY，未建立拒絕請求的門機紀錄，開門指令仍只有一筆。模擬時鐘走到第 3,000 毫秒後，用新 requestId 再送才成功。乙首次進場忙碌時尚無出席列。雙方離場後第一堂尚未扣堂，再執行背景工作核對最終核銷及餘額。

本機工作目錄為 gym-system-backend。日誌位於 `C:\Users\HarryLin\AppData\Local\Temp\gym-early-7hcmykp9`，下列命令退出碼皆為 0。測試均加上 `--logger "console;verbosity=normal"`。

| 命令 | 時間 | 結果 | 日誌 |
|---|---|---|---|
| `dotnet build gym-system-backend.slnx --no-restore` | 14.61 秒 | 0 錯誤、8 警告。NU1902、NU1903 同前，xUnit2031 位於 CreditReservationSqlTests.cs 的 932、933、1597、1613 行 | 0.log |
| `dotnet test tests/gym-system.Api.Tests --no-build --filter "FullyQualifiedName~TwoStudentsReturnAndPreEnterThenExitDuringOverlap\|FullyQualifiedName~PreviousStudentExitsWhileNextStudentEntersDuringOverlap"` | 7.78 秒 | 2 通過 | 1.log |
| `dotnet test tests/gym-system.Api.Tests --no-build --filter FullyQualifiedName~CreditReservationSqlTests` | 20.58 秒 | 75 通過 | 2.log |

## 未覆蓋範圍

尚未完成全部 49 個操作劇本的逐案端到端驗收。B01 已通過本機服務與 SQL 補測，仍需用兩台前端裝置輸入電話、確認忙碌提示及實際門機通行。E04 真實排程延遲和 E07 取消預入後的完整後台畫面仍待驗。尚未在測試機部署，也未做實機、瀏覽器串接驗收。
