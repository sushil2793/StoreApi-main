/* =====================================================================================
   DELETE REASON FEATURE - SQL NOTES (idempotent, safe to re-run)
   -------------------------------------------------------------------------------------
   PURPOSE:
     Har delete (Store/DeleteData wala main flow - Consumer/DT/DTC/Feeder/HTC/Production/
     Users survey+meter screens) me user se "Reason" le kar BackupTable me store karna.

   DB CHANGES:
     [1] dbo.BackupTable me naya column: DeleteReason NVARCHAR(500) NULL
     [2] dbo.DELETE_DATA_WITH_BACKUP_MULTIPLE_TABLES proc me naya optional param:
         @Reason NVARCHAR(500) = NULL  (param END me hai - purane callers safe)
         INSERT me DeleteReason bhi jaata hai.

   DEPLOY ORDER (IMPORTANT):
     1) PEHLE ye SQL file prod StoreDB par run karo (USE [StoreDB] verify kar lena)
     2) API deploy: SmartMeterAdmin.ViewModel.dll, SmartMeterAdmin.Services.dll,
        SmartMeterAdmin.dll (appsettings skip)
     3) UI deploy: fresh prod build + dist copy (environment.prod.ts chhedna nahi)
     4) IIS app pool restart

   API FILES CHANGED:
     - SmartMeterAdmin.ViewModel/Store/DeleteRequest.cs            (+ Reason)
     - SmartMeterAdmin/Controllers/StoreController.cs              (pass Reason)
     - SmartMeterAdmin.Services/Store/IStore.cs                    (signature)
     - SmartMeterAdmin.Services/Store/StoreService.cs              (+ @Reason param)

   UI FILES CHANGED (D:\WFM software\StoreUI):
     - src/app/Service/common.service.ts                           (+ reason param)
     - src/app/Views/... (17 deleteSelectedRows components - reason textarea added)

   NOTE:
     - Reason API me optional hai (backward compatible); UI me required rakha gaya hai.
     - Ye sirf MAIN delete flow (BackupTable) cover karta hai. Master area delete
       (Zone/Circle/Division/Subdivision/Substation/Feeder/DT), new-meter-list /
       old-meter-list / customer-data / sim-data ke alag delete endpoints isme NAHI hain.
   ===================================================================================== */

USE [StoreDB];
GO

SET NOCOUNT ON;
GO

/* =====================================================================================
   STEP 1: BackupTable me DeleteReason column add (idempotent)
   ===================================================================================== */
IF COL_LENGTH('dbo.BackupTable', 'DeleteReason') IS NULL
BEGIN
    ALTER TABLE dbo.BackupTable ADD DeleteReason NVARCHAR(500) NULL;
    PRINT 'BackupTable.DeleteReason column ADDED';
END
ELSE
    PRINT 'BackupTable.DeleteReason column already exists - skipped';
GO

/* =====================================================================================
   STEP 2: Proc CREATE OR ALTER (naya optional @Reason param + insert me DeleteReason)
   ===================================================================================== */
