USE [StoreDB];
GO

/* =============================================================================
   CONSUMER NEW METER LIST - IsReplacementMeter / ReplacementCode API FIX
   -----------------------------------------------------------------------------
   Problem: GET /api/Meter/GetAllNewConsumerMeterRender ke response me
            IsReplacementMeter (replacement code 1/3/4) kabhi nahi aata.
   Cause  : proc GetAllConsumerNewMeterRender ke SELECT me CNMD.IsReplacementMeter
            nahi hai aur UI grid ki TABLE_COLUMN config me bhi column nahi hai.
   Fix    : [1] CREATE OR ALTER proc - CNMD.IsReplacementMeter AS ReplacementCode
            [2] TABLE_COLUMN me 'replacementCode' row (UI auto column, no UI code)
   Idempotent: baar baar chalaya ja sakta hai. Koi DELETE/UPDATE of data nahi.
   Deploy order: PEHLE ye SQL, phir backend DLL publish, phir IIS restart.
   ============================================================================= */

CREATE OR ALTER PROCEDURE [dbo].[GetAllConsumerNewMeterRender]
    @FromDate DATE = NULL,
    @ToDate DATE = NULL,
    @SearchColumn VARCHAR(200) = NULL,
    @SearchValue VARCHAR(300) = NULL,
    @RecordLength INT = 10,
    @PageNumber INT = 0,
    @USERID INT,
    @ROLETYPE VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

    DECLARE @TABLE_USERID TABLE (USERID INT);

    INSERT INTO @TABLE_USERID
    SELECT * FROM GET_USER_ID(@USERID, @ROLETYPE);

    SELECT
        CNMD.ConsumerId,
        CNMD.NewConsumerId,
        CSM.MeterNo AS OldMeterNo,
        CSM.MeterType AS OldMeterType,
        CSM.MeterMode AS OldMeterMode,
        CSM.MeterStatus,
        CNMD.NewSmartMeterSrNo,
        PM.MeterType,
        PM.MeterMode,
        CNMD.BookNoOrSlipNo,
        CONVERT(VARCHAR(19), CNMD.DateOfInstallation, 120) AS DateOfInstallation,
        CNMD.OldMeterReadingKwh,
        CNMD.OldMeterReadingKvah,
        CNMD.BalanceOfPrepaidMeter,
        CNMD.ExistingReturnMeter,
        CNMD.InitialReadingKwh,
        CNMD.InitialReadingKvah,
        CNMD.NewMeterPhoto,
        CNMD.MeterPhotoWithConsumer,
        U.FullName AS InstallerName,
        U.MobileNo AS InstallerMobileNo,
        PU.FullName AS MeterMaker,
        PM.MeterBoxSealNo,
        PM.ICCID,
        PM.SIMNW,
        CS.DateOfSurvey,
        CS.Zone,
        CS.CircleWise AS Circle,
        CS.Division,
        CS.Subdivision,
        CS.Substation AS Substation3311KVName,
        CS.SubstationCode AS Substation3311KVCode,
        CS.DTFeeder AS Feeder11KVName,
        CS.DTFeederCode AS Feeder11KVCode,
        CS.ConsumerName,
        CS.ConsumerRelativeName AS FatherHusbandProprietorName,
        CSM.SanctionLoad AS SanctionLoadKW,
        CS.ConsumerAddress AS Address,
        CS.District AS DistrictName,
        CS.ConsumerMobileNo,
        CS.IdentityType AS ConsumerIDType,
        CS.AadharNo AS ConsumerIDCardNo,
        CSM.TarrifName AS TariffName,
        CSM.MeterNo AS OldMeterSerialNo,
        CSM.MeterSealStatus AS OldMeterStatus,
        CSM.MeterTerminalSealNo AS OldMeterTerminalSealNo,
        CSM.MeterBoxSealNo AS OldMeterBoxSealNo,
        CS.Latitude,
        CS.Longitude,
        CNMD.HesSend,
        CNMD.OldMeterStatusAtInstallation,
        CNMD.CtRatio,
        CNMD.IsReplacementMeter AS ReplacementCode,
        CSM.NewSmartmeterKWH,
        CSM.NewSmartmeterKVAH,
        CNMD.InitialNetMeterImportReading,
        CNMD.InitialNetMeterExportReading,
        CNMD.InitialNetMeterImportReadingKVAH,
        CNMD.InitialNetMeterExportReadingKVAH,
        SRM.TarrifName AS ConnectionStatus,
        CS.District,
        UM.FULLNAME AS ContractorName
    FROM
        ConsumerNewMeterDetails CNMD
        LEFT JOIN ConsumerSurvey CS
            ON CS.ConsumerId = CNMD.ConsumerId
        LEFT JOIN ConsumerSurveyMeter CSM
            ON CNMD.ConsumerId = CSM.ConsumerId
        LEFT JOIN SurveyRecivedMeter SRM
            ON CNMD.ConsumerId = SRM.ConsumerId
        LEFT JOIN ProductionMeter PM
            ON CNMD.NewSmartMeterSrNo = PM.MeterNo
        LEFT JOIN Users U
            ON CNMD.UserId = U.UserId
        LEFT JOIN Users PU
            ON PM.CreatedBy = PU.UserId
        LEFT JOIN Users SU
            ON SU.UserId = @USERID
            AND CS.Subdivision = SU.UserName
        LEFT JOIN @TABLE_USERID TU
            ON CNMD.UserId = TU.USERID
        LEFT JOIN Users UM
            ON U.CreatedBy = UM.USERID
    WHERE
        (
            (@ROLETYPE = 'Superadmin' OR @ROLETYPE = 'SurveyInspect')
            OR (@ROLETYPE = 'Subdivision' AND SU.UserID IS NOT NULL)
            OR TU.UserId IS NOT NULL
        )
        AND (@FromDate IS NULL OR CNMD.DateOfInstallation >= @FromDate)
        AND (@ToDate IS NULL OR CNMD.DateOfInstallation <= @ToDate)
        AND (
            @SearchColumn IS NULL OR @SearchColumn = ''
            OR (@SearchColumn = 'ConsumerId'
                AND CNMD.ConsumerId LIKE '%' + @SearchValue + '%')
            OR (@SearchColumn = 'NewConsumerId'
                AND CNMD.NewConsumerId LIKE '%' + @SearchValue + '%')
            OR (@SearchColumn = 'HesSend'
                AND 1 = (
                    CASE
                        WHEN @SearchValue = 'Processing' AND CNMD.HesSend = 'PENDING' THEN 1
                        WHEN @SearchValue = 'Updated' AND CNMD.HesSend = 'COMPLETED' THEN 1
                        WHEN @SearchValue = 'Not Updated' AND CNMD.HesSend IS NULL THEN 1
                        ELSE 0
                    END
                )
            )
            OR (@SearchColumn = 'MeterType'
                AND PM.MeterType LIKE '%' + @SearchValue + '%')
            OR (@SearchColumn = 'NewSmartMeterSrNo'
                AND CNMD.NewSmartMeterSrNo LIKE '%' + @SearchValue + '%')
            OR (@SearchColumn = 'ICCID'
                AND PM.ICCID LIKE '%' + @SearchValue + '%')
            OR (@SearchColumn = 'SIMNW'
                AND PM.SIMNW LIKE '%' + @SearchValue + '%')
            OR (@SearchColumn = 'MeterMake'
                AND PU.FullName LIKE '%' + @SearchValue + '%')
        )
    ORDER BY CNMD.DateOfInstallation DESC
    OFFSET
        CASE WHEN @RecordLength = 0 THEN 0
             ELSE @PageNumber * @RecordLength END ROWS
    FETCH NEXT
        CASE WHEN @RecordLength = -1 THEN 100000000
             ELSE @RecordLength END ROWS ONLY;
