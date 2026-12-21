# 03 Migration 草案與暫存表驗證

[進度與前置階段](README.md) · [現行規則](../current/README.md)

只驗證 SQL 草案，未套用到 GymDB。

[正向 SQL](../06-人工操作與異常處理/sql/02-ticket-usage-guards.sql) · [回復 SQL](../06-人工操作與異常處理/sql/02-ticket-usage-guards.rollback.sql)

核對舊資料 NULL 相容性、三種重複寫入、CHECK 的 NULL 分支及含沖銷歷史時拒絕回復。兩支腳本預設 @Apply = 0，實際執行會取得表鎖。

- 已驗證：本機 GymDB 唯讀查核 1 筆舊資料，無課程核銷。用 SQL Server tempdb 連線專屬簡化暫存表替換目標表與庫名，驗證預覽回滾、套用、無歷史回復、再次套用、原扣 → 整筆沖銷 → 人工重扣、三類重複寫入拒絕、三類非法組合拒絕及有歷史時阻止回復。sqlcmd 結束碼 0。未在 GymDB 執行 DDL。

## 執行紀錄

2026-12-21 已記錄上述決策或驗證範圍。
