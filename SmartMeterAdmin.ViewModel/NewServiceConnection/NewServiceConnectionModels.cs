using Microsoft.AspNetCore.Http;
using System;

namespace SmartMeterAdmin.ViewModel.NewServiceConnection
{
    /// <summary>
    /// dbo.NewServiceConnectionRequest ki ek row (WFM 29 columns + install tracking).
    /// </summary>
    public class NewServiceConnectionRow
    {
        public int Id { get; set; }
        public string WfmTransactionId { get; set; }
        public string BillingReplacementId { get; set; }
        public string RequestId { get; set; }
        public string AccountId { get; set; }
        public string OldMeterSrNo { get; set; }
        public string NewMeterSrNo { get; set; }
        public string MeterType { get; set; }
        public string MeterMake { get; set; }
        public string MeterInstallDate { get; set; }
        public string Latitude { get; set; }
        public string Longitude { get; set; }
        public string OldMeterType { get; set; }
        public string OldMeterMake { get; set; }
        public string ReplaceReason { get; set; }
        public string ReplacementCode { get; set; }
        public string ConsumerName { get; set; }
        public string ConsumerAddress { get; set; }
        public string District { get; set; }
        public string Zone { get; set; }
        public string CircleWise { get; set; }
        public string Division { get; set; }
        public string Subdivision { get; set; }
        public string Substation { get; set; }
        public string SubstationCode { get; set; }
        public string DTFeeder { get; set; }
        public string DTFeederCode { get; set; }
        public string DTName { get; set; }
        public string DTCode { get; set; }
        public DateTime? WfmCreatedAt { get; set; }
        public string MiStatus { get; set; }
        public string InstalledMeterSrNo { get; set; }
        public DateTime? InstalledAt { get; set; }
        public int? InstalledBy { get; set; }
        public string InstallRemarks { get; set; }
        public DateTime SyncedAt { get; set; }
    }

    /// <summary>
    /// ProductionMeter table se meter ki detail (meter no type karte hi auto-fill).
    /// </summary>
    public class NewServiceConnectionMeterDetails
    {
        public int Sid { get; set; }
        public string MeterNo { get; set; }
        public string MeterType { get; set; }
        public string MeterStatus { get; set; }
        public string MeterMode { get; set; }
        public string MeterMaker { get; set; }
        public string StoreName { get; set; }
        public string BoxId { get; set; }
        public string MSSIDN { get; set; }
        public string ICCID { get; set; }
        public string IMSINO { get; set; }
        public string IPV6 { get; set; }
        public string SIMNW { get; set; }
        public string SimStatus { get; set; }
        public string GPRSSealNo { get; set; }
        public string MeterSealNo { get; set; }
        public string MeterBoxSealNo { get; set; }
        public string MeterTerminalSealNo { get; set; }
        public string StoreReceivedDate { get; set; }
        public int? ContractorId { get; set; }
        public string ContractorName { get; set; }
        public bool IsAssignedToUser { get; set; }
    }

    /// <summary>WFM sync ka result summary.</summary>
    public class NewServiceConnectionSyncResult
    {
        public int Inserted { get; set; }
        public int Updated { get; set; }
    }

    /// <summary>
    /// Install form (multipart). Photos optional.
    /// </summary>
    public class NewServiceConnectionInstallRequest
    {
        public string AccountId { get; set; }
        public string NewMeterSrNo { get; set; }
        public DateTime? InstallDate { get; set; }

        public string InitialReadingKwh { get; set; }
        public string InitialReadingKvah { get; set; }
        public string InitialNetMeterImportReading { get; set; }
        public string InitialNetMeterExportReading { get; set; }
        public string InitialNetMeterExportReadingKVAH { get; set; }
        public string NetMeterImportReading { get; set; }
        public string NetMeterExportReading { get; set; }

        public string BookNoOrSlipNo { get; set; }
        public string CtRatio { get; set; }

        public string TarrifName { get; set; }
        public string SanctionLoad { get; set; }
        public string ConsumerMobileNo { get; set; }
        public string IdentityType { get; set; }
        public string AadharNo { get; set; }
        public string ConsumerRelativeName { get; set; }
        public string ConsumerResponse { get; set; }

        public string MeterType { get; set; }
        public string MeterMake { get; set; }
        public string MeterLocation { get; set; }
        public string MeterBoxStatus { get; set; }
        public string MeterStatus { get; set; }
        public string MeterSealStatus { get; set; }
        public string MeterBoxSealNo { get; set; }
        public string MeterTerminalSealNo { get; set; }
        public string MeterReading { get; set; }
        public string GPRSSignalStrengthAirtel { get; set; }
        public string GPRSSignalStrengthJio { get; set; }
        public string MeterMode { get; set; }

        // Master dropdowns se chuni hui hierarchy (optional, khaali ho to WFM value)
        public string Zone { get; set; }
        public string CircleWise { get; set; }
        public string Division { get; set; }
        public string Subdivision { get; set; }
        public string Substation { get; set; }
        public string DTFeeder { get; set; }
        public string DTName { get; set; }

        // UI par user ki entry (optional, khaali ho to WFM lat/long)
        public string Latitude { get; set; }
        public string Longitude { get; set; }

        public IFormFile NewMeterPhoto { get; set; }
        public IFormFile MeterPhotoWithConsumer { get; set; }

        // controller upload ke baad set karta hai
        public string NewMeterPhotoUrl { get; set; }
        public string MeterPhotoWithConsumerUrl { get; set; }
    }
}
