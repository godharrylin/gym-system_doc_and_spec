-- 僅限本機測試。每次用獨立連線，先用 sp_set_session_context 設定
-- @key=N'Wave2Case', @value=N'hit'、N'other' 或 N'empty'，逐次保存 XML 和 IO。
-- 為重現交易前預查，先提交獨立樣本，付款與取消分開回滾，最後按確切鍵清理。
-- 若連線被強制中斷，先依輸出的唯一標記核對測試資料，禁止前綴批次刪除。
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF @@SERVERNAME <> N'LAPTOP-GBB0UO0C' OR DB_NAME() <> N'GymDB'
    OR @@TRANCOUNT <> 0 OR (@@OPTIONS & 2) <> 0
    THROW 51100, 'Local GymDB only. Use a fresh connection.', 1;
DECLARE @scenario nvarchar(20)=CONVERT(nvarchar(20),SESSION_CONTEXT(N'Wave2Case'));
IF @scenario IS NULL OR @scenario NOT IN ('hit','other','empty')
    THROW 51101, 'Set Wave2Case to hit, other or empty.', 1;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
DECLARE @tag nvarchar(50)=N'TPTEST_W2_'+REPLACE(CONVERT(nvarchar(36),NEWID()),'-',''),
        @now datetime=GETDATE(), @buyer nvarchar(50), @orderId varchar(23),
        @target int, @sn int, @item int, @pass int, @current int,
        @n int=CASE WHEN @scenario='hit' THEN 1 ELSE 3 END,
        @i int=0, @seeded bit=0, @error nvarchar(2048);
DECLARE @keys TABLE (sn int PRIMARY KEY);
PRINT @tag;
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT dbo.users(usr_name,usr_phone,usr_pwd,usr_active)
    VALUES (@tag,'W2'+RIGHT(@tag,18),'test-only',1);
    SELECT @buyer=usr_id FROM dbo.users WHERE usr_name=@tag;
    INSERT dbo.sdt_profile(usr_id) VALUES (@buyer);

    WHILE @i < @n + CASE WHEN @scenario='other' THEN 1 ELSE 0 END
    BEGIN
        IF @i IN (0,@n)
        BEGIN
            DECLARE @amount int=CASE WHEN @i=0 THEN @n*300 ELSE 300 END;
            INSERT dbo.orders(order_buy_date,orders_buyer_id,orders_buyer_name,orders_overall_payment_state,
                orders_total_amount,orders_actual_amount,orders_create_pn,orders_create_dt)
            OUTPUT inserted.orders_sn INTO @keys
            VALUES (@now,@buyer,@tag,'UnPaid',@amount,@amount,@buyer,@now);
            SET @sn=SCOPE_IDENTITY();
            IF @i=0 SET @target=@sn;
        END;
        INSERT dbo.order_items(orders_sn,order_items_buy_date,order_items_type,order_items_ref_id,
            order_items_name,order_items_payment_state,order_items_payment_method,order_items_unit_price,
            order_items_total_amount,order_items_actual_amount,order_items_quantity)
        VALUES (@sn,@now,'Ticket','SINGLE',@tag,'UnPaid','Cash',300,300,300,1);
        SET @item=SCOPE_IDENTITY();
        DECLARE @active bit=CASE WHEN (@scenario='hit' AND @i=0) OR @i=@n THEN 1 ELSE 0 END;
        INSERT dbo.sdt_ticket_pass(create_dt,orders_sn,order_items_sn,owner_id,ticket_plan_kind_code,
            ticket_plan_kind_type,valid_status,credits_total,credits_remaining,create_pn)
        VALUES (@now,@sn,@item,@buyer,'SINGLE','PACK',IIF(@active=1,'Active','UnActive'),1,1,@buyer);
        SET @pass=SCOPE_IDENTITY();
        IF @active=1 SET @current=@pass;
        SET @i+=1;
    END;
    UPDATE s SET sdt_cur_ticket_id=p.pass_id,sdt_cur_ticket_payment_state='UnPaid'
    FROM dbo.sdt_profile s JOIN dbo.sdt_ticket_pass p ON p.pass_sn=@current AND p.owner_id=s.usr_id
    WHERE s.usr_id=@buyer;
    SELECT @orderId=orders_id FROM dbo.orders WHERE orders_sn=@target;
    COMMIT;
    SET @seeded=1;

    -- Dapper 訂單 ID varchar(23)，其餘字串 nvarchar(4000)、Int32、DateTime。保留原查詢和兩條異常偵測路徑。
    PRINT 'Q0';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'SELECT orders_buyer_id AS BuyerId FROM dbo.orders WHERE orders_id = @orderId',
        N'@orderId varchar(23)', @orderId;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    BEGIN TRANSACTION;
    PRINT 'Q1';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'SELECT usr_id
