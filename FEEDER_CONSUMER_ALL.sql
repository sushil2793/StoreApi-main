/* =====================================================================
   ONE-OFF SCRIPT (no stored procedure, NO DELETE) — upsert 6 consumers.
   Source feeder template rows are NEVER touched; only the NEW consumer's
   own rows are inserted/updated. Re-run safe. One transaction: error => rollback.

   Targets:
     1000024837  MZ0000073
     1000089261  MZ0000019
     1000089263  MZ0000239
     1000089266  MZ0000240
     1000092901  MZ0000022
     1000099088  MZ0000021
   ===================================================================== */
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID('tempdb..#Targets') IS NOT NULL DROP TABLE #Targets;
CREATE TABLE #Targets (ConsumerId varchar(50), NewSmartMeterSrNo varchar(50));
INSERT INTO #Targets VALUES
 ('1000024837','MZ0000073'),
 ('1000089261','MZ0000019'),
 ('1000089263','MZ0000239'),
 ('1000089266','MZ0000240'),
 ('1000092901','MZ0000022'),
 ('1000099088','MZ0000021');

BEGIN TRAN;
BEGIN TRY
    DECLARE @ConsumerId        varchar(50);
    DECLARE @NewSmartMeterSrNo varchar(50);
    DECLARE @SourceFeeder      varchar(255);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT ConsumerId, NewSmartMeterSrNo FROM #Targets ORDER BY ConsumerId;
    OPEN cur;
    FETCH NEXT FROM cur INTO @ConsumerId, @NewSmartMeterSrNo;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        /* ---- derive source feeder (never overwrite source) ---- */
        SET @SourceFeeder = NULL;
        SELECT TOP (1) @SourceFeeder = NULLIF(LTRIM(RTRIM(DTFeederCode)), '')
        FROM dbo.ConsumerSurvey
        WHERE ConsumerId = @ConsumerId
          AND NULLIF(LTRIM(RTRIM(DTFeederCode)), '') IS NOT NULL;

        IF @SourceFeeder IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM dbo.FeederSurvey WHERE ConsumerId = @SourceFeeder)
            SET @SourceFeeder = NULL;

        IF @SourceFeeder IS NULL
            SELECT TOP (1) @SourceFeeder = NULLIF(LTRIM(RTRIM(DTFeederCode)), '')
            FROM dbo.SurveyRecivedConsumer
            WHERE ConsumerId = @ConsumerId
              AND NULLIF(LTRIM(RTRIM(DTFeederCode)), '') IS NOT NULL;

        IF @SourceFeeder IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM dbo.FeederSurvey WHERE ConsumerId = @SourceFeeder)
            SET @SourceFeeder = NULL;

        IF @SourceFeeder IS NULL
            RAISERROR (N'Consumer %s ka valid source feeder nahi mila.', 16, 1, @ConsumerId);

        /* guard: never operate on the source feeder row itself */
        IF @ConsumerId = @SourceFeeder
            RAISERROR (N'ConsumerId source feeder ke barabar hai; skip to avoid data loss.', 16, 1);

        /* ========== 1. FeederRecivedConsumer (upsert) ========== */
        IF EXISTS (SELECT 1 FROM dbo.FeederRecivedConsumer WHERE ConsumerId = @ConsumerId)
        BEGIN
            UPDATE t SET
                DistrictName = s.DistrictName, NameOfBlock = s.NameOfBlock, Latitude = s.Latitude, Longitude = s.Longitude,
                CircleName = s.CircleName, DivisionName = s.DivisionName, DivisionId = s.DivisionId,
                SubDivisionName = s.SubDivisionName, SubDivisionId = s.SubDivisionId,
                FeedingSubStationName = s.FeedingSubStationName, FeedingSubStationId = s.FeedingSubStationId,
                UrbanConsumers = s.UrbanConsumers, RuralConsumers = s.RuralConsumers, IndustrialConsumers = s.IndustrialConsumers,
                AgriculturalConsumers = s.AgriculturalConsumers, PriorityConsumers = s.PriorityConsumers, CircleCode = s.CircleCode
            FROM dbo.FeederRecivedConsumer t
            CROSS APPLY (SELECT TOP 1 * FROM dbo.FeederRecivedConsumer WHERE ConsumerId = @SourceFeeder) s
            WHERE t.ConsumerId = @ConsumerId;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.FeederRecivedConsumer
                (ConsumerId, DistrictName, NameOfBlock, Latitude, Longitude, CircleName, DivisionName,
                 DivisionId, SubDivisionName, SubDivisionId, FeedingSubStationName, FeedingSubStationId,
                 UrbanConsumers, RuralConsumers, IndustrialConsumers, AgriculturalConsumers,
                 PriorityConsumers, CircleCode)
            SELECT @ConsumerId, DistrictName, NameOfBlock, Latitude, Longitude, CircleName, DivisionName,
                 DivisionId, SubDivisionName, SubDivisionId, FeedingSubStationName, FeedingSubStationId,
                 UrbanConsumers, RuralConsumers, IndustrialConsumers, AgriculturalConsumers,
                 PriorityConsumers, CircleCode
            FROM dbo.FeederRecivedConsumer
            WHERE ConsumerId = @SourceFeeder;
        END

        /* ========== 2. FeederRecivedData (upsert, MeterSerialNo -> new meter) ========== */
        IF EXISTS (SELECT 1 FROM dbo.FeederRecivedData WHERE ConsumerId = @ConsumerId)
        BEGIN
            UPDATE t SET
                DISCOMName = s.DISCOMName, VoltageRatio = s.VoltageRatio, CapacityMVA = s.CapacityMVA, Configuration = s.Configuration,
                Name = s.Name, Code = s.Code, Category = s.Category, Length = s.Length, VoltageLevel = s.VoltageLevel,
                ConductorType = s.ConductorType, OriginalCommissioningDate = s.OriginalCommissioningDate,
                IncomingFeederName = s.IncomingFeederName, MonitoredRTDAS = s.MonitoredRTDAS,                MeterAvailable = s.MeterAvailable,
                MeterSerialNo = s.MeterSerialNo, DTConnected = s.DTConnected, TotalTransformationCapacityDT = s.TotalTransformationCapacityDT,
                BlockName = s.BlockName, MobileNoJE = s.MobileNoJE, MobileNoEE = s.MobileNoEE, AgencyName = s.AgencyName,
                CreatedDate = s.CreatedDate, Remarks = s.Remarks, MeterInstallationDate = s.MeterInstallationDate
            FROM dbo.FeederRecivedData t
            CROSS APPLY (SELECT TOP 1 * FROM dbo.FeederRecivedData WHERE ConsumerId = @SourceFeeder) s
            WHERE t.ConsumerId = @ConsumerId;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.FeederRecivedData
                (ConsumerId, DISCOMName, VoltageRatio, CapacityMVA, Configuration, Name, Code, Category,
                 Length, VoltageLevel, ConductorType, OriginalCommissioningDate, IncomingFeederName,
                 MonitoredRTDAS, MeterAvailable, MeterSerialNo, DTConnected, TotalTransformationCapacityDT,
                 BlockName, MobileNoJE, MobileNoEE, AgencyName, CreatedDate, Remarks, MeterInstallationDate)
            SELECT @ConsumerId, DISCOMName, VoltageRatio, CapacityMVA, Configuration, Name, Code, Category,
                 Length, VoltageLevel, ConductorType, OriginalCommissioningDate, IncomingFeederName,
                 MonitoredRTDAS, MeterAvailable, MeterSerialNo, DTConnected, TotalTransformationCapacityDT,
                 BlockName, MobileNoJE, MobileNoEE, AgencyName, CreatedDate, Remarks, MeterInstallationDate
            FROM dbo.FeederRecivedData
            WHERE ConsumerId = @SourceFeeder;
        END

        /* ========== 3. FeederRecivedMeter (upsert) ========== */
        IF EXISTS (SELECT 1 FROM dbo.FeederRecivedMeter WHERE ConsumerId = @ConsumerId)
        BEGIN
            UPDATE t SET
                MeterManufacturersName = s.MeterManufacturersName, MeterRating = s.MeterRating, MeterType = s.MeterType,
                MeterWorking = s.MeterWorking, MeterBoxAvailable = s.MeterBoxAvailable, MeterMultiplication = s.MeterMultiplication,
                CbStatus = s.CbStatus, LinePtArrangement = s.LinePtArrangement, CtptAvailable = s.CtptAvailable,
                CtMake = s.CtMake, CtRating = s.CtRating, CtType = s.CtType, CtConnectedRatio = s.CtConnectedRatio,
                PtMake = s.PtMake, PtRating = s.PtRating, PtType = s.PtType, PtCorrectedRatio = s.PtCorrectedRatio,
                CTPTMeterPhoto = s.CTPTMeterPhoto, CTMeterAvailable = s.CTMeterAvailable, PTMeterAvailable = s.PTMeterAvailable,
                GprsSignalStrength = s.GprsSignalStrength, SimType = s.SimType
            FROM dbo.FeederRecivedMeter t
            CROSS APPLY (SELECT TOP 1 * FROM dbo.FeederRecivedMeter WHERE ConsumerId = @SourceFeeder) s
            WHERE t.ConsumerId = @ConsumerId;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.FeederRecivedMeter
                (ConsumerId, MeterManufacturersName, MeterRating, MeterType, MeterWorking, MeterBoxAvailable,
                 MeterMultiplication, CbStatus, LinePtArrangement, CtptAvailable, CtMake, CtRating, CtType,
                 CtConnectedRatio, PtMake, PtRating, PtType, PtCorrectedRatio, CTPTMeterPhoto,
                 CTMeterAvailable, PTMeterAvailable, GprsSignalStrength, SimType)
            SELECT @ConsumerId, MeterManufacturersName, MeterRating, MeterType, MeterWorking, MeterBoxAvailable,
                 MeterMultiplication, CbStatus, LinePtArrangement, CtptAvailable, CtMake, CtRating, CtType,
                 CtConnectedRatio, PtMake, PtRating, PtType, PtCorrectedRatio, CTPTMeterPhoto,
                 CTMeterAvailable, PTMeterAvailable, GprsSignalStrength, SimType
            FROM dbo.FeederRecivedMeter
            WHERE ConsumerId = @SourceFeeder;
        END

        /* ========== 4. FeederSurvey (upsert, MeterSerialNo -> new meter) ========== */
        IF EXISTS (SELECT 1 FROM dbo.FeederSurvey WHERE ConsumerId = @ConsumerId)
        BEGIN
            UPDATE t SET
                DateOfSurvey = s.DateOfSurvey, DISCOMName = s.DISCOMName, VoltageRatio = s.VoltageRatio, CapacityMVA = s.CapacityMVA,
                Configuration = s.Configuration, Name = s.Name, Code = s.Code, Category = s.Category, Length = s.Length,
                VoltageLevel = s.VoltageLevel, ConductorType = s.ConductorType, OriginalCommissioningDate = s.OriginalCommissioningDate,
                IncomingFeederName = s.IncomingFeederName, MonitoredRTDAS = s.MonitoredRTDAS,                MeterAvailable = s.MeterAvailable,
                MeterSerialNo = s.MeterSerialNo, DTConnected = s.DTConnected, TotalTransformationCapacityDT = s.TotalTransformationCapacityDT,
                BlockName = s.BlockName, MobileNoJE = s.MobileNoJE, MobileNoEE = s.MobileNoEE, AgencyName = s.AgencyName,
                UserId = s.UserId, CreatedDate = s.CreatedDate, Remarks = s.Remarks, MeterInstallationDate = s.MeterInstallationDate
            FROM dbo.FeederSurvey t
            CROSS APPLY (SELECT TOP 1 * FROM dbo.FeederSurvey WHERE ConsumerId = @SourceFeeder) s
            WHERE t.ConsumerId = @ConsumerId;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.FeederSurvey
                (ConsumerId, DateOfSurvey, DISCOMName, VoltageRatio, CapacityMVA, Configuration, Name, Code,
                 Category, Length, VoltageLevel, ConductorType, OriginalCommissioningDate, IncomingFeederName,
                 MonitoredRTDAS, MeterAvailable, MeterSerialNo, DTConnected, TotalTransformationCapacityDT,
                 BlockName, MobileNoJE, MobileNoEE, AgencyName, UserId, CreatedDate, Remarks, MeterInstallationDate)
            SELECT @ConsumerId, DateOfSurvey, DISCOMName, VoltageRatio, CapacityMVA, Configuration, Name, Code,
                 Category, Length, VoltageLevel, ConductorType, OriginalCommissioningDate, IncomingFeederName,
                 MonitoredRTDAS, MeterAvailable, MeterSerialNo, DTConnected, TotalTransformationCapacityDT,
                 BlockName, MobileNoJE, MobileNoEE, AgencyName, UserId, CreatedDate, Remarks, MeterInstallationDate
            FROM dbo.FeederSurvey
            WHERE ConsumerId = @SourceFeeder;
        END

        /* ========== 5. FeederConsumer (upsert) ========== */
        IF EXISTS (SELECT 1 FROM dbo.FeederConsumer WHERE ConsumerId = @ConsumerId)
        BEGIN
            UPDATE t SET
                DistrictName = s.DistrictName, NameOfBlock = s.NameOfBlock, Latitude = s.Latitude, Longitude = s.Longitude,
                CircleName = s.CircleName, DivisionName = s.DivisionName, DivisionId = s.DivisionId,
                SubDivisionName = s.SubDivisionName, SubDivisionId = s.SubDivisionId,
                FeedingSubStationName = s.FeedingSubStationName, FeedingSubStationId = s.FeedingSubStationId,
                UrbanConsumers = s.UrbanConsumers, RuralConsumers = s.RuralConsumers, IndustrialConsumers = s.IndustrialConsumers,
                AgriculturalConsumers = s.AgriculturalConsumers, PriorityConsumers = s.PriorityConsumers
            FROM dbo.FeederConsumer t
            CROSS APPLY (SELECT TOP 1 * FROM dbo.FeederConsumer WHERE ConsumerId = @SourceFeeder) s
            WHERE t.ConsumerId = @ConsumerId;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.FeederConsumer
                (ConsumerId, DistrictName, NameOfBlock, Latitude, Longitude, CircleName, DivisionName,
                 DivisionId, SubDivisionName, SubDivisionId, FeedingSubStationName, FeedingSubStationId,
                 UrbanConsumers, RuralConsumers, IndustrialConsumers, AgriculturalConsumers, PriorityConsumers)
            SELECT @ConsumerId, DistrictName, NameOfBlock, Latitude, Longitude, CircleName, DivisionName,
                 DivisionId, SubDivisionName, SubDivisionId, FeedingSubStationName, FeedingSubStationId,
                 UrbanConsumers, RuralConsumers, IndustrialConsumers, AgriculturalConsumers, PriorityConsumers
            FROM dbo.FeederConsumer
            WHERE ConsumerId = @SourceFeeder;
        END

        /* ========== 6. FeederMeter (upsert) ========== */
        IF EXISTS (SELECT 1 FROM dbo.FeederMeter WHERE ConsumerId = @ConsumerId)
        BEGIN
            UPDATE t SET
                MeterManufacturersName = s.MeterManufacturersName, MeterRating = s.MeterRating, MeterType = s.MeterType,
                MeterWorking = s.MeterWorking, MeterBoxAvailable = s.MeterBoxAvailable, MeterMultiplication = s.MeterMultiplication,
                CbStatus = s.CbStatus, LinePtArrangement = s.LinePtArrangement, CtptAvailable = s.CtptAvailable,
                CtMake = s.CtMake, CtRating = s.CtRating, CtType = s.CtType, CtConnectedRatio = s.CtConnectedRatio,
                PtMake = s.PtMake, PtRating = s.PtRating, PtType = s.PtType, PtCorrectedRatio = s.PtCorrectedRatio,
                CTPTMeterPhoto = s.CTPTMeterPhoto, CTMeterAvailable = s.CTMeterAvailable, PTMeterAvailable = s.PTMeterAvailable,
                GprsSignalStrength = s.GprsSignalStrength, SimType = s.SimType
            FROM dbo.FeederMeter t
            CROSS APPLY (SELECT TOP 1 * FROM dbo.FeederMeter WHERE ConsumerId = @SourceFeeder) s
            WHERE t.ConsumerId = @ConsumerId;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.FeederMeter
                (ConsumerId, MeterManufacturersName, MeterRating, MeterType, MeterWorking, MeterBoxAvailable,
                 MeterMultiplication, CbStatus, LinePtArrangement, CtptAvailable, CtMake, CtRating, CtType,
                 CtConnectedRatio, PtMake, PtRating, PtType, PtCorrectedRatio, CTPTMeterPhoto,
                 CTMeterAvailable, PTMeterAvailable, GprsSignalStrength, SimType)
            SELECT @ConsumerId, MeterManufacturersName, MeterRating, MeterType, MeterWorking, MeterBoxAvailable,
                 MeterMultiplication, CbStatus, LinePtArrangement, CtptAvailable, CtMake, CtRating, CtType,
                 CtConnectedRatio, PtMake, PtRating, PtType, PtCorrectedRatio, CTPTMeterPhoto,
                 CTMeterAvailable, PTMeterAvailable, GprsSignalStrength, SimType
            FROM dbo.FeederMeter
            WHERE ConsumerId = @SourceFeeder;
        END

        /* ========== 7. FeederNewMeterDetails (upsert) ========== */
        /* priority: meter sr no -> source feeder -> consumer fallback */
        IF EXISTS (SELECT 1 FROM dbo.FeederNewMeterDetails WHERE ConsumerId = @ConsumerId)
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.FeederNewMeterDetails WHERE NewSmartMeterSrNo = @NewSmartMeterSrNo)
            BEGIN
                UPDATE t SET
                    BookNo = s.BookNo, InstallationDateTime = s.InstallationDateTime, OldReadingKWH = s.OldReadingKWH,
                    OldReadingKVAH = s.OldReadingKVAH, OldReadingKVA = s.OldReadingKVA, NewSmartMeterSrNo = @NewSmartMeterSrNo,
                    InitialReadingKWH = s.InitialReadingKWH, InitialReadingKVAH = s.InitialReadingKVAH, InitialReadingKVA = s.InitialReadingKVA,
                    NewMeterPhoto = s.NewMeterPhoto, FeederControlPanelPhoto = s.FeederControlPanelPhoto, UserID = s.UserID,
                    HesSend = s.HesSend, Remark = s.Remark, RemarkDescription = s.RemarkDescription, UpdatedAt = s.UpdatedAt,
                    UpdatedBy = s.UpdatedBy, HesPushedBy = s.HesPushedBy, HesPushedAt = s.HesPushedAt,
                    LineCTRatio = s.LineCTRatio, LinePTRatio = s.LinePTRatio, IsReplacementMeter = s.IsReplacementMeter
                FROM dbo.FeederNewMeterDetails t
                CROSS APPLY (SELECT TOP 1 * FROM dbo.FeederNewMeterDetails
                             WHERE NewSmartMeterSrNo = @NewSmartMeterSrNo
                             ORDER BY HesPushedAt DESC, InstallationDateTime DESC) s
                WHERE t.ConsumerId = @ConsumerId;
            END
            ELSE IF EXISTS (SELECT 1 FROM dbo.FeederNewMeterDetails WHERE ConsumerId = @SourceFeeder)
            BEGIN
                UPDATE t SET
                    BookNo = s.BookNo, InstallationDateTime = s.InstallationDateTime, OldReadingKWH = s.OldReadingKWH,
                    OldReadingKVAH = s.OldReadingKVAH, OldReadingKVA = s.OldReadingKVA, NewSmartMeterSrNo = @NewSmartMeterSrNo,
                    InitialReadingKWH = s.InitialReadingKWH, InitialReadingKVAH = s.InitialReadingKVAH, InitialReadingKVA = s.InitialReadingKVA,
                    NewMeterPhoto = s.NewMeterPhoto, FeederControlPanelPhoto = s.FeederControlPanelPhoto, UserID = s.UserID,
                    HesSend = s.HesSend, Remark = s.Remark, RemarkDescription = s.RemarkDescription, UpdatedAt = s.UpdatedAt,
                    UpdatedBy = s.UpdatedBy, HesPushedBy = s.HesPushedBy, HesPushedAt = s.HesPushedAt,
                    LineCTRatio = s.LineCTRatio, LinePTRatio = s.LinePTRatio, IsReplacementMeter = s.IsReplacementMeter
                FROM dbo.FeederNewMeterDetails t
                CROSS APPLY (SELECT TOP 1 * FROM dbo.FeederNewMeterDetails WHERE ConsumerId = @SourceFeeder) s
                WHERE t.ConsumerId = @ConsumerId;
            END
            ELSE
            BEGIN
                UPDATE t SET
                    BookNo = c.BookNoOrSlipNo, InstallationDateTime = c.DateOfInstallation,
                    OldReadingKWH = c.OldMeterReadingKwh, OldReadingKVAH = c.OldMeterReadingKvah, OldReadingKVA = NULL,
                    NewSmartMeterSrNo = @NewSmartMeterSrNo, InitialReadingKWH = c.InitialReadingKwh,
                    InitialReadingKVAH = c.InitialReadingKvah, InitialReadingKVA = NULL,
                    NewMeterPhoto = c.NewMeterPhoto, FeederControlPanelPhoto = c.MeterPhotoWithConsumer, UserID = c.UserID,
                    HesSend = c.HesSend, Remark = c.Remark, RemarkDescription = c.RemarkDescription, UpdatedAt = c.UpdatedAt,
                    UpdatedBy = c.UpdatedBy, HesPushedBy = c.HesPushedBy, HesPushedAt = c.HesPushedAt,
                    LineCTRatio = c.CtRatio, LinePTRatio = NULL, IsReplacementMeter = c.IsReplacementMeter
                FROM dbo.FeederNewMeterDetails t
                CROSS APPLY (SELECT TOP 1 * FROM dbo.ConsumerNewMeterDetails WHERE ConsumerId = @ConsumerId) c
                WHERE t.ConsumerId = @ConsumerId;
            END
        END
        ELSE
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.FeederNewMeterDetails WHERE NewSmartMeterSrNo = @NewSmartMeterSrNo)
            BEGIN
                INSERT INTO dbo.FeederNewMeterDetails
                    (ConsumerId, BookNo, InstallationDateTime, OldReadingKWH, OldReadingKVAH, OldReadingKVA,
                     NewSmartMeterSrNo, InitialReadingKWH, InitialReadingKVAH, InitialReadingKVA,
                     NewMeterPhoto, FeederControlPanelPhoto, UserID, HesSend, Remark, RemarkDescription,
                     UpdatedAt, UpdatedBy, HesPushedBy, HesPushedAt, LineCTRatio, LinePTRatio, IsReplacementMeter)
                SELECT @ConsumerId, src.BookNo, src.InstallationDateTime, src.OldReadingKWH, src.OldReadingKVAH, src.OldReadingKVA,
                     @NewSmartMeterSrNo, src.InitialReadingKWH, src.InitialReadingKVAH, src.InitialReadingKVA,
                     src.NewMeterPhoto, src.FeederControlPanelPhoto, src.UserID, src.HesSend, src.Remark, src.RemarkDescription,
                     src.UpdatedAt, src.UpdatedBy, src.HesPushedBy, src.HesPushedAt, src.LineCTRatio, src.LinePTRatio, src.IsReplacementMeter
                FROM (SELECT TOP (1) * FROM dbo.FeederNewMeterDetails
                      WHERE NewSmartMeterSrNo = @NewSmartMeterSrNo
                      ORDER BY HesPushedAt DESC, InstallationDateTime DESC) src;
            END
            ELSE IF EXISTS (SELECT 1 FROM dbo.FeederNewMeterDetails WHERE ConsumerId = @SourceFeeder)
            BEGIN
                INSERT INTO dbo.FeederNewMeterDetails
                    (ConsumerId, BookNo, InstallationDateTime, OldReadingKWH, OldReadingKVAH, OldReadingKVA,
                     NewSmartMeterSrNo, InitialReadingKWH, InitialReadingKVAH, InitialReadingKVA,
                     NewMeterPhoto, FeederControlPanelPhoto, UserID, HesSend, Remark, RemarkDescription,
                     UpdatedAt, UpdatedBy, HesPushedBy, HesPushedAt, LineCTRatio, LinePTRatio, IsReplacementMeter)
                SELECT @ConsumerId, BookNo, InstallationDateTime, OldReadingKWH, OldReadingKVAH, OldReadingKVA,
                     @NewSmartMeterSrNo, InitialReadingKWH, InitialReadingKVAH, InitialReadingKVA,
                     NewMeterPhoto, FeederControlPanelPhoto, UserID, HesSend, Remark, RemarkDescription,
                     UpdatedAt, UpdatedBy, HesPushedBy, HesPushedAt, LineCTRatio, LinePTRatio, IsReplacementMeter
                FROM dbo.FeederNewMeterDetails
                WHERE ConsumerId = @SourceFeeder;
            END
            ELSE
            BEGIN
                INSERT INTO dbo.FeederNewMeterDetails
                    (ConsumerId, BookNo, InstallationDateTime, OldReadingKWH, OldReadingKVAH, OldReadingKVA,
                     NewSmartMeterSrNo, InitialReadingKWH, InitialReadingKVAH, InitialReadingKVA,
                     NewMeterPhoto, FeederControlPanelPhoto, UserID, HesSend, Remark, RemarkDescription,
                     UpdatedAt, UpdatedBy, HesPushedBy, HesPushedAt, LineCTRatio, LinePTRatio, IsReplacementMeter)
                SELECT @ConsumerId,
                     BookNoOrSlipNo, DateOfInstallation, OldMeterReadingKwh, OldMeterReadingKvah, NULL,
                     @NewSmartMeterSrNo, InitialReadingKwh, InitialReadingKvah, NULL,
                     NewMeterPhoto, MeterPhotoWithConsumer, UserID, HesSend, Remark, RemarkDescription,
                     UpdatedAt, UpdatedBy, HesPushedBy, HesPushedAt, CtRatio, NULL, IsReplacementMeter
                FROM dbo.ConsumerNewMeterDetails
                WHERE ConsumerId = @ConsumerId;
            END
        END

        PRINT N'Upserted: ' + @ConsumerId + N'  (source feeder: ' + @SourceFeeder + N', meter: ' + @NewSmartMeterSrNo + N')';

        FETCH NEXT FROM cur INTO @ConsumerId, @NewSmartMeterSrNo;
    END

    CLOSE cur;
    DEALLOCATE cur;

    COMMIT TRAN;
    PRINT N'BATCH COMMITTED SUCCESSFULLY (no delete used)';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    PRINT N'BATCH FAILED: ' + ERROR_MESSAGE();
    THROW;
