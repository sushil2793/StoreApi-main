/* =====================================================================
   Feeder tables : ConsumerId (old) -> NewConsumerId
   ---------------------------------------------------------------------
   Mapping :  OldConsumerId | NewSmartMeterSrNo | NewConsumerId
               10HA15      |    MZ0000019      |   1000024837
               10ED01      |    MZ0000021      |   1000089261
               10HA14      |    MZ0000022      |   1000089263
               10HH05      |    MZ0000073      |   1000089266
               10HA05      |    MZ0000239      |   1000092901
               10HA03      |    MZ0000240      |   1000099088

   Join Kaise Hota Hai:
     - FeederNewMeterDetails  : ConsumerId = OldConsumerId AND NewSmartMeterSrNo = Meter
     - Baaki 6 tables         : sirf ConsumerId = OldConsumerId

   Kaam:
     1) Naye ConsumerId pe pehle se padi GALAT row delete hoti hai
        (sirf tab jab us consumer ki old row maujood hai).
        FeederNewMeterDetails me sirf wo row delete hoti hai jiska meter
        mapping se match nahi karta.
     2) Old row ka ConsumerId = NewConsumerId kar diya jata hai.

   Sab ek transaction me - error aaya to pura rollback.
   ===================================================================== */
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Map TABLE
(
    OldConsumerId     varchar(50) NOT NULL PRIMARY KEY,
    NewSmartMeterSrNo varchar(50) NOT NULL,
    NewConsumerId     varchar(50) NOT NULL
);

INSERT INTO @Map (OldConsumerId, NewSmartMeterSrNo, NewConsumerId) VALUES
 ('10HA15', 'MZ0000019', '1000024837'),
 ('10ED01', 'MZ0000021', '1000089261'),
 ('10HA14', 'MZ0000022', '1000089263'),
 ('10HH05', 'MZ0000073', '1000089266'),
 ('10HA05', 'MZ0000239', '1000092901'),
 ('10HA03', 'MZ0000240', '1000099088');

