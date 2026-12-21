# 01-會員識別與進場資格｜現況

[跨功能規則](../../current/README.md) · [改版進度](../../implement_plan/README.md) · [歷史驗證紀錄](../../archive/2026-12-21/01-會員識別與進場資格/current/implementation-status.md)

- 新增內部 `IGymAccessEligibilityService`／`GymAccessEligibilityService`，提供 CheckEntryAsync／CheckExitAsync，電話 Trim 後只接受 ASCII `09xxxxxxxx`，精確查 users，不呼叫登入、不發 token。
- 進場檢查帳號啟用及啟用角色；Admin／Staff／Instructor 優先於 Student。保留所有啟用角色及此次身分類別，不另外定義三種工作角色之間的新優先順序。
- 工作人員不進入學生 profile／票券／交易流程；無適用角色回「尚未註冊會員」。Student 缺 profile 拒絕並記錄原因，不補建資料、不誤報過期。
- Student 經共用生命週期整理後檢查原始票券結果，不把 profile 或會員列表 Current Plan 當授權。檢查已付款、Active、起迄日期、堂數及資料完整性；效期按台灣日期，只有 SKU SINGLE 沿用無日期規則。
- 回傳 BasicEligibilityPassed、原因碼、身分類別、啟用角色、後端評估時間及當前票券；學生通過仍標示 RequiresClassAndReservationCheck，不提供 CanOpenDoor，不代表可繞過後續裝置／課程／占用驗證。
- 已識別使用者出場不因帳號／角色停用、profile 缺漏、票券過期或額度不足拒絕，保存結構化診斷日誌；出場診斷不整理／啟用票券、不改 profile 或館內狀態。可選診斷故障不變成票券拒絕；請求取消仍傳遞取消。
- 抽出 `ICurrentTicketService`／`CurrentTicketService` 共用生命週期與 profile 同步；購票、延遲付款、票券查詢、取消續約及學生進場都使用同一元件。呼叫端管理交易，服務不自行 Begin／Commit，避免巢狀交易。
- 共用啟用日期依來源原因區分：Depleted 當天、Expire 隔天，且不早於付款日；SQL 與記憶體 repository 同步。不改續約可購買／取消重訂期限，不代表已實作歷史還原。
- 原始票券快照補上 PlanCode、TicketStartDate，供資格檢查；不新增 profile DB 欄位。記憶體 ToSnapshot 改為必須傳入時間，不再自行用 DateTime.UtcNow；共用流程使用同一次後端台灣時間。
- 新增 StudentProfileSnapshotUpdateException，繼承 InvalidOperationException；票券查詢轉回既有 KeyNotFound／NotFound 語意，購票／註冊仍失敗回滾。已經使用者確認更新舊註冊測試的精確例外型別，保留回滾一次／提交零次斷言。

課程進場先識別身分，票券整理須等課程與前置結算檢查。基本資格本身不授予開門。完整 SQL 與現場授權情境需按環境核對。
