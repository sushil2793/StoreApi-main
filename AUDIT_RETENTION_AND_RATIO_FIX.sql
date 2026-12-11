USE [StoreDB];
GO

/* =============================================================================
   AUDIT + LINE/CT/PT RATIO FIX  (single production script)
   Run once. Safe to re-run (CREATE OR ALTER + idempotent seed).

   What this does:
   1) AUDIT_LOG me LineCTRatio / LinePTRatio / CtRatio ka OLD -> NEW likhne ke liye
      UpdateDTCNewMeterDetails, UpdateDTNewMeterDetails, UpdateFeederNewMeterDetails,
      BULK_UPDATE_LINE_RATIOS, SaveHTCDetails fix.
   2) GET_USER_ACTIVITY_LOGS ab RequestData + UserAgent bhi return karta hai.
   3) AuditRetentionPolicy + PURGE_USER_ACTIVITY_LOGS:
      important (replace/swap/edit/update/delete/upload/survey) = FOREVER (KeepDays 0),
      baaki sab = 7 din. AUDIT_LOG ko kabhi delete nahi kiya jata.

   Deploy order (repo convention): yahi SQL pehle, phir API DLL, phir UI dist, phir IIS restart.
   Verify: neeche "VERIFY" section dekho.
   ============================================================================= */

/* ---------------- 1. FEEDER: line ratios ko audit me daalo ---------------- */
CREATE OR ALTER PROCEDURE [dbo].[UpdateFeederNewMeterDetails]
 @ConsumerId VARCHAR(30) = '',
 @BookNo VARCHAR(30) = '',
 @OldReadingKWH VARCHAR(30) = '',
 @OldReadingKVAH VARCHAR(30) = '',
 @OldReadingKVA VARCHAR(30) = '',
 @NewSmartMeterSrNo VARCHAR(30) = '',
 @InitialReadingKWH VARCHAR(30) = '',
 @InitialReadingKVAH VARCHAR(30) = '',
 @InitialReadingKVA VARCHAR(30) = '',
 @NewMeterPhoto VARCHAR(250) = NULL,
 @FeederControlPanelPhoto VARCHAR(250) = NULL,
 @UserId INT,
 @LineCTRatio VARCHAR(50) = NULL,
 @LinePTRatio VARCHAR(50) = NULL
