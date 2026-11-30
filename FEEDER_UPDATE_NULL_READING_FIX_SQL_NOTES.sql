SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   FIX (27-Nov-2026): FEEDER New Meter edit pe 500 / SQL 515
   "Cannot insert the value NULL into column 'OldReadingKWH'"
   Reason: edit form kuch fields blank bhejta hai -> proc NOT NULL
   reading columns me NULL set karne ki koshish karta hai.
   Fix: BookNo + saare readings par same empty/NULL guard jo
   NewSmartMeterSrNo / photos / ratios par pehle se hai.
   RUN ON: StoreDB (idempotent - CREATE OR ALTER)
   ===================================================================== */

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
     BookNo =
     CASE WHEN @BookNo IS NULL OR @BookNo = ''
          THEN BookNo ELSE @BookNo END,
     OldReadingKWH =
     CASE WHEN @OldReadingKWH IS NULL OR @OldReadingKWH = ''
          THEN OldReadingKWH ELSE @OldReadingKWH END,
     OldReadingKVAH =
     CASE WHEN @OldReadingKVAH IS NULL OR @OldReadingKVAH = ''
          THEN OldReadingKVAH ELSE @OldReadingKVAH END,
     OldReadingKVA =
     CASE WHEN @OldReadingKVA IS NULL OR @OldReadingKVA = ''
          THEN OldReadingKVA ELSE @OldReadingKVA END,
     NewSmartMeterSrNo =
     CASE
         WHEN @NewSmartMeterSrNo IS NULL OR @NewSmartMeterSrNo = ''
         THEN NewSmartMeterSrNo
         ELSE UPPER(@NewSmartMeterSrNo)
     END,
     InitialReadingKWH =
     CASE WHEN @InitialReadingKWH IS NULL OR @InitialReadingKWH = ''
          THEN InitialReadingKWH ELSE @InitialReadingKWH END,
     InitialReadingKVAH =
     CASE WHEN @InitialReadingKVAH IS NULL OR @InitialReadingKVAH = ''
          THEN InitialReadingKVAH ELSE @InitialReadingKVAH END,
     InitialReadingKVA =
     CASE WHEN @InitialReadingKVA IS NULL OR @InitialReadingKVA = ''
          THEN InitialReadingKVA ELSE @InitialReadingKVA END,
     NewMeterPhoto =
     CASE WHEN @NewMeterPhoto IS NULL OR @NewMeterPhoto = ''
          THEN NewMeterPhoto ELSE @NewMeterPhoto END,
     FeederControlPanelPhoto =
     CASE WHEN @FeederControlPanelPhoto IS NULL OR @FeederControlPanelPhoto = ''
          THEN FeederControlPanelPhoto ELSE @FeederControlPanelPhoto END,
     LineCTRatio =
     CASE WHEN @LineCTRatio IS NULL OR @LineCTRatio = ''
          THEN LineCTRatio ELSE @LineCTRatio END,
     LinePTRatio =
     CASE WHEN @LinePTRatio IS NULL OR @LinePTRatio = ''
          THEN LinePTRatio ELSE @LinePTRatio END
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
     ']')
 INTO @AUDIT_STRING_TABLE(CHANGE_STRING)
 WHERE CONSUMERID = @ConsumerId;

 SELECT TOP 1 @CHANGE_STRING = CHANGE_STRING FROM @AUDIT_STRING_TABLE;

 IF @CHANGE_STRING IS NOT NULL
    AND LTRIM(RTRIM(@CHANGE_STRING)) NOT IN ('', '[', ']', '[]')
 BEGIN
     EXEC SYSTEM_AUDIT_LOG @CHANGE_STRING, @UserId;
 END
END
GO

SELECT
    CASE WHEN EXISTS (SELECT 1 FROM sys.parameters p JOIN sys.objects o ON p.object_id=o.object_id WHERE o.name='UpdateFeederNewMeterDetails' AND p.name='@LineCTRatio') THEN 1 ELSE 0 END AS HasLineCTRatio,
    CASE WHEN EXISTS (SELECT 1 FROM sys.parameters p JOIN sys.objects o ON p.object_id=o.object_id WHERE o.name='UpdateFeederNewMeterDetails' AND p.name='@LinePTRatio') THEN 1 ELSE 0 END AS HasLinePTRatio,
    (SELECT COUNT(*) FROM sys.parameters p JOIN sys.objects o ON p.object_id=o.object_id WHERE o.name='UpdateFeederNewMeterDetails') AS ParamCount;
