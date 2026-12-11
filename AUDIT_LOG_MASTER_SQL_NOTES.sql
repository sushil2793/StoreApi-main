USE [StoreDB];
GO

/* =============================================================================
   AUDIT LOG - MASTER SCRIPT (single file - production par bas yehi F5 karo)
   -----------------------------------------------------------------------------
   Isme sab kuch hai (idempotent, safe to re-run):
     0) Pre-deploy backup (existing definitions ka snapshot - result save karo)
     1) dbo.UserActivityLog me OldValue/NewValue columns
     2) Friendly label functions (FIELD_AUDIT_TABLE_LABEL / FIELD_AUDIT_COLUMN_LABEL)
     3) SAVE_USER_ACTIVITY_LOG      - insert (old/new included, 40KB cap)
     4) GET_USER_ACTIVITY_LOGS      - list + filters + paging (old/new included)
     5) GET_RECENT_FIELD_CHANGES    - EDIT ke baad recent AUDIT_LOG changes
     6) GET_FIELD_AUDIT_HISTORY     - Edit/Update History tab (all fields)
     7) GET_FIELD_AUDIT_COLUMNS     - Field dropdown
     8) GET_FIELD_AUDIT_TABLES      - Table dropdown
     9) SYSTEM_AUDIT_LOG            - trigger-mode me proc-level audit skip (duplicate na bane)
    10) AUTO UPDATE TRIGGERS        - SAB dbo tables (PK wale) par old/new audit - koi edit/update chhoote na
    11) Verify (columns, procs, params, triggers, smoke tests with ROLLBACK)

   NOTE:
   - Meter update procs (jo AUDIT_LOG likhte hain) is file me NAHI hain -
     wo `AUDIT_RETENTION_AND_RATIO_FIX.sql` se pehle deploy ho chuke hain.
   - Old activity rows ka OldValue/NewValue NULL rahega (backfill nahi hota).
   - Deploy order: SQL (ye file) -> API DLL -> UI dist -> IIS restart.
   ============================================================================= */

/* ============================ 0. PRE-DEPLOY BACKUP ============================
   Run se pehle ye result grid se file me save karo (SSMS: Results -> File).
   Rollback chahiye to in definitions ko ALTER karke wapas chala do.
   ============================================================================= */
SELECT o.name AS ObjectName, o.type_desc, m.definition AS CurrentDefinition
FROM sys.objects o
JOIN sys.sql_modules m ON m.object_id = o.object_id
WHERE o.name IN (
    'SAVE_USER_ACTIVITY_LOG', 'GET_USER_ACTIVITY_LOGS', 'GET_RECENT_FIELD_CHANGES',
    'GET_FIELD_AUDIT_HISTORY', 'GET_FIELD_AUDIT_COLUMNS', 'GET_FIELD_AUDIT_TABLES',
    'FIELD_AUDIT_TABLE_LABEL', 'FIELD_AUDIT_COLUMN_LABEL'
);
GO

/* ============================ 1. OLD/NEW COLUMNS ============================ */
IF COL_LENGTH('dbo.UserActivityLog', 'OldValue') IS NULL
BEGIN
    ALTER TABLE dbo.UserActivityLog ADD OldValue NVARCHAR(MAX) NULL;
    PRINT 'Added column: OldValue';
END
GO

IF COL_LENGTH('dbo.UserActivityLog', 'NewValue') IS NULL
BEGIN
    ALTER TABLE dbo.UserActivityLog ADD NewValue NVARCHAR(MAX) NULL;
    PRINT 'Added column: NewValue';
END
GO

/* ============================ 2. LABEL FUNCTIONS ============================ */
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

/* ============================ 3. SAVE USER ACTIVITY LOG ============================ */
CREATE OR ALTER PROCEDURE dbo.SAVE_USER_ACTIVITY_LOG
    @UserID      INT           = NULL,
    @UserName    VARCHAR(150)  = NULL,
    @FullName    VARCHAR(150)  = NULL,
    @RoleType    VARCHAR(50)   = NULL,
    @Action      VARCHAR(30)   = NULL,
    @Module      VARCHAR(100)  = NULL,
    @ActionName  VARCHAR(150)  = NULL,
    @EntityID    VARCHAR(50)   = NULL,
    @Description VARCHAR(500)  = NULL,
    @RequestData NVARCHAR(MAX) = NULL,
    @IPAddress   VARCHAR(50)   = NULL,
    @UserAgent   VARCHAR(300)  = NULL,
    @StatusCode  INT           = NULL,
    @DurationMs  INT           = NULL,
    @OldValue    NVARCHAR(MAX) = NULL,
    @NewValue    NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        INSERT INTO dbo.UserActivityLog
        (
            UserID, UserName, FullName, RoleType, Action, Module, ActionName,
            EntityID, Description, RequestData, OldValue, NewValue,
            IPAddress, UserAgent, StatusCode, DurationMs, CreatedDate
        )
        VALUES
        (
            @UserID, @UserName, @FullName, @RoleType, @Action, @Module, @ActionName,
            @EntityID, @Description, LEFT(@RequestData, 40000),
            LEFT(@OldValue, 40000), LEFT(@NewValue, 40000),
            @IPAddress, @UserAgent, @StatusCode, @DurationMs, GETDATE()
        );
    END TRY
    BEGIN CATCH
        -- Audit fail-safe: insert fail ho to caller flow kabhi na toote.
    END CATCH
