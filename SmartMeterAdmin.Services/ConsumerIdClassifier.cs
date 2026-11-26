using System.Collections.Generic;
using System.Linq;
using SmartMeterAdmin.ViewModel.Feeder;
using SmartMeterAdmin.ViewModel.HTCSurvey;
using SmartMeterAdmin.ViewModel.MeterViewModel;

namespace SmartMeterAdmin.Services
{
    public static class ConsumerIdClassifier
    {
        public static bool IsNumericConsumerId(string consumerId)
        {
            return !string.IsNullOrWhiteSpace(consumerId) && consumerId.All(c => c >= '0' && c <= '9');
        }

        public static IEnumerable<T> Page<T>(IEnumerable<T> rows, int pageNumber, int length)
        {
            var items = rows as IList<T> ?? rows.ToList();
            if (length <= 0)
                return items;
            return items.Skip((pageNumber < 0 ? 0 : pageNumber) * length).Take(length);
        }

        public static HTCMeterListViewModel ToHtcSurvey(FeederMeterListViewModel feeder)
        {
            return new HTCMeterListViewModel
            {
                ConsumerId = feeder.ConsumerId,
                NewConsumerId = feeder.ConsumerId,
                District = feeder.DistrictName,
                Division = feeder.DivisionName,
                Subdivision = feeder.SubDivisionName,
                Substation = feeder.FeedingSubStationName,
                DTFeeder = feeder.Name,
                DTFeederCode = feeder.Code,
                Latitude = feeder.Latitude,
                Longitude = feeder.Longitude,
                MeterNo = feeder.MeterSerialNo,
                MeterMake = feeder.MeterManufacturersName,
                MeterType = feeder.MeterType,
                GPRSSignalStrengthAirtel = feeder.GPRSSignalStrength,
                SurveyorName = feeder.SurveyorName,
                ContractorName = feeder.ContractorName,
                CreatedDate = string.IsNullOrEmpty(feeder.CreatedDate) ? feeder.DateOfSurvey : feeder.CreatedDate
            };
        }

        public static HTCNewMeterRenderViewModel ToHtcNewMeter(FeederNewMeterRenderViewModel feeder)
        {
            return new HTCNewMeterRenderViewModel
            {
                ConsumerId = feeder.ConsumerId,
                NewConsumerId = feeder.ConsumerId,
                OldMeterNo = feeder.OldMeterNo,
                NewSmartMeterSrNo = feeder.MeterNo,
                BookNoOrSlipNo = feeder.BookNo,
                DateOfInstallation = feeder.InstallationDateTime,
                OldMeterReadingKwh = feeder.OldReadingKWH,
                OldMeterReadingKvah = feeder.OldReadingKVAH,
                InitialReadingKwh = feeder.InitialReadingKWH,
                InitialReadingKvah = feeder.InitialReadingKVAH,
                NewMeterPhoto = feeder.NewMeterPhoto,
                MeterPhotoWithConsumer = feeder.FeederControlPanelPhoto,
                InstallerName = feeder.InstallerName,
                InstallerMobileNo = feeder.InstallerMobileNo,
                MeterMaker = feeder.MeterMaker,
                MeterType = feeder.MeterType,
                MeterBoxSealNo = feeder.MeterBoxSealNo,
                ICCID = feeder.ICCID,
                SIMNW = feeder.SIMNW,
                HesSend = feeder.HesSend,
                LineCTRatio = feeder.LineCTRatio,
                LinePTRatio = feeder.LinePTRatio,
                ContractorName = feeder.ContractorName
            };
        }
    }
}
