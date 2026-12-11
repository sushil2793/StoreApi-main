using System.Threading;

namespace SmartMeterAdmin.Infrastructure.Helpers
{
    /// <summary>
    /// Current request ka user id - SQL connection pe session context set karne ke liye.
    /// Isi se DB triggers AUDIT_LOG.ChangedBy bharte hain.
    /// </summary>
    public static class AuditRequestContext
    {
        private static readonly AsyncLocal<int> _userId = new AsyncLocal<int>();

        public static int UserId
        {
            get => _userId.Value;
            set => _userId.Value = value;
        }
    }
}
