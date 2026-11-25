using Dapper;
using SmartMeterAdmin.Services.Dapper_ORM;
using SmartMeterAdmin.ViewModel.NewServiceConnection;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.Extensions.Logging;

namespace SmartMeterAdmin.Services.NewServiceConnection
{
    public class NewServiceConnectionService : INewServiceConnection
    {
        private readonly IDapper _dapper;
        private readonly HttpClient _httpClient;
        private readonly ILogger<NewServiceConnectionService> _logger;

        private const string WfmUrl = "http://localhost:6005/api/wfm/getMeterReplacementData";
        private const string WfmBasicAuth = "TVpSOm16ckAxMjM=";

        public NewServiceConnectionService(IDapper dapper, HttpClient httpClient, ILogger<NewServiceConnectionService> logger)
        {
            _dapper = dapper;
            _httpClient = httpClient;
            _logger = logger;
        }

        public async Task<NewServiceConnectionSyncResult> SyncFromWfmAsync()
        {
            try
            {
                var rows = await FetchWfmRowsAsync();

                var mapped = rows
                    .Select(MapRow)
                    .Where(r => !string.IsNullOrWhiteSpace(r["AccountId"]))
                    .ToList();

                if (mapped.Count == 0)
                {
                    _logger.LogWarning("NSC sync: WFM se 0 rows aayi, table touch nahi hui.");
                    return new NewServiceConnectionSyncResult { Inserted = 0, Updated = 0 };
                }

                var json = JsonSerializer.Serialize(mapped);

                var parameters = new DynamicParameters();
                parameters.Add("@Json", json);

                var result = await _dapper.ExecuteProcedure<NewServiceConnectionSyncResult>(
                    "SAVE_NEW_SERVICE_CONNECTION_FROM_WFM", parameters);

                var syncResult = result.FirstOrDefault() ?? new NewServiceConnectionSyncResult();

                _logger.LogInformation("NSC sync: WFM rows {Rows}, inserted {Inserted}, updated {Updated}.",
                    mapped.Count, syncResult.Inserted, syncResult.Updated);

                return syncResult;
            }
            catch (Exception ex)
            {
                // Hangfire dashboard me fail dikhe aur retry ho, isliye rethrow
                _logger.LogError(ex, "NSC sync fail ho gaya (WFM fetch ya SAVE_NEW_SERVICE_CONNECTION_FROM_WFM).");
                throw;
            }
        }

        public async Task<IEnumerable<NewServiceConnectionRow>> GetListAsync(string search, string status)
        {
            var parameters = new DynamicParameters();
            parameters.Add("@Search", search ?? string.Empty);
            parameters.Add("@Status", status ?? string.Empty);

            const string query = @"
SELECT Id, WfmTransactionId, BillingReplacementId, RequestId, AccountId, OldMeterSrNo, NewMeterSrNo,
       MeterType, MeterMake, MeterInstallDate, Latitude, Longitude, OldMeterType, OldMeterMake,
       ReplaceReason, ReplacementCode, ConsumerName, ConsumerAddress, District, Zone, CircleWise,
       Division, Subdivision, Substation, SubstationCode, DTFeeder, DTFeederCode, DTName, DTCode,
       WfmCreatedAt, MiStatus, InstalledMeterSrNo, InstalledAt, InstalledBy, InstallRemarks, SyncedAt
FROM dbo.NewServiceConnectionRequest
WHERE (@Status = '' OR MiStatus = @Status)
  AND (@Search = '' OR AccountId LIKE '%' + @Search + '%'
       OR RequestId LIKE '%' + @Search + '%'
       OR ConsumerName LIKE '%' + @Search + '%'
       OR NewMeterSrNo LIKE '%' + @Search + '%')
ORDER BY Id DESC";

            return await _dapper.GetAllAsync<NewServiceConnectionRow>(query, parameters);
        }

