/* =====================================================================
   FEEDER TABLES  :  ConsumerId (old)  ->  NewConsumerId   [ONE-OFF FIX]
   ---------------------------------------------------------------------
   Mapping (Old ConsumerId + New Smart Meter No  ->  New ConsumerId):
       10HA15   MZ0000019   1000024837
       10ED01   MZ0000021   1000089261
       10HA14   MZ0000022   1000089263
       10HH05   MZ0000073   1000089266
       10HA05   MZ0000239   1000092901
       10HA03   MZ0000240   1000099088

   Tables (sab me PK sirf ConsumerId hai):
     Utility   : FeederRecivedConsumer, FeederRecivedData, FeederRecivedMeter
     H1 Survey : FeederSurvey, FeederMeter, FeederConsumer
     New meter : FeederNewMeterDetails

   Kya karta hai:
     - Old ConsumerId wali row ka ConsumerId = NewConsumerId kar deta hai.
     - FeederNewMeterDetails me NewSmartMeterSrNo bhi match karta hai, taaki
       kisi aur meter wali row galti se na uth jaye.
     - Agar naye ConsumerId pe pehle se koi row padi hai (purane galat run se),
       to report me CONFLICT dikhega. @ReplaceExisting = 1 karne par wahi
       purani/galat row delete hoti hai (old row ka data hi correct hai) aur
       old row naye id pe chali jaati hai. PK Conflict se script fail nahi hota.

   Chalane ka tarika:
     1) Pehle jaisa hai waisa hi chalao -> DRY RUN, sirf report aayegi.
     2) Report check karo, phir @Confirm = 1 karo.
     3) CONFLICT rows dikhein to @ReplaceExisting = 1 bhi karo.

   Safety:
     - @Backup = 1 (default): change se pehle affected rows JSON me
       dbo.FEEDER_CONSUMERID_FIX_BACKUP me save hoti hain.
     - Sab kuch ek transaction me: error aaya to pura rollback.

   NOTE: ye script sirf in 7 tables ka ConsumerId badalta hai.
         ConsumerSurvey / SurveyRecived* / ConsumerNewMeterDetails isme
         include NAHI hain.
   ===================================================================== */
SET NOCOUNT ON;
SET XACT_ABORT ON;

/* ---------------- 0. CONFIG ---------------- */
DECLARE @Confirm         bit = 0;   /* 0 = DRY RUN (kuch change nahi) | 1 = APPLY */
DECLARE @ReplaceExisting bit = 0;   /* 1 = naye id pe padi galat row delete karke old row le jao */
DECLARE @Backup          bit = 1;   /* 1 = change se pehle backup table me snapshot */

/* ---------------- 1. MAPPING ---------------- */
IF OBJECT_ID('tempdb..#Map') IS NOT NULL DROP TABLE #Map;
CREATE TABLE #Map
(
    OldConsumerId     varchar(50) NOT NULL,
    NewSmartMeterSrNo varchar(50) NOT NULL,
    NewConsumerId     varchar(50) NOT NULL
);

INSERT INTO #Map (OldConsumerId, NewSmartMeterSrNo, NewConsumerId) VALUES
 ('10HA15','MZ0000019','1000024837'),
 ('10ED01','MZ0000021','1000089261'),
 ('10HA14','MZ0000022','1000089263'),
 ('10HH05','MZ0000073','1000089266'),
 ('10HA05','MZ0000239','1000092901'),
 ('10HA03','MZ0000240','1000099088');

