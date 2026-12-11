using Dapper;
using Microsoft.Extensions.Configuration;
using SmartMeterAdmin.Infrastructure.Helpers;
using System;
using System.Collections.Generic;
using System.Data;
using System.Data.SqlClient;
using System.Threading.Tasks;

namespace SmartMeterAdmin.Services.Dapper_ORM
{
    public class Dapper_ORM : IDapper
    {
        private readonly IConfiguration _config;
        private readonly string Connectionstring = "DevConnection";

        public Dapper_ORM(IConfiguration config)
        {
            _config = config;
        }

        /// <summary>
        /// Connection khol ke audit session context set karta hai - DB triggers isi se
        /// user id aur trigger-mode padhte hain (AUDIT_LOG.ChangedBy ke liye).
        /// </summary>
        private async Task<SqlConnection> OpenConnectionAsync()
        {
            var connection = new SqlConnection(_config.GetConnectionString(Connectionstring));
            await connection.OpenAsync();

            try
            {
                await connection.ExecuteAsync(
                    "EXEC sys.sp_set_session_context @key=N'AuditUserID', @value=@UserID; " +
                    "EXEC sys.sp_set_session_context @key=N'AuditTriggerMode', @value=1;",
                    new { UserID = AuditRequestContext.UserId });
            }
            catch
            {
                // Audit context fail ho to main flow kabhi na toote.
            }

            return connection;
        }

        public async Task<IEnumerable<T>> GetAllAsync<T>(string query, DynamicParameters parameters)
        {
            using var connection = await OpenConnectionAsync();
            return await connection.QueryAsync<T>(query, parameters);
        }
        public async Task Delete(string query, DynamicParameters parameters)
        {
            using var connection = await OpenConnectionAsync();
            await connection.ExecuteAsync(query, parameters);
        }
        public async Task ExecuteProcedure(string procedureName, DynamicParameters parameters)
        {
            using var connection = await OpenConnectionAsync();
            await connection.ExecuteAsync(procedureName, parameters, commandType: CommandType.StoredProcedure);
        }
        public async Task ExecuteProcedure(string procedureName)
        {
            using var connection = await OpenConnectionAsync();
            await connection.ExecuteAsync(procedureName, commandType: CommandType.StoredProcedure);
        }

        public async Task<T> GetFirstOrDefaultAsync<T>(string query, DynamicParameters parameters)
        {
            using var connection = await OpenConnectionAsync();
            return await connection.QueryFirstOrDefaultAsync<T>(query, parameters);
        }

        public async Task<T> ExecuteProcedureFirstOrDefault<T>(string procedureName, DynamicParameters parameters)
        {
            using var connection = await OpenConnectionAsync();
            return await connection.QueryFirstOrDefaultAsync<T>(procedureName, parameters, commandType: CommandType.StoredProcedure);

        }
        public async Task<IEnumerable<T>> ExecuteProcedure<T>(string procedureName, DynamicParameters parameters)
        {
            using var connection = await OpenConnectionAsync();
            return await connection.QueryAsync<T>(procedureName, parameters, commandType: CommandType.StoredProcedure);
        }

        public async Task<SqlMapper.GridReader> ExecuteProcedureMultiple(string procedureName, DynamicParameters parameters)
        {
            var connection = await OpenConnectionAsync();
            return await connection.QueryMultipleAsync(procedureName, parameters, commandType: CommandType.StoredProcedure);
        }
    }
}
