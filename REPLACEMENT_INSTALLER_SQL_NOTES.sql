-- ================================================================================
-- REPLACEMENT INSTALLER / CONTRACTOR FIX (30-Nov-2026)
-- --------------------------------------------------------------------------------
-- USER REQUIREMENT:
--   Meter replacement hone par ConsumerNewMeterDetails me NAYE meter ka
--   installer (UserID) update hona chahiye. InstallerName aur ContractorName
--   UI me isi UserID se derive hote hain:
--     InstallerName  = Users.FullName (CNMD.UserID se)
--     ContractorName = installer user ka CreatedBy (contractor)
--
-- IMPORTANT:
--   1. ReplacementMeter (history) me KOI CHANGE NAHI - jaisa copy hota hai waisa.
--   2. Purani rows ko backfill NAHI karna - old data as-it-is.
--   3. @UserID NULL aane par purana behaviour (COALESCE fallback) - backward safe.
--
-- HOW TO APPLY:
--   sqlcmd -S <server> -d StoreDB -U <user> -P <password> -C -i REPLACEMENT_INSTALLER_SQL_NOTES.sql -b
--   (Ya SSMS me poora script run karo)
-- ================================================================================

IF OBJECT_ID('dbo.UPDATE_REPLACEMENT_METER', 'P') IS NULL
BEGIN
    RAISERROR('dbo.UPDATE_REPLACEMENT_METER not found - run on correct database.', 16, 1);
    RETURN;
END
GO

