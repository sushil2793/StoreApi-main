USE [StoreDB];
GO

/* =============================================================================
   RATIO AUDIT HISTORY  (Line CT Ratio / Line PT Ratio old -> new history)
   Run once on StoreDB (local + production). Safe to re-run (CREATE OR ALTER).

   Source: dbo.AUDIT_LOG (field-level audit, written by SYSTEM_AUDIT_LOG)
   Columns covered: LINECTRATIO, LINEPTRATIO (all new-meter tables)

   API: GET /api/AuditLog/GetRatioHistory
   UI : Audit Logs page -> "Line CT/PT Ratio History" tab
   ============================================================================= */

CREATE OR ALTER PROCEDURE dbo.GET_RATIO_AUDIT_HISTORY
    @UserID    INT          = NULL,   -- NULL/0 = all users
    @TableName VARCHAR(100) = NULL,   -- NULL = all tables
    @Search    VARCHAR(150) = NULL,   -- ConsumerId / UserName / FullName
    @FromDate  DATETIME     = NULL,
    @ToDate    DATETIME     = NULL,
    @PageNo    INT          = 1,
    @PageSize  INT          = 50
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

    DECLARE @Total INT;

    ;WITH Filtered AS
    (
        SELECT a.AuditID
        FROM dbo.AUDIT_LOG a WITH (NOLOCK)
        LEFT JOIN dbo.Users u WITH (NOLOCK) ON u.UserID = a.ChangedBy
        WHERE UPPER(a.ColumnName) IN ('LINECTRATIO', 'LINEPTRATIO')
          AND (@UserID IS NULL OR a.ChangedBy = @UserID)
          AND (@TableName IS NULL OR a.TableName = @TableName)
          AND (@From IS NULL OR a.ChangedDate >= @From)
          AND (@To IS NULL OR a.ChangedDate < DATEADD(DAY, 1, @To))
          AND (@Search IS NULL
               OR a.PrimaryKey LIKE '%' + @Search + '%'
               OR u.UserName LIKE '%' + @Search + '%'
               OR u.FullName LIKE '%' + @Search + '%')
    )
    SELECT @Total = COUNT(*) FROM Filtered;

    IF @Total > 0 AND (@PageNo - 1) * @PageSize >= @Total
        SET @PageNo = ((@Total - 1) / @PageSize) + 1;

    SELECT
        a.AuditID,
        a.TableName,
        CASE UPPER(a.TableName)
            WHEN 'CONSUMERNEWMETERDETAILS' THEN 'Consumer'
            WHEN 'DTCNEWMETERDETAILS'      THEN 'DTC'
            WHEN 'DTNEWMETERDETAILS'       THEN 'DT'
            WHEN 'FEEDERNEWMETERDETAILS'   THEN 'Feeder'
            WHEN 'HTCNEWMETERDETAILS'      THEN 'HTC'
            ELSE a.TableName
        END AS TableLabel,
        a.PrimaryKey,
        LTRIM(RTRIM(REPLACE(REPLACE(a.PrimaryKey, 'ID : ', ''), 'ID:', ''))) AS ConsumerId,
        a.ColumnName,
        CASE UPPER(a.ColumnName)
            WHEN 'LINECTRATIO' THEN 'Line CT Ratio'
            WHEN 'LINEPTRATIO' THEN 'Line PT Ratio'
            ELSE a.ColumnName
        END AS ColumnLabel,
        ISNULL(NULLIF(a.OldValue, ''), 'NULL') AS OldValue,
        ISNULL(NULLIF(a.NewValue, ''), 'NULL') AS NewValue,
        a.ChangedBy,
        ISNULL(u.UserName, '') AS UserName,
        ISNULL(u.FullName, '') AS FullName,
        ISNULL(u.RoleType, '') AS RoleType,
        a.ChangedDate,
        @Total AS TotalCount
    FROM dbo.AUDIT_LOG a WITH (NOLOCK)
    LEFT JOIN dbo.Users u WITH (NOLOCK) ON u.UserID = a.ChangedBy
    WHERE UPPER(a.ColumnName) IN ('LINECTRATIO', 'LINEPTRATIO')
      AND (@UserID IS NULL OR a.ChangedBy = @UserID)
      AND (@TableName IS NULL OR a.TableName = @TableName)
      AND (@From IS NULL OR a.ChangedDate >= @From)
      AND (@To IS NULL OR a.ChangedDate < DATEADD(DAY, 1, @To))
      AND (@Search IS NULL
           OR a.PrimaryKey LIKE '%' + @Search + '%'
           OR u.UserName LIKE '%' + @Search + '%'
           OR u.FullName LIKE '%' + @Search + '%')
    ORDER BY a.ChangedDate DESC, a.AuditID DESC
    OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
END
GO

/* ---------------- VERIFY ---------------- */
PRINT '--- Ratio audit history (latest 20) ---';
EXEC dbo.GET_RATIO_AUDIT_HISTORY @PageNo = 1, @PageSize = 20;
GO
