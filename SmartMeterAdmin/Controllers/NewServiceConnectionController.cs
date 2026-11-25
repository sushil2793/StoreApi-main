using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SmartMeterAdmin.Infrastructure.Helpers;
using SmartMeterAdmin.Services.NewServiceConnection;
using SmartMeterAdmin.ViewModel.NewServiceConnection;
using System;
using System.Threading.Tasks;
using static SmartMeterAdmin.Infrastructure.Helpers.ConstantValues;

namespace SmartMeterAdmin.Controllers
{
    /// <summary>
    /// New Service Connection (WFM) - sync, list aur install.
    /// </summary>
    [Authorize(AuthenticationSchemes = JwtBearerDefaults.AuthenticationScheme)]
    [Produces("application/json")]
    [Route("api/NewServiceConnection")]
    public class NewServiceConnectionController : ControllerBase
    {
        private readonly INewServiceConnection service;
        private readonly IJsonResponseFromat jsonResponseFromat;
        private readonly IBasicUtility basicUtility;

        public NewServiceConnectionController(
            INewServiceConnection service,
            IJsonResponseFromat jsonResponseFromat,
            IBasicUtility basicUtility)
        {
            this.service = service;
            this.jsonResponseFromat = jsonResponseFromat;
            this.basicUtility = basicUtility;
        }

        [HttpPost]
        [Route("Sync")]
        public async Task<IActionResult> Sync()
        {
            var result = await service.SyncFromWfmAsync();

            return Ok(jsonResponseFromat.JsonMessage(
                true,
                $"{result.Inserted} new, {result.Updated} updated",
                result));
        }

        [HttpGet]
        [Route("List")]
        public async Task<IActionResult> List([FromQuery] string search, [FromQuery] string status)
        {
            var data = await service.GetListAsync(search, status);
            return Ok(jsonResponseFromat.JsonMessage(true, DataList, data));
        }

        [HttpGet]
        [Route("MeterDetails")]
        public async Task<IActionResult> MeterDetails([FromQuery] string meterSrNo)
        {
            if (string.IsNullOrWhiteSpace(meterSrNo))
                return Ok(jsonResponseFromat.JsonMessage(false, "PLEASE ENTER VALID METER NO."));

            var role = User.Identity.GetUserRoleName();

            var data = await service.GetMeterDetailsAsync(
                meterSrNo,
                User.Identity.GetUserId(),
                role);

            if (data == null)
                return Ok(jsonResponseFromat.JsonMessage(false, "PLEASE ENTER VALID METER NO."));

            // Superadmin/Admin kisi bhi contractor ka meter install kar sakte hain.
            // Baaki roles ke liye meter usi contractor ko assigned hona chahiye.
            var isAdmin = string.Equals(role, "Superadmin", StringComparison.OrdinalIgnoreCase)
                          || string.Equals(role, "Admin", StringComparison.OrdinalIgnoreCase);

            if (!data.IsAssignedToUser && !isAdmin)
                return Ok(jsonResponseFromat.JsonMessage(false,
                    $"PLEASE ENTER VALID METER NO. (assigned to {data.ContractorName})", data));

            return Ok(jsonResponseFromat.JsonMessage(true, DataList, data));
        }

        [HttpPost]
        [Route("Install")]
        public async Task<IActionResult> Install([FromForm] NewServiceConnectionInstallRequest request)
        {
            if (request == null)
                return Ok(jsonResponseFromat.JsonMessage(false, SomethingWrong));

            if (string.IsNullOrWhiteSpace(request.AccountId))
                return Ok(jsonResponseFromat.JsonMessage(false, "Account ID is required"));

            if (string.IsNullOrWhiteSpace(request.NewMeterSrNo))
                return Ok(jsonResponseFromat.JsonMessage(false, "PLEASE ENTER VALID METER NO."));

            if (request.NewMeterPhoto != null && request.NewMeterPhoto.Length > 0)
            {
                var url = await basicUtility.UploadFile(
                    request.NewMeterPhoto,
                    "NewServiceConnection",
                    AllowedFileExtensions.GetAllowedFile("Image"));

                if (string.IsNullOrEmpty(url))
                    return Ok(jsonResponseFromat.JsonMessage(false, SelectValidFile));

                request.NewMeterPhotoUrl = url;
            }

            if (request.MeterPhotoWithConsumer != null && request.MeterPhotoWithConsumer.Length > 0)
            {
                var url = await basicUtility.UploadFile(
                    request.MeterPhotoWithConsumer,
                    "NewServiceConnection",
                    AllowedFileExtensions.GetAllowedFile("Image"));

                if (string.IsNullOrEmpty(url))
                    return Ok(jsonResponseFromat.JsonMessage(false, SelectValidFile));

                request.MeterPhotoWithConsumerUrl = url;
            }

            var result = await service.InstallAsync(
                request,
                User.Identity.GetUserId(),
                User.Identity.GetUserRoleName(),
                User.Identity.GetCompanyName());

            if (result == "INSTALLED")
                return Ok(jsonResponseFromat.JsonMessage(true, "Meter installed successfully."));

            if (result == "ALREADY INSTALLED")
                return Ok(jsonResponseFromat.JsonMessage(false, "METER ALREADY INSTALLED"));

            return Ok(jsonResponseFromat.JsonMessage(false, string.IsNullOrWhiteSpace(result) ? SomethingWrong : result));
        }
    }
}