CREATE OR ALTER PROCEDURE dbo.UPDATE_REPLACEMENT_METER
    @AREA_TYPE                              VARCHAR(25),
    @AREA_VALUE                             VARCHAR(50),    -- OLD meter no (jis ko replace karna hai)
    @NewAreaValue                           VARCHAR(50),    -- NEW smart meter no
    @NewInitialNetMeterImportReadingKWH     VARCHAR(25),
    @NewInitialNetMeterExportReadingKWH     VARCHAR(25),
    @NewInitialNetMeterImportReadingKVAH    VARCHAR(25),
    @NewInitialNetMeterExportReadingKVAH    VARCHAR(25),
    @OldInitialNetMeterImportReadingKWH     VARCHAR(25),
    @OldInitialNetMeterExportReadingKWH     VARCHAR(25),
    @OldInitialNetMeterImportReadingKVAH    VARCHAR(25),
    @OldInitialNetMeterExportReadingKVAH    VARCHAR(25),
    @OldMeterPhoto                          VARCHAR(255) = NULL,
    @NewMeterPhoto                          VARCHAR(255) = NULL,
    @UserID                                 INT = NULL      -- NEW: logged-in replacer (API token se)
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRAN;
        DECLARE @ConsumerId VARCHAR(50);
        -- 3-step fallback lookup: OLD meter no -> NewConsumerId -> ConsumerId
        SELECT @ConsumerId = ConsumerId
        FROM ConsumerNewMeterDetails
        WHERE NewSmartMeterSrNo = @AREA_VALUE;

        IF @ConsumerId IS NULL
        BEGIN
            SELECT @ConsumerId = ConsumerId
            FROM ConsumerNewMeterDetails
            WHERE NewConsumerId = @AREA_VALUE;
        END
        IF @ConsumerId IS NULL
        BEGIN
            SELECT @ConsumerId = ConsumerId
            FROM ConsumerNewMeterDetails
            WHERE ConsumerId = @AREA_VALUE;
        END
        IF @ConsumerId IS NULL
        BEGIN
            RAISERROR('Consumer not found',16,1);
            ROLLBACK;
            RETURN;
        END

        DECLARE @SurveyOldMeterNo VARCHAR(50);
        SELECT @SurveyOldMeterNo = MeterNo
        FROM ConsumerSurveyMeter
        WHERE ConsumerId = @ConsumerId;

        DECLARE @ConsumerNewMeterNo VARCHAR(50);
        SELECT @ConsumerNewMeterNo = NewSmartMeterSrNo
        FROM ConsumerNewMeterDetails
        WHERE ConsumerId = @ConsumerId;

        ------------------------------------------------------------
        -- 1) INSERT history row in ReplacementMeter (API values)
        --    NOTE: UserID yahan jaan-boojh kar source (purana installer) se
        --    copy hota hai - history snapshot as-it-is rahega.
        ------------------------------------------------------------
        INSERT INTO ReplacementMeter
        (
            ConsumerId,
            NewSmartMeterSrNo,
            BookNoOrSlipNo,
            DateOfInstallation,
            OldMeterReadingKwh,
            OldMeterReadingKvah,
            BalanceOfPrepaidMeter,
            ExistingReturnMeter,
            InitialReadingKwh,
            InitialReadingKvah,
            NewMeterPhoto,
            MeterPhotoWithConsumer,
            UserID,
            HesSend,
            NewConsumerId,
            OldMeterStatusAtInstallation,
            CtRatio,
            OldMeterPhotoWithCUMkvah,
            -- FIXED VALUES
            InitialNetMeterImportReading,
            InitialNetMeterExportReading,
            InitialNetMeterImportReadingKVAH,
            InitialNetMeterExportReadingKVAH,
            -- NEW COLUMNS (old meter readings - HES API se)
            OldInitialNetMeterImportReadingKWH,
            OldInitialNetMeterExportReadingKWH,
            OldInitialNetMeterImportReadingKVAH,
            OldInitialNetMeterExportReadingKVAH,
            -- OLD/NEW meter no explicitly store (grid ke liye)
            OldMeterNo,
            NewMeterNo,
            Remark,
            RemarkDescription,
            UpdatedAt,
            UpdatedBy,
            HesPushedBy,
            HesPushedAt,
            IsReplacementMeter,
            AreaType,
            CreatedAt
        )
        SELECT
            ConsumerId,
            @SurveyOldMeterNo,
            BookNoOrSlipNo,
            DateOfInstallation,
            @OldInitialNetMeterImportReadingKWH,        -- Old meter import KWH (HES se)
            @OldInitialNetMeterImportReadingKVAH,       -- Old meter import KVAH (HES se)
            BalanceOfPrepaidMeter,
            ExistingReturnMeter,
            @NewInitialNetMeterImportReadingKWH,        -- New meter initial KWH
            @NewInitialNetMeterImportReadingKVAH,       -- New meter initial KVAH
            @NewMeterPhoto,                             -- NEW photo param
            MeterPhotoWithConsumer,
            UserID,
            HesSend,
            NewConsumerId,
            OldMeterStatusAtInstallation,
            CtRatio,
            @OldMeterPhoto,                             -- NEW photo param (old meter photo)
            @NewInitialNetMeterImportReadingKWH,
            @NewInitialNetMeterExportReadingKWH,
            @NewInitialNetMeterImportReadingKVAH,
            @NewInitialNetMeterExportReadingKVAH,
            @OldInitialNetMeterImportReadingKWH,
            @OldInitialNetMeterExportReadingKWH,
            @OldInitialNetMeterImportReadingKVAH,
            @OldInitialNetMeterExportReadingKVAH,
            @AREA_VALUE,        -- OldMeterNo (jo replace hua)
            @NewAreaValue,      -- NewMeterNo (jo install hua)
            Remark,
            RemarkDescription,
            UpdatedAt,
            UpdatedBy,
            HesPushedBy,
            HesPushedAt,
            3,                  -- history row IsReplacementMeter = 3
            @AREA_TYPE,
            GETDATE()
        FROM ConsumerNewMeterDetails
        WHERE ConsumerId = @ConsumerId;

        ------------------------------------------------------------
        -- 2) Survey Update
        ------------------------------------------------------------
        UPDATE ConsumerSurveyMeter
        SET MeterNo = @ConsumerNewMeterNo
        WHERE ConsumerId = @ConsumerId;

        ------------------------------------------------------------
        -- 3) Main Table Update (NewConsumerMeter - readings + photos reflect)
        --    NEW: UserID = replacer (logged-in user) -> UI me InstallerName
        --    aur ContractorName (Users.CreatedBy) naye installer ke aa jayenge.
        --    Baaki fields (MeterMaker/SealNo/ICCID/SIM etc.) UNTOUCHED.
        ------------------------------------------------------------
        UPDATE ConsumerNewMeterDetails
        SET
            InitialReadingKwh  = @NewInitialNetMeterImportReadingKWH,
            InitialReadingKvah = @NewInitialNetMeterImportReadingKVAH,
            OldMeterReadingKwh  = @OldInitialNetMeterImportReadingKWH,
            OldMeterReadingKvah = @OldInitialNetMeterImportReadingKVAH,
            InitialNetMeterImportReading      = @NewInitialNetMeterImportReadingKWH,
            InitialNetMeterExportReading      = @NewInitialNetMeterExportReadingKWH,
            InitialNetMeterImportReadingKVAH  = @NewInitialNetMeterImportReadingKVAH,
            InitialNetMeterExportReadingKVAH  = @NewInitialNetMeterExportReadingKVAH,
            -- PHOTOS REFLECT IN MAIN TABLE (only overwrite jab value aaye)
            NewMeterPhoto            = COALESCE(NULLIF(@NewMeterPhoto,''), NewMeterPhoto),
            OldMeterPhotoWithCUMkvah = COALESCE(NULLIF(@OldMeterPhoto,''), OldMeterPhotoWithCUMkvah),
            UserID              = COALESCE(@UserID, UserID),   -- NEW: installer/contractor update
            IsReplacementMeter  = '3',
            UpdatedAt           = GETDATE(),
            DateOfInstallation  = GETDATE(),
            HesSend             = 'Not Updated'
        WHERE ConsumerId = @ConsumerId;

        ------------------------------------------------------------
        -- 4) Replace Meter (swap meter no)
        ------------------------------------------------------------
        UPDATE ConsumerNewMeterDetails
        SET
            NewSmartMeterSrNo = @NewAreaValue,
            IsReplacementMeter = 3
        WHERE ConsumerId = @ConsumerId;

        COMMIT;
    END TRY
    BEGIN CATCH
        ROLLBACK;
        THROW;
    END CATCH
END;
GO

-- ================================================================================
-- VERIFY (expected: 1 row, HasUserIDParam = 1)
-- ================================================================================
SELECT
    p.name              AS ProcName,
    CASE WHEN EXISTS (
        SELECT 1 FROM sys.parameters sp
        WHERE sp.object_id = p.object_id AND sp.name = '@UserID'
    ) THEN 1 ELSE 0 END AS HasUserIDParam,
    p.modify_date       AS LastModified
FROM sys.procedures p
WHERE p.name = 'UPDATE_REPLACEMENT_METER';
GO