END
GO

/* ============================ 4. GET USER ACTIVITY LOGS ============================ */
CREATE OR ALTER PROCEDURE dbo.GET_USER_ACTIVITY_LOGS
    @UserID   INT          = NULL,
    @Action   VARCHAR(30)  = NULL,
    @Module   VARCHAR(100) = NULL,
    @FromDate DATETIME     = NULL,
    @ToDate   DATETIME     = NULL,
    @Search   VARCHAR(150) = NULL,
    @PageNo   INT          = 1,
    @PageSize INT          = 50        -- -1 = All rows (no paging)
AS
BEGIN
    SET NOCOUNT ON;

    IF @PageNo IS NULL OR @PageNo < 1 SET @PageNo = 1;
    IF @PageSize IS NULL OR @PageSize = 0 SET @PageSize = 50;
    IF @PageSize > 5000 SET @PageSize = 5000;

    DECLARE @AllRows BIT = CASE WHEN @PageSize < 0 THEN 1 ELSE 0 END;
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
        CASE WHEN @AllRows = 1 OR RowNum <= @PageSize THEN 1 ELSE 0 END AS InCurrentPage
    FROM LogData
    WHERE @AllRows = 1
       OR (RowNum > (@PageNo - 1) * @PageSize
       AND RowNum <= @PageNo * @PageSize)
    ORDER BY CreatedDate DESC, LogID DESC;
END
GO

/* ============================ 5. GET RECENT FIELD CHANGES ============================ */
CREATE OR ALTER PROCEDURE dbo.GET_RECENT_FIELD_CHANGES
    @ChangedBy       INT          = NULL,
    @LookbackSeconds INT          = 120,
    @EntityID        VARCHAR(50)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @ChangedBy IS NULL OR @ChangedBy <= 0 RETURN;
    IF @LookbackSeconds IS NULL OR @LookbackSeconds < 5 SET @LookbackSeconds = 120;
    IF @LookbackSeconds > 900 SET @LookbackSeconds = 900;
    SET @EntityID = NULLIF(LTRIM(RTRIM(@EntityID)), '');

    SELECT TOP (50)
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
        0 AS TotalCount
    FROM dbo.AUDIT_LOG a WITH (NOLOCK)
    LEFT JOIN dbo.Users u WITH (NOLOCK) ON u.UserID = a.ChangedBy
    WHERE a.ChangedBy = @ChangedBy
      AND a.ChangedDate >= DATEADD(SECOND, -@LookbackSeconds, GETDATE())
      AND (@EntityID IS NULL OR a.PrimaryKey LIKE '%' + @EntityID + '%')
    ORDER BY a.AuditID DESC;
END
GO

/* ============================ 6. FIELD AUDIT HISTORY ============================ */
CREATE OR ALTER PROCEDURE dbo.GET_FIELD_AUDIT_HISTORY
    @UserID     INT          = NULL,   -- NULL/0 = all users
    @TableName  VARCHAR(100) = NULL,   -- NULL = all tables
    @ColumnName VARCHAR(100) = NULL,   -- NULL = all fields
    @Search     VARCHAR(150) = NULL,   -- ConsumerId / PrimaryKey / UserName / FullName / ColumnName
    @FromDate   DATETIME     = NULL,
    @ToDate     DATETIME     = NULL,
    @PageNo     INT          = 1,
    @PageSize   INT          = 50        -- -1 = All rows (no paging)