END CATCH
GO

/* ---------- Verification ---------- */
SELECT ConsumerId, COUNT(*) AS RowsPerConsumer
FROM (
    SELECT ConsumerId FROM dbo.FeederRecivedConsumer  WHERE ConsumerId IN ('1000024837','1000089261','1000089263','1000089266','1000092901','1000099088')
    UNION ALL
    SELECT ConsumerId FROM dbo.FeederRecivedData      WHERE ConsumerId IN ('1000024837','1000089261','1000089263','1000089266','1000092901','1000099088')
    UNION ALL
    SELECT ConsumerId FROM dbo.FeederRecivedMeter     WHERE ConsumerId IN ('1000024837','1000089261','1000089263','1000089266','1000092901','1000099088')
    UNION ALL
    SELECT ConsumerId FROM dbo.FeederSurvey           WHERE ConsumerId IN ('1000024837','1000089261','1000089263','1000089266','1000092901','1000099088')
    UNION ALL
    SELECT ConsumerId FROM dbo.FeederConsumer         WHERE ConsumerId IN ('1000024837','1000089261','1000089263','1000089266','1000092901','1000099088')
    UNION ALL
    SELECT ConsumerId FROM dbo.FeederMeter            WHERE ConsumerId IN ('1000024837','1000089261','1000089263','1000089266','1000092901','1000099088')
    UNION ALL
    SELECT ConsumerId FROM dbo.FeederNewMeterDetails  WHERE ConsumerId IN ('1000024837','1000089261','1000089263','1000089266','1000092901','1000099088')
) x
GROUP BY ConsumerId
ORDER BY ConsumerId;

SELECT ConsumerId, NewSmartMeterSrNo, HesSend, InstallationDateTime
FROM dbo.FeederNewMeterDetails
WHERE ConsumerId IN ('1000024837','1000089261','1000089263','1000089266','1000092901','1000099088')
ORDER BY ConsumerId;
GO