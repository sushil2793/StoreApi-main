USE [StoreDB];
GO

/* =============================================================================
   FIELD AUDIT HISTORY  (SABHI edit/update fields ka old -> new history)
   Run once on StoreDB (local + production). Safe to re-run (CREATE OR ALTER).

   Source: dbo.AUDIT_LOG (field-level audit, written by SYSTEM_AUDIT_LOG)
   Scope : ALL columns (Line CT/PT ratio, readings, meter no, address, etc.)

   API: GET /api/AuditLog/GetFieldHistory
        GET /api/AuditLog/GetFieldOptions
        GET /api/AuditLog/GetTableOptions
   UI : Audit Logs page -> "Edit / Update History" tab
   ============================================================================= */

/* Friendly labels - ek jagah maintain hote hain, teeno procs inhe use karte hain */
CREATE OR ALTER FUNCTION dbo.FIELD_AUDIT_TABLE_LABEL (@TableName VARCHAR(100))
RETURNS VARCHAR(150)
AS
BEGIN
    RETURN CASE UPPER(LTRIM(RTRIM(ISNULL(@TableName, ''))))
        WHEN 'CONSUMERNEWMETERDETAILS' THEN 'Consumer New Meter'
        WHEN 'DTCNEWMETERDETAILS'      THEN 'DTC New Meter'
        WHEN 'DTNEWMETERDETAILS'       THEN 'DT New Meter'
        WHEN 'FEEDERNEWMETERDETAILS'   THEN 'Feeder New Meter'
        WHEN 'HTCNEWMETERDETAILS'      THEN 'HTC New Meter'
        WHEN 'CONSUMERSURVEY'          THEN 'Consumer Survey'
        WHEN 'CONSUMERSURVEYMETER'     THEN 'Consumer Survey Meter'
        WHEN 'DTCSURVEY'               THEN 'DTC Survey'
        WHEN 'DTSURVEY'                THEN 'DT Survey'
        WHEN 'FEEDERSURVEY'            THEN 'Feeder Survey'
        WHEN 'HTCSURVEY'               THEN 'HTC Survey'
        ELSE @TableName
    END;
END
GO

CREATE OR ALTER FUNCTION dbo.FIELD_AUDIT_COLUMN_LABEL (@ColumnName VARCHAR(100))
RETURNS VARCHAR(150)
AS
BEGIN
    RETURN CASE UPPER(LTRIM(RTRIM(ISNULL(@ColumnName, ''))))
        WHEN 'LINECTRATIO'                  THEN 'Line CT Ratio'
        WHEN 'LINEPTRATIO'                  THEN 'Line PT Ratio'
        WHEN 'CTRATIO'                      THEN 'CT Ratio'
        WHEN 'LTCTRATING'                   THEN 'LT CT Rating'
        WHEN 'BOOKNO'                       THEN 'Book No'
        WHEN 'BOOKNOORSLIPNO'               THEN 'Book No / Slip No'
        WHEN 'NEWSMARTMETERSRNO'            THEN 'New Smart Meter Sr No'
        WHEN 'METERNO'                      THEN 'Meter No'
        WHEN 'CORRECTMETERNO'               THEN 'Correct Meter No'
        WHEN 'METERTYPE'                    THEN 'Meter Type'
        WHEN 'METERMAKE'                    THEN 'Meter Make'
        WHEN 'METERBOXSTATUS'               THEN 'Meter Box Status'
        WHEN 'METERLOCATION'                THEN 'Meter Location'
        WHEN 'METERREADING'                 THEN 'Meter Reading'
        WHEN 'INITIALREADINGKWH'            THEN 'Initial Reading kWh'
        WHEN 'INITIALREADINGKVAH'           THEN 'Initial Reading kVAh'
        WHEN 'INITIALREADINGKVA'            THEN 'Initial Reading kVA'
        WHEN 'OLDREADINGKWH'                THEN 'Old Reading kWh'
        WHEN 'OLDREADINGKVAH'               THEN 'Old Reading kVAh'
        WHEN 'OLDREADINGKVA'                THEN 'Old Reading kVA'
        WHEN 'OLDMETERREADINGKWH'           THEN 'Old Meter Reading kWh'
        WHEN 'OLDMETERREADINGKVAH'          THEN 'Old Meter Reading kVAh'
        WHEN 'INITIALNETMETERIMPORTREADING' THEN 'Initial Net Meter Import Reading'
        WHEN 'INITIALNETMETEREXPORTREADING' THEN 'Initial Net Meter Export Reading'
        WHEN 'CONSUMERNAME'                 THEN 'Consumer Name'
        WHEN 'CONSUMERADDRESS'              THEN 'Consumer Address'
        WHEN 'CORRECTCONSUMERADDRESS'       THEN 'Corrected Consumer Address'
        WHEN 'CONSUMERMOBILENO'             THEN 'Consumer Mobile No'
        WHEN 'CONSUMERRESPONSE'             THEN 'Consumer Response'
        WHEN 'AADHARNO'                     THEN 'Aadhar No'
        WHEN 'IDENTITYTYPE'                 THEN 'Identity Type'
        WHEN 'DISTRICT'                     THEN 'District'
        WHEN 'DIVISION'                     THEN 'Division'
        WHEN 'SUBDIVISION'                  THEN 'Subdivision'
        WHEN 'ZONE'                         THEN 'Zone'
        WHEN 'CIRCLEWISE'                   THEN 'Circle'
        WHEN 'SUBSTATION'                   THEN 'Substation'
        WHEN 'SUBSTATIONCODE'               THEN 'Substation Code'
        WHEN 'DTNAME'                       THEN 'DT Name'
        WHEN 'DTCODE'                       THEN 'DT Code'
        WHEN 'DTFEEDER'                     THEN 'DT Feeder'
        WHEN 'DTFEEDERCODE'                 THEN 'DT Feeder Code'
        WHEN 'LATITUDE'                     THEN 'Latitude'
        WHEN 'LONGITUDE'                    THEN 'Longitude'
        WHEN 'TARRIFNAME'                   THEN 'Tariff Name'
        WHEN 'BALANCEOFPREPAIDMETER'        THEN 'Balance of Prepaid Meter'
        WHEN 'EXISTINGRETURNMETER'          THEN 'Existing Return Meter'
        WHEN 'OLDMETERSTATUSATINSTALLATION' THEN 'Old Meter Status at Installation'
        ELSE @ColumnName
    END;
