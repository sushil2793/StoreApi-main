/* =====================================================================
   NEW SERVICE CONNECTION  -  DATABASE SCRIPT (LOCAL + SERVER)
   ---------------------------------------------------------------------
   Ye script local StoreDB par already run ho chuka hai.
   Server par bhi RUN karne ke liye safe hai (idempotent hai).

   Content:
     [1] dbo.NewServiceConnectionRequest  (WFM data + MiStatus)
     [2] dbo.SAVE_NEW_SERVICE_CONNECTION_FROM_WFM  (WFM -> table upsert)
     [3] dbo.SAVE_NEW_SERVICE_CONNECTION_INSTALL   (install -> 6 tables)
     [4] Verification queries
     [5] Rollback (appendix)
   ===================================================================== */

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   [1] TABLE : dbo.NewServiceConnectionRequest
   ---------------------------------------------------------------------
   WFM getMeterReplacementData ke 29 columns 1:1 + install tracking.
   MiStatus: PENDING / INSTALLED / FAILED
   Sync kabhi MiStatus / Installed* columns ko overwrite nahi karta.
   ===================================================================== */
IF OBJECT_ID('dbo.NewServiceConnectionRequest', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.NewServiceConnectionRequest
    (
        Id                     INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_NewServiceConnectionRequest PRIMARY KEY,
        WfmTransactionId       varchar(50)  NULL,   -- Meter Replacement Transaction ID
        BillingReplacementId   varchar(50)  NULL,   -- Billing Initiated Replacement ID
        RequestId              varchar(50)  NULL,   -- Request ID
        AccountId              varchar(50)  NOT NULL, -- Account ID
        OldMeterSrNo           varchar(50)  NULL,   -- Old Meter Srno
        NewMeterSrNo           varchar(50)  NULL,   -- New Meter Srno
        MeterType              varchar(50)  NULL,   -- Meter Type
        MeterMake              varchar(100) NULL,   -- Meter Make
        MeterInstallDate       varchar(50)  NULL,   -- Meter Install Date (as-is)
        Latitude               varchar(50)  NULL,   -- Latitude
        Longitude              varchar(50)  NULL,   -- Longitude
        OldMeterType           varchar(50)  NULL,   -- Old Meter Type
        OldMeterMake           varchar(100) NULL,   -- Old Meter Make
        ReplaceReason          varchar(255) NULL,   -- Replace Reason
        ReplacementCode        varchar(20)  NULL,   -- Replacement Code
        ConsumerName           varchar(255) NULL,   -- Consumer Name
        ConsumerAddress        varchar(500) NULL,   -- Consumer Address
        District               varchar(100) NULL,   -- District
        Zone                   varchar(255) NULL,   -- Zone
        CircleWise             varchar(255) NULL,   -- Circle Wise
        Division               varchar(255) NULL,   -- Division
        Subdivision            varchar(255) NULL,   -- Subdivision
        Substation             varchar(255) NULL,   -- Substation
        SubstationCode         varchar(50)  NULL,   -- Substation Code
        DTFeeder               varchar(255) NULL,   -- DT Feeder
        DTFeederCode           varchar(50)  NULL,   -- DT Feeder Code
        DTName                 varchar(255) NULL,   -- DT Name
        DTCode                 varchar(50)  NULL,   -- DT Code
        WfmCreatedAt           datetime     NULL,   -- Created At
        -- install tracking
        MiStatus               varchar(20)  NOT NULL
            CONSTRAINT DF_NSC_MiStatus DEFAULT ('PENDING'),
        InstalledMeterSrNo     varchar(50)  NULL,
        InstalledAt            datetime     NULL,
        InstalledBy            int          NULL,
        InstallRemarks         varchar(500) NULL,
        RawJson                nvarchar(max) NULL,
        SyncedAt               datetime     NOT NULL
            CONSTRAINT DF_NSC_SyncedAt DEFAULT (GETDATE())
    );

    CREATE UNIQUE INDEX UX_NSC_Account_Transaction
        ON dbo.NewServiceConnectionRequest (AccountId, WfmTransactionId)
        WHERE WfmTransactionId IS NOT NULL AND WfmTransactionId <> '';

    CREATE INDEX IX_NSC_AccountId ON dbo.NewServiceConnectionRequest (AccountId);
    CREATE INDEX IX_NSC_MiStatus  ON dbo.NewServiceConnectionRequest (MiStatus);
END
GO

/* =====================================================================
   [2] SYNC : WFM JSON  ->  dbo.NewServiceConnectionRequest
   ---------------------------------------------------------------------
   @Json = JSON array, har object me table ke column names ke saath
           values hote hain (API service banata hai).
   Matching key : AccountId + WfmTransactionId
                  (transaction id blank ho to AccountId + RequestId)
   MiStatus / Installed* ko sync touch nahi karta.
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.SAVE_NEW_SERVICE_CONNECTION_FROM_WFM
    @Json nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Result TABLE (ActionName varchar(10));

    ;WITH src AS
    (
        SELECT
            NULLIF(LTRIM(RTRIM(j.WfmTransactionId)), '')    AS WfmTransactionId,
            NULLIF(LTRIM(RTRIM(j.BillingReplacementId)), '') AS BillingReplacementId,
            NULLIF(LTRIM(RTRIM(j.RequestId)), '')           AS RequestId,
            NULLIF(LTRIM(RTRIM(j.AccountId)), '')           AS AccountId,
            NULLIF(LTRIM(RTRIM(j.OldMeterSrNo)), '')        AS OldMeterSrNo,
            NULLIF(LTRIM(RTRIM(j.NewMeterSrNo)), '')        AS NewMeterSrNo,
            NULLIF(LTRIM(RTRIM(j.MeterType)), '')           AS MeterType,
            NULLIF(LTRIM(RTRIM(j.MeterMake)), '')           AS MeterMake,
            NULLIF(LTRIM(RTRIM(j.MeterInstallDate)), '')    AS MeterInstallDate,
            NULLIF(LTRIM(RTRIM(j.Latitude)), '')            AS Latitude,
            NULLIF(LTRIM(RTRIM(j.Longitude)), '')           AS Longitude,
            NULLIF(LTRIM(RTRIM(j.OldMeterType)), '')        AS OldMeterType,
            NULLIF(LTRIM(RTRIM(j.OldMeterMake)), '')        AS OldMeterMake,
            NULLIF(LTRIM(RTRIM(j.ReplaceReason)), '')       AS ReplaceReason,
            NULLIF(LTRIM(RTRIM(j.ReplacementCode)), '')     AS ReplacementCode,
            NULLIF(LTRIM(RTRIM(j.ConsumerName)), '')        AS ConsumerName,
            NULLIF(LTRIM(RTRIM(j.ConsumerAddress)), '')     AS ConsumerAddress,
            NULLIF(LTRIM(RTRIM(j.District)), '')            AS District,
            NULLIF(LTRIM(RTRIM(j.Zone)), '')                AS Zone,
            NULLIF(LTRIM(RTRIM(j.CircleWise)), '')          AS CircleWise,
            NULLIF(LTRIM(RTRIM(j.Division)), '')            AS Division,
            NULLIF(LTRIM(RTRIM(j.Subdivision)), '')         AS Subdivision,
            NULLIF(LTRIM(RTRIM(j.Substation)), '')          AS Substation,
            NULLIF(LTRIM(RTRIM(j.SubstationCode)), '')      AS SubstationCode,
            NULLIF(LTRIM(RTRIM(j.DTFeeder)), '')            AS DTFeeder,
            NULLIF(LTRIM(RTRIM(j.DTFeederCode)), '')        AS DTFeederCode,
            NULLIF(LTRIM(RTRIM(j.DTName)), '')              AS DTName,
            NULLIF(LTRIM(RTRIM(j.DTCode)), '')              AS DTCode,
            CAST(TRY_CONVERT(datetimeoffset, NULLIF(LTRIM(RTRIM(j.WfmCreatedAt)), '')) AS datetime) AS WfmCreatedAt,
            j.RawJson
        FROM OPENJSON(@Json) WITH
        (
            WfmTransactionId     varchar(50)   '$.WfmTransactionId',
            BillingReplacementId varchar(50)   '$.BillingReplacementId',
            RequestId            varchar(50)   '$.RequestId',
            AccountId            varchar(50)   '$.AccountId',
            OldMeterSrNo         varchar(50)   '$.OldMeterSrNo',
            NewMeterSrNo         varchar(50)   '$.NewMeterSrNo',
            MeterType            varchar(50)   '$.MeterType',
            MeterMake            varchar(100)  '$.MeterMake',
            MeterInstallDate     varchar(50)   '$.MeterInstallDate',
            Latitude             varchar(50)   '$.Latitude',
            Longitude            varchar(50)   '$.Longitude',
            OldMeterType         varchar(50)   '$.OldMeterType',
            OldMeterMake         varchar(100)  '$.OldMeterMake',
            ReplaceReason        varchar(255)  '$.ReplaceReason',
            ReplacementCode      varchar(20)   '$.ReplacementCode',
            ConsumerName         varchar(255)  '$.ConsumerName',
            ConsumerAddress      varchar(500)  '$.ConsumerAddress',
            District             varchar(100)  '$.District',
            Zone                 varchar(255)  '$.Zone',
            CircleWise           varchar(255)  '$.CircleWise',
            Division             varchar(255)  '$.Division',
            Subdivision          varchar(255)  '$.Subdivision',
            Substation           varchar(255)  '$.Substation',
            SubstationCode       varchar(50)   '$.SubstationCode',
            DTFeeder             varchar(255)  '$.DTFeeder',
            DTFeederCode         varchar(50)   '$.DTFeederCode',
            DTName               varchar(255)  '$.DTName',
            DTCode               varchar(50)   '$.DTCode',
            WfmCreatedAt         varchar(50)   '$.WfmCreatedAt',
            RawJson              nvarchar(max) '$.RawJson'
        ) j
        WHERE NULLIF(LTRIM(RTRIM(j.AccountId)), '') IS NOT NULL
    )
    MERGE dbo.NewServiceConnectionRequest AS t
    USING src AS s
       ON t.AccountId = s.AccountId
      AND (
            (s.WfmTransactionId IS NOT NULL AND t.WfmTransactionId = s.WfmTransactionId)
         OR (s.WfmTransactionId IS NULL AND t.WfmTransactionId IS NULL
             AND ISNULL(t.RequestId, '') = ISNULL(s.RequestId, ''))
          )
    WHEN MATCHED THEN
        UPDATE SET
            t.BillingReplacementId = s.BillingReplacementId,
            t.RequestId            = s.RequestId,
            t.OldMeterSrNo         = s.OldMeterSrNo,
            t.NewMeterSrNo         = s.NewMeterSrNo,
            t.MeterType            = s.MeterType,
            t.MeterMake            = s.MeterMake,
            t.MeterInstallDate     = s.MeterInstallDate,
            t.Latitude             = COALESCE(s.Latitude, t.Latitude),
            t.Longitude            = COALESCE(s.Longitude, t.Longitude),
            t.OldMeterType         = s.OldMeterType,
            t.OldMeterMake         = s.OldMeterMake,
            t.ReplaceReason        = s.ReplaceReason,
            t.ReplacementCode      = s.ReplacementCode,
            t.ConsumerName         = s.ConsumerName,
            t.ConsumerAddress      = s.ConsumerAddress,
            t.District             = s.District,
            t.Zone                 = s.Zone,
            t.CircleWise           = s.CircleWise,
            t.Division             = s.Division,
            t.Subdivision          = s.Subdivision,
            t.Substation           = s.Substation,
            t.SubstationCode       = s.SubstationCode,
            t.DTFeeder             = s.DTFeeder,
            t.DTFeederCode         = s.DTFeederCode,
            t.DTName               = s.DTName,
            t.DTCode               = s.DTCode,
            t.WfmCreatedAt         = s.WfmCreatedAt,
            t.RawJson              = s.RawJson,
            t.SyncedAt             = GETDATE()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (WfmTransactionId, BillingReplacementId, RequestId, AccountId,
                OldMeterSrNo, NewMeterSrNo, MeterType, MeterMake, MeterInstallDate,
                Latitude, Longitude, OldMeterType, OldMeterMake, ReplaceReason,
                ReplacementCode, ConsumerName, ConsumerAddress, District, Zone,
                CircleWise, Division, Subdivision, Substation, SubstationCode,
                DTFeeder, DTFeederCode, DTName, DTCode, WfmCreatedAt, RawJson)
        VALUES (s.WfmTransactionId, s.BillingReplacementId, s.RequestId, s.AccountId,
                s.OldMeterSrNo, s.NewMeterSrNo, s.MeterType, s.MeterMake, s.MeterInstallDate,
                s.Latitude, s.Longitude, s.OldMeterType, s.OldMeterMake, s.ReplaceReason,
                s.ReplacementCode, s.ConsumerName, s.ConsumerAddress, s.District, s.Zone,
                s.CircleWise, s.Division, s.Subdivision, s.Substation, s.SubstationCode,
                s.DTFeeder, s.DTFeederCode, s.DTName, s.DTCode, s.WfmCreatedAt, s.RawJson)
    OUTPUT $action INTO @Result (ActionName);

    SELECT
        SUM(CASE WHEN ActionName = 'INSERT' THEN 1 ELSE 0 END) AS Inserted,
        SUM(CASE WHEN ActionName = 'UPDATE' THEN 1 ELSE 0 END) AS Updated
    FROM @Result;
END
GO

/* =====================================================================
   [3] INSTALL : ek hi transaction me 6 tables fill karta hai
   ---------------------------------------------------------------------
   1) SurveyRecivedConsumer / SurveyRecivedData / SurveyRecivedMeter
   2) dbo.SaveSurveyDetails            (ConsumerSurvey + ConsumerSurveyMeter)
   3) ConsumerSurvey.DateOfSurvey      = installation date
   4) dbo.SaveConsumerNewMeterDetails  (ConsumerNewMeterDetails, IsReplacementMeter=4)
   5) NewServiceConnectionRequest.MiStatus = INSTALLED

   Purane dono procs bilkul untouched hain - yahi wrapper unhe call karta hai.
   Old meter ki koi detail insert nahi hoti (new connection):
     - SurveyRecivedMeter.MeterNo / CorrectMeterNo / MeterType = NULL
     - SaveSurveyDetails @MeterNo / @CorrectMeterNo / @MeterType = NULL
       (ConsumerSurveyMeter.MeterNo + MeterType blank)
     - SaveConsumerNewMeterDetails @ExistingReturnMeter = NULL (existing behaviour)
     - InitialNetMeterExportReadingKVAH wrapper apni taraf se UPDATE karta hai
       (purana proc is param ko support hi nahi karta)
   Return : single row single column Message
            'INSTALLED' | 'ALREADY INSTALLED' | error text
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.SAVE_NEW_SERVICE_CONNECTION_INSTALL
    @AccountId                  varchar(50),
    @NewMeterSrNo               varchar(50),
    @InstallDate                datetime      = NULL,
    @UserId                     int,
    @RoleType                   varchar(25)   = NULL,
    @SurveyAgency               varchar(255)  = NULL,
    @InitialReadingKwh          varchar(10)   = NULL,
    @InitialReadingKvah         varchar(10)   = NULL,
    @NewMeterPhoto              varchar(250)  = NULL,
    @MeterPhotoWithConsumer     varchar(250)  = NULL,
    @BookNoOrSlipNo             varchar(50)   = NULL,
    @CtRatio                    varchar(10)   = NULL,
    @InitialNetMeterImportReading varchar(250) = NULL,
    @InitialNetMeterExportReading varchar(250) = NULL,
    @InitialNetMeterExportReadingKVAH varchar(250) = NULL,
    @TarrifName                 varchar(255)  = NULL,
    @SanctionLoad               varchar(255)  = NULL,
    @ConsumerMobileNo           varchar(255)  = NULL,
    @IdentityType               varchar(255)  = NULL,
    @AadharNo                   varchar(255)  = NULL,
    @ConsumerRelativeName       varchar(255)  = NULL,
    @ConsumerResponse           varchar(255)  = NULL,
    @MeterMake                  varchar(255)  = NULL,
    @MeterType                  varchar(255)  = NULL,
    @MeterLocation              varchar(255)  = NULL,
    @MeterBoxStatus             varchar(255)  = NULL,
    @MeterStatus                varchar(255)  = NULL,
    @MeterSealStatus            varchar(255)  = NULL,
    @MeterBoxSealNo             varchar(30)   = NULL,
    @MeterTerminalSealNo        varchar(30)   = NULL,
    @MeterReading               varchar(255)  = NULL,
    @GPRSSignalStrengthAirtel   varchar(255)  = NULL,
    @GPRSSignalStrengthJio      varchar(255)  = NULL,
    @MeterMode                  varchar(255)  = NULL,
    @NetMeterImportReading      varchar(255)  = NULL,
    @NetMeterExportReading      varchar(255)  = NULL,
    /* UI ke master hierarchy dropdowns (khaali ho to WFM request ki value) */
    @FormZone                   varchar(255)  = NULL,
    @FormCircleWise             varchar(255)  = NULL,
    @FormDivision               varchar(255)  = NULL,
    @FormSubdivision            varchar(255)  = NULL,
    @FormSubstation             varchar(255)  = NULL,
    @FormDTFeeder               varchar(255)  = NULL,
    @FormDTName                 varchar(255)  = NULL,
    @FormLatitude               varchar(50)   = NULL,
    @FormLongitude              varchar(50)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @InstallDate = ISNULL(@InstallDate, GETDATE());

    DECLARE @Msg varchar(500) = NULL;
    DECLARE @NscId int = NULL;
    DECLARE @MiStatus varchar(20) = NULL;
    DECLARE @Zone varchar(255), @CircleWise varchar(255), @Division varchar(255),
            @Subdivision varchar(255), @Substation varchar(255), @SubstationCode varchar(255),
            @DTFeeder varchar(255), @DTFeederCode varchar(255), @DTName varchar(255),
            @DTCode varchar(255), @ConsumerName varchar(255), @ConsumerAddress varchar(500),
            @District varchar(255), @WfmLatitude varchar(50), @WfmLongitude varchar(50),
            @WfmMeterType varchar(50), @WfmMeterMake varchar(100), @SaveUserId int = NULL;

    IF NULLIF(LTRIM(RTRIM(@AccountId)), '') IS NULL OR NULLIF(LTRIM(RTRIM(@NewMeterSrNo)), '') IS NULL
    BEGIN
        SELECT 'PLEASE ENTER VALID METER NO.' AS Message;
        RETURN;
    END

    SELECT TOP (1)
        @NscId = Id, @MiStatus = MiStatus,
        @Zone = Zone, @CircleWise = CircleWise, @Division = Division,
        @Subdivision = Subdivision, @Substation = Substation, @SubstationCode = SubstationCode,
        @DTFeeder = DTFeeder, @DTFeederCode = DTFeederCode, @DTName = DTName, @DTCode = DTCode,
        @ConsumerName = ConsumerName, @ConsumerAddress = ConsumerAddress, @District = District,
        @WfmLatitude = Latitude, @WfmLongitude = Longitude,
        @WfmMeterType = MeterType, @WfmMeterMake = MeterMake
    FROM dbo.NewServiceConnectionRequest
    WHERE AccountId = @AccountId
    ORDER BY CASE WHEN MiStatus = 'PENDING' THEN 0 ELSE 1 END, Id DESC;

    IF @NscId IS NULL
    BEGIN
        SELECT 'NEW SERVICE CONNECTION ACCOUNT NOT FOUND' AS Message;
        RETURN;
    END

    /* UI dropdowns se aayi hierarchy WFM value par override karti hai */
    SET @Zone        = COALESCE(NULLIF(LTRIM(RTRIM(@FormZone)), ''), @Zone);
    SET @CircleWise  = COALESCE(NULLIF(LTRIM(RTRIM(@FormCircleWise)), ''), @CircleWise);
    SET @Division    = COALESCE(NULLIF(LTRIM(RTRIM(@FormDivision)), ''), @Division);
    SET @Subdivision = COALESCE(NULLIF(LTRIM(RTRIM(@FormSubdivision)), ''), @Subdivision);
    SET @Substation  = COALESCE(NULLIF(LTRIM(RTRIM(@FormSubstation)), ''), @Substation);
    SET @DTFeeder    = COALESCE(NULLIF(LTRIM(RTRIM(@FormDTFeeder)), ''), @DTFeeder);
    SET @DTName      = COALESCE(NULLIF(LTRIM(RTRIM(@FormDTName)), ''), @DTName);
    SET @WfmLatitude  = COALESCE(NULLIF(LTRIM(RTRIM(@FormLatitude)), ''), @WfmLatitude);
    SET @WfmLongitude = COALESCE(NULLIF(LTRIM(RTRIM(@FormLongitude)), ''), @WfmLongitude);

    IF @MiStatus = 'INSTALLED'
    BEGIN
        SELECT 'ALREADY INSTALLED' AS Message;
        RETURN;
    END

    DECLARE @MsgTable TABLE (Message varchar(500));

    /* EXEC parameter list me expression allowed nahi hota -> pre-compute */
    DECLARE @SanctionLoadVal varchar(255) = ISNULL(@SanctionLoad, '');
    DECLARE @LatitudeVal varchar(255)     = ISNULL(NULLIF(@WfmLatitude, ''), '0');
    DECLARE @LongitudeVal varchar(255)    = ISNULL(NULLIF(@WfmLongitude, ''), '0');
    DECLARE @MeterMakeVal varchar(255)    = ISNULL(@MeterMake, @WfmMeterMake);
    DECLARE @SurveyAgencyVal varchar(255) = ISNULL(@SurveyAgency, 'WFM');
    DECLARE @InitialKwhVal varchar(10)    = ISNULL(@InitialReadingKwh, '0');
    DECLARE @InitialKvahVal varchar(10)   = ISNULL(@InitialReadingKvah, '0');

    BEGIN TRY
        BEGIN TRANSACTION;

        /* ---------- SurveyRecived* (3 tables) ---------- */
        IF NOT EXISTS (SELECT 1 FROM dbo.SurveyRecivedData WHERE ConsumerId = @AccountId)
            INSERT INTO dbo.SurveyRecivedData (ConsumerId, Latitude, Longitude, NewConsumerId, RecivedFrom)
            VALUES (@AccountId, ISNULL(NULLIF(@WfmLatitude, ''), '0'),
                    ISNULL(NULLIF(@WfmLongitude, ''), '0'), @AccountId, 'WFM');

        IF NOT EXISTS (SELECT 1 FROM dbo.SurveyRecivedConsumer WHERE ConsumerId = @AccountId)
            INSERT INTO dbo.SurveyRecivedConsumer
                (ConsumerId, Zone, CircleWise, Division, Subdivision, Substation, SubstationCode,
                 DTFeeder, DTFeederCode, DTName, DTCode, ConsumerName, ConsumerResponse,
                 ConsumerRelativeName, IdentityType, AadharNo, ConsumerMobileNo,
                 ConsumerAddress, CorrectConsumerAddress, District)
            VALUES
                (@AccountId, @Zone, @CircleWise, @Division, @Subdivision, @Substation, @SubstationCode,
                 @DTFeeder, @DTFeederCode, @DTName, @DTCode, @ConsumerName, @ConsumerResponse,
                 @ConsumerRelativeName, @IdentityType, @AadharNo, @ConsumerMobileNo,
                 @ConsumerAddress, @ConsumerAddress, @District);

        IF NOT EXISTS (SELECT 1 FROM dbo.SurveyRecivedMeter WHERE ConsumerId = @AccountId)
            INSERT INTO dbo.SurveyRecivedMeter
                (ConsumerId, TarrifName, SanctionLoad, MeterdConsumer, ConnectionStatus,
                 MeterMake, MeterNo, CorrectMeterNo, MeterBoxStatus, MeterStatus, MeterSealStatus,
                 MeterType, MeterLocation, MeterPhotoUrl, MeterReading,
                 GPRSSignalstrengthAirtel, GPRSSignalStrengthJio, MeterBoxSealNo,
                 MeterTerminalSealNo, MeterMode)
            VALUES
                (@AccountId, @TarrifName, ISNULL(@SanctionLoad, ''), 'Yes', 'New Connection',
                 ISNULL(@MeterMake, @WfmMeterMake), NULL, NULL,
                 @MeterBoxStatus, @MeterStatus, @MeterSealStatus,
                 NULL, @MeterLocation, @NewMeterPhoto, @MeterReading,
                 @GPRSSignalStrengthAirtel, @GPRSSignalStrengthJio, @MeterBoxSealNo,
                 @MeterTerminalSealNo, @MeterMode);

        /* ---------- ConsumerSurvey + ConsumerSurveyMeter (purana proc) ---------- */
        DELETE FROM @MsgTable;

        INSERT INTO @MsgTable (Message)
        EXEC dbo.SaveSurveyDetails
            @ConsumerId = @AccountId,
            @Zone = @Zone,
            @CircleWise = @CircleWise,
            @Division = @Division,
            @Subdivision = @Subdivision,
            @Substation = @Substation,
            @SubstationCode = @SubstationCode,
            @DTFeeder = @DTFeeder,
            @DTFeederCode = @DTFeederCode,
            @DTName = @DTName,
            @DTCode = @DTCode,
            @ConsumerName = @ConsumerName,
            @ConsumerResponse = @ConsumerResponse,
            @ConsumerRelativeName = @ConsumerRelativeName,
            @IdentityType = @IdentityType,
            @AadharNo = @AadharNo,
            @ConsumerMobileNo = @ConsumerMobileNo,
            @ConsumerAddress = @ConsumerAddress,
            @CorrectConsumerAddress = @ConsumerAddress,
            @District = @District,
            @TarrifName = @TarrifName,
            @SanctionLoad = @SanctionLoadVal,
            @MeterdConsumer = 'Yes',
            @ConnectionStatus = 'New Connection',
            @MeterMake = @MeterMakeVal,
            @MeterNo = NULL,
            @CorrectMeterNo = NULL,
            @MeterBoxStatus = @MeterBoxStatus,
            @MeterStatus = @MeterStatus,
            @MeterSealStatus = @MeterSealStatus,
            @MeterType = NULL,
            @MeterLocation = @MeterLocation,
            @MeterPhotoUrl = @NewMeterPhoto,
            @MeterPhotoUrlKVAH = NULL,
            @MeterReading = @MeterReading,
            @GPRSSignalStrengthAirtel = @GPRSSignalStrengthAirtel,
            @GPRSSignalStrengthJio = @GPRSSignalStrengthJio,
            @Latitude = @LatitudeVal,
            @Longitude = @LongitudeVal,
            @MeterBoxSealNo = @MeterBoxSealNo,
            @MeterTerminalSealNo = @MeterTerminalSealNo,
            @SurveyAgency = @SurveyAgencyVal,
            @MeterMode = @MeterMode,
            @NetMeterImportReading = @NetMeterImportReading,
            @NetMeterExportReading = @NetMeterExportReading,
            @UserId = @UserId,
            @Action = 'INSERT';

        SELECT TOP (1) @Msg = Message FROM @MsgTable WHERE ISNULL(Message, '') <> '';

        IF @Msg IS NOT NULL AND @Msg <> 'CONSUMER ALREADY SURVEYED'
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            UPDATE dbo.NewServiceConnectionRequest
                SET MiStatus = 'FAILED', InstallRemarks = @Msg, InstalledAt = NULL, InstalledBy = NULL
                WHERE Id = @NscId;
            SELECT @Msg AS Message;
            RETURN;
        END

        /* ---------- DateOfSurvey = installation date ---------- */
        UPDATE dbo.ConsumerSurvey
            SET DateOfSurvey = CONVERT(varchar(20), @InstallDate, 100)
            WHERE ConsumerId = @AccountId AND DateOfSurvey IS NULL;

        /* Superadmin/Admin: meter ka contractor id use karo taaki purana proc ka contractor check pass ho */
        SET @SaveUserId = @UserId;
        IF @RoleType IN ('Superadmin', 'Admin')
        BEGIN
            SELECT @SaveUserId = ISNULL((SELECT TOP (1) ContractorId FROM dbo.ProductionMeter WITH(NOLOCK) WHERE MeterNo = @NewMeterSrNo), @UserId);
            IF @SaveUserId IS NULL SET @SaveUserId = @UserId;
        END
        /* ---------- ConsumerNewMeterDetails (purana proc) ---------- */
        SET @Msg = NULL;
        DELETE FROM @MsgTable;

        INSERT INTO @MsgTable (Message)
        EXEC dbo.SaveConsumerNewMeterDetails
            @ConsumerId = @AccountId,
            @BookNoOrSlipNo = @BookNoOrSlipNo,
            @OldMeterReadingKwh = NULL,
            @OldMeterReadingKvah = NULL,
            @BalanceOfPrepaidMeter = NULL,
            @ExistingReturnMeter = NULL,
            @NewSmartMeterSrNo = @NewMeterSrNo,
            @InitialReadingKwh = @InitialKwhVal,
            @InitialReadingKvah = @InitialKvahVal,
            @NewMeterPhoto = @NewMeterPhoto,
            @MeterPhotoWithConsumer = @MeterPhotoWithConsumer,
            @UserId = @SaveUserId,
            @OldMeterStatusAtInstallation = 'New Connection',
            @CtRatio = @CtRatio,
            @OldMeterPhotoWithCUMkvah = NULL,
            @InitialNetMeterImportReading = @InitialNetMeterImportReading,
            @InitialNetMeterExportReading = @InitialNetMeterExportReading,
            @Action = 'INSERT',
            @ROLE_TYPE = @RoleType;

        SELECT TOP (1) @Msg = Message FROM @MsgTable WHERE ISNULL(Message, '') <> '';

        IF @Msg IS NOT NULL
        BEGIN
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            UPDATE dbo.NewServiceConnectionRequest
                SET MiStatus = 'FAILED', InstallRemarks = @Msg, InstalledAt = NULL, InstalledBy = NULL
                WHERE Id = @NscId;
            SELECT @Msg AS Message;
            RETURN;
        END

        /* ---------- Export KVAH reading (purana proc support nahi karta - wrapper set karta hai) ---------- */
        IF NULLIF(LTRIM(RTRIM(ISNULL(@InitialNetMeterExportReadingKVAH, ''))), '') IS NOT NULL
            UPDATE dbo.ConsumerNewMeterDetails
                SET InitialNetMeterExportReadingKVAH = @InitialNetMeterExportReadingKVAH
            WHERE ConsumerId = @AccountId;

        /* ---------- mark installed ---------- */
        UPDATE dbo.NewServiceConnectionRequest
            SET MiStatus = 'INSTALLED',
                InstalledMeterSrNo = @NewMeterSrNo,
                InstalledAt = @InstallDate,
                InstalledBy = @UserId,
                InstallRemarks = NULL
            WHERE Id = @NscId;

        COMMIT TRANSACTION;

        SELECT 'INSTALLED' AS Message;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        SET @Msg = ERROR_MESSAGE();

        UPDATE dbo.NewServiceConnectionRequest
            SET MiStatus = 'FAILED', InstallRemarks = LEFT(@Msg, 500)
            WHERE Id = @NscId;

        SELECT @Msg AS Message;
    END CATCH
END
GO

/* =====================================================================
   [4] VERIFICATION (server par run ke baad check karne ke liye)
   =====================================================================
SELECT COUNT(*) AS Total FROM dbo.NewServiceConnectionRequest;
SELECT MiStatus, COUNT(*) AS Total FROM dbo.NewServiceConnectionRequest GROUP BY MiStatus;
SELECT TOP (20) AccountId, RequestId, ConsumerName, Zone, CircleWise, Division,
       Subdivision, MiStatus, InstalledMeterSrNo, InstalledAt, InstallRemarks
FROM dbo.NewServiceConnectionRequest ORDER BY Id DESC;

   [5] ROLLBACK (appendix) - sirf zarurat padne par, dhyan se
   ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS dbo.SAVE_NEW_SERVICE_CONNECTION_INSTALL;
DROP PROCEDURE IF EXISTS dbo.SAVE_NEW_SERVICE_CONNECTION_FROM_WFM;
DROP TABLE IF EXISTS dbo.NewServiceConnectionRequest;
*/
