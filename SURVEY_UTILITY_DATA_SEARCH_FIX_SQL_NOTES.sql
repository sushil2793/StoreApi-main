USE [StoreDB];
GO

/* =============================================================================
   SURVEY UTILITY DATA - SEARCH / LENGTH FIX
   -----------------------------------------------------------------------------
   Problem: POST /api/Survey/GetAllSurveyUtilityData with
            {"length":0,"searchColumn":"NewConsumerNo","searchValue":"1006000007"}
            returns {"success":true,"data":[]} even though the row exists.
   Causes : [1] proc FETCH NEXT @RecordLength ROWS ONLY -> length 0 = zero rows.
            [2] proc supports only 'customerNo' and 'MeterType'; the UI dropdown
                sends NewConsumerNo / CircleWise / Division / Subdivision /
                Substation / DTFeeder / DTName / ConsumerName / MeterNo /
                DistrictName - all were ignored.
            [3] WHERE clause OR/AND precedence:
                  (@RoleType IN ('Superadmin','SurveyInspect'))
                  OR (@RoleType='Subdivision' AND ...) AND (search...)
                For Superadmin/SurveyInspect the search block never applied.
   Fix    : CREATE OR ALTER dbo.GETALLSURVEYUTILITYDATA with role scope and
            search scope in separate parentheses, every UI search column mapped,
            and length 0 (or any non-positive value other than -1) treated as
            the default page size 500. -1 still means All (100000000).
   Idempotent: safe to re-run. No data UPDATE/DELETE. SELECT shape unchanged.
   Deploy order: PEHLE ye SQL, phir (agar UI change ho to) UI build. API DLL
                 change NAHI hai.
   ============================================================================= */

CREATE OR ALTER PROCEDURE [dbo].[GETALLSURVEYUTILITYDATA]
    @RoleType VARCHAR(30),
    @SearchValue VARCHAR(300),
    @CreatedBy INT,
    @RecordLength INT,
    @SearchColumn VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT FS.*, FM.*, FC.*
    FROM SurveyRecivedData FS
    INNER JOIN SurveyRecivedConsumer FC ON FS.ConsumerId = FC.ConsumerId
    INNER JOIN SurveyRecivedMeter FM ON FS.ConsumerId = FM.ConsumerId
    LEFT JOIN Users SU ON SU.UserId = @CreatedBy AND FC.Subdivision = SU.UserName
    WHERE
        (
            @RoleType IN ('Superadmin', 'SurveyInspect')
            OR (@RoleType = 'Subdivision' AND SU.UserID IS NOT NULL)
        )
        AND
        (
            ISNULL(@SearchColumn, '') = ''
            OR ISNULL(@SearchValue, '') = ''
            OR CASE LOWER(LTRIM(RTRIM(ISNULL(@SearchColumn, ''))))
                    WHEN 'customerno' THEN
                        CASE WHEN FS.ConsumerId LIKE '%' + @SearchValue + '%'
                               OR FS.NewConsumerId LIKE '%' + @SearchValue + '%'
                             THEN 1 ELSE 0 END
                    WHEN 'newconsumerno' THEN
                        CASE WHEN FS.NewConsumerId LIKE '%' + @SearchValue + '%'
                               OR FS.ConsumerId LIKE '%' + @SearchValue + '%'
                             THEN 1 ELSE 0 END
                    WHEN 'circlewise' THEN
                        CASE WHEN FC.CircleWise LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'division' THEN
                        CASE WHEN FC.Division LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'subdivision' THEN
                        CASE WHEN FC.Subdivision LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'substation' THEN
                        CASE WHEN FC.Substation LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'dtfeeder' THEN
                        CASE WHEN FC.DTFeeder LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'dtname' THEN
                        CASE WHEN FC.DTName LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'consumername' THEN
                        CASE WHEN FC.ConsumerName LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'meterno' THEN
                        CASE WHEN FM.MeterNo LIKE '%' + @SearchValue + '%'
                               OR FM.CorrectMeterNo LIKE '%' + @SearchValue + '%'
                             THEN 1 ELSE 0 END
                    WHEN 'districtname' THEN
                        CASE WHEN FC.District LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'district' THEN
                        CASE WHEN FC.District LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    WHEN 'metertype' THEN
                        CASE WHEN FM.MeterType LIKE '%' + @SearchValue + '%' THEN 1 ELSE 0 END
                    ELSE 1
                END = 1
        )
    ORDER BY FS.ConsumerId DESC
    OFFSET 0 ROWS
    FETCH NEXT CASE WHEN @RecordLength = -1 THEN 100000000
                    WHEN @RecordLength <= 0 THEN 500
                    ELSE @RecordLength END ROWS ONLY;
END;
GO

/* ---------------- VERIFY ---------------- */
SELECT
    CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.GETALLSURVEYUTILITYDATA'))
              LIKE '%newconsumerno%' THEN 1 ELSE 0 END AS ProcHasNewConsumerNo,
    CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.GETALLSURVEYUTILITYDATA'))
              LIKE '%WHEN @RecordLength <= 0 THEN 500%' THEN 1 ELSE 0 END AS ProcHasLengthZeroGuard;

/* User smoke test - should return exactly 1 row: ConsumerId 1006000007 */
EXEC dbo.GETALLSURVEYUTILITYDATA
    @RoleType = 'Superadmin',
    @SearchValue = '1006000007',
    @CreatedBy = 620,
    @RecordLength = 0,
    @SearchColumn = 'NewConsumerNo';
GO