END
GO

CREATE OR ALTER PROCEDURE dbo.GET_FIELD_AUDIT_HISTORY
    @UserID     INT          = NULL,   -- NULL/0 = all users
    @TableName  VARCHAR(100) = NULL,   -- NULL = all tables
    @ColumnName VARCHAR(100) = NULL,   -- NULL = all fields
    @Search     VARCHAR(150) = NULL,   -- ConsumerId / PrimaryKey / UserName / FullName / ColumnName
    @FromDate   DATETIME     = NULL,
    @ToDate     DATETIME     = NULL,
    @PageNo     INT          = 1,
    @PageSize   INT          = 50
AS
BEGIN
    SET NOCOUNT ON;

    IF @PageNo IS NULL OR @PageNo < 1 SET @PageNo = 1;
    IF @PageSize IS NULL OR @PageSize < 1 SET @PageSize = 50;
    IF @PageSize > 5000 SET @PageSize = 5000;
    IF @UserID IS NOT NULL AND @UserID <= 0 SET @UserID = NULL;

    DECLARE @From DATE = @FromDate, @To DATE = @ToDate;
    SET @Search = NULLIF(LTRIM(RTRIM(@Search)), '');
    SET @TableName = NULLIF(LTRIM(RTRIM(@TableName)), '');
    SET @ColumnName = NULLIF(LTRIM(RTRIM(@ColumnName)), '');

    DECLARE @Total INT;

    ;WITH Filtered AS
    (
        SELECT a.AuditID
        FROM dbo.AUDIT_LOG a WITH (NOLOCK)
        LEFT JOIN dbo.Users u WITH (NOLOCK) ON u.UserID = a.ChangedBy
        WHERE (@UserID IS NULL OR a.ChangedBy = @UserID)
          AND (@TableName IS NULL OR a.TableName = @TableName)
          AND (@ColumnName IS NULL OR UPPER(LTRIM(RTRIM(a.ColumnName))) = UPPER(@ColumnName))
          AND (@From IS NULL OR a.ChangedDate >= @From)
          AND (@To IS NULL OR a.ChangedDate < DATEADD(DAY, 1, @To))
          AND (@Search IS NULL
               OR a.PrimaryKey LIKE '%' + @Search + '%'
               OR a.ColumnName LIKE '%' + @Search + '%'
               OR u.UserName LIKE '%' + @Search + '%'
               OR u.FullName LIKE '%' + @Search + '%')
    )
    SELECT @Total = COUNT(*) FROM Filtered;

    IF @Total > 0 AND (@PageNo - 1) * @PageSize >= @Total
        SET @PageNo = ((@Total - 1) / @PageSize) + 1;

    SELECT
        a.AuditID,
        a.TableName,
        dbo.FIELD_AUDIT_TABLE_LABEL(a.TableName) AS TableLabel,
        a.PrimaryKey,
        LTRIM(RTRIM(REPLACE(REPLACE(a.PrimaryKey, 'ID : ', ''), 'ID:', ''))) AS ConsumerId,
        ISNULL(LTRIM(RTRIM(a.Operation)), '') AS Operation,
        a.ColumnName,
        dbo.FIELD_AUDIT_COLUMN_LABEL(a.ColumnName) AS ColumnLabel,
        ISNULL(NULLIF(LTRIM(RTRIM(a.OldValue)), ''), 'NULL') AS OldValue,
        ISNULL(NULLIF(LTRIM(RTRIM(a.NewValue)), ''), 'NULL') AS NewValue,
        a.ChangedBy,
        ISNULL(u.UserName, '') AS UserName,
        ISNULL(u.FullName, '') AS FullName,
        ISNULL(u.RoleType, '') AS RoleType,
        a.ChangedDate,
        @Total AS TotalCount
    FROM dbo.AUDIT_LOG a WITH (NOLOCK)
    LEFT JOIN dbo.Users u WITH (NOLOCK) ON u.UserID = a.ChangedBy
    WHERE (@UserID IS NULL OR a.ChangedBy = @UserID)
      AND (@TableName IS NULL OR a.TableName = @TableName)
      AND (@ColumnName IS NULL OR UPPER(LTRIM(RTRIM(a.ColumnName))) = UPPER(@ColumnName))
      AND (@From IS NULL OR a.ChangedDate >= @From)
      AND (@To IS NULL OR a.ChangedDate < DATEADD(DAY, 1, @To))
      AND (@Search IS NULL
           OR a.PrimaryKey LIKE '%' + @Search + '%'
           OR a.ColumnName LIKE '%' + @Search + '%'
           OR u.UserName LIKE '%' + @Search + '%'
           OR u.FullName LIKE '%' + @Search + '%')
    ORDER BY a.ChangedDate DESC, a.AuditID DESC
    OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