AS
SET NOCOUNT ON;
BEGIN
 DECLARE @AUDIT_STRING_TABLE TABLE (CHANGE_STRING NVARCHAR(MAX));
 DECLARE @CHANGE_STRING NVARCHAR(MAX);

 IF NOT EXISTS (SELECT 1 FROM FeederNEWMETERDETAILS WHERE ConsumerID = @ConsumerId)
 BEGIN
     SELECT 'CONSUMER ID NOT FOUND';
     RETURN;
 END

 UPDATE FeederNEWMETERDETAILS
 SET
     BookNo = @BookNo,
     OldReadingKWH = @OldReadingKWH,
     OldReadingKVAH = @OldReadingKVAH,
     OldReadingKVA = @OldReadingKVA,
     NewSmartMeterSrNo = CASE WHEN @NewSmartMeterSrNo IS NULL OR @NewSmartMeterSrNo = ''
                              THEN NewSmartMeterSrNo ELSE UPPER(@NewSmartMeterSrNo) END,
     InitialReadingKWH = @InitialReadingKWH,
     InitialReadingKVAH = @InitialReadingKVAH,
     InitialReadingKVA = @InitialReadingKVA,
     NewMeterPhoto = CASE WHEN @NewMeterPhoto IS NULL OR @NewMeterPhoto = ''
                          THEN NewMeterPhoto ELSE @NewMeterPhoto END,
     FeederControlPanelPhoto = CASE WHEN @FeederControlPanelPhoto IS NULL OR @FeederControlPanelPhoto = ''
                          THEN FeederControlPanelPhoto ELSE @FeederControlPanelPhoto END,
     LineCTRatio = CASE WHEN @LineCTRatio IS NULL OR @LineCTRatio = '' THEN LineCTRatio ELSE @LineCTRatio END,
     LinePTRatio = CASE WHEN @LinePTRatio IS NULL OR @LinePTRatio = '' THEN LinePTRatio ELSE @LinePTRatio END
 OUTPUT
     CONCAT('[',
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','BOOKNO',INSERTED.BOOKNO,DELETED.BOOKNO,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','OLDREADINGKWH',INSERTED.OLDREADINGKWH,DELETED.OLDREADINGKWH,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','OLDREADINGKVAH',INSERTED.OLDREADINGKVAH,DELETED.OLDREADINGKVAH,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','OLDREADINGKVA',INSERTED.OLDREADINGKVA,DELETED.OLDREADINGKVA,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','NEWSMARTMETERSRNO',INSERTED.NEWSMARTMETERSRNO,DELETED.NEWSMARTMETERSRNO,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','INITIALREADINGKWH',INSERTED.INITIALREADINGKWH,DELETED.INITIALREADINGKWH,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','INITIALREADINGKVAH',INSERTED.INITIALREADINGKVAH,DELETED.INITIALREADINGKVAH,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','INITIALREADINGKVA',INSERTED.INITIALREADINGKVA,DELETED.INITIALREADINGKVA,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','LINECTRATIO',INSERTED.LINECTRATIO,DELETED.LINECTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
     dbo.BUILD_CHANGE_AUDIT_STRING('CONSUMERNEWMETERDETAILS','LINEPTRATIO',INSERTED.LINEPTRATIO,DELETED.LINEPTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
     ']')
 INTO @AUDIT_STRING_TABLE(CHANGE_STRING)
 WHERE CONSUMERID = @ConsumerId;

 SELECT TOP 1 @CHANGE_STRING = CHANGE_STRING FROM @AUDIT_STRING_TABLE;
 IF @CHANGE_STRING IS NOT NULL AND LTRIM(RTRIM(@CHANGE_STRING)) NOT IN ('', '[', ']', '[]')
     EXEC SYSTEM_AUDIT_LOG @CHANGE_STRING, @UserId;
END
GO

/* ---------------- 2. DTC: audit add (pehle bilkul nahi tha) ---------------- */
CREATE OR ALTER PROCEDURE [dbo].[UpdateDTCNewMeterDetails]
@ConsumerId VARCHAR(50),
@BookNoOrSlipNo VARCHAR(50) = NULL,
@OldMeterReadingKwh VARCHAR(10) = NULL,
@OldMeterReadingKvah VARCHAR(10) = NULL,
@BalanceOfPrepaidMeter VARCHAR(10) = NULL,
@ExistingReturnMeter VARCHAR(20) = NULL,
@NewSmartMeterSrNo VARCHAR(20) = NULL,
@InitialReadingKwh VARCHAR(10) = NULL,
@InitialReadingKvah VARCHAR(10) = NULL,
@NewMeterPhoto VARCHAR(250) = NULL,
@MeterPhotoWithConsumer VARCHAR(250) = NULL,
@OldMeterStatusAtInstallation VARCHAR(250) = NULL,
@CtRatio VARCHAR(10) = NULL,
@OldMeterReadingCumKVAH VARCHAR(255) = NULL,
@OldMeterReadingCumKWH VARCHAR(255) = NULL,
@Action VARCHAR(10) = 'UPDATE',
@LineCTRatio VARCHAR(50) = NULL,
@LinePTRatio VARCHAR(50) = NULL,
@UserId INT = NULL
AS
BEGIN
 SET NOCOUNT ON;
 IF @Action = 'UPDATE'
 BEGIN
  DECLARE @AUDIT_STRING_TABLE TABLE (CHANGE_STRING NVARCHAR(MAX));
  DECLARE @CHANGE_STRING NVARCHAR(MAX);

  UPDATE DTCNewMeterDetails
  SET
   BookNoOrSlipNo = ISNULL(@BookNoOrSlipNo, BookNoOrSlipNo),
   OldMeterReadingKwh = ISNULL(@OldMeterReadingKwh, OldMeterReadingKwh),
   OldMeterReadingKvah = ISNULL(@OldMeterReadingKvah, OldMeterReadingKvah),
   BalanceOfPrepaidMeter = ISNULL(@BalanceOfPrepaidMeter, BalanceOfPrepaidMeter),
   ExistingReturnMeter = ISNULL(@ExistingReturnMeter, ExistingReturnMeter),
   InitialReadingKwh = ISNULL(@InitialReadingKwh, InitialReadingKwh),
   InitialReadingKvah = ISNULL(@InitialReadingKvah, InitialReadingKvah),
   OldMeterStatusAtInstallation = ISNULL(@OldMeterStatusAtInstallation, OldMeterStatusAtInstallation),
   CtRatio = ISNULL(@CtRatio, CtRatio),
   OldMeterReadingCumKVAH = ISNULL(@OldMeterReadingCumKVAH, OldMeterReadingCumKVAH),
   OldMeterReadingCumKWH = ISNULL(@OldMeterReadingCumKWH, OldMeterReadingCumKWH),
   LineCTRatio = ISNULL(NULLIF(@LineCTRatio, ''), LineCTRatio),
   LinePTRatio = ISNULL(NULLIF(@LinePTRatio, ''), LinePTRatio)
  OUTPUT
   CONCAT('[',
   dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','BOOKNOORSLIPNO',INSERTED.BOOKNOORSLIPNO,DELETED.BOOKNOORSLIPNO,CONCAT('ID : ',INSERTED.CONSUMERID)),
   dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','CTRATIO',INSERTED.CTRATIO,DELETED.CTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
   dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','LINECTRATIO',INSERTED.LINECTRATIO,DELETED.LINECTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
   dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','LINEPTRATIO',INSERTED.LINEPTRATIO,DELETED.LINEPTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
   dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','NEWSMARTMETERSRNO',INSERTED.NEWSMARTMETERSRNO,DELETED.NEWSMARTMETERSRNO,CONCAT('ID : ',INSERTED.CONSUMERID)),
   dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','INITIALREADINGKWH',INSERTED.INITIALREADINGKWH,DELETED.INITIALREADINGKWH,CONCAT('ID : ',INSERTED.CONSUMERID)),
   dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','INITIALREADINGKVAH',INSERTED.INITIALREADINGKVAH,DELETED.INITIALREADINGKVAH,CONCAT('ID : ',INSERTED.CONSUMERID)),
   ']')
  INTO @AUDIT_STRING_TABLE(CHANGE_STRING)
  WHERE ConsumerId = @ConsumerId;

  SELECT TOP 1 @CHANGE_STRING = CHANGE_STRING FROM @AUDIT_STRING_TABLE;
  IF @CHANGE_STRING IS NOT NULL AND LTRIM(RTRIM(@CHANGE_STRING)) NOT IN ('', '[', ']', '[]')
      EXEC SYSTEM_AUDIT_LOG @CHANGE_STRING, @UserId;
 END
END
GO

/* ---------------- 3. DT: audit add ---------------- */
CREATE OR ALTER PROCEDURE [dbo].[UpdateDTNewMeterDetails]
(
 @ConsumerId VARCHAR(30),
 @NewSmartMeterSrNo VARCHAR(30) = NULL,
 @BookNo VARCHAR(30) = NULL,
 @OldReadingKWH VARCHAR(30) = NULL,
 @OldReadingKVAH VARCHAR(30) = NULL,
 @OldReadingKVA VARCHAR(30) = NULL,
 @OldMeterStatus VARCHAR(30) = NULL,
 @LTCTRating VARCHAR(30) = NULL,
 @NoOfLTCTInstalled VARCHAR(30) = NULL,
 @LugsSize VARCHAR(30) = NULL,
 @NoOfLugsInstalled VARCHAR(30) = NULL,
 @CableSize VARCHAR(30) = NULL,
 @LengthOfCable VARCHAR(30) = NULL,
 @SMCBoxSealNo VARCHAR(30) = NULL,
 @InitialReadingKWH VARCHAR(30) = NULL,
 @InitialReadingKVAH VARCHAR(30) = NULL,
 @InitialReadingKVA VARCHAR(30) = NULL,
 @LTCTMake VARCHAR(30) = NULL,
 @LTCTType VARCHAR(30) = NULL,
 @NewMMF VARCHAR(30) = NULL,
 @LengthOfCopperCable VARCHAR(30) = NULL,
 @NewMeterPhotourl VARCHAR(250) = NULL,
 @SMCBoxPhotourl VARCHAR(250) = NULL,
 @UserId INT,
 @LineCTRatio VARCHAR(50) = NULL,
 @LinePTRatio VARCHAR(50) = NULL
)
AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @AUDIT_STRING_TABLE TABLE (CHANGE_STRING NVARCHAR(MAX));
 DECLARE @CHANGE_STRING NVARCHAR(MAX);

 UPDATE DTNewMeterDetails
 SET
  NewSmartMeterSrNo = COALESCE(@NewSmartMeterSrNo, NewSmartMeterSrNo),
  BookNo = COALESCE(@BookNo, BookNo),
  OldReadingKWH = COALESCE(@OldReadingKWH, OldReadingKWH),
  OldReadingKVAH = COALESCE(@OldReadingKVAH, OldReadingKVAH),
  OldReadingKVA = COALESCE(@OldReadingKVA, OldReadingKVA),
  OldMeterStatus = COALESCE(@OldMeterStatus, OldMeterStatus),
  LTCTRating = COALESCE(@LTCTRating, LTCTRating),
  NoOfLTCTInstalled = COALESCE(@NoOfLTCTInstalled, NoOfLTCTInstalled),
  LugsSize = COALESCE(@LugsSize, LugsSize),
  NoOfLugsInstalled = COALESCE(@NoOfLugsInstalled, NoOfLugsInstalled),
  CableSize = COALESCE(@CableSize, CableSize),
  LengthOfCable = COALESCE(@LengthOfCable, LengthOfCable),
  SMCBoxSealNo = COALESCE(@SMCBoxSealNo, SMCBoxSealNo),
  InitialReadingKWH = COALESCE(@InitialReadingKWH, InitialReadingKWH),
  InitialReadingKVAH = COALESCE(@InitialReadingKVAH, InitialReadingKVAH),
  InitialReadingKVA = COALESCE(@InitialReadingKVA, InitialReadingKVA),
  LTCTMake = COALESCE(@LTCTMake, LTCTMake),
  LTCTType = COALESCE(@LTCTType, LTCTType),
  NewMMF = COALESCE(@NewMMF, NewMMF),
  LengthOfCopperCable = COALESCE(@LengthOfCopperCable, LengthOfCopperCable),
  NewMeterPhoto = COALESCE(@NewMeterPhotourl, NewMeterPhoto),
  SMCBoxPhoto = COALESCE(@SMCBoxPhotourl, SMCBoxPhoto),
  LineCTRatio = COALESCE(NULLIF(@LineCTRatio, ''), LineCTRatio),
  LinePTRatio = COALESCE(NULLIF(@LinePTRatio, ''), LinePTRatio)
 OUTPUT
  CONCAT('[',
  dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','NEWSMARTMETERSRNO',INSERTED.NEWSMARTMETERSRNO,DELETED.NEWSMARTMETERSRNO,CONCAT('ID : ',INSERTED.CONSUMERID)),
  dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','BOOKNO',INSERTED.BOOKNO,DELETED.BOOKNO,CONCAT('ID : ',INSERTED.CONSUMERID)),
  dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','LTCTRating',INSERTED.LTCTRating,DELETED.LTCTRating,CONCAT('ID : ',INSERTED.CONSUMERID)),
  dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','INITIALREADINGKWH',INSERTED.INITIALREADINGKWH,DELETED.INITIALREADINGKWH,CONCAT('ID : ',INSERTED.CONSUMERID)),
  dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','INITIALREADINGKVAH',INSERTED.INITIALREADINGKVAH,DELETED.INITIALREADINGKVAH,CONCAT('ID : ',INSERTED.CONSUMERID)),
  dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','LINECTRATIO',INSERTED.LINECTRATIO,DELETED.LINECTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
  dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','LINEPTRATIO',INSERTED.LINEPTRATIO,DELETED.LINEPTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
  ']')
 INTO @AUDIT_STRING_TABLE(CHANGE_STRING)
 WHERE ConsumerId = @ConsumerId;

 SELECT TOP 1 @CHANGE_STRING = CHANGE_STRING FROM @AUDIT_STRING_TABLE;
 IF @CHANGE_STRING IS NOT NULL AND LTRIM(RTRIM(@CHANGE_STRING)) NOT IN ('', '[', ']', '[]')
     EXEC SYSTEM_AUDIT_LOG @CHANGE_STRING, @UserId;
END
GO

/* ---------------- 4. BULK line ratio Excel: per-row audit ---------------- */
CREATE OR ALTER PROCEDURE [dbo].[BULK_UPDATE_LINE_RATIOS]
  @MeterNo VARCHAR(50),
  @LineCTRatio VARCHAR(50) = NULL,
  @LinePTRatio VARCHAR(50) = NULL,
  @UserId INT = NULL
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @CT VARCHAR(50) = NULLIF(LTRIM(RTRIM(@LineCTRatio)), '');
  DECLARE @PT VARCHAR(50) = NULLIF(LTRIM(RTRIM(@LinePTRatio)), '');
  DECLARE @Matched VARCHAR(100);
  DECLARE @AUDIT_STRING_TABLE TABLE (CHANGE_STRING NVARCHAR(MAX));
  DECLARE @CHANGE_STRING NVARCHAR(MAX) = '';

  IF @CT IS NULL AND @PT IS NULL
  BEGIN
    SELECT 'SKIPPED_EMPTY_RATIO' AS Result;
    RETURN;
  END

  IF @MeterNo IS NULL OR LTRIM(RTRIM(@MeterNo)) = ''
  BEGIN
    SELECT 'INVALID_METER_NO' AS Result;
    RETURN;
  END

  DECLARE @M VARCHAR(50) = UPPER(LTRIM(RTRIM(@MeterNo)));

  UPDATE DT
     SET LineCTRatio = COALESCE(@CT, DT.LineCTRatio),
         LinePTRatio = COALESCE(@PT, DT.LinePTRatio)
  OUTPUT CONCAT(
         dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','LINECTRATIO',INSERTED.LINECTRATIO,DELETED.LINECTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
         dbo.BUILD_CHANGE_AUDIT_STRING('DTNEWMETERDETAILS','LINEPTRATIO',INSERTED.LINEPTRATIO,DELETED.LINEPTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)))
  INTO @AUDIT_STRING_TABLE(CHANGE_STRING)
  FROM DTNewMeterDetails DT
  WHERE UPPER(LTRIM(RTRIM(DT.NewSmartMeterSrNo))) = @M;
  IF @@ROWCOUNT > 0 SET @Matched = 'DT';

  UPDATE DTC
     SET LineCTRatio = COALESCE(@CT, DTC.LineCTRatio),
         LinePTRatio = COALESCE(@PT, DTC.LinePTRatio)
  OUTPUT CONCAT(
         dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','LINECTRATIO',INSERTED.LINECTRATIO,DELETED.LINECTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
         dbo.BUILD_CHANGE_AUDIT_STRING('DTCNEWMETERDETAILS','LINEPTRATIO',INSERTED.LINEPTRATIO,DELETED.LINEPTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)))
  INTO @AUDIT_STRING_TABLE(CHANGE_STRING)
  FROM DTCNewMeterDetails DTC
  WHERE UPPER(LTRIM(RTRIM(DTC.NewSmartMeterSrNo))) = @M;
  IF @@ROWCOUNT > 0 SET @Matched = CONCAT(ISNULL(@Matched + ',', ''), 'DTC');

  UPDATE FN
     SET LineCTRatio = COALESCE(@CT, FN.LineCTRatio),
         LinePTRatio = COALESCE(@PT, FN.LinePTRatio)
  OUTPUT CONCAT(
         dbo.BUILD_CHANGE_AUDIT_STRING('FEEDERNEWMETERDETAILS','LINECTRATIO',INSERTED.LINECTRATIO,DELETED.LINECTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)),
         dbo.BUILD_CHANGE_AUDIT_STRING('FEEDERNEWMETERDETAILS','LINEPTRATIO',INSERTED.LINEPTRATIO,DELETED.LINEPTRATIO,CONCAT('ID : ',INSERTED.CONSUMERID)))
  INTO @AUDIT_STRING_TABLE(CHANGE_STRING)
  FROM FeederNewMeterDetails FN
  WHERE UPPER(LTRIM(RTRIM(FN.NewSmartMeterSrNo))) = @M;
  IF @@ROWCOUNT > 0 SET @Matched = CONCAT(ISNULL(@Matched + ',', ''), 'FEEDER');

  SELECT @CHANGE_STRING = COALESCE(@CHANGE_STRING, '') + CHANGE_STRING FROM @AUDIT_STRING_TABLE;
  IF LTRIM(RTRIM(@CHANGE_STRING)) <> ''
  BEGIN
      DECLARE @AUDIT_JSON NVARCHAR(MAX) = CONCAT('[', @CHANGE_STRING, ']');
      EXEC SYSTEM_AUDIT_LOG @AUDIT_JSON, @UserId;
  END

  SELECT ISNULL(@Matched, 'NOT_FOUND') AS Result;