FROM dbo.sdt_profile WITH (UPDLOCK, HOLDLOCK)
WHERE usr_id = @ownerId;',
        N'@ownerId nvarchar(4000)', @buyer;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    PRINT 'Q2';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'SELECT orders_sn AS OrderSn, orders_id AS OrderId, orders_buyer_id AS BuyerId,
       orders_overall_payment_state AS PaymentState, orders_actual_amount AS ActualAmount
FROM dbo.orders WITH (UPDLOCK, HOLDLOCK)
WHERE orders_id = @orderId',
        N'@orderId varchar(23)', @orderId;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    PRINT 'Q3';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'SELECT orders_sn AS OrderSn, order_items_sn AS OrderItemSn, order_items_type AS [Type],
       order_items_payment_state AS PaymentState, order_items_paid_at AS PaidAt,
       order_items_quantity AS Quantity, order_items_unit_price AS UnitPrice,
       order_items_total_amount AS TotalAmount, order_items_actual_amount AS ActualAmount
FROM dbo.order_items WITH (UPDLOCK, HOLDLOCK)
WHERE orders_sn = @orderSn
ORDER BY order_items_sn',
        N'@orderSn int', @target;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    PRINT 'Q4';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'SELECT orders_sn AS OrderSn, order_items_sn AS OrderItemSn, owner_id AS OwnerId
FROM dbo.sdt_ticket_pass
WHERE orders_sn = @orderSn
   OR order_items_sn IN (SELECT order_items_sn FROM dbo.order_items WHERE orders_sn = @orderSn)',
        N'@orderSn int', @target;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    PRINT 'Q5';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'UPDATE dbo.orders