END
GO

/* Distinct fields for the UI "Field" dropdown (optional table filter) */
CREATE OR ALTER PROCEDURE dbo.GET_FIELD_AUDIT_COLUMNS
    @TableName VARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @TableName = NULLIF(LTRIM(RTRIM(@TableName)), '');

    SELECT
        a.ColumnName,
        dbo.FIELD_AUDIT_COLUMN_LABEL(a.ColumnName) AS ColumnLabel,
        COUNT(*) AS ChangeCount
    FROM dbo.AUDIT_LOG a WITH (NOLOCK)
    WHERE (@TableName IS NULL OR a.TableName = @TableName)
    GROUP BY a.ColumnName
    ORDER BY a.ColumnName;
END
GO

/* Distinct tables for the UI "Table" dropdown */
CREATE OR ALTER PROCEDURE dbo.GET_FIELD_AUDIT_TABLES
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        a.TableName,
        dbo.FIELD_AUDIT_TABLE_LABEL(a.TableName) AS TableLabel,
        COUNT(*) AS ChangeCount
    FROM dbo.AUDIT_LOG a WITH (NOLOCK)
    GROUP BY a.TableName
    ORDER BY COUNT(*) DESC;
END
GO

/* ---------------- VERIFY ---------------- */
PRINT '--- Field audit history (latest 10, all fields) ---';
EXEC dbo.GET_FIELD_AUDIT_HISTORY @PageNo = 1, @PageSize = 10;

PRINT '--- Distinct fields ---';
EXEC dbo.GET_FIELD_AUDIT_COLUMNS;

PRINT '--- Distinct tables ---';
EXEC dbo.GET_FIELD_AUDIT_TABLES;
GO