END
GO

/* ---------------- 5. GET_USER_ACTIVITY_LOGS: RequestData/UserAgent/OldValue/NewValue bhi do ---------------- */
IF COL_LENGTH('dbo.UserActivityLog', 'OldValue') IS NULL
    ALTER TABLE dbo.UserActivityLog ADD OldValue NVARCHAR(MAX) NULL;
GO
IF COL_LENGTH('dbo.UserActivityLog', 'NewValue') IS NULL
    ALTER TABLE dbo.UserActivityLog ADD NewValue NVARCHAR(MAX) NULL;
GO

CREATE OR ALTER PROCEDURE dbo.GET_USER_ACTIVITY_LOGS
    @UserID   INT          = NULL,
    @Action   VARCHAR(30)  = NULL,
    @Module   VARCHAR(100) = NULL,
    @FromDate DATETIME     = NULL,
    @ToDate   DATETIME     = NULL,
    @Search   VARCHAR(150) = NULL,
    @PageNo   INT          = 1,
    @PageSize INT          = 50
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @From DATE = @FromDate, @To DATE = @ToDate;

    ;WITH LogData AS
    (
        SELECT
            l.LogID, l.UserID,
            ISNULL(NULLIF(l.UserName,''), u.UserName) AS UserName,
            ISNULL(NULLIF(l.FullName,''), u.FullName) AS FullName,
            ISNULL(NULLIF(l.RoleType,''), u.RoleType) AS RoleType,
            l.Action, l.Module, l.ActionName, l.EntityID, l.Description,
            l.RequestData, l.OldValue, l.NewValue, l.UserAgent,
            l.IPAddress, l.StatusCode, l.DurationMs, l.CreatedDate,
            ROW_NUMBER() OVER (ORDER BY l.CreatedDate DESC, l.LogID DESC) AS RowNum,
            COUNT(*) OVER () AS TotalCount
        FROM dbo.UserActivityLog l WITH (NOLOCK)
        LEFT JOIN dbo.Users u WITH (NOLOCK) ON u.UserID = l.UserID
        WHERE (@UserID   IS NULL OR l.UserID   = @UserID)
          AND (@Action   IS NULL OR l.Action   = @Action)
          AND (@Module   IS NULL OR l.Module   LIKE @Module + '%')
          AND (@From     IS NULL OR l.CreatedDate >= @From)
          AND (@To       IS NULL OR l.CreatedDate <  DATEADD(DAY, 1, @To))
          AND (@Search   IS NULL OR l.UserName LIKE '%' + @Search + '%'
                          OR l.FullName LIKE '%' + @Search + '%'
                          OR l.ActionName LIKE '%' + @Search + '%'
                          OR l.Description LIKE '%' + @Search + '%'
                          OR l.EntityID LIKE '%' + @Search + '%'
                          OR l.IPAddress LIKE '%' + @Search + '%'
                          OR l.RequestData LIKE '%' + @Search + '%'
                          OR l.OldValue LIKE '%' + @Search + '%'
                          OR l.NewValue LIKE '%' + @Search + '%')
    )
    SELECT
        LogID, UserID, UserName, FullName, RoleType, Action, Module, ActionName,
        EntityID, Description, RequestData, OldValue, NewValue, UserAgent, IPAddress,
        StatusCode, DurationMs, CreatedDate, TotalCount, RowNum,
        CASE WHEN RowNum <= @PageSize THEN 1 ELSE 0 END AS InCurrentPage
    FROM LogData
    WHERE RowNum > (@PageNo - 1) * @PageSize
       AND RowNum <= @PageNo * @PageSize
    ORDER BY CreatedDate DESC, LogID DESC;