CREATE OR ALTER PROCEDURE dbo.DELETE_DATA_WITH_BACKUP_MULTIPLE_TABLES
    @ActionType NVARCHAR(100),
    @KeyValues TVP_KeyValues READONLY,
    @DeletedBy NVARCHAR(255),
    @Reason NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @TableName1 NVARCHAR(100);
    DECLARE @TableName2 NVARCHAR(100);
    DECLARE @TableName3 NVARCHAR(100);
    DECLARE @FilterColumn NVARCHAR(50);
    DECLARE @Schema NVARCHAR(50) = 'dbo';
    DECLARE @HasColumn BIT;
    DECLARE @Query NVARCHAR(MAX);
    DECLARE @RawData NVARCHAR(MAX);
    DECLARE @CurrentTable NVARCHAR(100);
    DECLARE @i INT;
    DECLARE @KeyValue NVARCHAR(100);

    -- Map ActionType
    IF @ActionType = 'ConsumerSurvey'
    BEGIN
        SET @TableName1 = 'ConsumerSurvey';
        SET @TableName2 = 'ConsumerSurveyMeter';
        SET @TableName3 = NULL;
        SET @FilterColumn = 'ConsumerId';
    END
    ELSE IF @ActionType = 'DTSurvey'
    BEGIN
        SET @TableName1 = 'DTConsumer'
        SET @TableName2 = 'DTMeter'
        SET @TableName3 = 'DTSurvey'
        SET @FilterColumn = 'ConsumerId'
    END
    ELSE IF @ActionType = 'FeederSurvey'
    BEGIN
        SET @TableName1 = 'FeederConsumer'
        SET @TableName2 = 'FeederMeter'
        SET @TableName3 = 'FeederSurvey'
        SET @FilterColumn = 'ConsumerId'
    END
    ELSE IF @ActionType = 'DTCSurvey'
    BEGIN
        SET @TableName1 = 'DTCSurvey';
        SET @TableName2 = 'DTCSurveyMeter';
        SET @TableName3 = NULL;
        SET @FilterColumn = 'ConsumerId';
    END
    ELSE IF @ActionType = 'HTCSurvey'
    BEGIN
        SET @TableName1 = 'HTCSurvey';
        SET @TableName2 = 'HTCSurveyMeter';
        SET @TableName3 = NULL;
        SET @FilterColumn = 'ConsumerId';
    END
    ELSE IF @ActionType = 'ConsumerData'
    BEGIN
        SET @TableName1 = 'SurveyRecivedConsumer'
        SET @TableName2 = 'SurveyRecivedData'
        SET @TableName3 = 'SurveyRecivedMeter'
        SET @FilterColumn = 'ConsumerId'
    END
    ELSE IF @ActionType = 'DTData'
    BEGIN
        SET @TableName1 = 'DTRecivedConsumer'
        SET @TableName2 = 'DTRecivedSurvey'
        SET @TableName3 = 'DTRecivedMeter'
        SET @FilterColumn = 'ConsumerId'
    END
    ELSE IF @ActionType = 'FeederData'
    BEGIN
        SET @TableName1 = 'FeederRecivedConsumer'
        SET @TableName2 = 'FeederRecivedMeter'
        SET @TableName3 = 'FeederRecivedData'
        SET @FilterColumn = 'ConsumerId'
    END
    ELSE IF @ActionType = 'ConsumerMeter'
    BEGIN
        SET @TableName1 = 'ConsumerNewMeterDetails'
        SET @TableName2 = NULL
        SET @TableName3 = NULL
        SET @FilterColumn = 'ConsumerId'
    END
    ELSE IF @ActionType = 'DTMeter'
    BEGIN
        SET @TableName1 = 'DTNewMeterDetails'
        SET @TableName2 = NULL
        SET @TableName3 = NULL
        SET @FilterColumn = 'ConsumerId'
    END
    ELSE IF @ActionType = 'FeederMeter'
    BEGIN
        SET @TableName1 = 'FeederNewMeterDetails'
        SET @TableName2 = NULL
        SET @TableName3 = NULL
        SET @FilterColumn = 'ConsumerId'
    END
    ELSE IF @ActionType = 'DTCMeter'
    BEGIN
        SET @TableName1 = 'DTCNewMeterDetails';
        SET @TableName2 = NULL;
        SET @TableName3 = NULL;
        SET @FilterColumn = 'ConsumerId';
    END
    ELSE IF @ActionType = 'HTCMeter'
    BEGIN
        SET @TableName1 = 'HTCNewMeterDetails';
        SET @TableName2 = NULL;
        SET @TableName3 = NULL;
        SET @FilterColumn = 'ConsumerId';
    END
    ELSE IF @ActionType = 'Production'
    BEGIN
        SET @TableName1 = 'ProductionMeter';
        SET @TableName2 = NULL;
        SET @TableName3 = NULL;
        SET @FilterColumn = 'MeterNo';
    END
    ELSE IF @ActionType = 'Users'
    BEGIN
        SET @TableName1 = 'Users';
        SET @TableName2 = NULL;
        SET @TableName3 = NULL;
        SET @FilterColumn = 'UserId';
    END
    ELSE
    BEGIN
        RAISERROR('Invalid ActionType: %s', 16, 1, @ActionType);
        RETURN;
    END

    -- Loop through all KeyValues
    DECLARE key_cursor CURSOR FOR
    SELECT KeyValue FROM @KeyValues;

    OPEN key_cursor;
    FETCH NEXT FROM key_cursor INTO @KeyValue;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @i = 1;

        WHILE @i <= 3
        BEGIN
            SET @CurrentTable = CASE @i
                WHEN 1 THEN @TableName1
                WHEN 2 THEN @TableName2
                WHEN 3 THEN @TableName3
            END;

            IF @CurrentTable IS NOT NULL
            BEGIN
                -- Check if column exists
                SELECT @HasColumn = CASE WHEN EXISTS (
                    SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS
                    WHERE TABLE_SCHEMA = @Schema AND TABLE_NAME = @CurrentTable AND COLUMN_NAME = @FilterColumn
                ) THEN 1 ELSE 0 END;

                IF @HasColumn = 1
                BEGIN
                    SET @Query = '
                        SELECT @RawDataOut = (
                            SELECT * FROM ' + QUOTENAME(@Schema) + '.' + QUOTENAME(@CurrentTable) + '
                            WHERE ' + QUOTENAME(@FilterColumn) + ' = @Key
                            FOR JSON PATH
                        )';

                    EXEC sp_executesql @Query,
                        N'@RawDataOut NVARCHAR(MAX) OUTPUT, @Key NVARCHAR(100)',
                        @RawData OUTPUT, @KeyValue;

                    IF @RawData IS NOT NULL
                    BEGIN
                        INSERT INTO BackupTable (KeyType, KeyValue, RawData, CreateDate, DeletedBy, DeleteReason)
                        VALUES (@FilterColumn, @KeyValue, @RawData, GETDATE(), @DeletedBy, @Reason);

                        SET @Query = '
                            DELETE FROM ' + QUOTENAME(@Schema) + '.' + QUOTENAME(@CurrentTable) + '
                            WHERE ' + QUOTENAME(@FilterColumn) + ' = @Key';

                        EXEC sp_executesql @Query,
                            N'@Key NVARCHAR(100)',
                            @KeyValue;
                    END
                END
            END

            SET @i += 1;
        END

        FETCH NEXT FROM key_cursor INTO @KeyValue;
    END

    CLOSE key_cursor;
    DEALLOCATE key_cursor;
