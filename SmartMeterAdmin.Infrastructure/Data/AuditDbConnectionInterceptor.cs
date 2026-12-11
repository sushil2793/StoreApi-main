using Microsoft.EntityFrameworkCore.Diagnostics;
using SmartMeterAdmin.Infrastructure.Helpers;
using System.Data.Common;
using System.Threading;
using System.Threading.Tasks;

namespace SmartMeterAdmin.Infrastructure.Data
{
    /// <summary>
    /// EF Core connection khulte hi audit session context set karta hai:
    /// AuditUserID + AuditTriggerMode=1. Isse DB triggers sahi user ke naam par
    /// AUDIT_LOG me old/new likhte hain.
    /// </summary>
    public class AuditDbConnectionInterceptor : DbConnectionInterceptor
    {
        public override void ConnectionOpened(DbConnection connection, ConnectionEndEventData eventData)
        {
            SetAuditContext(connection);
        }

        public override Task ConnectionOpenedAsync(DbConnection connection, ConnectionEndEventData eventData,
            CancellationToken cancellationToken = default)
        {
            SetAuditContext(connection);
            return Task.CompletedTask;
        }

        private static void SetAuditContext(DbConnection connection)
        {
            try
            {
                using var command = connection.CreateCommand();
                command.CommandText =
                    "EXEC sys.sp_set_session_context @key=N'AuditUserID', @value=@uid; " +
                    "EXEC sys.sp_set_session_context @key=N'AuditTriggerMode', @value=1;";

                var parameter = command.CreateParameter();
                parameter.ParameterName = "@uid";
                parameter.Value = AuditRequestContext.UserId;
                command.Parameters.Add(parameter);

                command.ExecuteNonQuery();
            }
            catch
            {
                // Audit context best-effort hai - main DB flow kabhi na toote.
            }
        }
    }
}