AS
BEGIN
    SET NOCOUNT ON;

    IF @PageNo IS NULL OR @PageNo < 1 SET @PageNo = 1;
    IF @PageSize IS NULL OR @PageSize = 0 SET @PageSize = 50;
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

    IF @PageSize > 0 AND @Total > 0 AND (@PageNo - 1) * @PageSize >= @Total
        SET @PageNo = ((@Total - 1) / @PageSize) + 1;

    ;WITH Numbered AS
    (
        SELECT
            a.AuditID, a.TableName, a.PrimaryKey, a.Operation, a.ColumnName,
            a.OldValue, a.NewValue, a.ChangedBy, a.ChangedDate,
            u.UserName, u.FullName, u.RoleType,
            ROW_NUMBER() OVER (ORDER BY a.ChangedDate DESC, a.AuditID DESC) AS RowNum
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
    SELECT
        AuditID,
        TableName,
        dbo.FIELD_AUDIT_TABLE_LABEL(TableName) AS TableLabel,
        PrimaryKey,
        LTRIM(RTRIM(REPLACE(REPLACE(PrimaryKey, 'ID : ', ''), 'ID:', ''))) AS ConsumerId,
        ISNULL(LTRIM(RTRIM(Operation)), '') AS Operation,
        ColumnName,
        dbo.FIELD_AUDIT_COLUMN_LABEL(ColumnName) AS ColumnLabel,
        ISNULL(NULLIF(LTRIM(RTRIM(OldValue)), ''), 'NULL') AS OldValue,
        ISNULL(NULLIF(LTRIM(RTRIM(NewValue)), ''), 'NULL') AS NewValue,
        ChangedBy,
        ISNULL(UserName, '') AS UserName,
        ISNULL(FullName, '') AS FullName,
        ISNULL(RoleType, '') AS RoleType,
        ChangedDate,
        @Total AS TotalCount
    FROM Numbered
    WHERE @PageSize < 0
       OR (RowNum > (@PageNo - 1) * @PageSize
       AND RowNum <= @PageNo * @PageSize)
    ORDER BY RowNum;
END
GO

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

/* ============================ 9. SYSTEM_AUDIT_LOG: duplicate suppression ============================
   API connections pe (AuditTriggerMode=1) triggers hi AUDIT_LOG likhte hain.
   Isliye purane proc-level SYSTEM_AUDIT_LOG calls ko is mode me no-op kar diya -
   warna har edit ki 2 rows (proc + trigger) banengi. Baaki connections (SSMS/jobs)
   par purana behaviour bilkul same rehta hai.
   ==================================================================================================== */
CREATE OR ALTER PROCEDURE [dbo].[SYSTEM_AUDIT_LOG]
    @CHANGE_STRING NVARCHAR(MAX),
    @USER_ID INT
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(CAST(SESSION_CONTEXT(N'AuditTriggerMode') AS INT), 0) = 1
        RETURN;

    SET @CHANGE_STRING=STUFF(@CHANGE_STRING, LEN(@CHANGE_STRING) - 1, 1, '')

    INSERT INTO dbo.AUDIT_LOG
    (
        TableName,
        PrimaryKey,
        Operation,
        ChangedBy,
        ChangedDate,
        ColumnName,
        OldValue,
        NewValue
    )
    SELECT 
      j.TABLE_NAME,
      j.PRIMARY_KEY,
      'U',
      @USER_ID,
      GETDATE(),
      j.COLUMN_NAME,
      j.OLD_VALUE,
      j.NEW_VALUE
    FROM OPENJSON(@CHANGE_STRING, '$')
    WITH (
      TABLE_NAME NVARCHAR(100),
      COLUMN_NAME NVARCHAR(100),
      PRIMARY_KEY NVARCHAR(200),
      OLD_VALUE NVARCHAR(MAX),
      NEW_VALUE NVARCHAR(MAX)
    ) AS j
END;
GO

/* ============================ 10. AUTO UPDATE TRIGGERS (SAB dbo tables) ============================
   Har PK wale dbo table par AFTER UPDATE trigger generate hota hai.
   - Sirf changed columns audit hote hain (old <> new).
   - ChangedBy = API request user (SESSION_CONTEXT AuditUserID se).
   - Triggers sirf tab likhte hain jab AuditTriggerMode=1 ho (API connections).
   - TableName/PrimaryKey format purane AUDIT_LOG jaisa hi hai: 'ID : <pk>'.
   - Re-run safe: TR_AUDIT_* triggers drop ho ke dobara bante hain.
   ================================================================================================== */
SET NOCOUNT ON;

DECLARE @dropSql NVARCHAR(MAX) = N'';
SELECT @dropSql = @dropSql
       + N'DROP TRIGGER IF EXISTS ' + QUOTENAME(SCHEMA_NAME(t.schema_id)) + N'.' + QUOTENAME(tr.name) + N';' + CHAR(10)
FROM sys.triggers tr
JOIN sys.tables t ON t.object_id = tr.parent_id
WHERE tr.name LIKE N'TR_AUDIT[_]%';

IF LEN(@dropSql) > 0
    EXEC sp_executesql @dropSql;
GO

DECLARE @oid INT, @schemaName SYSNAME, @tableName SYSNAME;

DECLARE table_cursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.object_id, s.name, t.name
    FROM sys.tables t
    JOIN sys.schemas s ON s.schema_id = t.schema_id
    WHERE t.is_ms_shipped = 0
      AND s.name = N'dbo'
      AND t.name NOT IN (N'AUDIT_LOG', N'UserActivityLog', N'AuditRetentionPolicy',
                         N'SurveyDeleteBackup', N'__EFMigrationsHistory', N'sysdiagrams')
      AND t.name NOT LIKE N'Hangfire%'
      AND EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = t.object_id AND i.is_primary_key = 1);