END
GO

/* =====================================================================================
   STEP 3: VERIFY (expected: 1 | 1 | 1)
   ===================================================================================== */
SELECT
    CASE WHEN COL_LENGTH('dbo.BackupTable', 'DeleteReason') IS NOT NULL THEN 1 ELSE 0 END AS BackupTableHasDeleteReason,
    CASE WHEN EXISTS (
        SELECT 1 FROM sys.parameters
        WHERE object_id = OBJECT_ID('dbo.DELETE_DATA_WITH_BACKUP_MULTIPLE_TABLES')
          AND name = '@Reason'
    ) THEN 1 ELSE 0 END AS ProcHasReasonParam,
    CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.DELETE_DATA_WITH_BACKUP_MULTIPLE_TABLES')) LIKE '%DeleteReason%'
        THEN 1 ELSE 0 END AS ProcInsertsReason;
GO

-- Recent deletes with reason (after deployment + testing)
SELECT TOP 20 Id, KeyType, KeyValue, DeletedBy, DeleteReason, CreateDate
FROM dbo.BackupTable
ORDER BY Id DESC;
GO

/* =====================================================================================
   ROLLBACK (EMERGENCY ONLY - tabhi chalao jab feature hatana ho)
   -------------------------------------------------------------------------------------
   -- Proc se @Reason/DeleteReason hata kar purana version restore karo, phir:
   -- IF COL_LENGTH('dbo.BackupTable', 'DeleteReason') IS NOT NULL
   --     ALTER TABLE dbo.BackupTable DROP COLUMN DeleteReason;
   ===================================================================================== */
