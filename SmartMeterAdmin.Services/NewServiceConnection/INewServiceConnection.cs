using SmartMeterAdmin.ViewModel.NewServiceConnection;
using System.Collections.Generic;
using System.Threading.Tasks;

namespace SmartMeterAdmin.Services.NewServiceConnection
{
    public interface INewServiceConnection
    {
        Task<NewServiceConnectionSyncResult> SyncFromWfmAsync();
        Task<IEnumerable<NewServiceConnectionRow>> GetListAsync(string search, string status);
        Task<string> InstallAsync(NewServiceConnectionInstallRequest model, int userId, string roleType, string surveyAgency);
        Task<NewServiceConnectionMeterDetails> GetMeterDetailsAsync(string meterSrNo, int userId, string roleType);
    }
}