/* validation */
IF EXISTS (SELECT 1 FROM #Map GROUP BY OldConsumerId HAVING COUNT(*) > 1)
BEGIN
    RAISERROR (N'MAPPING ERROR: ek hi OldConsumerId do baar hai.', 16, 1);
    RETURN;
END
IF EXISTS (SELECT 1 FROM #Map GROUP BY NewConsumerId HAVING COUNT(*) > 1)
BEGIN
    RAISERROR (N'MAPPING ERROR: ek hi NewConsumerId do baar hai.', 16, 1);
    RETURN;
END
IF EXISTS (SELECT 1 FROM #Map WHERE OldConsumerId = NewConsumerId)
BEGIN
    RAISERROR (N'MAPPING ERROR: Old aur New ConsumerId same hai.', 16, 1);
    RETURN;
END
/* old aur new id ke set alag hone chahiye, warna ek row ka update doosri row se takrayega */
IF EXISTS (SELECT 1 FROM #Map a JOIN #Map b ON a.OldConsumerId = b.NewConsumerId)
BEGIN
    RAISERROR (N'MAPPING ERROR: kisi ka OldConsumerId kisi doosre ka NewConsumerId hai.', 16, 1);
    RETURN;
END

/* ---------------- 2. TABLES LIST ---------------- */
IF OBJECT_ID('tempdb..#Tables') IS NOT NULL DROP TABLE #Tables;
CREATE TABLE #Tables (TableName sysname NOT NULL PRIMARY KEY, HasMeter bit NOT NULL);

INSERT INTO #Tables (TableName, HasMeter) VALUES
 ('FeederRecivedConsumer' , 0),
 ('FeederRecivedData'     , 0),
 ('FeederRecivedMeter'    , 0),
 ('FeederSurvey'          , 0),
 ('FeederMeter'           , 0),
 ('FeederConsumer'        , 0),
 ('FeederNewMeterDetails' , 1);

IF EXISTS (SELECT 1 FROM #Tables WHERE OBJECT_ID('dbo.' + TableName, 'U') IS NULL)
BEGIN
    RAISERROR (N'Koi table database me nahi mili. Pehle table list check karo.', 16, 1);
    RETURN;
END

/* ---------------- 3. DRY RUN REPORT ---------------- */
IF OBJECT_ID('tempdb..#Report') IS NOT NULL DROP TABLE #Report;
CREATE TABLE #Report
(
    TableName         sysname      NOT NULL,
    OldConsumerId     varchar(50)  NOT NULL,
    NewSmartMeterSrNo varchar(50)  NOT NULL,
    NewConsumerId     varchar(50)  NOT NULL,
    OldRowExists      bit          NOT NULL,
    OldMeterMatches   bit          NOT NULL,
    NewRowExists      bit          NOT NULL,
    NewMeterMatches   bit          NOT NULL
);

DECLARE @TblTable sysname, @HasMeter bit, @Sql nvarchar(max);

DECLARE tblcur CURSOR LOCAL FAST_FORWARD FOR
    SELECT TableName, HasMeter FROM #Tables ORDER BY TableName;
OPEN tblcur;
FETCH NEXT FROM tblcur INTO @TblTable, @HasMeter;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @Sql = N'
    INSERT INTO #Report (TableName, OldConsumerId, NewSmartMeterSrNo, NewConsumerId,
                         OldRowExists, OldMeterMatches, NewRowExists, NewMeterMatches)
    SELECT @Tbl, m.OldConsumerId, m.NewSmartMeterSrNo, m.NewConsumerId,
           CASE WHEN EXISTS (SELECT 1 FROM dbo.' + QUOTENAME(@TblTable) + N' o
                              WHERE o.ConsumerId = m.OldConsumerId) THEN 1 ELSE 0 END,
           ' +
           CASE WHEN @HasMeter = 1
                THEN N'CASE WHEN EXISTS (SELECT 1 FROM dbo.' + QUOTENAME(@TblTable) + N' o
                                          WHERE o.ConsumerId = m.OldConsumerId
                                            AND o.NewSmartMeterSrNo = m.NewSmartMeterSrNo) THEN 1 ELSE 0 END'
                ELSE N'CONVERT(bit, 1)' END + N',
           CASE WHEN EXISTS (SELECT 1 FROM dbo.' + QUOTENAME(@TblTable) + N' n
                              WHERE n.ConsumerId = m.NewConsumerId) THEN 1 ELSE 0 END,
           ' +
           CASE WHEN @HasMeter = 1
                THEN N'CASE WHEN EXISTS (SELECT 1 FROM dbo.' + QUOTENAME(@TblTable) + N' n
                                          WHERE n.ConsumerId = m.NewConsumerId
                                            AND n.NewSmartMeterSrNo = m.NewSmartMeterSrNo) THEN 1 ELSE 0 END'
                ELSE N'CONVERT(bit, 1)' END + N'
    FROM #Map m;';

    EXEC sp_executesql @Sql, N'@Tbl sysname', @TblTable;

    FETCH NEXT FROM tblcur INTO @TblTable, @HasMeter;
END
CLOSE tblcur;
DEALLOCATE tblcur;

SELECT
    TableName,
    OldConsumerId,
    NewSmartMeterSrNo,
    NewConsumerId,
    OldRowExists,
    OldMeterMatches,
    NewRowExists,
    NewMeterMatches,
    CASE
        WHEN OldRowExists = 1 AND OldMeterMatches = 1 AND NewRowExists = 0
            THEN 'UPDATE  old -> new'
        WHEN TableName = 'FeederNewMeterDetails' AND OldRowExists = 1 AND OldMeterMatches = 1
             AND NewRowExists = 1 AND NewMeterMatches = 1
            THEN 'SKIP    (new id pe sahi meter wali row already hai)'
        WHEN OldRowExists = 1 AND OldMeterMatches = 1 AND NewRowExists = 1
            THEN 'CONFLICT (new id pe row padi hai -> @ReplaceExisting = 1)'
        WHEN OldRowExists = 1 AND OldMeterMatches = 0
            THEN 'SKIP    (old row ka meter match nahi karta)'
        WHEN OldRowExists = 0 AND NewRowExists = 1
            THEN 'SKIP    (old row hai hi nahi, new id pe row padi hai)'
        ELSE 'SKIP    (kahan row nahi mili)'
    END AS Action
FROM #Report
ORDER BY TableName, OldConsumerId;

/* ---------------- 4. APPLY ---------------- */
IF @Confirm = 0
BEGIN
    PRINT N'>>> DRY RUN : kuch change NAHI kiya. Report dekh kar @Confirm = 1 karo.';
END
ELSE
BEGIN
    DECLARE @RunTag datetime2 = SYSDATETIME();
    DECLARE @Del int, @Upd int;

    IF OBJECT_ID('tempdb..#ChangeLog') IS NOT NULL DROP TABLE #ChangeLog;
    CREATE TABLE #ChangeLog (TableName sysname, Deleted int, Updated int);

    BEGIN TRANSACTION;
    BEGIN TRY

        IF @Backup = 1 AND OBJECT_ID('dbo.FEEDER_CONSUMERID_FIX_BACKUP', 'U') IS NULL
            CREATE TABLE dbo.FEEDER_CONSUMERID_FIX_BACKUP
            (
                Id        int IDENTITY(1,1) NOT NULL
                    CONSTRAINT PK_FEEDER_CONSUMERID_FIX_BACKUP PRIMARY KEY,
                RunTag    datetime2   NOT NULL,
                TableName sysname     NOT NULL,
                RowJson   nvarchar(max) NULL
            );

        DECLARE applycur CURSOR LOCAL FAST_FORWARD FOR
            SELECT TableName, HasMeter FROM #Tables ORDER BY TableName;
        OPEN applycur;
        FETCH NEXT FROM applycur INTO @TblTable, @HasMeter;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            /* ---- 4a. backup ---- */
            IF @Backup = 1
            BEGIN
                SET @Sql = N'
                INSERT INTO dbo.FEEDER_CONSUMERID_FIX_BACKUP (RunTag, TableName, RowJson)
                SELECT @RunTag, @Tbl,
                       (SELECT * FROM dbo.' + QUOTENAME(@TblTable) + N' b
                        WHERE b.ConsumerId IN (SELECT OldConsumerId FROM #Map
                                               UNION
                                               SELECT NewConsumerId FROM #Map)
                        FOR JSON PATH)';
                EXEC sp_executesql @Sql, N'@RunTag datetime2, @Tbl sysname', @RunTag, @TblTable;
            END

            /* ---- 4b. delete stale row under new id + re-key old row ---- */
            SET @Sql = N'
            IF @ReplaceExisting = 1
            BEGIN
                DELETE t
                FROM dbo.' + QUOTENAME(@TblTable) + N' t
                JOIN #Map m ON t.ConsumerId = m.NewConsumerId
                WHERE ' +
                CASE WHEN @HasMeter = 1
                     THEN N'ISNULL(t.NewSmartMeterSrNo, '''') <> m.NewSmartMeterSrNo
                           AND EXISTS (SELECT 1 FROM dbo.' + QUOTENAME(@TblTable) + N' o
                                       WHERE o.ConsumerId = m.OldConsumerId
                                         AND o.NewSmartMeterSrNo = m.NewSmartMeterSrNo)'
                     ELSE N'EXISTS (SELECT 1 FROM dbo.' + QUOTENAME(@TblTable) + N' o
                                   WHERE o.ConsumerId = m.OldConsumerId)' END + N';
            END
            SET @Del = @@ROWCOUNT;

            UPDATE t
            SET ConsumerId = m.NewConsumerId
            FROM dbo.' + QUOTENAME(@TblTable) + N' t
            JOIN #Map m ON t.ConsumerId = m.OldConsumerId' +
                CASE WHEN @HasMeter = 1
                     THEN N' AND t.NewSmartMeterSrNo = m.NewSmartMeterSrNo'
                     ELSE N'' END + N'
            WHERE NOT EXISTS (SELECT 1 FROM dbo.' + QUOTENAME(@TblTable) + N' x
                              WHERE x.ConsumerId = m.NewConsumerId);
            SET @Upd = @@ROWCOUNT;';

            EXEC sp_executesql @Sql,
                 N'@ReplaceExisting bit, @Del int OUTPUT, @Upd int OUTPUT',
                 @ReplaceExisting, @Del OUTPUT, @Upd OUTPUT;

            INSERT INTO #ChangeLog (TableName, Deleted, Updated) VALUES (@TblTable, @Del, @Upd);

            FETCH NEXT FROM applycur INTO @TblTable, @HasMeter;
        END
        CLOSE applycur;
        DEALLOCATE applycur;

        COMMIT TRANSACTION;

        PRINT N'>>> APPLIED (transaction committed).';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        PRINT N'>>> FAILED, rollback ho gaya: ' + ERROR_MESSAGE();
        THROW;
    END CATCH

    SELECT TableName, Deleted, Updated FROM #ChangeLog ORDER BY TableName;
    SELECT SUM(Deleted) AS TotalDeleted, SUM(Updated) AS TotalUpdated FROM #ChangeLog;
END

/* ---------------- 5. VERIFICATION ---------------- */
/* (a) naye ConsumerId par har table me rows */
SELECT
    t.TableName,
    m.NewConsumerId,
    CASE t.TableName
        WHEN 'FeederRecivedConsumer' THEN (SELECT COUNT(*) FROM dbo.FeederRecivedConsumer x WHERE x.ConsumerId = m.NewConsumerId)
        WHEN 'FeederRecivedData'     THEN (SELECT COUNT(*) FROM dbo.FeederRecivedData     x WHERE x.ConsumerId = m.NewConsumerId)
        WHEN 'FeederRecivedMeter'    THEN (SELECT COUNT(*) FROM dbo.FeederRecivedMeter    x WHERE x.ConsumerId = m.NewConsumerId)
        WHEN 'FeederSurvey'          THEN (SELECT COUNT(*) FROM dbo.FeederSurvey          x WHERE x.ConsumerId = m.NewConsumerId)
        WHEN 'FeederMeter'           THEN (SELECT COUNT(*) FROM dbo.FeederMeter           x WHERE x.ConsumerId = m.NewConsumerId)
        WHEN 'FeederConsumer'        THEN (SELECT COUNT(*) FROM dbo.FeederConsumer        x WHERE x.ConsumerId = m.NewConsumerId)
        WHEN 'FeederNewMeterDetails' THEN (SELECT COUNT(*) FROM dbo.FeederNewMeterDetails x WHERE x.ConsumerId = m.NewConsumerId)
    END AS RowsUnderNewId
FROM #Tables t
CROSS JOIN #Map m
ORDER BY t.TableName, m.NewConsumerId;

/* (b) old ConsumerId kahin bacha to nahi */
SELECT 'FeederRecivedConsumer' AS TableName, ConsumerId FROM dbo.FeederRecivedConsumer WHERE ConsumerId IN (SELECT OldConsumerId FROM #Map)
UNION ALL SELECT 'FeederRecivedData',     ConsumerId FROM dbo.FeederRecivedData     WHERE ConsumerId IN (SELECT OldConsumerId FROM #Map)
UNION ALL SELECT 'FeederRecivedMeter',    ConsumerId FROM dbo.FeederRecivedMeter    WHERE ConsumerId IN (SELECT OldConsumerId FROM #Map)
UNION ALL SELECT 'FeederSurvey',          ConsumerId FROM dbo.FeederSurvey          WHERE ConsumerId IN (SELECT OldConsumerId FROM #Map)
UNION ALL SELECT 'FeederMeter',           ConsumerId FROM dbo.FeederMeter           WHERE ConsumerId IN (SELECT OldConsumerId FROM #Map)
UNION ALL SELECT 'FeederConsumer',        ConsumerId FROM dbo.FeederConsumer        WHERE ConsumerId IN (SELECT OldConsumerId FROM #Map)
UNION ALL SELECT 'FeederNewMeterDetails', ConsumerId FROM dbo.FeederNewMeterDetails WHERE ConsumerId IN (SELECT OldConsumerId FROM #Map);

/* (c) consumer -> meter pairing (New meter page) */
SELECT m.OldConsumerId, m.NewConsumerId, m.NewSmartMeterSrNo,
       f.NewSmartMeterSrNo AS MeterInFeederNewMeterDetails
FROM #Map m
LEFT JOIN dbo.FeederNewMeterDetails f ON f.ConsumerId = m.NewConsumerId
ORDER BY m.NewConsumerId;