END;
GO

/* UI grid column: UI code change nahi - dynamic TABLE_COLUMN se column banta hai */
IF NOT EXISTS (
    SELECT 1 FROM dbo.TABLE_COLUMN
    WHERE TableName = 'ConsumerNewMeter' AND ColumnName = 'replacementCode'
)
BEGIN
    INSERT INTO dbo.TABLE_COLUMN (TableName, ColumnName, ColumnDescription, Is_Image_Column)
    VALUES ('ConsumerNewMeter', 'replacementCode', 'Replacement Code', 0);
END;
GO

/* ---------------- VERIFY ---------------- */
SELECT
    CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.GetAllConsumerNewMeterRender'))
              LIKE '%AS ReplacementCode%' THEN 1 ELSE 0 END AS ProcHasReplacementCode;

SELECT ID, TableName, ColumnName, ColumnDescription, Is_Image_Column
FROM dbo.TABLE_COLUMN
WHERE TableName = 'ConsumerNewMeter' AND ColumnName = 'replacementCode';

/* Smoke test - should return replacementCode = 1 */
EXEC dbo.GetAllConsumerNewMeterRender
    @FromDate = NULL, @ToDate = NULL,
    @SearchColumn = 'ConsumerId', @SearchValue = '1000048497',
    @RecordLength = 5, @PageNumber = 0,
    @USERID = 3, @ROLETYPE = 'Superadmin';
GO