SET orders_overall_payment_state = ''Paid'', orders_up_pn = @operatorId, orders_up_dt = @paidAt
WHERE orders_sn = @OrderSn AND orders_buyer_id = @BuyerId AND orders_overall_payment_state = ''UnPaid''',
        N'@OrderSn int, @BuyerId nvarchar(4000), @paidAt datetime, @operatorId nvarchar(4000)', @target,@buyer,@now,@buyer;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    PRINT 'Q6';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'UPDATE dbo.order_items
SET order_items_payment_state = ''Paid'', order_items_paid_at = @paidAt,
    order_items_payment_method = ''Cash'', order_items_up_pn = @operatorId, order_items_up_dt = @paidAt
WHERE orders_sn = @OrderSn AND order_items_payment_state = ''UnPaid'' AND order_items_paid_at IS NULL',
        N'@OrderSn int, @paidAt datetime, @operatorId nvarchar(4000)', @target,@now,@buyer;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    PRINT 'Q7';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'UPDATE s SET sdt_cur_ticket_payment_state = ''Paid''
FROM dbo.sdt_profile AS s
WHERE s.usr_id = @BuyerId AND EXISTS (
    SELECT 1 FROM dbo.sdt_ticket_pass AS p
    JOIN dbo.order_items AS i ON i.orders_sn = p.orders_sn AND i.order_items_sn = p.order_items_sn
    WHERE p.orders_sn = @OrderSn AND p.owner_id = s.usr_id AND p.pass_id = s.sdt_cur_ticket_id
)',
        N'@OrderSn int, @BuyerId nvarchar(4000)', @target,@buyer;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;

    IF (SELECT COUNT(*) FROM dbo.order_items WHERE orders_sn=@target AND order_items_payment_state='Paid')<>@n
       OR NOT EXISTS (SELECT 1 FROM dbo.orders WHERE orders_sn=@target AND orders_overall_payment_state='Paid')
       OR NOT EXISTS (SELECT 1 FROM dbo.sdt_profile WHERE usr_id=@buyer AND
           (sdt_cur_ticket_payment_state=CASE WHEN @scenario='hit' THEN 'Paid' ELSE 'UnPaid' END
            OR (@scenario='empty' AND sdt_cur_ticket_id IS NULL AND sdt_cur_ticket_payment_state IS NULL)))
        THROW 51102, 'Payment or snapshot mismatch.', 1;
    ROLLBACK;

    -- 取消另開交易，依序先取得根鎖、主檔與明細。
    BEGIN TRANSACTION;
    EXEC sys.sp_executesql N'SELECT usr_id
FROM dbo.sdt_profile WITH (UPDLOCK, HOLDLOCK)
WHERE usr_id = @ownerId;',
        N'@ownerId nvarchar(4000)', @buyer;
    EXEC sys.sp_executesql N'SELECT orders_sn AS OrderSn, orders_id AS OrderId, orders_buyer_id AS BuyerId,
       orders_overall_payment_state AS PaymentState, orders_actual_amount AS ActualAmount
FROM dbo.orders WITH (UPDLOCK, HOLDLOCK)
WHERE orders_id = @orderId',
        N'@orderId varchar(23)', @orderId;
    EXEC sys.sp_executesql N'SELECT orders_sn AS OrderSn, order_items_sn AS OrderItemSn, order_items_type AS [Type],
       order_items_payment_state AS PaymentState, order_items_paid_at AS PaidAt,
       order_items_quantity AS Quantity, order_items_unit_price AS UnitPrice,
       order_items_total_amount AS TotalAmount, order_items_actual_amount AS ActualAmount
FROM dbo.order_items WITH (UPDLOCK, HOLDLOCK)
WHERE orders_sn = @orderSn
ORDER BY order_items_sn',
        N'@orderSn int', @target;
    PRINT 'Q8';
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC sys.sp_executesql N'SELECT p.pass_sn AS Sn, p.pass_id AS Id, p.orders_sn AS OrderSn, p.order_items_sn AS ItemSn,
       p.owner_id AS OwnerId, p.valid_status AS Status, p.renewed_from_pass_sn AS SourceSn,
       p.credits_total AS Total, p.credits_remaining AS Remaining,
       CAST(CASE WHEN p.ticket_plan_kind_type=''PACK'' THEN 1 ELSE 0 END AS bit) AS IsPack
FROM dbo.sdt_ticket_pass AS p WITH (UPDLOCK, HOLDLOCK)
WHERE p.owner_id = @ownerId
ORDER BY p.pass_sn ASC',
        N'@ownerId nvarchar(4000)', @buyer;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;

    ROLLBACK;
END TRY
BEGIN CATCH
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    IF @@TRANCOUNT>0 ROLLBACK;
    SET @error=ERROR_MESSAGE();
END CATCH;

IF @seeded=1
BEGIN
    BEGIN TRANSACTION;
    IF NOT EXISTS (SELECT 1 FROM dbo.users WHERE usr_id=@buyer AND usr_name=@tag)
        THROW 51103, 'Fixture ownership mismatch.', 1;
    DELETE dbo.sdt_profile WHERE usr_id=@buyer;
    DELETE dbo.sdt_ticket_pass WHERE owner_id=@buyer AND orders_sn IN (SELECT sn FROM @keys);
    DELETE dbo.order_items WHERE order_items_name=@tag AND orders_sn IN (SELECT sn FROM @keys);
    DELETE dbo.orders WHERE orders_buyer_id=@buyer AND orders_buyer_name=@tag AND orders_sn IN (SELECT sn FROM @keys);
    DELETE dbo.users WHERE usr_id=@buyer AND usr_name=@tag;
    COMMIT;
END;
IF @error IS NOT NULL THROW 51104,@error,1;
