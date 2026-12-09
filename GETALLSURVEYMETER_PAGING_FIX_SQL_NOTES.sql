USE [StoreDB];
GO

/* =============================================================================
   GETALLSURVEYMETER - PAGING (FETCH 0 ROWS) FIX
   Error: "The number of rows provided for a FETCH clause must be greater then zero."
   Cause: API request me `length = 0` aata hai (Swagger/AgGrid default), proc
          `FETCH NEXT @RecordLength ROWS ONLY` chala deta tha -> SQL error 500.
   Fix  : length NULL/0/<-1 -> 500 rows default; -1 -> All; PageNumber guard.
          ToDate ko end-of-day tak include kiya (< next day).

   Endpoint: POST /api/Survey/GetAllSurveyMeterRender
   Run once on StoreDB (local + production). Safe to re-run (CREATE OR ALTER).
   ============================================================================= */

CREATE OR ALTER PROCEDURE [dbo].[GETALLSURVEYMETER]
    @FromDate DATE = NULL,
    @ToDate DATE = NULL,
    @SearchColumn VARCHAR(200) = NULL,
    @SearchValue VARCHAR(300) = NULL,
    @RecordLength INT = 10,
    @PageNumber INT = 0,
    @USERID INT,
    @ROLETYPE VARCHAR(20)
AS
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

BEGIN
    /* ---- paging guards (yahi 500 error ki root cause thi) ---- */
    IF @RecordLength IS NULL OR @RecordLength = 0 OR @RecordLength < -1
        SET @RecordLength = 500;          -- 0/NULL = default 500 rows
    IF @PageNumber IS NULL OR @PageNumber < 0
        SET @PageNumber = 0;

    DECLARE @TABLE_USERID TABLE (USERID INT)

    INSERT INTO @TABLE_USERID
    SELECT * FROM GET_USER_ID(@USERID, @ROLETYPE)

    SELECT
        CS.*,
        CM.*,
        U.FullName AS SurveyorName,
        U.MobileNo AS SurveyorMobileNo,
        CASE
            WHEN U.RoleType = 'Subcontractor'
                 AND UM.RoleType = 'Contractor'
                THEN UM.FullName
            WHEN U.RoleType = 'Contractor'
                THEN U.FullName
            ELSE U.FullName
        END AS ContractorName
    FROM ConsumerSurvey CS
    INNER JOIN ConsumerSurveyMeter CM ON CS.ConsumerId = CM.ConsumerId
    INNER JOIN USERS U ON CS.UserId = U.UserID
    LEFT JOIN @TABLE_USERID US ON CS.UserId = US.USERID
    LEFT JOIN Users SU ON SU.UserId = @USERID AND CS.Subdivision = SU.UserName
    LEFT JOIN USERS UM ON U.CreatedBy = UM.UserID
    WHERE
        (@ROLETYPE = 'Superadmin' OR @ROLETYPE = 'SurveyInspect' OR
         (@ROLETYPE = 'Subdivision' AND SU.UserID IS NOT NULL) OR US.UserId IS NOT NULL)
        AND (@FromDate IS NULL OR CS.CreatedDate >= @FromDate)
        AND (@ToDate IS NULL OR CS.CreatedDate < DATEADD(DAY, 1, @ToDate))
        AND (
            @SearchColumn IS NULL OR @SearchColumn = '' OR
            (@SearchColumn = 'ConsumerId' AND CS.ConsumerId LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'NewConsumerId' AND CS.NewConsumerId LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'CircleWise' AND CS.CircleWise LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'Division' AND CS.Division LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'Subdivision' AND CS.Subdivision LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'Substation' AND CS.Substation LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'DTFeeder' AND CS.DTFeeder LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'DTName' AND CS.DTName LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'ConsumerName' AND CS.ConsumerName LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'MeterNo' AND CM.MeterNo LIKE '%' + @SearchValue + '%') OR
            (@SearchColumn = 'MeterType' AND CM.MeterType LIKE '%' + @SearchValue + '%')
        )
    ORDER BY CS.CreatedDate DESC
    OFFSET CASE WHEN @RecordLength = -1 THEN 0 ELSE @PageNumber * @RecordLength END ROWS
    FETCH NEXT CASE WHEN @RecordLength = -1 THEN 2147483647 ELSE @RecordLength END ROWS ONLY;
END;
GO

/* ---------------- VERIFY ---------------- */
PRINT '--- length=0 (pehle 500 error deta tha) ---';
EXEC dbo.GETALLSURVEYMETER
    @FromDate = NULL, @ToDate = NULL,
    @SearchColumn = 'NewConsumerId', @SearchValue = '1000000001',
    @RecordLength = 0, @PageNumber = 0, @USERID = 36, @ROLETYPE = 'Contractor';

PRINT '--- length=-1 (All) count ---';
EXEC dbo.GETALLSURVEYMETER
    @SearchColumn = 'NewConsumerId', @SearchValue = '1000000001',
    @RecordLength = -1, @PageNumber = 0, @USERID = 36, @ROLETYPE = 'Contractor';
GO