        public async Task<string> InstallAsync(NewServiceConnectionInstallRequest model, int userId,
            string roleType, string surveyAgency)
        {
            var parameters = new DynamicParameters();
            parameters.Add("@AccountId", model.AccountId);
            parameters.Add("@NewMeterSrNo", model.NewMeterSrNo);
            parameters.Add("@InstallDate", model.InstallDate);
            parameters.Add("@UserId", userId);
            parameters.Add("@RoleType", roleType);
            parameters.Add("@SurveyAgency", surveyAgency);
            parameters.Add("@InitialReadingKwh", model.InitialReadingKwh);
            parameters.Add("@InitialReadingKvah", model.InitialReadingKvah);
            parameters.Add("@NewMeterPhoto", model.NewMeterPhotoUrl);
            parameters.Add("@MeterPhotoWithConsumer", model.MeterPhotoWithConsumerUrl);
            parameters.Add("@BookNoOrSlipNo", model.BookNoOrSlipNo);
            parameters.Add("@CtRatio", model.CtRatio);
            parameters.Add("@InitialNetMeterImportReading", model.InitialNetMeterImportReading);
            parameters.Add("@InitialNetMeterExportReading", model.InitialNetMeterExportReading);
            parameters.Add("@InitialNetMeterExportReadingKVAH", model.InitialNetMeterExportReadingKVAH);
            parameters.Add("@TarrifName", model.TarrifName);
            parameters.Add("@SanctionLoad", model.SanctionLoad);
            parameters.Add("@ConsumerMobileNo", model.ConsumerMobileNo);
            parameters.Add("@IdentityType", model.IdentityType);
            parameters.Add("@AadharNo", model.AadharNo);
            parameters.Add("@ConsumerRelativeName", model.ConsumerRelativeName);
            parameters.Add("@ConsumerResponse", model.ConsumerResponse);
            parameters.Add("@MeterMake", model.MeterMake);
            parameters.Add("@MeterType", model.MeterType);
            parameters.Add("@MeterLocation", model.MeterLocation);
            parameters.Add("@MeterBoxStatus", model.MeterBoxStatus);
            parameters.Add("@MeterStatus", model.MeterStatus);
            parameters.Add("@MeterSealStatus", model.MeterSealStatus);
            parameters.Add("@MeterBoxSealNo", model.MeterBoxSealNo);
            parameters.Add("@MeterTerminalSealNo", model.MeterTerminalSealNo);
            parameters.Add("@MeterReading", model.MeterReading);
            parameters.Add("@GPRSSignalStrengthAirtel", model.GPRSSignalStrengthAirtel);
            parameters.Add("@GPRSSignalStrengthJio", model.GPRSSignalStrengthJio);
            parameters.Add("@MeterMode", model.MeterMode);
            parameters.Add("@NetMeterImportReading", model.NetMeterImportReading);
            parameters.Add("@NetMeterExportReading", model.NetMeterExportReading);
            parameters.Add("@FormZone", model.Zone);
            parameters.Add("@FormCircleWise", model.CircleWise);
            parameters.Add("@FormDivision", model.Division);
            parameters.Add("@FormSubdivision", model.Subdivision);
            parameters.Add("@FormSubstation", model.Substation);
            parameters.Add("@FormDTFeeder", model.DTFeeder);
            parameters.Add("@FormDTName", model.DTName);
            parameters.Add("@FormLatitude", model.Latitude);
            parameters.Add("@FormLongitude", model.Longitude);

            return await _dapper.ExecuteProcedureFirstOrDefault<string>(
                "SAVE_NEW_SERVICE_CONNECTION_INSTALL", parameters);
        }

        public async Task<NewServiceConnectionMeterDetails> GetMeterDetailsAsync(string meterSrNo, int userId,
            string roleType)
        {
            if (string.IsNullOrWhiteSpace(meterSrNo))
                return null;

            var parameters = new DynamicParameters();
            parameters.Add("@MeterNo", meterSrNo.Trim());
            parameters.Add("@UserId", userId);
            parameters.Add("@RoleType", roleType);

            const string query = @"
DECLARE @ContractorId int = CASE WHEN @RoleType = 'SUBCONTRACTOR'
                                 THEN (SELECT CreatedBy FROM dbo.Users WHERE UserId = @UserId)
                                 ELSE @UserId END;

SELECT TOP (1)
       PM.Sid, PM.MeterNo, PM.MeterType, PM.MeterStatus, PM.MeterMode,
       ISNULL(MK.FullName, '') AS MeterMaker,
       ISNULL(ST.FullName, '') AS StoreName,
       PM.BoxId, PM.MSSIDN, PM.ICCID, PM.IMSINO, PM.IPV6, PM.SIMNW, PM.SimStatus,
       PM.GPRSSealNo, PM.MeterSealNo, PM.MeterBoxSealNo, PM.MeterTerminalSealNo,
       CONVERT(varchar(20), PM.StoreReceivedDate, 105) AS StoreReceivedDate,
       PM.ContractorId,
       ISNULL(CU.FullName, '') AS ContractorName,
       CASE WHEN PM.ContractorId = @ContractorId THEN 1 ELSE 0 END AS IsAssignedToUser
FROM dbo.ProductionMeter PM WITH(NOLOCK)
LEFT JOIN dbo.Users MK ON PM.CreatedBy = MK.UserId
LEFT JOIN dbo.Users ST ON PM.StoreId = ST.UserId
LEFT JOIN dbo.Users CU ON PM.ContractorId = CU.UserId
WHERE PM.MeterNo = @MeterNo";

            return await _dapper.GetFirstOrDefaultAsync<NewServiceConnectionMeterDetails>(query, parameters);
        }