END
GO

/* ---------------- 6. Retention policy table + seed ---------------- */
IF OBJECT_ID('dbo.AuditRetentionPolicy') IS NULL
BEGIN
    CREATE TABLE dbo.AuditRetentionPolicy
    (
        PolicyID   INT IDENTITY(1,1) PRIMARY KEY,
        Module     VARCHAR(100) NULL,
        ActionName VARCHAR(150) NOT NULL,
        KeepDays   INT NOT NULL DEFAULT(7),
        Enabled    BIT NOT NULL DEFAULT(1)
    );
END
GO

/* KeepDays = 0 => forever. Seed idempotent. */
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Meter' AND ActionName = 'MeterSwap')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Meter', 'MeterSwap', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Store' AND ActionName = 'UpdateReplacementMeter')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Store', 'UpdateReplacementMeter', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Meter' AND ActionName = 'BulkUpdateLineRatios')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Meter', 'BulkUpdateLineRatios', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Meter' AND ActionName = 'Edit%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Meter', 'Edit%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Meter' AND ActionName = 'Update%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Meter', 'Update%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Meter' AND ActionName = 'Save%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Meter', 'Save%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Survey' AND ActionName = 'SaveSurveyDetails')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Survey', 'SaveSurveyDetails', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Survey' AND ActionName = 'Update%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Survey', 'Update%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module = 'Survey' AND ActionName = 'Delete%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES ('Survey', 'Delete%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module IS NULL AND ActionName = 'Edit%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES (NULL, 'Edit%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module IS NULL AND ActionName = 'Update%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES (NULL, 'Update%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module IS NULL AND ActionName = 'Save%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES (NULL, 'Save%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module IS NULL AND ActionName = 'Delete%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES (NULL, 'Delete%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module IS NULL AND ActionName = 'Import%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES (NULL, 'Import%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module IS NULL AND ActionName = 'Upload%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES (NULL, 'Upload%', 0);
IF NOT EXISTS (SELECT 1 FROM dbo.AuditRetentionPolicy WHERE Module IS NULL AND ActionName = 'Export%')
    INSERT INTO dbo.AuditRetentionPolicy (Module, ActionName, KeepDays) VALUES (NULL, 'Export%', 0);
