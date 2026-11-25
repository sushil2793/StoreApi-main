/* =====================================================================
   NSC ROW KO "INSTALLED" MARK KARO  (meter pehle se install hai)
   ---------------------------------------------------------------------
   Case: meter MZ1038512 pehle se dbo.ConsumerNewMeterDetails me install
   pada hai (IsReplacementMeter = 4, yani NSC install flow se), lekin
   dbo.NewServiceConnectionRequest me uski row abhi bhi PENDING hai.

   Ye script NSC row ko meter ke hisaab se INSTALLED mark karti hai:
     - AccountId matching: ConsumerNewMeterDetails.ConsumerId = NSC.AccountId
     - InstalledMeterSrNo  = ConsumerNewMeterDetails.NewSmartMeterSrNo
     - InstalledAt         = ConsumerNewMeterDetails.DateOfInstallation
     - InstalledBy         = ConsumerNewMeterDetails.UserID (jisne install kiya)
     - InstallRemarks      = manual mark ka note (audit ke liye)

   Idempotent: dobara chalane par kuch nahi badlega (already INSTALLED
   rows skip ho jaati hain).

   NOTE: @NewMeterSrNo apne meter serial par set karo.
   ===================================================================== */

SET NOCOUNT ON;
/* DB me indexed view hone ki wajah se ye zaroori hain */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;

DECLARE @NewMeterSrNo varchar(50) = 'MZ1038512';
DECLARE @Remark      varchar(500) = 'Manually marked INSTALLED from ConsumerNewMeterDetails';

/* ---------------------------------------------------------------------
   1) PEHLE DEKHO - kya update hoga (dry run)
   --------------------------------------------------------------------- */
SELECT  n.Id,
        n.AccountId,
        n.RequestId,
        n.NewMeterSrNo          AS NscNewMeterSrNo,
        n.MiStatus,
        n.InstalledMeterSrNo,
        c.NewSmartMeterSrNo     AS CsmMeterSrNo,
        c.DateOfInstallation,
        c.UserID                AS InstallUserId,
        c.IsReplacementMeter
  FROM dbo.NewServiceConnectionRequest n
  JOIN dbo.ConsumerNewMeterDetails c ON c.ConsumerId = n.AccountId
 WHERE c.NewSmartMeterSrNo = @NewMeterSrNo;

/* ---------------------------------------------------------------------
   2) UPDATE (ek transaction me)
   --------------------------------------------------------------------- */
BEGIN TRY
    BEGIN TRANSACTION;

    UPDATE n
       SET n.MiStatus           = 'INSTALLED',
           n.InstalledMeterSrNo = c.NewSmartMeterSrNo,
           n.InstalledAt        = ISNULL(c.DateOfInstallation, GETDATE()),
           n.InstalledBy        = ISNULL(c.UserID, n.InstalledBy),
           n.InstallRemarks     = @Remark
      FROM dbo.NewServiceConnectionRequest n
      JOIN dbo.ConsumerNewMeterDetails c ON c.ConsumerId = n.AccountId
     WHERE c.NewSmartMeterSrNo = @NewMeterSrNo
       AND ISNULL(n.MiStatus, '') <> 'INSTALLED';

    DECLARE @Rows int = @@ROWCOUNT;

    COMMIT TRANSACTION;

    SELECT @Rows AS RowsUpdated;   -- 1 = update hua, 0 = pehle se INSTALLED tha
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SELECT ERROR_MESSAGE() AS ErrorMessage;
END CATCH;

/* ---------------------------------------------------------------------
   3) VERIFY
   --------------------------------------------------------------------- */
SELECT Id, AccountId, RequestId, NewMeterSrNo, MiStatus,
       InstalledMeterSrNo, InstalledAt, InstalledBy, InstallRemarks
  FROM dbo.NewServiceConnectionRequest
 WHERE InstalledMeterSrNo = @NewMeterSrNo
    OR AccountId IN (SELECT ConsumerId FROM dbo.ConsumerNewMeterDetails
                      WHERE NewSmartMeterSrNo = @NewMeterSrNo)
 ORDER BY Id DESC;

/* ---------------------------------------------------------------------
   4) ROLLBACK (galat row update ho gaya ho to)
   ---------------------------------------------------------------------
   UPDATE dbo.NewServiceConnectionRequest
      SET MiStatus = 'PENDING', InstalledMeterSrNo = NULL,
          InstalledAt = NULL, InstalledBy = NULL, InstallRemarks = NULL
    WHERE InstalledMeterSrNo = 'MZ1038512';
   --------------------------------------------------------------------- */