        // ================= WFM =================

        private async Task<List<Dictionary<string, string>>> FetchWfmRowsAsync()
        {
            var jsonContent = new StringContent(
                JsonSerializer.Serialize(new { levelName = "All", levelValue = "" }),
                Encoding.UTF8, "application/json");

            using var request = new HttpRequestMessage(HttpMethod.Post, WfmUrl) { Content = jsonContent };
            request.Headers.Authorization = new AuthenticationHeaderValue("Basic", WfmBasicAuth);

            using var response = await _httpClient.SendAsync(request);
            response.EnsureSuccessStatusCode();

            var body = await response.Content.ReadAsStringAsync();
            return ParseColumnarResponse(body);
        }

        /// <summary>
        /// WFM response shape:
        /// { "data": [ { "1": [headers...], "2": [row values...], "3": [...] } ] }
        /// Header index se value map hoti hai.
        /// </summary>
        private static List<Dictionary<string, string>> ParseColumnarResponse(string body)
        {
            var rows = new List<Dictionary<string, string>>();

            using var doc = JsonDocument.Parse(body);
            var root = doc.RootElement;

            if (!root.TryGetProperty("data", out var dataArray) ||
                dataArray.ValueKind != JsonValueKind.Array ||
                dataArray.GetArrayLength() == 0)
                return rows;

            var data = dataArray[0];
            if (!data.TryGetProperty("1", out var headersElement) ||
                headersElement.ValueKind != JsonValueKind.Array)
                return rows;

            var headers = headersElement.EnumerateArray()
                .Select(x => x.ValueKind == JsonValueKind.Null ? string.Empty : x.ToString())
                .ToList();

            foreach (var property in data.EnumerateObject())
            {
                if (property.Name == "1" || property.Name == "0") continue;
                if (property.Value.ValueKind != JsonValueKind.Array) continue;

                var row = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                var index = 0;
                foreach (var value in property.Value.EnumerateArray())
                {
                    if (index < headers.Count && !string.IsNullOrWhiteSpace(headers[index]))
                    {
                        row[headers[index]] = value.ValueKind == JsonValueKind.Null
                            ? string.Empty
                            : value.ToString();
                    }
                    index++;
                }

                if (row.Count > 0) rows.Add(row);
            }

            return rows;
        }

        private static string Get(Dictionary<string, string> row, string header)
        {
            return row.TryGetValue(header, out var value) ? (value ?? string.Empty) : string.Empty;
        }

        /// <summary>WFM header naam -> table column naam.</summary>
        private static Dictionary<string, string> MapRow(Dictionary<string, string> wfm)
        {
            var row = new Dictionary<string, string>
            {
                ["WfmTransactionId"] = Get(wfm, "Meter Replacement Transaction ID"),
                ["BillingReplacementId"] = Get(wfm, "Billing Initiated Replacement ID"),
                ["RequestId"] = Get(wfm, "Request ID"),
                ["AccountId"] = Get(wfm, "Account ID"),
                ["OldMeterSrNo"] = string.Empty,
                ["NewMeterSrNo"] = Get(wfm, "New Meter Srno"),
                ["MeterType"] = Get(wfm, "Meter Type"),
                ["MeterMake"] = Get(wfm, "Meter Make"),
                ["MeterInstallDate"] = Get(wfm, "Meter Install Date"),
                ["Latitude"] = Get(wfm, "Latitude"),
                ["Longitude"] = Get(wfm, "Longitude"),
                ["OldMeterType"] = string.Empty,
                ["OldMeterMake"] = string.Empty,
                ["ReplaceReason"] = Get(wfm, "Replace Reason"),
                ["ReplacementCode"] = Get(wfm, "Replacement Code"),
                ["ConsumerName"] = Get(wfm, "Consumer Name"),
                ["ConsumerAddress"] = Get(wfm, "Consumer Address"),
                ["District"] = Get(wfm, "District"),
                ["Zone"] = Get(wfm, "Zone"),
                ["CircleWise"] = Get(wfm, "Circle Wise"),
                ["Division"] = Get(wfm, "Division"),
                ["Subdivision"] = Get(wfm, "Subdivision"),
                ["Substation"] = Get(wfm, "Substation"),
                ["SubstationCode"] = Get(wfm, "Substation Code"),
                ["DTFeeder"] = Get(wfm, "DT Feeder"),
                ["DTFeederCode"] = Get(wfm, "DT Feeder Code"),
                ["DTName"] = Get(wfm, "DT Name"),
                ["DTCode"] = Get(wfm, "DT Code"),
                ["WfmCreatedAt"] = Get(wfm, "Created At")
            };

            row["RawJson"] = JsonSerializer.Serialize(row);
            return row;
        }
    }
}