BEGIN TRANSACTION;
BEGIN TRY

    /* ---------- STEP 1 : naye id pe padi galat row hatao ---------- */

    DELETE f
    FROM dbo.FeederNewMeterDetails f
    JOIN @Map m ON f.ConsumerId = m.NewConsumerId
    WHERE ISNULL(f.NewSmartMeterSrNo, '') <> m.NewSmartMeterSrNo
      AND EXISTS (SELECT 1 FROM dbo.FeederNewMeterDetails o
                  WHERE o.ConsumerId = m.OldConsumerId
                    AND o.NewSmartMeterSrNo = m.NewSmartMeterSrNo);

    DELETE t FROM dbo.FeederRecivedConsumer t JOIN @Map m ON t.ConsumerId = m.NewConsumerId
    WHERE EXISTS (SELECT 1 FROM dbo.FeederRecivedConsumer o WHERE o.ConsumerId = m.OldConsumerId);

    DELETE t FROM dbo.FeederRecivedData t JOIN @Map m ON t.ConsumerId = m.NewConsumerId
    WHERE EXISTS (SELECT 1 FROM dbo.FeederRecivedData o WHERE o.ConsumerId = m.OldConsumerId);

    DELETE t FROM dbo.FeederRecivedMeter t JOIN @Map m ON t.ConsumerId = m.NewConsumerId
    WHERE EXISTS (SELECT 1 FROM dbo.FeederRecivedMeter o WHERE o.ConsumerId = m.OldConsumerId);

    DELETE t FROM dbo.FeederSurvey t JOIN @Map m ON t.ConsumerId = m.NewConsumerId
    WHERE EXISTS (SELECT 1 FROM dbo.FeederSurvey o WHERE o.ConsumerId = m.OldConsumerId);

    DELETE t FROM dbo.FeederMeter t JOIN @Map m ON t.ConsumerId = m.NewConsumerId
    WHERE EXISTS (SELECT 1 FROM dbo.FeederMeter o WHERE o.ConsumerId = m.OldConsumerId);

    DELETE t FROM dbo.FeederConsumer t JOIN @Map m ON t.ConsumerId = m.NewConsumerId
    WHERE EXISTS (SELECT 1 FROM dbo.FeederConsumer o WHERE o.ConsumerId = m.OldConsumerId);

    /* ---------- STEP 2 : old row ko naye id pe le jao ---------- */

    UPDATE f SET f.ConsumerId = m.NewConsumerId
    FROM dbo.FeederNewMeterDetails f
    JOIN @Map m ON f.ConsumerId = m.OldConsumerId
               AND f.NewSmartMeterSrNo = m.NewSmartMeterSrNo;

    UPDATE t SET t.ConsumerId = m.NewConsumerId
    FROM dbo.FeederRecivedConsumer t JOIN @Map m ON t.ConsumerId = m.OldConsumerId;

    UPDATE t SET t.ConsumerId = m.NewConsumerId
    FROM dbo.FeederRecivedData t JOIN @Map m ON t.ConsumerId = m.OldConsumerId;

    UPDATE t SET t.ConsumerId = m.NewConsumerId
    FROM dbo.FeederRecivedMeter t JOIN @Map m ON t.ConsumerId = m.OldConsumerId;

    UPDATE t SET t.ConsumerId = m.NewConsumerId
    FROM dbo.FeederSurvey t JOIN @Map m ON t.ConsumerId = m.OldConsumerId;

    UPDATE t SET t.ConsumerId = m.NewConsumerId
    FROM dbo.FeederMeter t JOIN @Map m ON t.ConsumerId = m.OldConsumerId;

    UPDATE t SET t.ConsumerId = m.NewConsumerId
    FROM dbo.FeederConsumer t JOIN @Map m ON t.ConsumerId = m.OldConsumerId;

    COMMIT TRANSACTION;
    PRINT 'DONE : ConsumerId change ho gaya.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT 'FAILED, rollback ho gaya: ' + ERROR_MESSAGE();
    THROW;
END CATCH

/* ---------- CHECK ---------- */

/* (1) naye id ke saath consumer + meter */
SELECT m.OldConsumerId, m.NewConsumerId, m.NewSmartMeterSrNo,
       f.NewSmartMeterSrNo AS MeterAbhi
FROM @Map m
LEFT JOIN dbo.FeederNewMeterDetails f ON f.ConsumerId = m.NewConsumerId;

/* (2) purana id bacha to nahi (0 rows aana chahiye) */
SELECT 'FeederRecivedConsumer' AS TableName, ConsumerId FROM dbo.FeederRecivedConsumer WHERE ConsumerId IN (SELECT OldConsumerId FROM @Map)
UNION ALL SELECT 'FeederRecivedData',     ConsumerId FROM dbo.FeederRecivedData     WHERE ConsumerId IN (SELECT OldConsumerId FROM @Map)
UNION ALL SELECT 'FeederRecivedMeter',    ConsumerId FROM dbo.FeederRecivedMeter    WHERE ConsumerId IN (SELECT OldConsumerId FROM @Map)
UNION ALL SELECT 'FeederSurvey',          ConsumerId FROM dbo.FeederSurvey          WHERE ConsumerId IN (SELECT OldConsumerId FROM @Map)
UNION ALL SELECT 'FeederMeter',           ConsumerId FROM dbo.FeederMeter           WHERE ConsumerId IN (SELECT OldConsumerId FROM @Map)
UNION ALL SELECT 'FeederConsumer',        ConsumerId FROM dbo.FeederConsumer        WHERE ConsumerId IN (SELECT OldConsumerId FROM @Map)
UNION ALL SELECT 'FeederNewMeterDetails', ConsumerId FROM dbo.FeederNewMeterDetails WHERE ConsumerId IN (SELECT OldConsumerId FROM @Map);