OPEN table_cursor;
FETCH NEXT FROM table_cursor INTO @oid, @schemaName, @tableName;

WHILE @@FETCH_STATUS = 0
BEGIN
    DECLARE @pkJoin NVARCHAR(MAX), @pkDisplay NVARCHAR(MAX), @cols NVARCHAR(MAX);
    SET @pkJoin = NULL; SET @pkDisplay = NULL; SET @cols = NULL;

    SELECT
        @pkJoin = STRING_AGG(CONVERT(NVARCHAR(MAX), N'i.' + QUOTENAME(c.name) + N' = d.' + QUOTENAME(c.name)), N' AND ')
                   WITHIN GROUP (ORDER BY ic.key_ordinal),
        @pkDisplay = STRING_AGG(CONVERT(NVARCHAR(MAX), N'CONVERT(NVARCHAR(200), d.' + QUOTENAME(c.name) + N')'), N' + N''|'' + ')
                   WITHIN GROUP (ORDER BY ic.key_ordinal)
    FROM sys.indexes i
    JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
    JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
    WHERE i.object_id = @oid AND i.is_primary_key = 1;

    SELECT @cols = STRING_AGG(
        CONVERT(NVARCHAR(MAX),
        N'            (''' + REPLACE(c.name, '''', '''''') + N''', ' +
        N'LEFT(CONVERT(NVARCHAR(MAX), d.' + QUOTENAME(c.name) + N'), 4000), ' +
        N'LEFT(CONVERT(NVARCHAR(MAX), i.' + QUOTENAME(c.name) + N'), 4000))'),
        N',' + CHAR(10))
    FROM sys.columns c
    JOIN sys.types ty ON ty.user_type_id = c.user_type_id
    WHERE c.object_id = @oid
      AND c.is_computed = 0
      AND ty.name NOT IN (N'timestamp', N'rowversion', N'image', N'text', N'ntext',
                          N'geography', N'geometry', N'hierarchyid', N'sql_variant');

    IF @pkJoin IS NOT NULL AND @pkDisplay IS NOT NULL AND @cols IS NOT NULL
    BEGIN
        DECLARE @trName NVARCHAR(128) = LEFT(N'TR_AUDIT_' + @tableName, 128);

        DECLARE @trSql NVARCHAR(MAX) = N'
CREATE OR ALTER TRIGGER ' + QUOTENAME(@schemaName) + N'.' + QUOTENAME(@trName) + N'
ON ' + QUOTENAME(@schemaName) + N'.' + QUOTENAME(@tableName) + N' AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF ISNULL(CAST(SESSION_CONTEXT(N''AuditTriggerMode'') AS INT), 0) <> 1
        RETURN;

    DECLARE @uid INT = ISNULL(TRY_CAST(SESSION_CONTEXT(N''AuditUserID'') AS INT), 0);

    INSERT INTO dbo.AUDIT_LOG (TableName, PrimaryKey, Operation, ChangedBy, ChangedDate, ColumnName, OldValue, NewValue)
    SELECT N''' + REPLACE(@tableName, '''', '''''') + N''',
           CONCAT(N''ID : '', ' + @pkDisplay + N'),
           ''U'',
           @uid,
           GETDATE(),
           v.ColumnName,
           v.OldValue,
           v.NewValue
    FROM inserted i
    JOIN deleted d ON ' + @pkJoin + N'
    CROSS APPLY (VALUES
' + @cols + N'
    ) v(ColumnName, OldValue, NewValue)
    WHERE ISNULL(v.OldValue, N'''') <> ISNULL(v.NewValue, N'''');
END';

        EXEC sp_executesql @trSql;
    END

    FETCH NEXT FROM table_cursor INTO @oid, @schemaName, @tableName;
END

CLOSE table_cursor;
DEALLOCATE table_cursor;
GO

/* ============================ 11. VERIFY (post-deploy) ============================ */
PRINT '--- 1) Columns (2 rows expected: OldValue, NewValue / nvarchar) ---';
SELECT name, TYPE_NAME(user_type_id) AS DataType, max_length
FROM sys.columns
WHERE object_id = OBJECT_ID('dbo.UserActivityLog')
  AND name IN ('OldValue', 'NewValue');

PRINT '--- 2) Procs (6 rows expected) ---';
SELECT name AS ProcName
FROM sys.procedures
WHERE name IN (
    'SAVE_USER_ACTIVITY_LOG', 'GET_USER_ACTIVITY_LOGS', 'GET_RECENT_FIELD_CHANGES',
    'GET_FIELD_AUDIT_HISTORY', 'GET_FIELD_AUDIT_COLUMNS', 'GET_FIELD_AUDIT_TABLES'
)
ORDER BY name;

PRINT '--- 3) New params (OldValue/NewValue/LookbackSeconds/EntityID present hona chahiye) ---';
SELECT p.name AS ProcName, pa.name AS ParamName
FROM sys.procedures p
JOIN sys.parameters pa ON pa.object_id = p.object_id
WHERE p.name IN ('SAVE_USER_ACTIVITY_LOG', 'GET_RECENT_FIELD_CHANGES')
  AND pa.name IN ('@OldValue', '@NewValue', '@ChangedBy', '@LookbackSeconds', '@EntityID')
ORDER BY p.name, pa.name;

PRINT '--- 4) Smoke test (insert -> read -> ROLLBACK; koi row save nahi hogi) ---';
BEGIN TRAN;

EXEC dbo.SAVE_USER_ACTIVITY_LOG
     @UserID = 0, @UserName = 'verify', @Action = 'EDIT',
     @Module = 'AuditMasterVerify', @ActionName = 'Verify',
     @OldValue = '[{"field":"Line CT Ratio","value":"100/5A"}]',
     @NewValue = '[{"field":"Line CT Ratio","value":"600/5A"}]';

SELECT TOP (1) LogID, OldValue, NewValue
FROM dbo.UserActivityLog
WHERE Module = 'AuditMasterVerify'
ORDER BY LogID DESC;

ROLLBACK;

PRINT '--- 5) Field history smoke (latest 3) ---';
EXEC dbo.GET_FIELD_AUDIT_HISTORY @PageNo = 1, @PageSize = 3;

PRINT '--- 6) Auto update triggers (sab PK wale dbo tables par 1-1) ---';
SELECT COUNT(*) AS AuditTriggerCount
FROM sys.triggers
WHERE name LIKE N'TR_AUDIT[_]%';

PRINT '--- 7) Trigger smoke test (Users update -> AUDIT_LOG row -> ROLLBACK) ---';
BEGIN TRAN;

EXEC sys.sp_set_session_context @key = N'AuditUserID', @value = 3;
EXEC sys.sp_set_session_context @key = N'AuditTriggerMode', @value = 1;

UPDATE dbo.Users SET FullName = FullName + N'_AUDITTEST' WHERE UserID = 3;

SELECT TOP (3) TableName, PrimaryKey, Operation, ColumnName, OldValue, NewValue, ChangedBy
FROM dbo.AUDIT_LOG
WHERE TableName = N'Users' AND ChangedBy = 3
ORDER BY AuditID DESC;

EXEC sys.sp_set_session_context @key = N'AuditTriggerMode', @value = NULL;
EXEC sys.sp_set_session_context @key = N'AuditUserID', @value = NULL;

ROLLBACK;

PRINT '--- 8) Proc-level audit suppression check (mode=1 => PASS/suppressed) ---';
BEGIN TRAN;

DECLARE @AuditCountBefore INT = (SELECT COUNT(*) FROM dbo.AUDIT_LOG);
EXEC sys.sp_set_session_context @key = N'AuditTriggerMode', @value = 1;

EXEC dbo.SYSTEM_AUDIT_LOG
     N'[{"TABLE_NAME":"X","COLUMN_NAME":"Y","PRIMARY_KEY":"ID : 1","OLD_VALUE":"a","NEW_VALUE":"b"},]',
     3;

SELECT CASE WHEN (SELECT COUNT(*) FROM dbo.AUDIT_LOG) = @AuditCountBefore
            THEN 'PASS (suppressed)' ELSE 'FAIL (duplicate row)' END AS SuppressionCheck;

EXEC sys.sp_set_session_context @key = N'AuditTriggerMode', @value = NULL;

ROLLBACK;
GO
