# 課前 10 分鐘進場與跨堂重疊實作計畫

2026-12-23 · [改版總表](../README.md) · [現行規則](../../current/README.md) · [目標規格](01-rules.md) · [進場案例](02-entry-cases.md)

本輪已實作每堂提前 10 分鐘進場與連續上課顯示。01～08 已完成本機指定範圍，09 尚待現場驗收，10 已同步本機結果。詳見[重測結果與未覆蓋項目](verification.md)。

| 階段 | 涉及範圍與步驟 | 驗收依據 |
|---|---|---|
| 01 規格 | 核對兩項 A 決策、A/B 時間與非相鄰課後回場 | 已確認有效原堂回場優先，含回場截止當下 |
| 02 案例 | 以學生身分、成功回應時間及票券狀態列出預期 | 已建立案例表，待逐案驗證 |
| 03 時間窗 | 在 ClassAdmissionPolicy.cs 的 CourseSessionWindow 分開計算開放、截止與回場時間 | A01～A04、A12～A14，排課下限不變 |
| 04 課程選擇 | 修改 ClassAdmissionPolicy.Select，先排除取消與衝突場次，區分原堂回場、預入及一般進場 | A05～A11、D01～D10，核對回場截止前後的課程歸屬 |
| 05 進場驗票 | 核對 ClassAdmissionService、AdjacentSettlementService 與票券查詢，確保預入不提前觸發前堂 B | C01～C07，核對原票、候補及暫占 |
| 06 出場與重送 | 核對 GatePassageService、ClassAdmissionService，分開處理回場期限與離場歸屬，保留重送防護及跨截止成功時間 | B01～B03、B09、C08、E01～E03、E06～E07，核對歷史與暫占 |
| 07 排程與出席歷程 | 核對 AttendanceConfirmationService 延遲確認與 ClassSettlementService 防重。調整 DapperStudentAttendanceHistoryQuery、出席歷程 API 及 CourseAttendanceHistory.tsx，區分連續上課、實際離場與無紀錄 | B04～B08、C04～C07、E01～E08，核對核銷及畫面，避免將連續上課誤列為漏簽退 |
| 08 自動驗證 | 補應用、SQL、前端及 API 測試，覆蓋同時進出、改課、逾時重試、毫秒邊界與方案 A 顯示 | 逐案記錄測試名稱、結果、未覆蓋項，建置與測試分列 |
| 09 現場驗收 | 核對部署版本與啟用設定，兩名學生實測同時段回場及預入、出場及再入 | [B01 雙人同向、反向通行](verification.md) 已通過本機模擬門機與 SQL 測試。實機與電話輸入流程待驗 |
| 10 文件交接 | 按歸檔日保存被取代文件，依證據更新 current、部署狀態及總表 | 核對連結及未驗事項，保留前輪待辦 |

沿用現有資料表、索引與排程約束。後端建置、應用及 SQL 指定測試通過，前端型別檢查、建置及指定測試通過。未部署測試機，未完成實機驗收。