GO

/* ---------------- 7. Purge proc (sirf non-important, 7 din se purana) ---------------- */
CREATE OR ALTER PROCEDURE dbo.PURGE_USER_ACTIVITY_LOGS
    @DryRun   BIT = 0,
    @BatchSize INT = 5000
AS
BEGIN
    SET NOCOUNT ON;

    SELECT l.LogID
    INTO #ToDelete
    FROM dbo.UserActivityLog l WITH (NOLOCK)
    OUTER APPLY (
        SELECT TOP 1 p.KeepDays
        FROM dbo.AuditRetentionPolicy p
        WHERE p.Enabled = 1
          AND (p.Module IS NULL OR l.Module LIKE p.Module + '%')
          AND l.ActionName LIKE p.ActionName
        ORDER BY CASE WHEN p.Module IS NULL THEN 1 ELSE 0 END, p.PolicyID
    ) pol
    CROSS APPLY (SELECT KeepDays = ISNULL(pol.KeepDays, 7)) k
    WHERE k.KeepDays > 0
      AND l.CreatedDate < DATEADD(DAY, -k.KeepDays, GETDATE())
      AND NOT (l.Action = 'LOGIN' AND l.Description LIKE '%FAILED%');

    IF @DryRun = 1
    BEGIN
        SELECT COUNT(*) AS RowsToDelete FROM #ToDelete;
        RETURN;
    END

    WHILE EXISTS (SELECT 1 FROM #ToDelete)
    BEGIN
        DELETE TOP (@BatchSize) l
        FROM dbo.UserActivityLog l
        INNER JOIN #ToDelete t ON t.LogID = l.LogID;

        DELETE TOP (@BatchSize) FROM #ToDelete;
    END
END
GO

/* ---------------- 8. Survey delete: backup table + safe proc ---------------- */
IF OBJECT_ID('dbo.SurveyDeleteBackup') IS NULL
BEGIN
    CREATE TABLE dbo.SurveyDeleteBackup
    (
        BackupID   BIGINT IDENTITY(1,1) PRIMARY KEY,
        ConsumerId VARCHAR(50) NOT NULL,
        TableName  SYSNAME NOT NULL,
        DeletedData NVARCHAR(MAX) NULL,
        DeletedBy  VARCHAR(150) NULL,
        DeletedAt  DATETIME NOT NULL DEFAULT(GETDATE())
    );
END
GO

CREATE OR ALTER PROCEDURE [dbo].[DELETE_SURVEY_RECORD_SAFE]
    @ConsumerId VARCHAR(50),
    @DeletedBy  VARCHAR(150) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @ConsumerId IS NULL OR LTRIM(RTRIM(@ConsumerId)) = ''
    BEGIN
        SELECT 'INVALID_CONSUMER_ID' AS Result;
        RETURN;
    END

    DECLARE @Ids TABLE (ConsumerId VARCHAR(50));
    INSERT INTO @Ids (ConsumerId)
    SELECT LTRIM(RTRIM(value)) FROM STRING_SPLIT(@ConsumerId, ',')
    WHERE LTRIM(RTRIM(value)) <> '';

    BEGIN TRY
        BEGIN TRAN;

        IF EXISTS (SELECT 1 FROM ConsumerSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'ConsumerSurvey',
                   (SELECT * FROM ConsumerSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        IF EXISTS (SELECT 1 FROM ConsumerSurveyMeter WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'ConsumerSurveyMeter',
                   (SELECT * FROM ConsumerSurveyMeter WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        IF EXISTS (SELECT 1 FROM HTCSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'HTCSurvey',
                   (SELECT * FROM HTCSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        IF EXISTS (SELECT 1 FROM HTCSurveyMeter WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'HTCSurveyMeter',
                   (SELECT * FROM HTCSurveyMeter WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        IF EXISTS (SELECT 1 FROM DTCSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'DTCSurvey',
                   (SELECT * FROM DTCSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        IF EXISTS (SELECT 1 FROM DTCSurveyMeter WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'DTCSurveyMeter',
                   (SELECT * FROM DTCSurveyMeter WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        IF EXISTS (SELECT 1 FROM FeederSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'FeederSurvey',
                   (SELECT * FROM FeederSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        IF EXISTS (SELECT 1 FROM DTSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'DTSurvey',
                   (SELECT * FROM DTSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        IF EXISTS (SELECT 1 FROM DTRecivedSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids))
            INSERT INTO dbo.SurveyDeleteBackup (ConsumerId, TableName, DeletedData, DeletedBy)
            SELECT @ConsumerId, 'DTRecivedSurvey',
                   (SELECT * FROM DTRecivedSurvey WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids) FOR JSON PATH),
                   @DeletedBy;

        DELETE FROM ConsumerSurveyMeter WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids);
        DELETE FROM ConsumerSurvey     WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids);
        DELETE FROM HTCSurveyMeter     WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids);
        DELETE FROM HTCSurvey          WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids);
        DELETE FROM DTCSurveyMeter     WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids);
        DELETE FROM DTCSurvey          WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids);
        DELETE FROM FeederSurvey       WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids);
        DELETE FROM DTSurvey           WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids);
        DELETE FROM DTRecivedSurvey    WHERE ConsumerId IN (SELECT ConsumerId FROM @Ids) OR NewConsumerId IN (SELECT ConsumerId FROM @Ids);

        COMMIT;
        SELECT 'DELETED' AS Result;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SELECT CONCAT('FAILED: ', ERROR_MESSAGE()) AS Result;
    END CATCH
END
GO

/* ---------------- VERIFY ---------------- */
PRINT '--- Policy (0 = forever) ---';
SELECT Module, ActionName, KeepDays FROM dbo.AuditRetentionPolicy ORDER BY KeepDays DESC, Module, ActionName;

PRINT '--- Dry run: kitne rows delete honge (important wale nahi) ---';
EXEC dbo.PURGE_USER_ACTIVITY_LOGS @DryRun = 1;

PRINT '--- Kaun kiya / kab kiya (EDIT + DELETE) ---';
SELECT TOP (20) UserName, FullName, RoleType, Action, ActionName, EntityID, Description, CreatedDate
FROM dbo.UserActivityLog
WHERE Action IN ('EDIT', 'DELETE')
ORDER BY CreatedDate DESC;

PRINT '--- Field-level OLD -> NEW (line/CT/PT ratio) ---';
SELECT TOP (20) TableName, PrimaryKey, ColumnName, OldValue, NewValue, ChangedBy, ChangedDate
FROM dbo.AUDIT_LOG
WHERE ColumnName LIKE '%RATIO%' OR ColumnName LIKE '%LINE%'
ORDER BY ChangedDate DESC;

PRINT '--- Survey delete backup (last 10) ---';
SELECT TOP (10) BackupID, ConsumerId, TableName, DeletedBy, DeletedAt
FROM dbo.SurveyDeleteBackup ORDER BY BackupID DESC;
GO
