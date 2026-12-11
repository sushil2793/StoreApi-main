## Last updated: 11-Dec-2026 - PAGE SIZE "ALL" OPTION (dono audit tabs) + 10-Dec AUDIT WORK KA SERVER DEPLOY - SAB DONE (DB+API+UI USER NE DEPLOY KIYA)
- REQUIREMENT (user): Activity Logs + Edit/Update History page-size dropdown me "All" option ho to saari rows ek saath aayein (25/50/100/500 ke saath).
- SQL (AUDIT_LOG_MASTER_SQL_NOTES.sql UPDATED - canonical, prod par yehi run hui): `GET_USER_ACTIVITY_LOGS` me `@PageSize=-1` → `@AllRows BIT` + paging WHERE skip (guards: PageNo<1→1, 0→50, >5000 cap); `GET_FIELD_AUDIT_HISTORY` me `-1` → OFFSET/FETCH ki jagah `Numbered` CTE (ROW_NUMBER) + conditional WHERE (page clamp sirf @PageSize>0 par).
- API: `AuditLogger.ResolvePageSize(int)` — `-1` pass-through, `<=0`→50, cap 5000; `GetLogs` + `GetFieldHistory` dono me. UI `pageSize=-1` bhejta hai.
- UI (`D:\WFM software\StoreUI`, git repo NAHI): `audit-log.component.html` dono page-size dropdowns me `<option [ngValue]="-1">All</option>`; `audit-log.component.ts` `totalPages`/`fieldTotalPages` me `pageSize<=0 → 1` (Page 1 of 1). 10-Dec ke Old Value/New Value columns + 09-Dec ka poora Edit/Update History tab bhi isi UI build me server par chala gaya (user ne UI dist deploy ki).
- LOCAL TEST PASS (11-Dec): master script EXIT=0 (restore ke baad local DB par dobara chalani padi thi); triggers 101; Activity All 26450/26450 (DB) → API `GetLogs?pageSize=-1` rows=total=26451; `GetFieldHistory?pageSize=-1` 1863=1863; pageSize=50 normal (50 rows); ng serve bundle me `ngValue:-1` + Old Value column compile verified.
- PROD VERIFY PASS (11-Dec, user SSMS output): pehle run me columns MISSING mile (restore/sahi run nahi hua tha) -> temp #a drop + master script dobara F5 -> script internal verify SAB PASS (Old/New nvarchar MAX, 6 procs, params, smoke insert JSON, field history, **AuditTriggerCount 101**, trigger test Users->AUDIT_LOG, **Suppression PASS**); follow-up: SmokeLogRollback=0, UsersRestore=SUPERADMIN, **All 26453/26453**. API + UI dist user ne deploy kiye.
- DEPLOYED STATUS (11-Dec end): DB ✅ + API ✅ + UI ✅ server par. NOTE: local/server DB restore karna pade to `AUDIT_LOG_MASTER_SQL_NOTES.sql` dobara chalani padegi (columns/triggers/proc wipe ho jate hain). `AUDIT_RETENTION_AND_RATIO_FIX.sql` me purana GET_USER_ACTIVITY_LOGS hai - prod par kabhi dobara mat chalao (All bigad jayega).

## Last updated: 10-Dec-2026 - SAB EDIT/UPDATE KA OLD/NEW AUDIT (AUTO TRIGGERS) - LOCAL TESTED
- AUDIT_LOG_MASTER_SQL_NOTES.sql ab canonical single script hai (sirf yahi production me run karna): UserActivityLog Old/New columns+procs+field-history + SYSTEM_AUDIT_LOG trigger-mode guard + TR_AUDIT_* AFTER UPDATE triggers sab PK-wale dbo tables par (101 triggers). Trigger mode API connections par (AuditTriggerMode=1, AuditUserID) hi likhta hai; isliye proc-level audit duplicate nahi hota.
- API code: AuditRequestContext (AsyncLocal) + AuditDbConnectionInterceptor (EF) + Dapper_ORM.OpenConnectionAsync() session-context set. Request middleware UseAuthentication ke baad user id set karta hai (Program.cs).
- Local verify (2026-12-10): master script 2nd run EXIT=0; trigger count 101 (105 PK tables - 4 excluded audit tables); smoke test Users update => AUDIT_LOG row (ChangedBy=3) + ROLLBACK PASS; SYSTEM_AUDIT_LOG suppression PASS. E2E: Superadmin ne UpdateRemark (ConsumerNewMeterDetails 02680427 PENDING->ACCEPT) kiya => AUDIT_LOG me 3 rows (Remark/UpdatedBy/UpdatedAt old/new, ChangedBy=3) + UserActivityLog Old/New JSON auto-filled; test data cleanup+restore kiya. dotnet build 0 errors (28 pre-existing warnings), API restarted PID 7008 on http://localhost:5102.
- Production deploy order (DB->API->UI): 1) SSMS me **sirf** AUDIT_LOG_MASTER_SQL_NOTES.sql run (backup result set save). 2) StoreApi publish/deploy+restart. 3) StoreUI build ($env:NODE_OPTIONS='--openssl-legacy-provider'; npm run build) aur dist/SmartMeterInstallation deploy. 4) smoke: koi bhi record edit karo -> AUDIT_LOG me row + Activity Logs me Old/New dikhe.
- Note: bina-PK 26 tables par trigger nahi (name list handoff me pehle se). AUDIT_RETENTION_AND_RATIO_FIX.sql prod par dobara mat chalao.

# REPLACEMENT METER - PROJECT STATUS (Handoff Notes)

## PROJECT PATHS (LOCAL DEV) - har session me yahi use karo, dobara mat pucho
- BACKEND / API (ye repo): `D:\WFM software\working\FINAL\New folder\StoreApi-main` (project `SmartMeterAdmin/SmartMeterAdmin.csproj`)
- UI (ANGULAR): `D:\WFM software\StoreUI`  (root me `package.json` + `angular.json`; dev env file = `src/src/environments/environment.ts`; build output `dist/SmartMeterInstallation/`)
  - NOTE: purane notes ka `D:/UI/StoreUI` path ab valid NAHI hai. sahi path yahi hai.
- LOCAL API RUN: `cd SmartMeterAdmin && ASPNETCORE_ENVIRONMENT=Development dotnet run --no-launch-profile --urls "http://localhost:5102"` -> swagger `http://localhost:5102/swagger`, Hangfire `http://localhost:5102/smartmeter/job-dashboard` (Superadmin / P@ssword123)
- LOCAL UI RUN: `cd "D:/WFM software/StoreUI" && npm start` (ng serve, default `http://localhost:4200`; API ki CORS allow list me 4200 hai)
- LOCAL UI ENV (dev): `apiUrl: http://localhost:5102/api`, `imageUrl` + `meterPhotoUrl: http://localhost:5102` (environment.prod.ts ko chhedna nahi - production URL wahi rahega)
- LOCAL DB: `Server=localhost;Database=StoreDB;User Id=sushil;Password=Sushil@123` (API `appsettings.json` -> `DevConnection`)

# Last updated: 10-Dec-2026 - AUDIT LOG ME OLD VALUE / NEW VALUE (same table, 2 naye column) - LOCAL E2E TESTED
- REQUIREMENT (user): Activity Log wali hi table (`dbo.UserActivityLog`) me 2 naye column `OldValue`, `NewValue` add karo - taaki audit row ke saath "old se new me kya change hua" bhi dikhe. Production me ek hi SQL script chahiye + DB->API->UI deploy steps.
- SQL (SINGLE canonical script repo root): **`AUDIT_LOG_MASTER_SQL_NOTES.sql`** (idempotent - prod par bas yehi ek baar F5):
  - [0] Pre-deploy backup: existing procs/functions ki definitions result set me (SSMS Results -> File se save karo; rollback ke liye).
  - [1] `ALTER TABLE dbo.UserActivityLog ADD OldValue/NewValue NVARCHAR(MAX) NULL` (COL_LENGTH guard).
  - [2] `FIELD_AUDIT_TABLE_LABEL` / `FIELD_AUDIT_COLUMN_LABEL` (CREATE OR ALTER).
  - [3] `SAVE_USER_ACTIVITY_LOG` - `@OldValue`/`@NewValue` insert (LEFT(...,40000) cap, TRY/CATCH fail-safe same).
  - [4] `GET_USER_ACTIVITY_LOGS` - dono column return + search.
  - [5] `GET_RECENT_FIELD_CHANGES @ChangedBy, @LookbackSeconds=120, @EntityID` - `AUDIT_LOG` se usi user ke recent changes (friendly labels ke saath). EntityID mila to PrimaryKey se narrow.
  - [6-8] `GET_FIELD_AUDIT_HISTORY` / `GET_FIELD_AUDIT_COLUMNS` / `GET_FIELD_AUDIT_TABLES` (Edit/Update History tab ke purane procs bhi isi master me).
  - [9] Verify block: columns, 6 procs, naye params, insert->read->**ROLLBACK** smoke test, field history sample.
  - NOTE: intermediate `ACTIVITY_LOG_OLD_NEW_SQL_NOTES.sql` delete kar diya (master me merge). `AUDIT_RETENTION_AND_RATIO_FIX.sql` me bhi GET proc sync hai par us bade file ko dobara run karne ki zaroorat nahi.
- API: `UserActivityLogViewModel` me `OldValue`/`NewValue`; `AuditLogger.LogAsync` params pass; `IAuditLogger.GetRecentFieldChanges(userId, entityId)`; `AuditLogActionFilter` - sirf `EDIT` action par (auth user) recent 120s ke changes uthata hai aur per-field JSON store karta hai: `[{"table":"DT New Meter","entity":"...","field":"Line CT Ratio","value":"100/5A"}]` (Old aur New alag columns). Best-effort try/catch - fail ho to activity log phir bhi save hota hai.
- UI (`D:\WFM software\StoreUI`): Activity Logs grid me `Old Value` / `New Value` columns (`audit-log.component.ts`, tooltip ke saath).
- LOCAL TEST PASS (10-Dec, full E2E):
  - SQL: master script do baar chalaya (EXIT=0 dono baar) - columns `nvarchar(max)`, 6 procs, params sahi, smoke insert ROLLBACK (koi verify row nahi bachi).
  - API build 0 errors (28 pre-existing warnings). Local API stop -> build -> naya exe start (port 5102).
  - E2E: Superadmin login (user 3) OK; test ke liye `AUDIT_LOG` me fake row (`ID : TESTOLDNEW01`, LINECTRATIO 100/5A -> 600/5A) insert; `PUT /api/Store/UpdateRemark` (EDIT action) call; filter ne `UserActivityLog` row me OldValue/NewValue JSON sahi bhara (`DT New Meter` / `Line CT Ratio` labels ke saath); `GET /api/AuditLog/GetLogs?search=TESTOLDNEW01` me dono fields JSON me aaye; cleanup ke baad test rows 0.
  - Regressions: `GetFieldHistory` total=1863, `GetTableOptions`=4, `GetLogs` total=26304 - sab 200/success.
  - UI: `npm run build` (`NODE_OPTIONS=--openssl-legacy-provider`) success - `dist/SmartMeterInstallation` updated.
- LIMITATION: old/new sirf un edit endpoints ke liye bharega jinke SQL procs `SYSTEM_AUDIT_LOG` call karte hain (Feeder/DTC/DT meter update, Bulk line ratios, HTC details). Baaki update paths (EF Core user/master, delete) ke liye NULL rahega. DELETE ke liye AUDIT_LOG me old/new hota hi nahi.
- PROD DEPLOY STEPS (user): (1) DB: SSMS -> StoreDB -> `AUDIT_LOG_MASTER_SQL_NOTES.sql` F5 (section 0 result save karo pehle); verify section ke 6 procs/2 columns check karo. (2) API: Release publish -> IIS site par DLLs copy (`appsettings.json` overwrite mat karo) -> app pool recycle. (3) UI: `NODE_OPTIONS=--openssl-legacy-provider npm run build` -> `dist/SmartMeterInstallation` contents IIS UI folder me copy. (4) Verify: login -> koi DT/DTC/Feeder meter edit -> Audit Logs -> Activity tab me Old Value/New Value columns; Edit/Update History tab bhi pehle jaisa chale.

# Last updated: 09-Dec-2026 (night) - GetAllSurveyMeterRender 500 ERROR (FETCH 0 ROWS) FIX (LOCAL TESTED)
- USER REPORT: Contractor login (`vaibhavsahumz@gmail.com`, user 36) ke baad Swagger se `POST /api/Survey/GetAllSurveyMeterRender` body `{"length":0,"searchColumn":"NewConsumerId","searchValue":"1000000001","roleType":"string","fromDate":...,"toDate":...}` par error.
- ROOT CAUSE: proc `GETALLSURVEYMETER` me `FETCH NEXT CASE WHEN @RecordLength = -1 THEN 100000000 ELSE @RecordLength END ROWS ONLY` tha - `length=0` aane par SQL error `The number of rows provided for a FETCH clause must be greater then zero.` -> API 500. (Same class jaisa pehle `GETALLSURVEYUTILITYDATA` me fix hua tha.)
- SECOND BUG (isi curl me): `@FromDate`/`@ToDate` proc me DATE hain aur `CS.CreatedDate <= @ToDate` tha - aaj ke din ki rows (midnight ke baad) exclude ho rahi thi. Curl me aaj ki date thi, isliye fix ke bina data nahi aata.
- FIX (naya file repo root): `GETALLSURVEYMETER_PAGING_FIX_SQL_NOTES.sql` - idempotent `CREATE OR ALTER dbo.GETALLSURVEYMETER`: `@RecordLength` NULL/0/<-1 -> 500 default, -1 -> All; `@PageNumber` NULL/<0 -> 0; OFFSET/FETCH guarded; `@ToDate` ab `< DATEADD(DAY,1,@ToDate)` (end-of-day inclusive). Role/security/joins/search logic bilkul same. **Prod par ek baar F5** - API DLL/UI deploy ki zaroorat nahi.
- LOCAL TEST PASS: SQL script EXIT=0 (length=0 aur length=-1 dono 1 row, consumer 1000000001); exact same curl (user 36 Contractor token) -> `200 OK`, `success=True`, `rows=1` (consumer/meter names sahi). Note: body me `roleType:"string"` Swagger placeholder hai; `GET_USER_ID(36,'string')` khud user 36 return karta hai isliye data aa gaya - real UI apna sahi role bhejti hai.
- RISK NOTE: local DB me abhi bhi kuch procs `@RecordLength` ko guard nahi karte (e.g., `GETALLDTDATA`, `GETALLFEEDERDATA`, `GetNewMeters`, `GetOldMeters`, `GetProductionMeters`, `Get_SIM_DATA_LIST`) - unke endpoints par `length=0` bheja to same 500 aa sakta hai. Abhi sirf reported endpoint fix kiya hai.

# Last updated: 09-Dec-2026 (evening) - SABHI EDIT/UPDATE FIELDS KI HISTORY (AUDIT LOG) - KISI BHI USER/TABLE/FIELD KE CHANGES UI ME (LOCAL TESTED)
- REQUIREMENT (user ne update kiya): sirf LineCTRatio/LinePTRatio nahi - **SAABHI edit/update fields** ka old -> new history dikhe, kisi bhi user/table/field ke filter ke saath.
- SQL (naya file repo root): `FIELD_AUDIT_HISTORY_SQL_NOTES.sql` (pehla ratio-only `RATIO_AUDIT_HISTORY_SQL_NOTES.sql` isi me merge/rename ho gaya) - idempotent `CREATE OR ALTER` on top of existing field-level `AUDIT_LOG` (koi naya trigger/table nahi):
  - `GET_FIELD_AUDIT_HISTORY` - ALL columns, filters `@UserID` (NULL/0 = All), `@TableName`, `@ColumnName` (NULL = All fields), `@Search` (ConsumerId/PrimaryKey/UserName/FullName/ColumnName), dates, paging, `TotalCount`, latest-first.
  - `GET_FIELD_AUDIT_COLUMNS @TableName` - Field dropdown ke liye distinct columns + friendly label + change count.
  - `GET_FIELD_AUDIT_TABLES` - Table dropdown ke liye distinct tables + label + change count.
  - `FIELD_AUDIT_TABLE_LABEL` / `FIELD_AUDIT_COLUMN_LABEL` scalar functions: friendly labels (Consumer/DTC/DT/Feeder/HTC New Meter & Survey tables; ratio/reading/meter/address etc.), unknown names raw rehte hain. **Prod par ek baar F5** - chhota standalone script hai.
- API: `SmartMeterAdmin.ViewModel/AuditLog/UserActivityLogViewModel.cs` me `FieldAuditHistoryViewModel`, `FieldAuditHistoryFilter`, `FieldAuditColumnViewModel`, `FieldAuditTableViewModel`; `AuditLogger`/`IAuditLogger.GetFieldHistory(filter)`, `GetFieldOptions(tableName)`, `GetTableOptions()`; `AuditController` -> `GET /api/AuditLog/GetFieldHistory?userId=&tableName=&columnName=&search=&fromDate=&toDate=&pageNo=&pageSize=`, `GET /api/AuditLog/GetFieldOptions?tableName=`, `GET /api/AuditLog/GetTableOptions` (wahi Superadmin/Admin + UserAuditAccess check).
- UI: `Views/MeterSwap/audit-log` (route `/manage-meter/auditlog`) me do tabs - **Activity Logs** (purana) aur **Edit / Update History** (naya). Naye tab ka grid: Changed Date, User ID, User Name, Full Name, Role, Table, Consumer ID, Operation, Field, Old Value, New Value; filters: page size, Table (dynamic), Field (dynamic, selected table ke hisab se), User ID, search (Consumer/Meter/User/Field), from/to date, Reset/Go, CSV export, server-side pagination. Service: `ProductionService.getFieldAuditHistory/getFieldAuditOptions/getFieldAuditTableOptions`.
- LOCAL TEST PASS (StoreDB me 1,865 audit rows): SQL EXIT=0 (sabhi fields + field/table options sahi); API All -> total 1865, `columnName=LINECTRATIO` -> 1 row (100/5A->600/5A), `userId=620` filter OK; `GetFieldOptions?tableName=DTCNEWMETERDETAILS` -> ratio labels OK; `GetTableOptions` -> Consumer Survey (1580), Consumer New Meter (225), Consumer Survey Meter (40), DTC Survey (18), DTC New Meter (2). `dotnet build` 0 errors; UI `npm run build` OK (Node 22 ke liye `NODE_OPTIONS=--openssl-legacy-provider` zaroori hai) + headless Chrome E2E: tab labels sahi, 46 field options, 6 table options, all = Page 1 of 38, field filter se sirf Line CT Ratio row, saare `GetField*` 200, koi console exception nahi.
- NOTE: dev server `npm start` (port 4200) already running tha to naye code auto-recompile ho gaye; API `--no-build` se chal raha tha isliye stop -> build -> restart kiya (naya PID). Machine par memory pressure (SQL Server handshake timeout) aaya tha - headless Chrome band karte hi SQL phir se OK.
- FEEDER LABEL NOTE (existing, cosmetic): `AUDIT_RETENTION_AND_RATIO_FIX.sql` me Feeder proc ratio audit TableName `CONSUMERNEWMETERDETAILS` likhta hai (copy-paste bug) - us table ke rows "Consumer New Meter" label dikhenge. Functional history par asar nahi; chaho to alag se fix kar sakte hain. (Purana `GET_RATIO_AUDIT_HISTORY` proc agar kisi DB par pehle se bana hai to harmless hai - ab koi use nahi karta.)

# Last updated: 09-Dec-2026 - PROD APPROVE/REJECT FAIL (IIS WebDAV PUT/DELETE 405) - ROOT CAUSE + web.config FIX
- USER REPORT: local API + local UI + local DB par login aur Approve/Reject check karna; prod curl `PUT /api/Store/UpdateRemark` (consumer 1000179721, accept) kaam nahi kar raha.
- LOCAL VERIFY PASS (API `https://localhost:60592` + `http://localhost:5102`, UI `http://localhost:4200`, StoreDB): login Superadmin/P@ssword4321 token OK; approve consumer 1000093300 -> DB `Remark=ACCEPT`; reject 1000177870 (reason ke saath) -> DB `Remark=REJECT` + `RemarkDescription`; `UpdatedBy=SUPERADMIN`. Headless Chrome se UI E2E bhi pass (Approve confirm + Reject reason dialog, `Store/UpdateRemark` 200, list refresh). Test rows wapas NULL restore kiye.
- ROOT CAUSE (PROD): exact prod curl -> IIS `405 Method Not Allowed`, `Allow: GET, HEAD, OPTIONS, TRACE` - request API tak pahunchi hi nahi. `GET /api/Store/UpdateRemark` -> 405 `Allow: PUT` (route deployed hai), `OPTIONS` -> 204 CORS OK, par PUT body aur DELETE dono IIS par 405. Classic **IIS WebDAV module** issue - PUT/DELETE module level par block. Login/GET/POST sab chal rahe the, sirf approve/reject (PUT) fail.
- FIX: naya file `SmartMeterAdmin/web.config` repo me add - `<remove name="WebDAVModule" />` (modules) + `<remove name="WebDAV" />` (handlers) + aspNetCore handler. `dotnet publish -c Release` se verify: publish output ke web.config me removals present hain.
- DEPLOY (PROD): publish folder se `web.config` API site par copy/merge (existing `<aspNetCore ...>` line untouched) -> IIS App Pool recycle. Sirf web.config change se bhi kaam ho jayega (deployed DLL me route already hai, GET->Allow: PUT proof). Full publish karo to `appsettings.json` OVERWRITE MAT karo (usme local DB connection hai) aur `wwwroot` ke uploaded folders delete mat karo (photos/Excel data) - upar se overwrite only.
- POST-DEPLOY VERIFY: wahi prod curl -> 405 ki jagah `{"success":true,"message":"Remark updated"}`; UI approve/reject -> DB me ACCEPT/REJECT + UpdatedBy set.
- BROWSER NOTE: agar 405 phir bhi aaye to IIS se **WebDAV Publishing** feature remove/disable karna padega (server-level lock se web.config ka remove fail ho sakta hai).
- MISC: local StoreDB me consumer `1000179721` kisi bhi 5 new-meter tables me nahi hai; `sp_UpdateConsumerRemark` non-existent ConsumerId par bhi `SUCCESS` return karta hai (silent no-op) - future me existence check add kar sakte hain. UI approve/reject ka `isDisabled` check lowercase `accept`/`reject` par hai jabki DB me `ACCEPT`/`REJECT` - abhi block nahi karta kyunki list sirf PENDING/REAPPROVED dikhati hai, par casing fix kar sakte hain.

# Last updated: 08-Dec-2026 - AUDIT LOG RETENTION + LINE/CT/PT RATIO AUDIT + SURVEY DELETE API (LOCAL TESTED, USER PROD DEPLOY DONE)
- REQUIREMENT: (1) line CT/PT ratio badalne ka change audit me nahi dikhta tha; (2) UI Audit Log me kaun/kab aur EDIT/DELETE/Excel-upload jaise activities hamesha rahein, baaki sab log 7 din me purge; (3) UI se `/Survey/DeleteSurveyRecord` call tha par backend API nahi thi.
- ROOT CAUSES: do alag audit systems the - UI page `UserActivityLog` sirf request-log hai (old/new diff nahi, EntityID NULL, RequestData search/return nahi karta); field-level `AUDIT_LOG` sirf tab likhti hai jab proc khud `SYSTEM_AUDIT_LOG` call kare aur DB me **koi trigger nahi**. `UpdateDTCNewMeterDetails`/`UpdateDTNewMeterDetails`/`UpdateFeederNewMeterDetails`/`BULK_UPDATE_LINE_RATIOS` me ratio columns `OUTPUT` se bahar the ya guard se ratio-only change skip hota tha; `SaveHTCDetails` me `@AUDIT_STRING_TABLE` declare par fill nahi hota tha; HTC edit UI `LineCTRatio`/`LinePTRatio` bhejta hi nahi tha.
- SQL FIX (single idempotent file): repo root `AUDIT_RETENTION_AND_RATIO_FIX.sql` - CREATE OR ALTER `UpdateFeederNewMeterDetails`, `UpdateDTCNewMeterDetails`, `UpdateDTNewMeterDetails`, `BULK_UPDATE_LINE_RATIOS`, `SaveHTCDetails`, `GET_USER_ACTIVITY_LOGS` (ab RequestData + UserAgent return karta hai aur asli paging karta hai); naya `AuditRetentionPolicy` table + `PURGE_USER_ACTIVITY_LOGS` (5,000-row batch, `@DryRun=1`); naya `SurveyDeleteBackup` + `DELETE_SURVEY_RECORD_SAFE` (pehle JSON backup, phir 9 survey tables se transaction me delete, CSV multiple ConsumerId support). Production me ek hi baar SSMS se F5 - SQL → API DLL → UI dist → IIS restart.
- RETENTION POLICY: `KeepDays = 0` = forever (MeterSwap, UpdateReplacementMeter, Edit%/Update%/Save% (Meter + global), Delete% (global), Import%/Upload%/Export%, Survey Save/Update/Delete, failed LOGIN); baaki sab default 7 din. `AUDIT_LOG` ko kabhi purge NAHI. Hangfire recurring `AuditLog-PurgeOldLogs`, cron `0 2 * * *` (override key `AuditPurgeCron`); DLL deploy na ho to manually `EXEC dbo.PURGE_USER_ACTIVITY_LOGS;`.
- API FIX: `AuditLogActionFilter` - `swap`/`replace` -> EDIT, `model.Action="UPDATE"` -> EDIT, `model` argument se ConsumerId/MeterNo nikal ke EntityID; `AuditLogger.PurgeOldLogsAsync()`; `Program.cs` me Hangfire job; `MeterServices.UpdateDTCNewMeterDetails` me `@UserId` pass (proc me naya param); `SurveyController` me `DELETE /api/Survey/DeleteSurveyRecord?consumerId=` aur UI-style `POST /api/Survey/DeleteSurveyRecord` (body `consumerId`/`ids`/`KeyValues`, CSV allow) - sirf Superadmin/Admin/SurveyInspect, baaki ko `Access denied.`
- UI FIX: HTC new-meter edit me `LineCTRatio`/`LinePTRatio` inputs (`new-meter.ts` model + update-htcnewmeter ts/html); Audit Log page me action/module/search filters + Reset button; RequestData/UserAgent columns ab populate hote hain (proc fix se). Survey delete ke liye UI me koi nayi change nahi - service me call pehle se hai (ek baat: source me us service method ka koi button/call-site nahi mila; user ke build me button ho to chalega).
- LOCAL TEST PASS (API `https://localhost:60592`, UI `http://localhost:4200`, local StoreDB): SQL script do baar `EXIT=0` (DB restore ke baad bhi); DT/DTC/Feeder/Bulk ratio edit par `AUDIT_LOG` me old→new + ChangedBy; purge dry-run aur real run rollback ke saath (54,029 → 35,867; EDIT/DELETE/UPLOAD unchanged; restore ke baad 13,468 purge, test DELETE rows purge set me 0); `MeterSwap` ab EDIT, `UpdateSurveyDetails` EDIT + EntityID, `GetLogs` me user/time/RequestData/UserAgent; Hangfire hash me job + Cron + next execution verify; UI `Compiled successfully`, chunks me `lineCTRatio`/`Line CT Ratio`/`All Actions`, `tsc --noEmit` pass (`npm run lint` timeout ho gaya, naya error nahi).
- SURVEY DELETE TEST PASS: synthetic consumers create karke DELETE aur POST dono verbs se delete - 200 `Deleted Successfully`, 3 tables 0 rows, `SurveyDeleteBackup` me JSON rows (DeletedBy 620), audit `DELETE / DeleteSurveyRecord / EntityID / SUCCESS | ConsumerId:`; contractor token par `Access denied.` + `FAILED` audit; multiple IDs CSV bhi chal gaye.
- UI VISIBILITY NOTE: pehle `ZTT7` change UI me isliye nahi dikha kyunki `GetNewDTCMeterDetails` proc `DTCSurveyMeter` se join karta hai aur us consumer ki wahan row nahi thi (`data:null`) - wo change revert kar diya. Ab UI verification ke liye `TPSDTR0004` (meter `MZ0006341`) par LineCTRatio `100/5A → 600/5A`, LinePTRatio `240/240V → 33000/110V` kiya - local UI `http://localhost:4200/meter/dtcnewmeterupdate/TPSDTR0004` par dikha (user confirmed "dikh gya"). Agar aap IIS wali UI kholo to wo prod API se baat karegi, local change nahi dikhega.
- BUILD: `dotnet build` 0 errors (pre-existing NETSDK1138/CS0436 warnings); local API + UI dono naye code ke saath restart kiye aur chal rahe hain.
- PROD STATUS (08-Dec, user): "SAB KAR DIA" - SQL + API DLL + UI dist + IIS restart user ne kar diya. Post-deploy verify checklist pehle message me diya gaya tha (audit filters, ratio old/new, UI delete → backup + audit, contractor denied, purge dry-run me EDIT/DELETE/UPLOAD nahi).
- SESSION CLOSE: is commit ke saath handoff notes + `AUDIT_RETENTION_AND_RATIO_FIX.sql` + survey utility search fix SQL notes + C#/UI changes push. Aaj koi pending nahi; agla pending item OPEN ITEMS me wahi DT/DTC 500-risk hai.

# Last updated: 07-Dec-2026 - SURVEY UTILITY DATA API (GetAllSurveyUtilityData) EMPTY RESULT FIX (PROD SQL RUN + UI SEARCH VERIFIED - DONE)
- USER REPORT: prod curl POST `/api/Survey/GetAllSurveyUtilityData` with `{"length":0,"searchColumn":"NewConsumerNo","searchValue":"1006000007"}` -> `{"data":[]}` although row exists. Same reproduced on local API + local DB.
- ROOT CAUSES (3): (1) proc `GETALLSURVEYUTILITYDATA` me `FETCH NEXT @RecordLength ROWS ONLY` - length 0 = zero rows; (2) proc sirf 'customerNo'/'MeterType' support karta hai, UI dropdown ke baaki search columns ignore hote the; (3) WHERE me OR/AND precedence ki wajah se Superadmin/SurveyInspect ke liye search block kabhi apply hi nahi hota tha.
- SQL FIX: idempotent CREATE OR ALTER dbo.GETALLSURVEYUTILITYDATA - role scope aur search scope alag parentheses; UI dropdown ke saare search columns LIKE se support (NewConsumerNo -> FS.NewConsumerId/ConsumerId, DistrictName -> FC.District, MeterNo -> FM.MeterNo/CorrectMeterNo); length 0/negative -> default 500 rows, -1 -> All unchanged. Local StoreDB par apply + verify (ProcHasNewConsumerNo=1, ProcHasLengthZeroGuard=1, smoke test 1 row). Script prod par chalane ke baad local SQL files delete hue the; ab `SURVEY_UTILITY_DATA_SEARCH_FIX_SQL_NOTES.sql` future reference ke liye wapas repo me add hai (08-Dec).
- UI FIX: `StoreUI/src/src/app/Service/survey.service.ts` me `getAllSurveyMeterDataRender` URL ke andar stray newline tha (`GetAllSurveyUtilityData\n`) -> %0A se 404 risk; newline hata diya. ng serve + `npm run build` dono me clean URL verify.
- LOCAL TEST PASS (API https://localhost:60592 + local StoreDB + UI http://localhost:4200, user-provided token): exact payload ab 1 row (1006000007); 12 search cases pass; length 0 empty search -> 500 rows, length 5 -> 5 rows; Subdivision role scoping verify (sahi user ke 3 rows, galat user 0 rows). Headless Chrome se `/meter/surveydata`: initial load 500 rows, phir searchColumn=NewConsumerNo + searchValue=1006000007 + length=0 par request payload sahi gaya, API 1 row, ag-grid me 1 row.
- BUILD: `dotnet build` 0 errors (3 pre-existing NETSDK1138 warnings); `npm run build` success; `npm run lint` pre-existing TSLint errors (doosre files me), is change se koi naya lint error nahi.
- PROD STATUS: user ne SQL prod StoreDB par run kiya aur prod UI par search karke row aa gayi (verify). UI dist copy / IIS restart ki zarurat NAHI (existing prod UI theek chal raha hai). API DLL change NAHI. UI source me 1-line newline fix local repo me rehti hai (future rebuild ke liye), prod deploy nahi kiya. Saare SQL note files local se delete (cleanup).
- SESSION CLOSE (user: "aaj ka ho gya"): commit `d52f603` `origin/main` par push ho gaya (handoff notes update + obsolete SQL cleanup). Aaj ka koi pending nahi; agla pending item neeche OPEN ITEMS me hai (DT/DTC new-meter edit 500 risk).

# Last updated: 30-Nov-2026 - METER REPLACEMENT INSTALLER/CONTRACTOR FIX (PROD DB RESTORE + API DEPLOY USER NE KAR DIYA)
- REQUIREMENT: meter replacement ke time `ConsumerNewMeterDetails` me **replacer (logged-in user) ka UserID** update ho, jisse New Consumer Meter grid me InstallerName/ContractorName naya aadmi dikhe. `ReplacementMeter` history **as-is** rahe (copy snapshot), purani rows untouched - no backfill.
- ROOT CAUSE: proc `UPDATE_REPLACEMENT_METER` me `@UserID` param hi nahi tha, CNMD me purana UserID hi reh jata tha. UI form UserID nahi bhejti - user JWT token se aata hai.
- SQL FIX: repo root `REPLACEMENT_INSTALLER_SQL_NOTES.sql` (idempotent) - `CREATE OR ALTER dbo.UPDATE_REPLACEMENT_METER` with naya `@UserID INT = NULL`; CNMD update me `UserID = COALESCE(@UserID, UserID)`; `ReplacementMeter` INSERT **unchanged**; file me verify query bhi hai. Local apply verified (`HasUserIDParam=1`).
- API FIX: `StoreController.UpdateReplacementMeter` -> `User.Identity.GetUserId()` pass; `IStore`/`StoreService` -> `UpdateReplacementMeter(..., int userId)` -> `@UserID`. Build 0 errors (27 pre-existing warnings).
- UI: **koi code change nahi** - ConsumerNew Meter grid dynamic columns me `installerName`, `installerMobileNo`, `contractorName` pehle se `TABLE_COLUMN` me configured hain; backend data change se auto update. Meters Replacements grid unchanged (history as-is).
- NAME DERIVATION (proc `GetAllConsumerNewMeterRender`): `InstallerName = Users.FullName` (join CNMD.UserId); `ContractorName = installer ke Creator (Users.CreatedBy) ka FullName`.
- LOCAL E2E TEST PASS: API replacement as Superadmin (UserID 3) -> CNMD.UserID=3; proc direct `@UserID=605` -> InstallerName=LALRAMTHARA, ContractorName=Harsh; ReplacementMeter row UserID 152 (purana snapshot) unchanged; 255 rows/max id 1280 untouched; survey meter swap OK; test rows + test UserActivityLog cleanup done.
- KNOWN EDGE: Superadmin replacement kare to contractor name SUPERADMIN dikhega (replacer ka creator). Field replacements subcontractor se hote hain to sahi rahega.
- EXAMPLE ROW: ReplacementId 1280 - ConsumerId 10102553, NewConsumerId 1000076860, Old MZ1007669, New MZ1038015, stored UserID 152 (Nikhil Rai 2, Subcontractor CreatedBy 150 Rakesh Sharma); actual performer tha 605 LALRAMTHARA (UserActivityLog LogID 46508).
- PROD STATUS (30-Nov, user): production DB restore + API deploy **done**. UI deploy optional/not needed for this fix.

# Last updated: 29-Nov-2026 - DELETE REASON FEATURE (LOCAL DONE, DB RESTORE KE BAAD BHI VERIFIED)
- Backup/delete flow me reason capture: `BackupTable.DeleteReason` column + proc `DELETE_DATA_WITH_BACKUP_MULTIPLE_TABLES` me `@Reason` param; API `DeleteRequest.Reason` -> controller -> service; UI ke 17 delete components me reason modal/textarea.
- SQL notes: repo root `DELETE_REASON_SQL_NOTES.sql` (idempotent). User ke DB restore ke baad bhi DeleteReason column + proc `@Reason` param present verified - restore ne change preserve kiya.
- SQL Server hang (paging/lock, delete queries) local pe service restart se resolve hua; **permanent memory settings pending** (OPEN ITEMS dekho).

## OPEN ITEMS / PENDING (as of 30-Nov-2026, user update)
1. ~~Delete-archive plan~~ CLOSED/deferred by user (30-Nov: "sab ho gya hai") - jab dobara bole tab start karna. (Old-meter-list/new/old meter delete endpoints inventory bhi isi ke saath.)
2. ~~SQL Server permanent memory fix~~ user ne 30-Nov ko sab done confirm kiya (agar dobara paging/hang aaye to `max server memory` / Lock Pages / RAM check karna).
3. **DT/DTC new-meter edit 500 risk (ONLY OPEN ITEM)**: `update-dtnewmeter`/`update-dtcnewmeter` me FEEDER wala same casing/NULL-reading pattern maujood hai - abhi fix nahi kiya (user ne 30-Nov ko bhi acknowledge kiya).
4. ~~Delete Reason UI prod deploy~~ done (user confirmed 30-Nov).
5. ~~Feeder 27-Nov fix prod verify~~ **VERIFIED DONE by user (30-Nov)**.

# Last updated: 27-Nov-2026 - FEEDER NEW METER EDIT 500 FIX (LOCAL DONE + VERIFIED, PROD DEPLOY KAL 28-Nov-2026 - USER KAREGA)
- LIVE issue: FEEDER edit form se koi bhi change (Line CT/PT Ratio etc.) save karne par 500 / SQL 515 "Cannot insert the value NULL into column 'OldReadingKWH'".
- ROOT CAUSE (3 bugs): (1) UI edit form API response galat casing se padhta tha (`oldReadingKWH` vs `oldReadingKwH`, `oldReadingKVA` vs `oldReadingKva`, `meterNo` vs `newSmartMeterSrNo`) -> readings + Sr No blank prefill -> empty strings submit; (2) `UpdateFeederNewMeterDetails` proc BookNo + readings direct SET karta tha (NULL/'' guard nahi) -> NOT NULL reading columns me NULL -> SQL 515; (3) API service `@NewSmartMeterSrNo` pass hi nahi karta tha -> Sr No edit save nahi hota.
- FIX: UI `D:/WFM software/StoreUI/src/src/app/Views/MeterInfoList/update-feedernewmeter/update-feedernewmeter.component.ts` `getUserDetails()` me API fields -> form model mapping; API `SmartMeterAdmin.Services/Meter/MeterServices.cs` `UpdateFeederNewMeterDetails` me `@NewSmartMeterSrNo` add; naya idempotent SQL repo root `FEEDER_UPDATE_NULL_READING_FIX_SQL_NOTES.sql` (`CREATE OR ALTER dbo.UpdateFeederNewMeterDetails`) - BookNo + 6 readings par empty/NULL guard (existing value safe), ratios/photos/SrNo guards pehle jaise.
- LOCAL VERIFY (real API https://localhost:60592, StoreDB): user ka exact curl ab 200 "Created Successfully" + DB me BookNo set + readings preserve; ratio-only update (LineCTRatio 500/5A) bhi 200 + readings/BookNo preserve; test row restore (BookNo NULL, 600/5A, 11000/110V). UI ng serve recompile OK. API build 0 errors.
- PROD DEPLOY ORDER: (1) `FEEDER_UPDATE_NULL_READING_FIX_SQL_NOTES.sql` prod StoreDB par run (PEHLE), (2) backend publish - `SmartMeterAdmin.Services.dll` (+ `SmartMeterAdmin.dll` fresh publish), (3) UI prod build + dist copy, (4) IIS app pool restart.
- NOTE (same pattern, NOT fixed): `update-dtnewmeter` aur `update-dtcnewmeter` components bhi `this.userForm = res.data` direct karte hain + lowercase-w fields use karte hain - wahan bhi wahi casing/prefill + SQL 515 risk ho sakta hai (user ne abhi FEEDER hi report kiya).
- USER DECISION (27-Nov, end of day): AAJ PROD DEPLOY NAHI KARNA - **KAL 28-Nov-2026** karega. Kal session start pe user ko remind karna: deploy order SQL -> API DLL -> UI dist -> IIS restart; sab local pe ready + verified hai, sirf production deploy pending.
# Last updated: 26-Nov-2026 - LINE CT RATIO / LINE PT RATIO FEEDER + HTC DONO ME (UI/API/SQL local done, prod test pending)
- Pehle se: FEEDER new-meter list + edit form me `lineCTRatio`/`linePTRatio` the (TABLE_COLUMN me selected=1, API data me value aati hai - tableId 920/921). HTC list/config me bhi columns the (tableId 926/927) PAR HTC **edit form** me inputs nahi the aur `UpdateHTCNewMeterDetails` proc/API me y params hi nahi the - isliye HTC me value dikhti thi par edit/save nahi hota tha.
- UI (Angular `D:/WFM software/StoreUI`): `src/app/Model/new-meter.ts` (HtcNewMeter class me 2 fields), `src/app/Views/MeterInfoList/update-htcnewmeter/update-htcnewmeter.component.html` (CT Ratio ke baad 2 inputs), `.component.ts` (FormData me `LineCTRatio`/`LinePTRatio` append). FEEDER form pehle se complete tha - usme koi change NAHI.
- API: `SmartMeterAdmin.Services/Meter/MeterServices.cs` me `UpdateHTCNewMeterDetails` ke params me `@LineCTRatio`, `@LinePTRatio` add (empty string -> null guard).
- SQL: naya idempotent file repo root `HTC_NEW_METER_LINE_RATIO_SQL_NOTES.sql` - `CREATE OR ALTER PROC dbo.UpdateHTCNewMeterDetails` with 2 optional params end me + `LINECTRATIO`/`LINEPTRATIO` columns update + 2 change-audit strings. LOCAL StoreDB par apply kiya, verify `HasLineCTRatio=1`, `HasLinePTRatio=1`. Purane callers safe (params end me, default NULL).
- Build verify: API `dotnet build` 0 errors; UI `npm run build` success (hash bb1f4af2f6c42fe4fbb4). Local API 60592 + UI 4200 up.
- PROD DEPLOY ORDER: (1) SQL script prod StoreDB par run (`USE [StoreDB]` verify) - PEHLE karo, warna purana proc unknown @LineCTRatio param se fail hoga; (2) backend publish - `SmartMeterAdmin.Services.dll` + `SmartMeterAdmin.dll` (appsettings skip); (3) UI prod build fresh + dist copy (`environment.prod.ts` chhedo nahi); (4) IIS app pool restart.
- USER TEST PENDING ("bad me dekhte hai"): HTC New Meter edit kholo -> Line CT Ratio / Line PT Ratio fields dikhein, value badal ke save karo, list me naya value dikhe, audit me EDIT entry aaye. FEEDER me pehle se kaam kar raha hai.
# Last updated: 26-Nov-2026 evening - EDIT + AUDIT TEST LOCAL ME DONE, PROD DEPLOY/TEST PENDING (user karega)
### EDIT / AUDIT TEST RESULTS (real API PUT, local http://localhost:60592, DB verify + test data restore ke saath)
- FEEDER survey edit WORKS: `PUT /api/Feeder/UpdateFeederDetails` (form me ConsumerId, Remarks, **Action=UPDATE** zaroori hai - controller Action ko call ke BAAD set karta hai) -> DB me Remarks badla (10HA01: OK -> BUFFY_EDIT_TEST_20261126 -> OK restore), HTTP 200, audit `EDIT | Feeder | UpdateFeederDetails` bana.
- Native HTC survey edit WORKS: `PUT /api/HTC/UpdateHTCDetails` full form payload (GET `/api/HTC/GetHTCDetails?customerId=Bhhvvvv` se data lekar) -> DB ConsumerName badla phir wapas restore, audit `EDIT | HTCSurvey | UpdateHTCDetails` bana. Dhyan: proc fields direct SET karta hai (ISNULL nahi) - partial payload se dusre fields khali ho sakte hain; photo file na bhejo to controller photo URLs ko empty overwrites karta hai.
- SHIFTED NUMERIC ROWS KA EDIT SILENTLY FAIL (known caveat, is round me change NAHI kiya):FEEDER se HTC me dikhaye gaye ID (e.g. `1000024837`) ke liye `GET /api/HTC/GetHTCDetails` blank/null-ish object deta hai aur `/api/Meter/GetNewHTCMeterDetails` -> `data:null`. Phir bhi `PUT /api/HTC/UpdateHTCDetails` aur `PUT /api/Meter/UpdateHTCNewMeterDetails` HTTP 200 "Updated Successfully" dete hain par DB me koi update/insert NAHI hota (proc: CONSUMER NOT FOUND FOR UPDATE - data physically FEEDER tables me hai). Audit EDIT zaroor banta hai. UI ko user ko 'updated' message dikhta hai ye galat signal hai - fix Phase 2 me (detail/update endpoints ko numeric IDs ke liye FEEDER tables par route karo, ya rows physically HTC me migrate karo).
- AUDIT WORKS: global `AuditLogActionFilter` har POST/PUT ko `dbo.UserActivityLog` me likhta hai (GET sirf important actions). Test me `EDIT | Feeder`, `EDIT | HTCSurvey`, `EDIT | Meter` entries confirm. `EntityID` form-body se empty aata hai (ResolveEntityId form fields nahi padhta) - baaki fields (UserID/UserName/RoleType/Action/Module/ActionName/Description/RequestData/StatusCode/DurationMs) sahi.
### PROD API DEPLOY + VERIFY (user karega - ABHI PROD TEST PENDING)
- BACKEND ONLY deploy: badle hue DLLs = `SmartMeterAdmin.Services.dll` (naya `ConsumerIdClassifier.cs` + FeederService/HTCService/MeterServices/SurveyService) aur `SmartMeterAdmin.dll`. **SQL change NAHI, UI change NAHI** (local `environment.ts` 60592 pe hai; prod build `environment.prod.ts` use karta hai - usse chhedo nahi).
- Deploy order: Release publish -> DONETAPI folder -> `appsettings.json` + `appsettings.Development.json` skip/delete -> IIS app pool restart -> swagger 200.
- PROD VERIFY checklist: (1) `POST /api/Feeder/GetAllFeederMeterRender` me numeric ConsumerId rows NAHI; (2) `POST /api/HTC/GetAllHTCMeterRender` + `POST /api/Meter/GetAllNewHTCMeterRender` me numeric rows DIKHEIN; (3) `GET /api/Meter/GetNewMeterDashboardCount` FEEDER count kam + HTC count badha; (4) `GET /api/Survey/GetSurveyDashboardCount` FEEDER count kam (HTC survey count as-is); (5) edit + audit: kisi FEEDER/native-HTC row ko edit karo, `dbo.UserActivityLog` me nayi EDIT row check karo. Shifted numeric rows ka HTC-edit abhi silently fail karega (upar caveat).
- LOCAL STATUS: list/paging/search, dono dashboard counts, FEEDER + native HTC edit, audit - SAB PASS. PROD me user test karega (pending).
- ROLLBACK: checkpoint commit `f0f2a91` remote par hai; aaj ke changes UNCOMMITTED - `git checkout -- <changed files>` + nayi `ConsumerIdClassifier.cs` delete.
- LOCAL ENV NOTE: SQL Server error log me "memory paged out (332-939s)" - login 7-15s timeout aur 2-5 min ki hang; 90s connect timeout se tests kiye. Prod par expected nahi.
# Last updated: 26-Nov-2026 - FEEDER numeric ConsumerId ko API-side HTC me dikhana (PHASE 1 DONE, LOCAL VERIFIED): rule = `ConsumerId` sirf 0-9 ho to CONSUMER (HTC), warna UTILITY (FEEDER). Naya helper `SmartMeterAdmin.Services/ConsumerIdClassifier.cs` (IsNumericConsumerId + C# paging + Feeder->HTC mapping). 4 list methods change: `FeederService.GetFeederMetersList` aur `MeterServices.GetAllNewFeederMeterRender` se numeric rows hatayi; `HTCService.GetHTCMetersList` aur `MeterServices.GetAllNewHTCMeterRender` me wahi numeric FEEDER rows HTC ViewModel me map karke merge. Procs ko `RecordLength=-1` se poora filtered data la kar C# me `Skip/Take` (SQL paging me numeric rows page se bahar ho sakte the). Utility `FeederRecived*` bilkul untouched. DASHBOARD FIX (26-Nov, API-side, UI change NAHI): `MeterServices.GetNewMeterDashboardCount` ab `GET_NEWMETER_COUNT_WEB` ke result me numeric-ConsumerId FEEDER new-meter rows ko FEEDER count se ghata kar HTC count me jodta hai (query count proc ke jaisa hi join + role scope); local verify: numeric rows FEEDER se ghata kar HTC me gayi (last check: TotalFeederNewMeter 327->320, TotalHTCNewMeter 0->7; earlier 325->319 / 0->6 - DB data badalne ke saath count bhi badalta hai), today dono 0. LOCAL API http://localhost:60592 par verify: FEEDER survey 468 rows / 0 numeric (pehle 474 / 6), HTC survey 24 / 10 numeric (6 shifted + 4 purane), FEEDER new 320 / 0 numeric, HTC new 6 / 6 numeric; search+paging bhi OK (page 0/1/2 alag-alag 3 rows). UI/SQL change NAHI. CAVEAT (Phase 2 pending): data physically FEEDER tables me hi hai - HTC list se Edit/HES abhi bhi FEEDER detail endpoints par jayega, SURVEY DASHBOARD FIX (sirf FEEDER, API-side): `SurveyService.GetSurveyDashboardCount` me numeric FEEDER survey rows ko FEEDER count se ghataaya - HTC survey count chheda NAHI; local verify TotalFEEDERSurvey 476->469, TotalHTCSurvey 21 as-is, TotalFeederData 464 as-is. LOCAL ENV NOTE: SQL Server error log me "memory paged out (610s)" - login phase intermittent timeout (7-15s), API restart/requests 1-2 min tak fail ho sakte hain; DB recover par sab OK (service restart ki permission nahi thi). Ye feature ke changes UNCOMMITTED hain (rollback = git checkout); checkpoint commit f0f2a91 pehle push ho gaya.
# Last updated: 25-Nov-2026 - ADMIN USERS + SUPERADMIN PASSWORD RESET + NSC ROW MANUALLY INSTALLED MARK: 2 nayi SQL files ready (`ADMIN_USERS_CREATE_SQL_NOTES.sql`, `NSC_MARK_INSTALLED_SQL_NOTES.sql`), LOCAL pe run + verify ho chuki hain, PROD RUN USER karega (neeche Session 25-Nov). IMPORTANT FACT: NSC install status **automatic update NAHI** hota. SIDEBAR: Admin login pe kam menu dikhta hai kyunki UI role-string se `adminMenu` chunta hai (`superadminMenu` nahi) - fix = `ADMIN_USERS_CREATE_SQL_NOTES.sql` me `@AdminRole='Superadmin'` (DB-only, instant), details Session 25-Nov section E.
# Last updated: 24-Nov-2026 - NEW SERVICE CONNECTION AUTO SYNC **PROD DONE + VERIFIED**: Hangfire recurring job `NSC-SyncFromWfm` (cron `0 */12 * * *` UTC = 05:30/17:30 IST) + startup pe ek immediate run; prod failure ka root cause WFM URL tha (IIS se `hesapi.mizopower.com:6011` blocked) -> `WfmUrl` ab `http://localhost:6005/api/wfm/getMeterReplacementData`; prod pe Sync 200 ("0 new, 1 updated") aur List me 1 row. **DB change NAHI**. PENDING: `StoreService.cs` ka doosra 6011 URL (`getnsc/accountId`) — wo alag endpoint hai, prod pe wahi network error dega. Neeche Session 24-Nov.
# Last updated: 23-Nov-2026 - NEW SERVICE CONNECTION: export KWH+KVAH readings save, kisi bhi survey table me meter detail nahi (ExistingReturnMeter/CSM.MeterNo+MeterType/SRM.MeterNo+MeterType NULL), install form checkbox-click modal popup + scroll. SQL+API+UI local done, build 0 errors. USER NE AAJ PROD DEPLOY NAHI KIYA — KAL KAREGA, poora checklist Session [M] me (SQL -> API -> UI + test).
# Last updated: 21-Nov-2026 - NEW SERVICE CONNECTION: WFM bulk API (getMeterReplacementData) + naya staging table + install-status column + single install API (6 tables ek transaction me) + web page ka PLAN LIKH DIYA. CODE/DB ME ABHI KUCH CHANGE NAHI KIYA (user ne "pahle kuch change nahi karna" bola tha). Neeche Session 21-Nov.
# Last updated: 17-Nov-2026 - USER CONFIRM: PROD DEPLOY HO GAYA - (2) Consumer IsReplacementMeter SQL+backend, (3) DT->DTC shift full run, (4) Audit Access PROD UI dist copy - TEENO DONE. BAKI: (1) DT Excel fix SQL (Session 30-Oct) + (5) purane 30-Sep SQL scripts (ADMIN_FULL_ACCESS / USER_MANAGE_TEMPLATE / ADMIN_USER_UI_FIX) - DONO BAAD ME KARENGE.
# Last updated: 30-Oct-2026 - DT EXCEL IMPORT FIX: TempDTSurvey +5 columns + SYNCDTSURVEY proc (Msg 213 + ColumnMapping crash) - SQL ONLY, LOCAL E2E PASS, PROD PENDING (neeche Session 30-Oct)
# Last updated: 23-Oct-2026 - CONSUMER EXCEL UPLOAD: IsReplacementMeter column add - DB (TempConsumerNewMeter + SYNCCONSUMERNEWMETER proc) + C# (mapping + BulkCopy optional-column guard) - LOCAL E2E TEST PASS, PROD DEPLOY PENDING (neeche Session 23-Oct)
# Last updated: 22-Oct-2026 - DT->DTC: SAB SCRIPTS EK FILE ME: DT_TO_DTC_FULL_RUN_ONE_FILE.sql (STEP 1..8, 8 consumers baked, delete @@Confirm gate + rollback proc). PURANI 4 script files DELETE ho gayin.

## ============================================================ SESSION 30-Oct: DT EXCEL IMPORT FIX - TempDTSurvey + SYNCDTSURVEY (LOCAL E2E PASS, PROD PENDING - BAAD ME KARNA HAI) ============================================================

USER REPORT: "Import DT Data" Excel upload fail - UI pe "File Uploaded For Processing" dikhta
tha lekin row kabhi main table me nahi aati thi. UI/UX fix NAHI chahiye tha, NewConsumerId
behavior change nahi chahiye tha, SQL-only fix authorized (user prod pe SQL khud chalayenge,
build deploy khud karenge).

### ROOT CAUSE (2 blockers, dono confirmed)
- ISSUE 1 (upload crash): dbo.TempDTSurvey me sirf 56 columns the. C# mapping
  (ColumnNameByTable.TempDTSurveyTable = 61 entries) + sample Excel template (61 headers)
  dono me ZoneCode/CircleCode/DivisionCode/SubDivisionCode/NewConsumerId the -> SqlBulkCopy
  throw karta: "The given ColumnMapping does not match up with any column in the source or
  destination" (ImportExcelDataIntoDatabase.InsertDataIntoTable). Hangfire job Failed
  (AutomaticRetry=0) -> SyncDTData continuation kabhi chalta hi nahi (Awaiting stuck).
- ISSUE 2 (proc crash, latent): SYNCDTSURVEY proc ka INSERT INTO DTRecivedConsumer 15 values
  deta tha lekin table ke 19 columns the (4 codes 13-Jun-2026 ko add hue the) -> Msg 213
  "Column name or number of supplied values does not match table definition" (0 rows pe bhi
  fail). Proc me transaction NAHI tha -> agar baad ki statement fail hoti to partial commit
  se orphan rows DTRecivedSurvey/DTRecivedMeter me aa jaate (GETALLDTDATA INNER JOIN hai ->
  invisible).

### CHANGES (SQL ONLY - zero code/UI change, NO BUILD NEEDED)
- SQL: DT_EXCEL_IMPORT_FIX_SQL_NOTES.sql (repo root, idempotent, safe re-run):
  [1] ALTER TABLE TempDTSurvey ADD 5 columns (COL_LENGTH guard + dynamic SQL):
      ZoneCode/CircleCode/DivisionCode/SubDivisionCode = nvarchar(100) (DTRecivedConsumer
      codes ki tarah; varchar->nvarchar implicit conversion safe), NewConsumerId =
      varchar(255) (temp table convention; proc isko kabhi padhta nahi - NULL jaata hai)
  [2] CREATE OR ALTER PROC SYNCDTSURVEY:
      - SET XACT_ABORT ON + BEGIN TRY / TRAN / COMMIT / CATCH / ROLLBACK / THROW
        (atomic sync, error Hangfire me visible)
      - pehla UPDATE (DTRecivedConsumer) ab 4 codes bhi ISNULL pattern se carry karta hai
      - teeno INSERTs ab EXPLICIT column lists use karte hain (schema-drift bug class fix)
      - DTRecivedSurvey.NewConsumerId = NULL rakhne ka behavior BILKUL UNCHANGED (user
        requirement: Excel wala NewConsumerId mat carry karo)
  [3] Verify queries + expected output (file me likhe hue hain)
- DTRecivedConsumer ka ALTER DEFENSIVE add NAHI kiya (19 columns pehle se the, sirf proc
  ki supply 15 thi).

### LOCAL E2E TEST (30-Oct, StoreDB localhost, REAL API + Hangfire) - SAB PASS
- API restart karna pada (purana process hung tha, koi port listen nahi kar raha tha).
  SSL dev-cert dikkat ke liye HTTP endpoint use kiya (http://localhost:5102).
- Login Superadmin (api/Account/Login, DeviceType field zaroori hai - warna Claim crash).
- Test Excel: sample template copy karke 61/61 fields fill (ConsumerId=BUFFYDTTEST01,
  ZoneCode=Z1, CircleCode=C1, DivisionCode=D1, SubDivisionCode=SD1, NewConsumerId=1000999001,
  DateOfSurvey=30/10/2026). Upload curl.exe se (PowerShell manual multipart file signature
  bigad deta hai).
- Result: job 149954 (import) Succeeded + 149955 (SyncDTData continuation) Succeeded.
  DTRecivedSurvey/Consumer/Meter = 2249-2249-2249 (baseline 2248 se +1). BuffYDTTEST01
  teeno tables me. DTRecivedConsumer me ZoneCode=Z1, CircleCode=C1, DivisionCode=D1,
  SubDivisionCode=SD1 (codes carry). DateOfSurvey = '30/10/2026' clean. DTRecivedSurvey
  NewConsumerId = NULL (behavior preserved). GetAllDTDataRender API row return karti hai
  (UI list path OK).
- Cleanup: BUFFYDTTEST01 teeno tables se delete + TempDTSurvey me lingering row delete
  (temp row next sync pe delete hoti hai - pre-existing design, DELETE INSERT se pehle
  chalta hai, unchanged). Baseline 2248/2248/2248 restored, TempDT=0.

### PROD DEPLOY (user karega, ORDER ME)
1. SSMS: purane SYNCDTSURVEY ka "Script Stored Procedure as CREATE" lekar save karo
   (rollback ke liye)
2. SSMS: DT_EXCEL_IMPORT_FIX_SQL_NOTES.sql StoreDB par run (USE [StoreDB] file me hai -
   DB name verify kar lena)
3. Verify section chalao: TempDT_ColCount=61, 5 columns ka type check, Consumer_ColCount=19,
   ProcExists=1/HasTransaction=1/HasCodes=1, OrphanSurveyRows (purane historical orphans
   dikha sakte hain 13-Jun-2026 se - business decision, script unhe delete NAHI karta)
4. NO app restart / NO deploy / NO build - SQL only hai. Excel template + C# mapping pehle
   se 61 columns ke saath match karte hain.

## ============================================================ SESSION 23-Oct: CONSUMER EXCEL UPLOAD - IsReplacementMeter COLUMN (LOCAL DONE + E2E PASS, PROD DEPLOY DONE 17-Nov) ============================================================

USER REQUIREMENT: ConsumerNewMeterDataExcel upload me user ab ek naya column "IsReplacementMeter"
Excel me khud bharega - upload pe wo value final table (ConsumerNewMeterDetails) me update ho jaye.
UI ME KOI CHANGE NAHI (Excel me hi column bharna hai).

### FLOW (kaunse step me kya change hua)
  UI Excel upload -> api/Meter/ImportConsumerNewMeterDataByExcel (NO CHANGE)
  -> Hangfire ImportExcelData (NO CHANGE) -> SqlBulkCopy -> dbo.TempConsumerNewMeter (+COLUMN)
  -> SYNCCONSUMERNEWMETER proc (UPDATED - ab IsReplacementMeter bhi INSERT karta hai)
  -> ConsumerNewMeterDetails (main table - column PEHLE SE THA, VARCHAR(255))
  -> ProductionMeter insert (unchanged) -> temp TRUNCATE (unchanged)

### CHANGES
- SQL: CONSUMER_EXCEL_ISREPLACEMENTMETER_SQL_NOTES.sql (repo root, IDEMPOTENT):
  [1] ALTER TABLE TempConsumerNewMeter ADD IsReplacementMeter VARCHAR(255) NULL (IF NOT EXISTS guard)
  [2] SYNCCONSUMERNEWMETER proc CREATE OR ALTER - INSERT me IsReplacementMeter add, baaki
      STEP 1/3/4 BILKUL UNCHANGED (existing-consumer delete / ProductionMeter insert / TRUNCATE)
  [3] Built-in verify (expected: TempHasColumn=1, ProcHasIsRep=1, FinalHasColumn=1)
- C# (2 files + 1 duplicate copy, build 0 errors):
  * SmartMeterAdmin.Infrastructure/Helpers/ColumnNameByTable.cs: TempConsumerNewMeterTable()
    mapping me { "IsReplacementMeter", "IsReplacementMeter" } add
  * BulkCopy OPTIONAL-COLUMN GUARD (IMPORTANT): ImportExcelDataIntoDatabase.cs ke
    InsertDataIntoTable me ab `if (dt.Columns.Contains(column.Key))` guard hai - warna PURANE
    format ki Excel (IsReplacementMeter column ke bina) upload pe SqlBulkCopy
    'ColumnMapping does not match' throw karta. GUARD 2 JAGAH LAGAYA:
    - SmartMeterAdmin/SmartmeterAdmin.Hangfire/ExcelJobs/ImportExcelDataIntoDatabase.cs  <-- YE LIVE HAI (CS0436 se inner copy jeet jaati hai)
    - SmartmeterAdmin.Hangfire/ExcelJobs/ImportExcelDataIntoDatabase.cs (outer Hangfire project - consistency)
  * NOTE (pre-existing known issue): ImportExcelDataIntoDatabase 2 copies me hai aur
    SmartMeterAdmin project wali (inner, ExcelDataReader-based) hi controllers use karte hain -
    outer wali dead code CS0436 warning. (Isi wajah se 29->30 warnings - 1 naya CS0436 mapping change se.)

### LOCAL E2E TEST (23-Oct, StoreDB localhost, REAL API + Hangfire ke through) - SAB PASS
- Login user 36 (vaibhavsahumz@gmail.com) - password local pe TEST@123 set kiya test ke liye
  (TripleDES hex; PURANA PASSWORD OVERWRITE HO GAYA - user ko local pe wapas set karna hoga)
- Test 1 (NAYA format, IsReplacementMeter header ke sath):
  Row 1 IsReplacementMeter="YES" -> ConsumerNewMeterDetails me IsRep="YES" PASS
  Row 2 blank -> IsRep=NULL PASS (date 22/10/2026 theek parse, UserID=36 set, temp truncate, ProductionMeter 2 insert)
- Test 2 (PURANA format, IsReplacementMeter header BINA) -> upload PASS, row insert, IsRep=NULL PASS
  (optional-column guard kaam kar raha hai - naye deploy ke baad bhi purani Excel files chalengi)
- Cleanup: BuffyTest* rows ConsumerNewMeterDetails + ProductionMeter dono se delete, temp khaali, API band

### PROD DEPLOY (user karega, ORDER ME)
1. SSMS: CONSUMER_EXCEL_ISREPLACEMENTMETER_SQL_NOTES.sql (USE [StoreDB] check) -> verify 1/1/1
2. Backend publish (DONETAPI copy, appsettings skip, IIS restart) - changed files:
   SmartMeterAdmin.Infrastructure.dll (ColumnNameByTable), SmartMeterAdmin.dll,
   SmartmeterAdmin.Hangfire.dll (dono ImportExcelDataIntoDatabase)
3. UI me kuch nahi - Excel me naya column "IsReplacementMeter" add karke upload
   (header me space ho to bhi chalega - code space strip karta hai)

## ============================================================ SESSION 21-Oct: DT -> DTC DATA SHIFT SCRIPT (LOCAL TESTED, PROD DEPLOY DONE 17-Nov) ============================================================
# >>> 21-Oct: DT survey data ko DTC side (DTCSurvey/DTCSurveyMeter/DTCNewMeterDetails) me shift karne ka GENERIC script bana. 3 fields (ConsumerId | NewConsumerId | NewSmartMeterSrNo) Excel/notepad se deta hai user, baaki sab DT side se auto-map hota hai. 4 files: DT_TO_DTC_SHIFT_SQL_NOTES.sql (copy+backup) + DT_TO_DTC_VERIFY_SQL_NOTES.sql (compare) + DT_TO_DTC_DELETE_SQL_NOTES.sql (delete - ALAG, user compare karke chalayega) + DT_TO_DTC_INPUT_TEMPLATE.txt. Local pe 2 consumers (803HAZ0219/803HAZ0220) pe E2E TEST PASS (44 fields field-by-field PASS, API se bhi verify). PROD PE KAL KARNA HAI - STEP-BY-STEP GUIDE SESSION 21-Oct section me. <<<
# Last updated: 10-Oct-2026 - AUDIT ACCESS: PERMISSIONS 3 -> 2 (View | Edit & Delete), CanDelete REMOVED - DB/API/UI + LOCAL TEST + PROD DEPLOY (DB+API DONE, UI DIST COPY BAKI)
# >>> 03-Oct: Consumer push (UpdateHesStatus CONSUMER) ab sync 1-by-1 hota hai aur response me poora push log (payload + HES response + status) aata hai. UI ME KOI CHANGE NAHI. Backend 4 files, build 0 errors, DEPLOY PENDING (neeche Session 03-Oct). <<<
# >>> 10-Oct: Audit access permissions 3 se 2 hui - ab sirf View aur combined "Edit & Delete" hai. CanDelete DB column/API param/UI checkbox SAB JAGAH HATA DIYA (user ne Option B chuna). Migration script USER_AUDIT_ACCESS_DROP_CANDELETE_SQL_NOTES.sql (repo root) - local+prod DB run ho gaya, backend 5 files deploy ho gaya (DONETAPI publish). PROD UI dist copy BAKI (neeche Session 10-Oct). <<<
# >>> 30-Sep: 3 naye Satnam admin users production pe deploy ho gaye (user ne). Admin full-scope ka SQL fix READY - production pe RUN BAKI hai. Production UI bundle bhi PURANA hai - dist copy BAKI. EDIT BUTTON FIX = Users.Access=1 UPDATE (production pe RUN BAKI) - alag script file user ne DELETE kar di, fix ab USER_MANAGE_TEMPLATE_SQL_NOTES.sql ke sath run hoga (neeche dekho). <<<

## ============================================================ SESSION 21-Oct: DT -> DTC DATA SHIFT SCRIPT (LOCAL TESTED, PROD PENDING) ============================================================

USER REQUIREMENT: kuch consumers jo DT side (DTSurvey / DTMeter / DTNewMeterDetails) me hain,
unhe DTC side (DTCSurvey / DTCSurveyMeter / DTCNewMeterDetails) me chahiye. Future me Excel me
sirf 3 fields dega (ConsumerId | NewConsumerId | NewSmartMeterSrNo) - baaki sab auto-derive hona
chahiye. Pehle LOCAL, phir PROD script.

### FILES (repo root) - UPDATE 22-Oct: SINGLE FILE
- **`DT_TO_DTC_FULL_RUN_ONE_FILE.sql`** - EK HI FILE, STEP 1..8: [1] prep backup+counts,
  [2] data load + source check, [3] SHIFT (proc + exec, idempotent), [4] pre-delete verify
  (PASS/**DIFF** + DTC safety check), [5] DELETE par @@Confirm BIT gate - pehla EXEC dbo.SHIFT... preview
  only, confirm ke liye `EXEC dbo.DELETE_DT_AFTER_SHIFT 1;` uncomment karna pada hai,
  [6] post-delete backup-vs-DTC verify (@Suffix; backup-table list query bhi hai), [7] final counts,
  [8] ROLLBACK proc (CREATE hota hai par EXEC commented hai - emergency only).
- 8 consumers ka data isi file ke STEP 2 @@Paste block me baked hai:
  803HAZ0316|1000275314|MZ0006118, 803HAZ0109|1000274599|MZ0006175, TPSDTR0004|1000276714|MZ0006341,
  803HAZ0218|1000277176|MZ0006457, 802HAZ0419|1000276527|MZ0000709, 802HAZ0423|1000275617|MZ0006866,
  803HAZ0223|1000275639|MZ0001438, 803HAZ0225|1000340023|MZ0001439
- PURANI 4 files (SHIFT/VERIFY/DELETE .sql + INPUT_TEMPLATE.txt) 22-Oct ko DELETE kar di
  (user ne bola) - unka logic upar wali single file me merge hai + git history me recoverable.
- `DT_TO_DTC_PROD_RUN_GUIDE.md` abhi bhi hai (expected-output details; par ab single file pe point karta hai).
- PURANE FILES (reference ke liye, AB NAHI HAIN): DT_TO_DTC_SHIFT_SQL_NOTES.sql (backup + COPY + verify + compare, DELETE nahi karta),
  DT_TO_DTC_VERIFY_SQL_NOTES.sql (SECTION A = live DT vs DTC delete se pehle + SECTION B = backup vs DTC delete ke baad),
  DT_TO_DTC_DELETE_SQL_NOTES.sql (delete + rollback block), DT_TO_DTC_INPUT_TEMPLATE.txt.

### KAISE CHALAO (PROD ORDER)
1. `DT_TO_DTC_SHIFT_SQL_NOTES.sql` -> SECTION 2 me apne Excel/notepad rows paste karo
   (format: `ConsumerId|NewConsumerId|NewSmartMeterSrNo`, 1 row per line; TAB/comma/semicolon
   bhi auto-normalize ho jata hai) -> uske baad Section 3-6 chalao.
2. `DT_TO_DTC_VERIFY_SQL_NOTES.sql` -> SECTION A chalao (live compare) - sab 'PASS' hona chahiye.
3. `DT_TO_DTC_DELETE_SQL_NOTES.sql` chalao -> DT rows (DTSurvey/DTMeter/DTNewMeterDetails) delete.
4. Delete ke baad `DT_TO_DTC_VERIFY_SQL_NOTES.sql` SECTION B chalao (backup vs DTC) - PASS confirm.
5. Section 3 (ROLLBACK) commented block hai - galat ho gaye to @Suffix date set karke EXEC karo.

### IMPORTANT DESIGN FACTS (jo future me bhoolna mat)
- **ConsumerId CHANGED NAHI hota** (803HAZ0220 wahi rehta hai) - sirf NewConsumerId add hota hai.
  Reason: `GET_NEWMETER_COUNT_WEB` / `GET_SURVEY_COUNT_WEB` me DTC counts
  `INNER JOIN DTConsumer ON ConsumerId` - aur DTConsumer me DT consumer id hi hai
  (DTConsumer 2064 rows = DTMeter count; ye DT side ka master hai, name misleading hai).
  ConsumerId badal diya to DTC dashboard count 0 ho jayega.
- `DTConsumer` TABLE DELETE/UPDATE NAHI hota - sirf 3 DT tables delete hote hain.
- Staging table `dbo.Temp_DT_TO_DTC_Shift` PERSISTENT hai (shift + delete dono scripts usi se
  chalte hain) - user compare ke beech me data nahi khone se bachata hai.
- Mapping: DTSurvey->DTCSurvey (+DTConsumer se Zone/Circle/Division/Subdivision/Substation/
  Feeder/District), DTMeter->DTCSurveyMeter (Make/Type/Status/GPRS/CtRatio/DtRatingKVA),
  DTNewMeterDetails->DTCNewMeterDetails (readings/photos/HesSend/LineCTRatio/LinePTRatio).
- DT me jo field nahi hai (ConsumerName/AadharNo/Mobile/Address/TarrifName/old meter seal no)
  wo DTC me NULL jaata hai - Source me data hi nahi hai.
- Backup tables (auto, date-suffix): BK_DT_TO_DTC_{SURVEY,METER,NEWMETER}_YYYYMMDD (shift se pehle)
  + BK_DT_TO_DTC_DELETE_{SURVEY,METER,NEWMETER}_YYYYMMDD (delete se pehle). ROLLBACK inhe use karta hai.
- Re-run safe: DTC row pehle se exist karta hai to UPDATE hota hai (duplicate nahi banta).

### LOCAL TEST (21-Oct, E2E PASS - StoreDB localhost)
- Data: 803HAZ0220|1000277109|MZ0006886 aur 803HAZ0219|1000277086|MZ0006458
- Shift: DTCSurvey 70->72, DTCSurveyMeter 65->67, DTCNewMeterDetails 57->59 (2 baar re-run kiya,
  duplicate nahi bane - idempotent OK)
- Delete: DT tables se 2-2 rows hat gaye (DTSurvey 2063->2061, DTMeter 2064->2062,
  DTNewMeterDetails 1832->1830), DTC rows intact
- ROLLBACK bhi test kiya (backup se 2-2 rows wapas aaye) phir dobara delete
- API verify: api/DTC/GetAllDTCMeterRender = 2 rows, api/Meter/GetAllNewDTCMeterRender = 2 rows
  (NewSmartMeterSrNo MZ0006886/MZ0006458, HesSend COMPLETED, CT Meter type ProductionMeter se)
- Dashboard: totalDTCNewMeter 56->58, totalDTNewMeter 1832->1830 (shift ka maqsad - DT se DTC me gaya)

### FULL VERIFICATION (21-Oct - field-by-field + API, sab PASS)
- `DT_TO_DTC_VERIFY_SQL_NOTES.sql` SECTION B (backup vs DTC) => 2 consumers x 3 table-pairs
  = **PASS PASS PASS** (saare 44 mapped fields exact match, 0 DIFF)
- DB table scan (DT/DTC flow ke 24 tables): DTSurvey/DTMeter/DTNewMeterDetails = 0 rows,
  DTCSurvey/DTCSurveyMeter/DTCNewMeterDetails = 2 rows each, DTConsumer = 2 (unchanged),
  ProductionMeter(SRN) = 2, SurveyRecivedData/SurveyRecivedMeter = 2 (MDM master - NewConsumerId
  1000277086/1000277109 wahan maujood hai, valid hai), DTRecived*/TempDT*/SwapMeter/
  Replacement_*Meter/HES = 0 (koi leftover nahi)
- API list endpoints (500 rows pull karke check): DT lists me 0 of ours, DTC lists me 2 of ours
- API detail endpoints: api/DTC/GetDTCDetails + api/Meter/GetNewDTCMeterDetails -> data de rahe
  hain; api/DT/GetDTDetails + api/Meter/GetNewDTMeterDetails -> null (DT side khaali) ✓
- PRE-EXISTING BUG (shift se related NAHI): `api/Meter/GetDTCNewMeterByConsumerId` 500 deta hai
  - control consumer 1000070306 pe bhi 500 (proc 'GetDTCNewMeterByConsumerId' hi kharab hai)
- PRE-EXISTING GAP (shift se related NAHI): GetDTCMeterDetails proc me subdivision/district/
  contractorName/meterType select hi nahi hai -> ViewModel me null (control consumer pe bhi null)
- NOTE: `WITH (ORDINALITY)` is SQL build (2022 RTM 16.0.1210.3) me NAHI chal raha - script
  CHARINDEX-based parser use karta hai (delimiter auto-normalize: TAB/comma/semicolon -> pipe)

### PROD STATUS
- SQL scripts ready hain, PROD pe ABHI NAHI chala. Koi API/UI change nahi - pure DB script hai.
- PROD pe script chalao to DTC survey + DTC new meter screens me rows dikhenge (UI already support karta hai).

### ============================================================
### PROD RUN GUIDE - STEP BY STEP (kal production pe karne ke liye)
### ============================================================

STEP 0 - PREP (5 min)
  0.1 SSMS kholo -> production DB (StoreDB) select karo. `USE [StoreDB]` script me already hai.
      (SAHI DB CHECK: production me DB ka naam 'StoreDB' hona chahiye - agar alag hai to script
       ke 'USE [StoreDB]' line ko change kar dena)
  0.2 Ek BACKUP lo (safety):
      SELECT * INTO dbo.BK_DTC_PRE_SHIFT_20261022 FROM dbo.DTCSurvey;
      SELECT * INTO dbo.BK_DTCSM_PRE_SHIFT_20261022 FROM dbo.DTCSurveyMeter;
      SELECT * INTO dbo.BK_DTCNM_PRE_SHIFT_20261022 FROM dbo.DTCNewMeterDetails;
      (date apne hisaab se change karna - jo date aaj raat ko prod pe kar rahe ho)
  0.3 PROD me pehle se data kya hai, ye note kar lo (compare ke liye):
      SELECT 'DTCSurvey' T, COUNT(*) C FROM dbo.DTCSurvey
      UNION ALL SELECT 'DTCSurveyMeter', COUNT(*) FROM dbo.DTCSurveyMeter
      UNION ALL SELECT 'DTCNewMeterDetails', COUNT(*) FROM dbo.DTCNewMeterDetails
      UNION ALL SELECT 'DTSurvey', COUNT(*) FROM dbo.DTSurvey
      UNION ALL SELECT 'DTMeter', COUNT(*) FROM dbo.DTMeter
      UNION ALL SELECT 'DTNewMeterDetails', COUNT(*) FROM dbo.DTNewMeterDetails;

STEP 1 - DATA PREPARE (10 min)
  1.1 Excel me 3 column banao: ConsumerId | NewConsumerId | NewSmartMeterSrNo
  1.2 Notepad me paste karo (pipe '|' se separated, 1 row per line). Template:
      DT_TO_DTC_INPUT_TEMPLATE.txt
      Excel se copy karne ho to TAB bhi chalega (script auto-normalize karta hai)
  1.3 DHYAN DO: ConsumerId wahi hona chahiye jo DTSurvey/DTMeter/DTNewMeterDetails me hai
      (yaani DT consumer id jaise 803HAZ0220). NewConsumerId naya MDM number (1000277109).

STEP 2 - SHIFT CHALAO (5 min)  -> file: DT_TO_DTC_SHIFT_SQL_NOTES.sql
  2.1 SSMS me file kholo (File > Open > DT_TO_DTC_SHIFT_SQL_NOTES.sql)
  2.2 SECTION 2 me apna data paste karo (jo line DECLARE @Paste ... N'...' wali hai):
        DECLARE @Paste NVARCHAR(MAX) = N'803HAZ0220|1000277109|MZ0006886
        803HAZ0219|1000277086|MZ0006458';
      (agar single row hai to N'...'; semicolon sahi rakho)
  2.3 File chalao (F5 / Execute)
  2.4 EXPECTED OUTPUT (sab 'OK' hona chahiye):
        STAGING ROWS = <jitne rows diye>
        Source check table: DtSurvey=OK, DtMeter=OK, DtNewMeter=OK (har row ke liye)
        ShiftedConsumers = <rows>
        DTCSurveyRows / DTCSurveyMeterRows / DTCNewMeterDetailsRows = <rows> each
        BackupSurveyRows / BackupMeterRows / BackupNewMeterRows = <rows> each
        DTrowsStillThere(Survey/Meter/NewMeter) = <rows> each  <-- ye abhi SAME hona chahiye
                                                                 (delete toh abhi nahi hua)
        Status column = OK (har row ke liye)
      AGAR koi row me 'NO DTSurvey' / 'NO DTMeter' aaye -> wo consumer skip ho jayega.
      ConsumerId me spelling check karo (space/typo). Phir dobara run karo (script safe hai).

STEP 3 - VERIFY (compare, delete se PEHLE)  -> file: DT_TO_DTC_VERIFY_SQL_NOTES.sql
  3.1 File kholo -> sirf SECTION A chalao (delete nahi hua hai abhi, to live compare sahi hai)
  3.2 EXPECTED: DtSurveySrc / DtMeterSrc / DtNewMeterSrc = 'OK'
                 DTCSurvey / DTCSurveyMeter / DTCNewMeterDetails = 'PASS' (har row me)
      Koi '**DIFF**' aaya -> DELETE MAT KARO, mujhe batao (ya DT_TO_DTC_SHIFT_SQL_NOTES.sql
      ka Section 4 compare output dekh ke kaunsa field alag hai).
  3.3 Optional extra: DT_TO_DTC_SHIFT_SQL_NOTES.sql ka SECTION 4 (side-by-side DT vs DTC)

STEP 4 - DELETE (user ke confirm ke baad)  -> file: DT_TO_DTC_DELETE_SQL_NOTES.sql
  4.1 File kholo -> chalao (F5)
  4.2 Script pehle dikhayega "WILL DELETE - ..." list aur DTC side safety check
      (agar kisi consumer ka DTCSurvey row nahi bana hua to script apne aap ruk jayega - safe hai)
  4.3 EXPECTED OUTPUT:
        DTrowsLeft_Survey = 0
        DTrowsLeft_Meter = 0
        DTrowsLeft_NewMeter = 0
        DTCrows_Survey / DTCrows_SurveyMeter / DTCrows_NewMeter = <rows> each (intact)

STEP 5 - POST-DELETE VERIFY  -> file: DT_TO_DTC_VERIFY_SQL_NOTES.sql
  5.1 SECTION B chalao (backup vs DTC compare) - @Suffix wahi date hona chahiye jo aaj ka hai.
      Agar prod pe aaj raat ko 22-Oct ko kar rahe ho to:
        SET @Suffix = '20261022';
  5.2 EXPECTED: BackupSurvey/Meter/NewMeter = OK, aur 3 columns = PASS

STEP 6 - UI CHECK (browser me)
  6.1 DT New Meter list -> wo consumer NAHI dikhna chahiye
  6.2 DTC Survey list + DTC New Meter list -> consumer DIKHNA chahiye
      (NewSmartMeterSrNo = Excel wala, NewConsumerId = Excel wala)
  6.3 Dashboard: DT new meter count girega, DTC new meter count badhega

STEP 7 - (agar rollback chahiye)
  DT_TO_DTC_DELETE_SQL_NOTES.sql ka SECTION 3 (ROLLBACK) uncomment karke @Suffix set karke chalao.
  Backup tables se DT side wapas aa jayega.

### IMPORTANT - PROD KE LIYE YAAD RAKHNE WALI BAATEIN
- Script idempotent hai - 2 baar chalao to duplicate row nahi bane (UPDATE hota hai).
  (Local pe 2 baar chala ke test kiya tha - DTCSurvey 70->72, 72 hi raha, duplicate nahi.)
- Har run me backup tables banti hain: BK_DT_TO_DTC_{SURVEY,METER,NEWMETER}_<date> (shift me)
  aur BK_DT_TO_DTC_DELETE_{SURVEY,METER,NEWMETER}_<date> (delete me).
- Staging table dbo.Temp_DT_TO_DTC_Shift PERSISTENT hai - shift aur delete dono usi se chalte hain.
  (Shift aur Delete ke beech me koi aur script usse DELETE mat karna!)
- 'USE [StoreDB]' - production DB ka naam verify kar lena (script me hardcoded hai).
- HES push / Hangfire kuch nahi badalta - HesSend value as-is copy hoti hai.
- ProductionMeter me meter no (MZ000xxxx) pehle se hona chahiye - nahi hai to DTC new meter grid
  me us meter ke columns (MeterType/ICCID/SIMNW/MeterBoxSealNo) NULL dikhenge (row dikhegi).

## ============================================================ SESSION 10-Oct: AUDIT ACCESS 2-PERMISSION (View | Edit & Delete) - CanDelete REMOVED - DB+API+UI SAB PROD ME DONE (17-Nov confirm) ============================================================

USER REQUIREMENT: Audit access permission model 3 permissions (View / Edit / Delete) se 2 me
convert karo - sirf View aur combined "Edit & Delete" (ek checkbox dono kaam kare). TABLE, UI
and API TINO jagah sirf 2 options. User ne OPTION B chuna: CanDelete column DB se PURI TARAH
hatao (null/migrate nahi karna). Iska canAccess (existing Users audit flag) wale feature se koi
lena dena nahi - wo alag cheez hai.

### MIGRATION SQL: USER_AUDIT_ACCESS_DROP_CANDELETE_SQL_NOTES.sql (repo root, final version 3x local tested)
- [1] Data safety-fix: CanDelete=1 & CanEdit=0 wale rows -> CanEdit=1 (warna drop ke baad CanDelete
  access ka data kho jata). IMPORTANT FIX: initial script me ye UPDATE re-run pe
  'Msg 207 Invalid column name CanDelete' deta tha (harmless 0-rows but ugly) - IF/ELSE guard se
  bhi fix NAHI hua (SQL Server dono branches compile-time parse karta hai) => FINAL FIX:
  sp_executesql DYNAMIC SQL me column-exist guard. Script idempotent hai - jitni baar marzi re-run.
- [2] Constraint fix: DF_UAA_CanDelete default constraint DROP COLUMN block karta tha (Msg 5074) =>
  script ab sys.default_constraints se dynamically drop karta hai, phir ALTER TABLE DROP COLUMN.
- [3] 4 proc rewrites (CREATE OR ALTER, clean 2-param versions, purane full-scope
  USER_MANAGE_TEMPLATE_SQL_NOTES.sql ke tarah pattern):
  * MANAGE_USER: @CanDelete param nahi
  * GET_USER_AUDIT_ACCESS_LIST: canView/canEdit two columns, canDelete=0 matches
  * SAVE_USER_AUDIT_ACCESS (targetUserId, canView, canEdit, updatedBy)
  * GET_USER_AUDIT_ACCESS (targetUserId) -> canView/canEdit
- [4] Built-in verify query at end (expected: CanDeleteCol=0, SaveCanDeleteParam=0, ManageAuditParams=2, AllProcsExist=4)
- USER ka SSMS screenshot (local + prod dono): 0/0/2/4 + 'No issues found' + 'CanDelete column dropped + procs clean - deployment OK'

### BACKEND (5 files, dotnet build 0 errors, 29 warnings sab pre-existing CS0436 - is session se related nahi)
- SmartMeterAdmin.ViewModel/UserViewModel/UserViewModel.cs: CanDelete property removed
- SmartMeterAdmin.ViewModel/AuditLog/UserActivityLogViewModel.cs: 3 classes se CanDelete removed
  (UserAuditAccessViewModel, UserAuditAccessListViewModel, SaveUserAuditAccessRequest)
- SmartMeterAdmin.Services/User/UserService.cs: ManageUser me @CanDelete param removed;
  SaveUserAuditAccess signature ab (targetUserId, canView, canEdit, updatedBy)
- SmartMeterAdmin.Services/User/IUser.cs: interface updated
- SmartMeterAdmin/Controllers/UserController.cs: SaveUserAuditAccess call 4-arg;
  IsAccessManager() guard (RoleName=='Superadmin' AND UserID==3) existing hai;
  AuditController.ClearCanViewCache() call existing hai
- SmartMeterAdmin/Controllers/AuditController.cs: UNCHANGED (sirf CanView use karta hai, verified)

### UI (ANGULAR REPO = D:/UI/StoreUI - NOTE: purane notes me 'D:/WFM software/StoreUI/src/src' likha tha, AB WAHI REPO NAHI HAI; Angular root repo me package.json hai)
- IMPORTANT: is repo me audit-access feature KAHIN THA HI NAHI (purana repo) - feature FRESH ADD hua
  is session me (user ka screenshot confirm: "view and edit & Delete ka check box nahi hai"
  pehle). UI Angular 11.2 + Node 22 => ng serve pe `export NODE_OPTIONS=--openssl-legacy-provider` chahiye.
- 4 files changed:
  * src/app/Model/user.ts: +canView?/canEdit? (koi canDelete nahi)
  * src/app/Service/admin-user.service.ts: +getUserAuditAccessList(roleType, search),
    +saveUserAuditAccess(userId, canView, canEdit)
  * src/app/Views/create-admin-user/create-admin-user.component.html + .ts: naya Audit Access
    section (2 checkbox: View | Edit & Delete); .ts me ngOnInit default true/true, onAccessChange
    cascade: edit ON -> view auto-ON; view OFF -> edit auto-OFF
  * src/app/Views/admin-user/admin-user.component.html + .ts: access-modal (2 checkbox) + Action
    column label 'Edit & Delete' + onRowAction -> openAccessModal; .ts se unused Router import+
    ctor param hataya (TS6138 fix)
- ng serve final: 'Compiled successfully'
- environment.ts ab PROD pe point karta hai (user ki local-UI testing ke liye): apiUrl
  'https://wfmapi.mizopower.com/api' + meterPhotoUrl/imageUrl bhi wfmapi (prod build pe koi asar nahi -
  environment.prod.ts hi use hota hai)

### LOCAL TEST RESULTS (user ne khud kiya, 2 baar restore+re-run zaroori tha)
- Local DB localhost/StoreDB (user sushil / Sushil@123 - appsettings DevConnection) se 2 BAAR delete+'
  restore hua - har restore ke baad CanDelete column WAPAS aata tha => migration re-apply zaroori thi
  (script idempotent hui - easily re-runnable)
- FINAL LOCAL DB STATE: CanDeleteCol=0, 161 rows (153 view-only, 8 Edit&Delete, 0 no-access), 4 procs clean
- Local: dotnet build 0 errors + ng serve 'Compiled successfully' verified

### PRODUCTION DEPLOY STATUS (user ne kiya, verify ho gaya)
- PROD DB: migration run ho gaya (user SSMS screenshot = 0/0/2/4 verify + 'No issues found')
- PROD API: deploy ho gaya (user IIS/DONETAPI copy) - Buffy VERIFY: swagger.json me canDelete 0
  matches + SaveUserAuditAccess + canView/canEdit present
- PROD UI: dist copy BAKI - live index.html abhi bhi main.0efdb638499e45380fa0.js (30-Sep wala PURANA
  bundle 777KB, canEdit=0 matches)... USER ko dist copy karna hai (neeche REMAINING)
- PATH NOTE: dotnet publish to C:/Users/sushi/OneDrive/Desktop/DONETAPI (wahi purana path user ne
  diya, 110 files) - publish ke BAAD appsettings.json + appsettings.Development.json DELETE
  (deploy rule), web.config present. Temp Desktop DONETAPI_PUBLISH folder delete kar diya

### DEPLOY ORDER (critical): SQL pehle => turant API (purana API unknown @CanDelete param bhejke
  proc fail karega) => UI dist last. PROD UI COPY LESSON (03-Oct wala):
  dist/SmartMeterInstallation ke ANDAR KI FILES us folder me copy karo jahan prod index.html pada hai
  (folder-in-folder copy se bachna)

### REMAINING (user karega)
1. ~~PROD UI dist copy~~ DONE (17-Nov confirm) - Audit Access UI ab production pe live hai
2. OPTIONAL (future): admin-user.component.html me purana BULK-DELETE toolbar button
   (deleteSelectedRows) abhi bhi hai - gating decide nahi hui, user decide karega
3. UI create-admin-user form me Audit Access section ka visual confirmation user-side nahi hua
   (screenshot me sirf form fields dikhe, section nahi) - section HTML me added hai, user ne
   'ALL DONE' bola - next session me coordinate kare

## ============================================================ SESSION 03-Oct: CONSUMER HES PUSH - SYNC 1-BY-1 + RESPONSE ME FULL PUSH LOG (LOCAL DONE, DEPLOY PENDING) ============================================================

USER REQUIREMENT: Consumer New Meter push (POST /api/Meter/UpdateHesStatus, areaType=CONSUMER)
pe response sirf {"success":true,"message":"Updated Successfully"} deta tha - user ko POORA push
log chahiye jo pehle sirf log file (LogCritical) me jaata tha. UI ME KOI CHANGE NAHI (user ne
bola jaisa hai waisa rahe - log response JSON me hi dekhega). Push 1-BY-1 (user requirement).
DT/DTC/FEEDER/HTC push UNCHANGED (purana async Hangfire flow).

### BACKEND (4 files, build 0 errors - 29 warnings sab pre-existing CS0436)
- NEW SmartMeterAdmin.ViewModel/Hes/HesPushLogEntry.cs: HesPushLogEntry (ConsumerId, MeterNo,
  Status SUCCESS/FAILED, HesHttpStatus, HesResponse, Message, Payload) + HesPushResult
  (AreaType, Total, Success, Failed, Error, Logs)
- SmartmeterAdmin.Hangfire/SyncHesMeter/HesMeter.cs:
  * NAYA PushSelectedNow(areaType, commaIds): HES login -> GetPendingHesMeter se SELECTED ids
    C# me filter (koi SQL change NAHI) -> 1-by-1 push -> har meter ka log entry + success pe
    UpdateHesStatus COMPLETED. MeterNo = payload ka DeviceSerialNo
  * SendToHesApi ab wrapper hai - naya SendToHesApiDetailed (HTTP status + response body return).
    Background SendToHes flow BILKUL untouched
  * HesPayloadSerializerSettings() helper - dono flows ka payload format same (camelCase+indented)
- MeterController.cs: HesMeter ctor-inject + UpdateHesStatus me CONSUMER branch: sync push ->
  response {success, message:"HES Push Completed: X/Y success", data:{summary, logs}}
  + 5-min delayed BackgroundJob.Schedule<HesMeter>(SendToHes) = fail/leftover PENDING ka
  safety-net (delay se double-push race avoid). Total==0 -> "koi PENDING meter nahi mila";
  HES login fail -> success=false + error message. Baaki areaTypes purane flow pe
- Program.cs: builder.Services.AddTransient<HesMeter>() add (pehle sirf Hangfire activator
  banata tha; controller constructor-inject ke liye DI registration zaroori thi)

### RESPONSE SHAPE (CONSUMER push)
{"success":true,"message":"HES Push Completed: 2/2 success",
 "data":{"summary":{"areaType":"CONSUMER","total":2,"success":2,"failed":0,"error":null},
         "logs":[{"consumerId":"...","meterNo":"MZ...","status":"SUCCESS","hesHttpStatus":"200",
                  "hesResponse":"<HES body>","message":"HES push done, DB status COMPLETED",
                  "payload":"<poora HES JSON camelCase indented>"}]}}

### LOCAL TEST (user khud karega)
- API: cd SmartMeterAdmin && dotnet run --no-launch-profile --urls https://localhost:60592
- UI: ng serve 4200 (environment.ts already local pe hai) -> Consumer New Meter -> rows select ->
  Update Selected Rows -> F12 > Network > UpdateHesStatus > Response -> data.logs
- UI toaster same rahega - log sirf API response JSON me hai

### DEPLOY PENDING (is feature ka): sirf backend publish (4 files) - koi SQL NAHI, koi UI change NAHI

### DEPLOY PREP DONE (03-Oct evening) - PUBLISH PACKAGES READY
- Local API/UI band kiye. dotnet build-server shutdown + clean (Release+Debug) + Release build: 0 errors (29 pre-existing CS0436 warnings)
- Publish: dotnet publish SmartMeterAdmin.csproj -c Release -o C:/Users/sushi/OneDrive/Desktop/DONETAPI -> 577 files (fresh Oct 3 14:57-14:58), appsettings.json + appsettings.Development.json DELETE ho gaye (deploy rule)
- UI prod build: D:/WFM software/StoreUI/dist/SmartMeterInstallation/ (Oct 3 15:03) - markers verified: 'audit-report' main.js me (4), 'AuditLog/GetLogs' src-app-Module-manage-meter-module.js me
- NOTE: Angular root D:/WFM software/StoreUI/ hai (package.json wahan) - src/src me NAHI. ng serve bhi wahi se chalta hai (npm start = cross-env openssl-legacy ng serve)
- environment.ts abhi LOCAL pe hai (apiUrl=localhost:60592) - prod build environment.prod.ts use karta hai, koi asar nahi
- Bacha hai (user karega): SSMS SQL scripts -> DONETAPI copy -> IIS restart -> dist copy -> verify (plan user ko de diya)

### PRODUCTION DEPLOY (03-Oct) - USER NE KAR DIYA + VERIFY RESULTS
- USER CONFIRM: "sab ho gya" - SQL (5 runs incl. Users.Access=1 update), backend copy + IIS restart, UI dist copy
- VERIFY (Buffy, 03-Oct evening):
  * PROD API = LIVE NAYA: swagger 165 endpoints, AuditLog/GetLogs + UpdateHesStatus dono present
  * PROD UI = DOUBTFUL: curl https://wfm.mizopower.com/main.js -> sirf 13.5KB + 'audit-report' marker 0
    (local dist main.js me marker 4 tha) - YA TO purana bundle live hai, YA UI dusre path/CDN-cache se serve ho raha
    -> USER BROWSER ME CHECK KARE: Ctrl+Shift+R -> Audit Report menu dikhe + Network me UpdateHesStatus response me data.logs
- Note: local API/UI dono band kar diye (03-Oct end) - koi process nahi chal raha
- UI VERIFY FINAL: live index.html -> main.0efdb638499e45380fa0.js (30-Sep wala PURANA bundle, 777KB, audit-report marker 0)
  -> dist copy EFFECTIVE NAHI HUI. FIX: dist/SmartMeterInstallation ke ANDAR KI FILES us folder me copy karo jahan prod
  index.html + main.0efdb... pada hai (folder-in-folder copy se bachna) -> purane hashed js overwrite -> Ctrl+Shift+R


## ============================================================ SESSION 30-Sep (LATER): NEW CONSUMER METER 'EDIT' BUTTON NAHI DIKH RAHA THA ============================================================

### ROOT CAUSE: Users.Access column = 0 (role ya audit access se KOI LENA DENA NAHI)
- Edit button UI me EditButtonComponent (Shared/AgGrid/edit-button) render karta hai.
  Template: *ngIf="params?.visible !== false && isAccess" -> isAccess FALSE = button render HI NAHI hota.
- isAccess logic: localStorage 'Access' (login pe res.data.access se AES-encrypted store hota hai)
  -> access !== '0' (kuch bhi aur ho - '1', 'true', garbage - sab chalta hai; sirf '0' hide karta hai).
- Access backend se AccountController.Login -> Users table ka BIT Access column -> JWT claim + response.
- 3 naye Satnam users INSERT me Access column set NAHI kiya gaya tha -> BIT default 0 -> login ke
  baad Access='0' store -> saare grids me Edit/HES buttons hide (HES/delete button consumer page pe
  alag checks hain: HES=!isSurveyInspect && isAccess, delete=isSuperadmin && isAccess).
- Yehi 'Access column 0 hona NORMAL hai' wala purana note GALAT tha - wo sirf LOGIN ke liye normal
  tha, UI buttons ispe depend karte hain. Purana Admin (hliraazl 609) ka bhi Access=0 hi hai ->
  unhe bhi kabhi Edit nahi dikhta tha (kisi ne notice nahi kiya hoga). Superadmins ka Access=1 hai.

### FIX (LOCAL DONE + VERIFIED, PRODUCTION PE RUN BAKI)
- Alag script file (EDIT_ACCESS_FIX_SQL_NOTES.sql) user ne DELETE kar di - FILE AB EXIST NAHI KARTI.
  FIX AB AISE RUN HOGA (2 tarike, koi bhi ek):
  (a) Direct SSMS query:
      UPDATE dbo.Users SET Access = 1 WHERE RoleType IN ('Superadmin','Admin') AND Access = 0;
      (Saare Superadmin+Admin cover - role-based hai, UserID pe depend nahi.)
  (b) YA USER_MANAGE_TEMPLATE_SQL_NOTES.sql run karke proc se:
      EXEC dbo.MANAGE_APP_USER @Action='EDIT', @Email='harshpathak@satnamglobal.in', @Access=1;
      EXEC dbo.MANAGE_APP_USER @Action='EDIT', @Email='saurabhsati@satnamglobal.in', @Access=1;
      EXEC dbo.MANAGE_APP_USER @Action='EDIT', @Email='msbhardwaj510@gmail.com',  @Access=1;
  (a) recommended - ek query me sab cover.
- LOCAL: teeno Satnam users (611/612/613) Access 0->1 UPDATE + verify PASS.
- IMPORTANT: Access JWT (390 din) + localStorage me AES-encrypted store hota hai -> SQL ke baad
  LOGOUT + LOGIN (dobara) zaroori, warna purana Access=0 token hi chalega.
- EK KAAM AUR BAKI (UI): EditButtonComponent me pehla isAccess check `decryptedAccess === '1'`
  hai (strict '1'), dusra `access !== '0'` - pehla dead code hai, harmless hai par glt result
  console.log karta hai. Kabhi saaf karna ho to dono ko `access !== '0'` kar dena. Abhi kaam
  chal raha hai (Access=1 pe dono path pass) - production UI copy ke saath ye bhi chala sakte ho.

### MASTER USER TEMPLATE: USER_MANAGE_TEMPLATE_SQL_NOTES.sql (30-Sep, LOCAL E2E TESTED)
- Ek baar run karo -> dbo.MANAGE_APP_USER proc ban jayegi (CREATE OR ALTER, idempotent)
- Har kaam ab chhote EXEC se: CREATE / EDIT (email,mobile,name,role,password,Access,audit rights) /
  VIEW / DELETE (soft) / RESTORE - examples script ke comments me ready hain
- CREATE built-in safety: Access=1 + UserAuditAccess 1/1/1 + duplicate-email guard
- Password plaintext SQL me KABHI nahi - PwdHex (CryptoUtility TripleDES hex) Buffy se banwana
- Test: CREATE(615) -> EDIT(mobiel/name/role/Access/email-change) -> VIEW -> DELETE -> RESTORE ->
  cleanup - SAB PASS. Local pe proc abhi bani hui hai (production me run karna hai).

### ADMIN USER LIST UI FIX: ADMIN_USER_UI_FIX_SQL_NOTES.sql (30-Sep, LOCAL E2E TESTED, PRODUCTION RUN BAKI)
- USER REQUIREMENT: /user/adminuser (Admin User List) pe Superadmin + Admin dikhenge (abhi 'No Rows
  To Show' aa raha tha) aur Add New se naya user ban sake with full access
- ROOT CAUSE (2 problems, dono DB procs me - UI/backend code change NAHI chahiye):
  1. UI AdminUserService.getAllAdminUser() -> GetAllUserByRole?roletype=Admin -> GET_USER_LIST proc.
     Sirf Admin role aata tha; production me proc ka ADMIN-bypass shayad purana hai (local me tha).
  2. MANAGE_USER proc INSERT me Users.Access set NAHI karti (naya user Access=0 = wahi 30-Sep
     Edit-button bug future me dobara!) + UserAuditAccess row bhi nahi banti.
- FIX (CREATE OR ALTER, idempotent, no IIS restart):
  [A] GET_USER_LIST: @ROLE_TYPE='Admin' me Admin + Superadmin DONO (baaki roles unchanged)
  [B] MANAGE_USER: INSERT me [Access]=1 column + SCOPE_IDENTITY se UserAuditAccess 1/1/1 row
      (UPDATE branch untouched; duplicate guard pehle se tha: UserName+Roletype NOT EXISTS)
  [C] Backfill: purane Admin/Superadmin jinke paas audit row nahi - unki 1/1/1 ban gayi
- LOCAL E2E TEST PASS: list me Admin+Superadmin dono (OtherRoles=0), test user MANAGE_USER se
  banaya -> Access=1 + audit 1/1/1 auto, test user cleanup done
- NOTE: Add New form se roleType hamesha 'Admin' hi jata hai (create-admin-user.component.ts
  hardcoded RoleEnum.Admin) - Superadmin UI se nahi banega, SQL template se ban sakta hai

### ACCESS UI SE MANAGE: USER_AUDIT_ACCESS_UI_SQL_NOTES.sql + API + UI (30-Sep, LOCAL E2E TESTED, PROD DEPLOY BAKI)
- USER REQUIREMENT: Admin User List se hi kisi bhi user ko audit View/Edit/Delete access UI se de/pa sake
- SQL (USER_AUDIT_ACCESS_UI_SQL_NOTES.sql - 2 NAYI procs, existing GET_USER_AUDIT_ACCESS untouched):
  * GET_USER_AUDIT_ACCESS_LIST(@ROLE_TYPE,@SEARCH): sab users + LEFT JOIN access (na ho to 0/0/0)
  * SAVE_USER_AUDIT_ACCESS(@UserID,@CanView,@CanEdit,@CanDelete,@UpdatedBy): upsert + verify row wapas
- BACKEND (5 files changed, build 0 errors):
  * UserActivityLogViewModel.cs: +UserAuditAccessListViewModel, +SaveUserAuditAccessRequest
  * IUser.cs / UserService.cs: GetUserAuditAccessList + SaveUserAuditAccess (proc calls)
  * UserController.cs: GET api/User/GetUserAuditAccessList (roleType,search),
    POST api/User/SaveUserAuditAccess - DONO pe IsAdminLevelRole() guard (Superadmin/Admin only, 403)
  * IdentityExtensions.cs: +GetName() (Name claim)
  * AuditController.cs: +public static ClearCanViewCache(userId) - save pe cache turant invalidate
- ANGULAR (3 files, prod build SUCCESS 4.13 MB, marker verified in user-module bundle):
  * admin-user.service.ts: getUserAuditAccessList + saveUserAuditAccess
  * admin-user.component.ts: Access column (purple button har row me) + openAccessModal +
    loadAccessList + onAccessCheckboxChange (Edit->View auto, Delete-> teeno auto, View off-> sab off)
  * admin-user.component.html: header me purple 'Access' button + modal (role filter, search,
    table UserID/Username/Name/Role/View/Edit/Delete checkboxes, instant save per checkbox)
- LOCAL E2E TESTS (sab PASS, API localhost:60592):
  * Admin (saurabhsati 611) login -> access list aayi (Contractor filter: 564 CanView=1 tha)
  * REVOKE 564+101 (CanView=0) -> DB 0/0/0 -> 101 ka GetLogs TURANT 'Access denied' (cache clear kaam)
  * GRANT wapas 101 -> GetLogs TURANT success+data (232 logs)
  * 403: Contractor (101) se GetUserAuditAccessList -> HTTP 403 Access denied
  * Cleanup: 101 aur 564 original state (CanView=1, Edit/Delete=0) restore
- PRODUCTION DEPLOY ORDER: [1] SQL script (2 procs) -> [2] Backend publish (DONETAPI copy,
  appsettings skip, restart) -> [3] Angular dist/SmartMeterInstallation copy + hard refresh
  -> [4] Admin User List kholo -> Access button (header + har row) -> modal me checkbox se grant/revoke
  -> save turant effective (revoke wale ko 'Access denied' mil jayega agle request pe)
- NOTE: access changes ab AUDIT ME BHI jayenge (AuditLogActionFilter POST /api/User/SaveUserAuditAccess
  ko log karega - kaun kisne kisko kya diya, sab record hoga)
- UPDATE (30-Sep late): ACCESS AB SIRF MASTER SUPERADMIN (UserID 3) KE LIYE - final requirement:
  * Backend (UserController.cs): IsAccessManager() = RoleName=='Superadmin' AND UserID==3
    (AccessManageAllowedUserId const = 3 - future me change karna ho to yahin karo)
  * Baaki SAB (Admin + doosre Superadmins jaise 219/579/580/611) -> 403 Access denied
  * UI (admin-user component): header Access button *ngIf=isAccessManager (RoleName=='Superadmin'
    AND UserID==3, UserID localStorage 'UserID' se) + row Access column bhi sirf manager ko
  * IMPORTANT: UI check ke liye UserID localStorage me hona zaroori (login.component set karta hai)
  * LOCAL: saurabhsati (611) ko test ke liye Superadmin bana diya tha (Admin tha), par UserID 3 na
    hone se usko Access button/milna NAHI chahiye - sirf 'Superadmin' username (UserID 3) wala
  * E2E PASS (local API): UserID 3 -> list 200 + save 200 | 611 (Superadmin, not 3) -> 403 |
    612 (Admin) -> 403 | prod dist rebuilt
  * NOTE: production me UserID 3 = 'Superadmin' master account hai (same restore)
  * IMPORTANT: kisi bhi role/user change ke baad RE-LOGIN zaroori (JWT+localStorage me purana hai)
- UPDATE (30-Sep night): ADD NEW FORM SE ACCESS + SUPERADMIN PASSWORD CHANGE:
  * Superadmin (UserID 3) ka password ab P@ssword123321 hai (local) - purana P@ssword123 rejected
    (production me ye password abhi nahi gaya - deploy ke waqt SQL me karna hoga ya rehne dena)
  * MANAGE_USER proc me 3 NAYE optional params END me: @CanView/@CanEdit/@CanDelete (default 1/1/1)
    -> INSERT ke waqt hi UserAuditAccess row form ki values se banti hai
  * Backend: UserViewModel +CanView/CanEdit/CanDelete (bool?, null=default) + UserService wire
  * UI: create-admin-user form me 'Audit Access' checkboxes (View/Edit/Delete, Edit->View auto,
    Delete->teeno auto) + user.ts model me canView/canEdit/canDelete
  * E2E PASS: user created via API with View=1/Edit=0/Delete=0 -> DB 1/0/0 -> login -> GetLogs
    ALLOW (View=1) -> test user cleanup done | prod dist rebuilt
  * USER_AUDIT_ACCESS_UI_SQL_NOTES.sql ab FULL deploy file hai (MANAGE_USER + list/save procs)
  * DEPLOY NOTE: MANAGE_USER me params END me hain (positional-safe) - purana UI bhi chalega

## ============================================================ SESSION 30-Sep: SATNAM ADMIN USERS + ADMIN FULL DATA-SCOPE FIX ============================================================

### 1. 3 NAYE ADMIN USERS - CREATE + PRODUCTION DEPLOY DONE (user ne SSMS me run kiya)
- Script: SATNAM_ADMIN_USERS_SQL_NOTES.sql (project root)
- Users (teeno RoleType='Admin' + UserAuditAccess CanView/CanEdit/CanDelete=1/1/1):
  * saurabhsati@satnamglobal.in  (Saurabh Sati)
  * harshpathak@satnamglobal.in  (Harsh Pathak)
  * msbhardwaj510@gmail.com      (M S Bhardwaj)
- Passwords alag-alag set kiye (user ne khud diye) - encrypted hex CryptoUtility TripleDES
  (same key/iv) se generate, roundtrip decrypt test PASS. Plaintext passwords script ke
  comments me hain - deploy ke baad comment delete karne bola tha user ko.
- LOCAL UserIDs: 611/612/613. PRODUCTION UserID ALAG HAIN (screenshot: harshpathak prod pe 613,
  local pe 612) - UserID server-specific hai, username se hi check karna.
- Production login verify hua (screenshot): success, role=Admin, access:0 (Access column 0
  hona NORMAL hai - purana Admin 609 ka bhi 0 hai; login check sirf password decrypt pe hai)

### 2. PROBLEM: LOGIN KE BAAD SAB DATA 0 DIKHTA THA (dashboard counts, lists khali)
- ROOT CAUSE: dbo.GET_USER_ID(@USERID,@ROLETYPE) function - ye 24 dashboard/list/render procs
  me data-scope decide karta hai. Purana logic: sirf own + CreatedBy=@USERID users ka data,
  bypass sirf 'Superadmin'/'SurveyInspect' ke liye. ADMIN ROLE KAHIN FULL-SCOPE NAHI THA
  (purana Admin 609 ka bhi same behavior - Admin ko kabhi full data nahi milta tha).
- Proof: production API direct curl - GetNewMeterDashboardCount?userId=0&roleType=Admin ->
  HTTP 200 par saare counts 0. UI/API/code sab sahi the - sirf DB scope function ka issue.
- Superadmin ko isliye sab dikhta tha kyunki procs me IN ('Superadmin',...) literal bypass hai.

### 3. FIX: ADMIN_FULL_ACCESS_SQL_NOTES.sql (project root) - PRODUCTION PE RUN BAKI !!!
- GET_USER_ID() function CREATE OR ALTER: ab 'Admin' bhi full scope (sab users) -
  WHERE @ROLETYPE IN ('Superadmin','Admin') OR (CreatedBy=@USERID for baaki roles)
- EK FIX SE SAARE 24 procs cover (GET_NEWMETER_COUNT_WEB, GET_SURVEY_COUNT_WEB, saare
  *Render/*List procs jo sys.sql_expression_dependencies me GET_USER_ID use karte hain)
- Baaki roles (Contractor/Subcontractor/Subdivision/Store) ka behavior BILKUL UNCHANGED
- LOCAL TEST PASS: Admin 613 -> totalConsumerNewMeter=87139 (pehle 0), DT=1744, Feeder=326;
  Contractor 36 -> scope same as before (1)
- IDEMPOTENT (CREATE OR ALTER). ROLLBACK def script ke comment me hai.
- NOTE: function change INSTANT hai - IIS restart ki zaroorat NAHI.

### 4. REUSABLE TEMPLATE: NEW_USER_CREATE_TEMPLATE_SQL_NOTES.sql (project root)
- Har naye user ke liye process: Buffy ko bolo "naya user banao: <email>, <name>, password <x>
  ya generate karo" -> encrypted hex bhar ke final script milega -> SSMS me run
- Template: [A] user insert (NOT EXISTS guard) + [B] UserAuditAccess 1/1/1 + [C] verify
- E2E TESTED (local, 30-Sep): test user 614 banaaya template-pattern se -> login PASS +
  dashboard 87139 meters + audit logs 218 -> test user CLEAN kar diya (ab exist nahi karta)

### 5. DOOSRA ISSUE (ALAG): PRODUCTION UI BUNDLE PURANA HAI - DIST COPY BAKI
- Production main.js (main.0efdb638499e45380fa0.js) me AUDIT CODE HI NAHI hai:
  'AuditLog/GetLogs' / 'audit-report' / 'GetSummary' / 'ExportExcel' sab 0 matches
- Local dist (29-Sep build): D:/WFM software/StoreUI/dist/SmartMeterInstallation/ me
  audit markers PRESENT hain (src-app-Module-manage-meter-module.js + main.js me)
- FIX (user karega): dist/SmartMeterInstallation/ ka content production UI folder me
  copy/overwrite + purane hashed js delete + browser hard refresh (Ctrl+Shift+R)
- Verify: curl -sk https://wfm.mizopower.com/main.js | grep -c 'AuditLog/GetLogs'  (>=1 aana chahiye)
- NOTE: data-scope fix (section 3) ke baad CURRENT purane UI me bhi data dikh jayega -
  UI copy audit-report screen ke liye chahiye, dashboard ke liye nahi.

### 6. BACKEND/API VERIFY (30-Sep, sab sahi mila)
- wfmapi.mizopower.com (prod UI ka main API) pe NAYA backend live: swagger me
  AuditLog/GetLogs + GetSummary + ExportExcel present (163 endpoints)
- wfm.mizopower.com:5032 is machine se connection-refused deta hai (firewall) - wfmapi se test karo
- Production login (harshpathak) PASS; Local E2E (saurabhsati) PASS
- Local API test ke liye: cd SmartMeterAdmin && dotnet run --no-launch-profile --urls
  "https://localhost:60592" (nohup background; test ke baad kill kar diya - PID 3780)

### 7. PRODUCTION DEPLOY CHECKLIST (AGLA STEP - ISI ORDER ME)
- [ ] SSMS me ADMIN_FULL_ACCESS_SQL_NOTES.sql run karo (USE [StoreDB] check)
- [ ] Verify: Admin_FullScope = sab users count (~156+), Superadmin same, OtherRole unchanged
- [ ] Production UI: dist/SmartMeterInstallation/ copy (section 5) + hard refresh
- [ ] Satnam users se login -> dashboard counts NON-ZERO + Audit Report me data
- [ ] (Satnam users production me already hain - SATNAM script dobara RUN MAT KARNA)

### KEY DECISIONS (30-Sep)
- Admin role ab full data-scope (Superadmin jaisa) - role change karne ki zaroorat nahi padi,
  function-level single fix chuna (37 procs me Superadmin literal tha, 24 GET_USER_ID use karte hain)
- User ne bola: aage se naye users ke liye ready script dega (template process section 4)
- Access=0 Users column me normal hai (koi kaam ka nahi) - JWT me Access claim jata hai par
  login/account logic uspe depend nahi karta

## ============================================================ SESSION 29-Sep: PRODUCTION DEPLOY COMPLETE + VERIFY ============================================================

### 1. LOCAL PRE-DEPLOY VERIFY (29-Sep, sab PASS)
- dotnet build -c Release (sln): 0 errors. dotnet run + swagger 200 + Login API ne DB query ki
  (valid response) + Hangfire dashboard 200 (SQL storage OK) - DB connectivity RESTORE KE BAAD BHI VERIFIED.
- Serilog me aaj ka koi naya error log nahi bana. (Kal 28-Sep 02:32 wala Hangfire Error Number:-2
  connection timeout DB restore ke time ka tha - ab clean.)

### 2. SQL SCRIPTS PRODUCTION PE RUN + VERIFIED (29-Sep, user ne SSMS me run kiye)
- USER_ACTIVITY_LOG_SQL_NOTES.sql: RUN DONE.
- USER_AUDIT_ACCESS_SQL_NOTES.sql: RUN DONE - screenshot verify:
  SeededRows=155 | TableExists=1 | RowCount=155 | ViewCount=155 | EditCount=3 | DeleteCount=3 |
  ProcExists=1 | OrphanUserCount=0 (GATE PASS - production UserIDs match) | Proc tests:
  219->1,1,1 | 609->1,0,0 | 3(Superadmin)->1,0,0 (sahi - EDIT sirf 219/579/580 ko hai)
- UserNameMismatchCount=1 = KNOWN HARMLESS (UserID 218 Excel 'Swami@gmail' vs DB 'Swami@gmail,com'
  comma typo - access UserID se hota hai, koi asar nahi. Rehne do.)

### 3. BACKEND DEPLOY + CONFIRMED LIVE (29-Sep)
- DONETAPI folder C:/Users/sushi/OneDrive/Desktop/DONETAPI (110 files) -> production copy.
- appsettings.json + appsettings.Development.json DONETAPI se REMOVE kiye gaye (production wala
  overwrite na ho - deploy rule). web.config rehne diya (IIS ke liye zaroori).
- CONFIRM LIVE: https://wfm.mizopower.com:5032/swagger/v1/swagger.json me /api/AuditLog/GetLogs,
  GetSummary, ExportExcel teeno endpoints present (163 total endpoints).

### 4. VS PUBLISH ISSUE (agar dobara aaye to iska fix yaad rakho)
- VS IDE ka 'Publish - Build failed' DONO BAAR aaya, jabki CLI + VS ka apna MSBuild.exe command
  line se 0 errors me pass the = code ka issue NAHI tha.
- ROOT CAUSE: stale MSBuild build-server processes (dotnet build-server shutdown se fix) +
  OneDrive conflict - DONETAPI OneDrive/Desktop me hai; VS publish ne DeleteExistingFiles se
  folder empty kiya aur OneDrive sync ne copy step fail kiya (web.config deletion bhi revert hui thi).
- FIX/WORKAROUND: CLI se publish - dotnet publish SmartMeterAdmin.csproj -c Release
  -o "C:/Users/sushi/OneDrive/Desktop/DONETAPI" -> fir appsettings*.json delete kar lo.
  (Ya permanent: .pubxml me PublishUrl OneDrive se bahar shift karo, e.g. D:\Deploy\DONETAPI.)

### 5. ANGULAR FRESH PROD BUILD (29-Sep 17:40, SUCCESS)
- cd "D:/WFM software/StoreUI/src" && NODE_OPTIONS=--openssl-legacy-provider npx ng build --source-map=false
- OUTPUT PATH NOTE: is baar dist D:/WFM software/StoreUI/dist/SmartMeterInstallation/ me bana
  (26 MB; project-name folder ke saath - purane 28-Sep wale path se alag ho sakta hai).
- Verified: prod URLs baked (wfmapi.mizopower.com + wfm.mizopower.com:5032), 'audit-report' route
  bundle me present. Prod UI https://wfm.mizopower.com pe khud bhi audit-report string confirm hui.

### 6. LOCAL UI TEST ATTEMPT (29-Sep) - START KIYA THA FIR STOP KAR DIYA
- Local API (https://localhost:60592) + ng serve (4200) start kiya, fir user ne stop bola -
  teeno processes kill + ports free verified. Abhi kuch bhi local pe chal nahi raha.

### 7. ABHI KA STATUS / NEXT
- Production: SQL done + backend live + UI deploy (user ne deploy kiya). USER TESTING PENDING.
- Testing checklist (Step 5 wali): non-admin ko Audit menu dikhe, report data + LOGIN entry,
  meter push pe Meter No + Consumer ID + Result columns, Refresh/Action filter/Export Excel,
  CanView=0 deny test (5-min cache). UI purana cache ho to Ctrl+Shift+R.
- Test creds note (LOCAL ONLY): users 101/36 password P@ssword123 - production pe applicable NAHI.
- Test meters (local DB) MZ0004190/92/89 wale local the - production pe mat dhundo.

## ============================================================ NEXT SESSION (29-Sep): PRODUCTION DEPLOY - STEP BY STEP (ISI ORDER ME) ============================================================
SAB READY HAI (28-Sep ko implement + test ho chuka - neeche Session 28-Sep section me details).
Kal bas ye 5 steps chalane hain:

### STEP 1: SQL Script 1 - USER_ACTIVITY_LOG_SQL_NOTES.sql (project root)
- SSMS me production DB pe run karo. PEHLE check: script me 'USE [StoreDB]' - production
  ka DB naam sahi ho to hi run karo.
- EXPECTED VERIFY OUTPUT: TableExists=1 | IndexCount=3 | SaveProc=1 | LogsProc=1 |
  SummaryProc=1 | SaveProcReturnValue=0
- End me test row aayegi (UserName='verify-script') - optional delete:
  DELETE FROM UserActivityLog WHERE UserName='verify-script';

### STEP 2: SQL Script 2 - USER_AUDIT_ACCESS_SQL_NOTES.sql (project root)
- EXPECTED VERIFY OUTPUT: TableExists=1 | RowCount=155 | ViewCount=155 | EditCount=3 |
  DeleteCount=3 | ProcExists=1 | OrphanUserCount=0
- !!! AGAR OrphanUserCount != 0: production ke UserIDs local se alag hain -> RUKEIN,
  mujhe (AI) ko batana, seed UserID-wise fix karna padega. UserNameMismatchCount bhi
  dekhna (0 ideal; kuch aaye to note karke batana).

### STEP 3: Backend Publish
- VS Release publish -> DONETAPI folder -> production API folder me COPY/OVERWRITE
- RULES: appsettings.json SKIP (production wala overwrite NAHI), folder DELETE NAHI
- IIS restart (app pool recycle)
- Is build me naya: AuditController (CanView check - UserAuditAccess se),
  AuditLogActionFilter, AuditLogger, MeterServices, IMeter, MeterController, IDapper,
  Dapper_ORM, Program.cs + NEW: MeterPushInfo.cs (ViewModel/Hes/),
  UserActivityLogViewModel.cs (4+1 viewmodels)
- TIP: deploy se pehle production folder ka BACKUP copy rakh lena (rollback easy)

### STEP 4: Angular dist -> Production
- DIST ALREADY BUILT (28-Sep, 4.13 MB, 0 errors): D:/WFM software/StoreUI/src/dist/
- Fresh build chahiye to: cd "D:/WFM software/StoreUI/src" &&
  NODE_OPTIONS=--openssl-legacy-provider npx ng build --source-map=false
- dist folder production server pe copy karo (jahan pehle dist copy hota hai)

### STEP 5: Live Verify (production pe, deploy ke baad)
- [ ] Koi bhi NON-ADMIN user (Subcontractor/Contractor koi bhi) login kare ->
      sidebar me 'Audit > Audit Report' DIKHE (ab sabko dikhta hai)
- [ ] Non-admin report khole -> DATA DIKHE (CanView=1 sabki hai)
- [ ] Koi login kare -> Audit Report me LOGIN entry aaye
- [ ] Meter push karo -> entry me Meter No + Consumer ID + Result columns bhare
- [ ] Refresh button + Action filter + Export Excel test
- [ ] OPTIONAL deny test: DB me kisi user ka CanView=0 karo -> us user ko
      'Access denied' mile (5-min cache expire ke baad). Test ke baad CanView=1 wapas.

### ROLLBACK (agar kuch toote):
- Backend: backup copy wapas overwrite + IIS restart
- SQL: UserAuditAccess table safe DROP ho sakta hai (koi dependency nahi - sirf access)
- UserActivityLog table DROP MAT KARNA (agar logs ban chuke hain - immutable data)

### KAL KE BAAD KE OPTIONAL KAAM:
- EDIT/DELETE rights (3 superadmins: 219/579/580) abhi sirf STORE hain - purge/edit
  capability banani ho to alag se (audit table immutable by design)
- users_access_list.txt + csv files stale hain (26-Sep) - chaho to .xlsx se regenerate

## ============================================================ SESSION 28-Sep: USER AUDIT ACCESS + FULL PRE-DEPLOY VERIFY ============================================================

## ============================================================ SESSION 28-Sep: USER AUDIT ACCESS + FULL PRE-DEPLOY VERIFY ============================================================

### 1. USER NE EXCEL BHAR DIYA (UserAccessList/UserAccessList.xlsx, 28-Sep 13:52 update)
- PARSED + VERIFIED: 155 users, 0 blank, 0 duplicate UserID, 0 invalid value
- FINAL MARKS:
  * VIEW=1   -> SABHI 155 users (USER NE CONFIRM KIYA: sabko audit report dikhani hai)
  * EDIT=1   -> sirf 3: UserID 219 (Nageshsharma), 579 (Asanga), 580 (Damtea) - teeno Superadmin
  * DELETE=1 -> wahi 3 (EDIT/DELETE abhi sirf STORE honge - audit table immutable hai,
               koi update/delete function NAHI bana; user ne khud option select kiya)
- NOTE: sirf .xlsx update hua - users_access_list.txt + csv PURANE (26-Sep) hain, stale.
  Script .xlsx se banaya (sahi source).

### 2. NAYA SCRIPT: USER_AUDIT_ACCESS_SQL_NOTES.sql (project root) - PRODUCTION PE RUN KARNA HAI
- [A] UserAuditAccess table (UserID PK, UserName ref, CanView/CanEdit/CanDelete BIT,
      UpdatedDate/UpdatedBy)
- [B] Seed 155 rows EXACTLY Excel se (automated 155/155 diff verify PASS).
      INSERT-only WHERE NOT EXISTS -> dobara run safe, purani rows overwrite NAHI hoti.
- [C] GET_USER_AUDIT_ACCESS proc (@UserID -> rights; 0 rows = access denied)
- [D] Verify: TableExists=1, RowCount=155, ViewCount=155, EditCount=3, DeleteCount=3,
      ProcExists=1, OrphanUserCount=0 (production me 0 NAHI aaya to UserID mismatch - RUKEIN)
- FIXES during make: UserID 41 email typo (csakshi745), RowCount reserved word -> [RowCount]
- LOCAL RUN + VERIFIED (28-Sep): sab PASS, re-run idempotent, proc tests:
  219 -> 1,1,1 | 609 -> 1,0,0 | 999999 -> 0 rows
- Known harmless: UserID 218 Excel 'Swami@gmail' vs Users 'Swami@gmail,com' (comma typo,
  DB quirk) - access UserID key se hota hai, koi asar nahi.

### 3. DEPLOY SE PEHLE FULL VERIFY (28-Sep) - SAB PASS
- Dono SQL scripts local re-run: idempotent PASS (ActivityLog: TableExists=1, IndexCount=3,
  procs 1,1,1, SaveProcReturnValue=0; local rows 192+)
- Backend dotnet build -c Release: 0 ERRORS (30 warnings sab pre-existing CS0436
  ImportExcelDataIntoDatabase type-conflict - purana known issue, audit se related nahi)
- Saari 11 backend deploy files EXIST verified. NOTE: MeterPushInfo.cs
  SmartMeterAdmin/ViewModel/Hes/ me hai (notes me Controllers likha tha - galat tha)
- Program.cs wiring verified: IAuditLogger DI + AuditLogActionFilter global
  (AddControllers options) + AuditLog_StartTime middleware - key names match
- MeterController enrichment verified: GetMeterNosByIds (MeterServices line 581, IMeter 80)
  + Audit_EntityId / Audit_DescSuffix Items keys (lines 1325-1334)
- Dapper ExecuteProcedureMultiple verified (Dapper_ORM line 60, IDapper interface me)
- Angular 8/8 files verified (D:/WFM software/StoreUI/src/src):
  audit-log.model.ts, audit.service.ts (actionType rename OK), audit-report component
  ts/html/scss, module declare + routing 'audit-report', menu.ts me 2 entries (line 423+634)
- ENVIRONMENTS: environment.prod.ts -> production (wfmapi.mizopower.com) OK;
  environment.ts (dev) -> localhost:60592 (local). ng build prod config use karta hai
  -> prod file jayegi, theek. Local ng serve pe dev file chalegi.

### 4. ROLE-CHECK UPDATE IMPLEMENTED + E2E TESTED (28-Sep, user ke 'kar do' ke baad)
- BACKEND (2 files changed):
  * AuditController.cs: IsAuthorizedRole() -> async IsAuthorizedAsync()
    - Superadmin/Admin fast-path (DB hit nahi hota)
    - Baaki roles: GET_USER_AUDIT_ACCESS proc se CanView check
    - Per-request cache (HttpContext.Items[Audit_CanView]) + static 5-min
      ConcurrentDictionary cache (UserID -> CanView)
    - Fail-closed: DB fail = deny; proc fail = deny
    - 3 endpoints (GetLogs/GetSummary/ExportExcel) sab await IsAuthorizedAsync() use karte hain
    - NEW DI: IDapper inject hua
  * UserActivityLogViewModel.cs: + UserAuditAccessViewModel class (CanView/CanEdit/CanDelete)
- ANGULAR (3 files changed):
  * menu.ts: shared auditMenuBlock property banaya + contractor/store/survey/production/
    subdivision menus ke end me add (ab 7 menus me Audit hai)
  * layout.component.ts: getLoginStatus() me else branch - Subcontractor/jo-bhi-role
    menu-less hai usko sirf Audit menu dikhega (menuData = [auditMenuBlock])
  * random.guard.ts: checkUserHasAccess() me '/manage-meter/audit-report' URL sab roles
    ke liye open (asli control backend CanView pe hai)
- E2E TEST RESULTS (local, 28-Sep, sab PASS):
  * Test setup: users 101 (Subcontractor) + 36 (Contractor) ko P@ssword123 set kiya
    (CryptoUtility TripleDES same key/iv, python pyCryptodome se encrypt karke DB me daala)
  * Login 101 -> JWT OK (UserID+RoleName claims confirm)
  * GetLogs (CanView=1) -> SUCCESS, totalCount=196, user ka apna LOGIN entry dikha
  * GetSummary -> SUCCESS (VIEW=148, LOGIN=20, CREATE=15...)
  * CanView=0 kiya (101) -> 5-min cache expire (310s wait) -> 'Access denied.' FAIL-CLOSED OK
  * CanView wapas 1 kiya (restore). API band kar di test ke baad.
  * Backend build: 0 errors | Angular prod build: SUCCESS (4.13 MB initial, no errors)
- TEST CREDENTIALS NOTE: users 101/36 ka password ab P@ssword123 hai (LOCAL DB ONLY)

### 4a. PURANA DECISION RECORD (28-Sep first half)
- 28-Sep ko user ne pucha 'Excel bhar diya to hardcoded kyu hai' - explanation diya:
  Excel -> SQL -> DB table ho gaya, par backend code table ko read nahi karta (Step 2 adhura)
- Pehle user ne 'Abhi sirf store rakho' chuna tha; baad me decision badla ->
  'karke test karke bata do' -> upar wala implementation hua (section 4)

### 5. PRODUCTION DEPLOY ORDER (SQL scripts dono, fir backend, fir Angular)
1. SQL: USER_ACTIVITY_LOG_SQL_NOTES.sql -> verify: TableExists=1, IndexCount=3,
   procs 1,1,1, SaveProcReturnValue=0
2. SQL: USER_AUDIT_ACCESS_SQL_NOTES.sql -> verify: RowCount=155, EditCount=3,
   ProcExists=1, OrphanUserCount=0 (0 nahi aaya = production UserIDs alag - RUKEIN)
3. Backend publish -> DONETAPI copy/overwrite (appsettings.json SKIP, folder DELETE nahi)
   -> IIS restart
4. Angular: cd 'D:/WFM software/StoreUI/src' -> NODE_OPTIONS=--openssl-legacy-provider
   npx ng build --source-map=false -> dist copy
5. Live verify: login entry, Audit Report menu (AB SAB ROLES ko dikhega), meter push pe
   Meter No + Consumer ID + Result columns, Refresh + Action filter + Export Excel,
   non-CanView user ko Access denied (ab UserAuditAccess se control hota hai)

## ============================================================ CURRENT STATUS / NEXT SESSION TODO (26-Sep evening) ============================================================

## ============================================================ CURRENT STATUS / NEXT SESSION TODO (26-Sep evening) ============================================================

### ✅ Aaj ka complete kaam (26-Sep): USER ACTIVITY AUDIT LOG FEATURE
Neeche full details hain. Ye feature abhi PRODUCTION PE DEPLOY NAHI HUA. Next session me deploy karna hai.

### 🚀 NEXT SESSION - PRODUCTION DEPLOY (4 STEPS, ISI ORDER ME):
1. **SQL**: USER_ACTIVITY_LOG_SQL_NOTES.sql production pe run karo (USE [StoreDB] naam check).
   Expected: TableExists=1, IndexCount=3, teeno procs=1, SaveProcReturnValue=0.
   End me verify-script test row aati hai - delete optional:
   DELETE FROM UserActivityLog WHERE UserName='verify-script';
2. **Backend publish**: Release publish -> DONETAPI folder -> production me COPY/OVERWRITE
   (appsettings.json SKIP, folder DELETE nahi) -> IIS restart.
   Changed: AuditController.cs, AuditLogActionFilter.cs, AuditLogger.cs, MeterServices.cs,
   IMeter.cs, MeterController.cs, IDapper.cs, Dapper_ORM.cs, Program.cs
   + NEW: MeterPushInfo.cs, UserActivityLogViewModel.cs
3. **Angular build**: cd "D:\WFM software\StoreUI\src"
   NODE_OPTIONS=--openssl-legacy-provider npx ng build --source-map=false -> dist copy
4. **Live verify**:
   - Login -> Audit Report me LOGIN entry
   - Sidebar: Audit > Audit Report (Superadmin + Admin ko dikhta hai)
   - Meter push karo -> entry me Meter No + Consumer ID + Result columns bhare
   - Refresh button + Action filter + Export Excel test
   - Non-admin user ko "Access denied" aana chahiye

### 📋 PENDING TASK: USER-WISE AUDIT ACCESS (user ne list banwai hai)
- Sabhi 155 users ki list ready: UserAccessList/users_access_list.txt (txt)
  + UserAccessList/UserAccessList.xlsx (Excel, VIEW?/EDIT?/DELETE? blank columns)
- Users summary: Subcontractor 83, Subdivision 36, Contractor 13, Superadmin 7,
  Production 6, SurveyInspect 5, Store 3, Admin 1, Swami 1
- USER KO YE KARNA HAI: Excel me har user ke saamne VIEW/EDIT/DELETE me se access mark karna
- JAB USER EXCEL BHARKE DE: usse UserAuditAccess table + proc script banaunga,
  backend role-check update (sirf Superadmin/Admin nahi - list wale bhi)
- Abhi implementation: sirf Superadmin + Admin hi audit report dekh sakte hain (hardcoded)

### 🐛 AAJ KE BUG FIXES (deploy me included, yaad rakhne layak):
1. `action` query param ASP.NET route value se collide tha -> rename `actionType`
   (AuditController.cs + audit.service.ts)
2. UI ka userId=0 (All Users) filter UserID=0 ban raha tha -> blank grid -> ab 0=ALL
   (AuditController.cs: UserID = userId > 0 ? userId : null)
3. Push audit me list IDs type-name dikh rahe the -> ab actual IDs (AuditLogActionFilter.cs)
4. NEW: push pe Meter No + NewConsumerId audit me - GetMeterNosByIds (MeterServices/IMeter)
   + MeterController UpdateHesStatus enrichment + AuditLogActionFilter EntityId/DescSuffix keys
5. Angular unused import fix (audit.service.ts HttpHeaders)

### 💻 LOCAL SETUP (abhi bhi chal raha hai - next session start pe band kar sakte ho):
- API: https://localhost:60592 (dotnet run, x86) - audit feature ke saath latest build
- UI: http://localhost:4200 (ng serve, background process)
- Local SQL: UserActivityLog table + 3 procs created + tested (155 test logs already there)
- Test users: Superadmin/P@ssword123
- Test meters pushed: MZ0004190, MZ0004192 (1000038289), MZ0004189 (1000038290) - sab log hue

### 📊 AUDIT REPORT UI (aaj improve kiya):
Columns: Date&Time (pinned) | User (Login ID) | User Name | Role | Activity | Screen |
Meter No | Consumer ID | Result (SUCCESS green/FAILED red) | IP | Time Taken | Details | API Endpoint
+ Refresh button + Export Excel + filters (UserID/Action/Module/Date range/Search)

# Ye file padh kar poora context wapas milega - koi bhi naya session me.

## ================= SESSION 26-Sep (EVENING): USER ACTIVITY AUDIT LOG + AUDIT REPORT (COMPLETE + LOCAL TESTED, DEPLOY PENDING) =================
Task: Koi bhi user kuch bhi kare (view/edit/delete/login/upload/export) to automatic log bane
+ Superadmin/Admin ke liye Audit Report screen (filters + grid + Excel export).

### KEY DECISIONS (user-approved)
- Report access: Superadmin + Admin (backend role-check + dono menus me entry)
- GET logging: sirf IMPORTANT GETs (login/export/download/user-list/swap-list etc.) - polling/dashboard GET skip
- Retention: FOREVER - koi purge job nahi
- Approach: Custom Action Filter (koi new package nahi) - project Dapper/proc pattern me fit

### 1. SQL SCRIPT: USER_ACTIVITY_LOG_SQL_NOTES.sql (project root) - PRODUCTION PE RUN KARNA HAI
- [A] UserActivityLog table (LogID BIGINT PK, UserID, UserName, FullName, RoleType, Action, Module,
  ActionName, EntityID, Description, RequestData NVARCHAR(MAX), IPAddress, UserAgent, StatusCode,
  DurationMs, CreatedDate) + 3 indexes (CreatedDate DESC, UserID+CreatedDate, Action+CreatedDate)
- [B] SAVE_USER_ACTIVITY_LOG (insert, RequestData 40KB cap, TRY/CATCH swallow)
- [C] GET_USER_ACTIVITY_LOGS (filters: UserID/Action/Module/FromDate/ToDate/Search + paging;
  Users LEFT JOIN se UserName/FullName enrich; InCurrentPage flag)
- [D] GET_USER_ACTIVITY_SUMMARY (resultset1: action-wise counts, resultset2: top 25 users)
- [E] Verify: TableExists=1, IndexCount=3, teeno procs=1, test insert + cleanup note
- LOCAL RUN + VERIFIED (26-Sep): sab PASS. Table immutable - koi update/delete proc NAHI.

### 2. BACKEND (8 files, build 0 errors, local E2E tested)
- SmartMeterAdmin.ViewModel/AuditLog/UserActivityLogViewModel.cs (NEW) - 4 viewmodels
- SmartMeterAdmin.Services/AuditLog/AuditLogger.cs (NEW) - IAuditLogger + AuditLogger (Dapper,
  fail-safe: log fail ho to main flow kabhi nahi tootta)
- SmartMeterAdmin.Services/Dapper_ORM/IDapper.cs + Dapper_ORM.cs: NAYA ExecuteProcedureMultiple
  (SqlMapper.GridReader - summary proc ke 2 resultsets ke liye)
- SmartMeterAdmin/Middleware/AuditLogActionFilter.cs (NEW):
  * AuditLogActionFilter : IAsyncActionFilter - GLOBAL registered (Program.cs AddControllers options)
  * Action detect: action name keywords (login/export/delete/update/save...) warna HTTP method
  * SENSITIVE sanitize: password/token/secret/apikey/profileimage/documenturl/base64 keys remove
  * GET policy: ImportantGetActions list match tabhi log (user decision: sirf important GETs)
  * SkipAuditLogAttribute (NEW) - kisi endpoint pe lagao to log nahi banta (polling ke liye)
  * IP: X-Forwarded-For aware (IIS/proxy ke peeche sahi); Duration: HttpContext.Items start time
  * Description: 'POST Account/Login -> SUCCESS/FAILED' format (response JSON parse)
- SmartMeterAdmin/Program.cs: IAuditLogger DI + filter global registration + request start-time middleware
- SmartMeterAdmin/Controllers/AuditController.cs (NEW): GET api/AuditLog/GetLogs (paging+filters),
  GetSummary, ExportExcel (NPOI, cap 5000 rows) - SAB pe Superadmin/Admin role-check (IsAuthorizedRole)
- Login logging: global filter se automatic (LOGIN action, success+fail dono) - controllers touch nahi kiye

### 3. ANGULAR (D:\WFM software\StoreUI\src\src - 8 files)
- Model/audit-log.model.ts (NEW), Service/audit.service.ts (NEW - getLogs/getSummary/exportExcel blob)
- Views/MeterSwap/audit-report/ (NEW folder): component.ts (filters + ag-grid + server paging +
  excel download blob), component.html (filter row + grid + paging), component.scss (action color badges)
- Module/manage-meter.module.ts: AuditReportComponent declare
- Routing/manage-meter-routing.module.ts: path 'audit-report'
- Shared/layout/menu.ts: 'Audit > Audit Report' parent menu - superadminMenu + adminMenu DONO me
- NOTE: Angular build nahi chalaya (user khud karega: NODE_OPTIONS=--openssl-legacy-provider npx ng build)

### 4. LOCAL E2E TEST RESULTS (26-Sep, sab PASS)
- LOGIN success + LOGIN failed dono log hue (UserName captured, password sanitize verified)
- VIEW (GetLogs) + EXPORT (ExportExcel) log hue; ExportExcel ne 4.4KB xlsx download kiya
- GetSummary: actionSummary + topUsers dono resultsets sahi
- GetLogs paging + totalCount sahi; users join enrich working

### 5. PRODUCTION DEPLOY ORDER (jab user bole)
1. SQL: USER_ACTIVITY_LOG_SQL_NOTES.sql (USE [StoreDB] naam check) -> verify output
2. Backend: publish -> DONETAPI folder copy/overwrite (appsettings.json skip) -> restart
3. Angular: NODE_OPTIONS=--openssl-legacy-provider npx ng build --source-map=false -> dist copy
4. Live verify: koi bhi user login/edit/delete kare -> Audit Report me dikhe; Excel export;
   non-admin ko report access denied

### Notes
- Audit log user ki REPLACE flows (consumer/dt/etc.) sab modules pe automatic lagu - koi per-controller
  code nahi. Agar koi noisy endpoint mile to bas [SkipAuditLog] attribute laga do.
- Reporting API bhi apna hi access log karta hai (GetLogs/ExportExcel) - by design.

## ================= KYA KARNA THA (purana - 16-Sep, sab complete) =================
Consumer meter replacement flow (StoreApi + StoreUI Angular):
1. UpdateReplacementMeter API naye fields ke saath:
   - AreaType = REASON (free text reason)
   - AreaValue = OLD meter no (jis ko replace karna hai)
   - NewAreaValue = NEW smart meter no
   - 4 "NewinitialNetMeter*" readings (user bharta hai)
   - 4 "OldinitialNetMeter*" readings (HES API se AUTO-FILL)
   - OldMeterPhoto + NewMeterPhoto (file upload)
2. Old meter readings HES API (getUiDailyLoadProfileData) se auto-fill jab user old meter no dale
3. Grid (GetReplacementMeters) me:
   - Old Meter No + New Meter No alag columns
   - UserID ki jagah installer ka NAME (Users table se)
   - NewConsumerId sahi (NULL ho to ConsumerId fallback)

## ================= FILE CHANGES (COMPLETE) =================
### Backend (StoreApi-main):
1. SmartMeterAdmin.ViewModel/UpdateReplacementMeterRequest/UpdateReplacementMeterRequest.cs
   - Naye 8 reading fields + 2 IFormFile photos (purane KWH/KVAH fields removed)
2. SmartMeterAdmin/Controllers/StoreController.cs
   - UpdateReplacementMeter: [FromBody] -> [FromForm] (multipart), photo upload
     (basicUtility.UploadFile, folder "ReplacementMeter"), 11 field validations
   - NEW endpoint: [HttpGet("GetOldMeterReadingsFromHes?meterNo=...")]
3. SmartMeterAdmin.Services/Store/IStore.cs
   - UpdateReplacementMeter 13-param signature
   - Task<string?> GetOldMeterReadingsFromHesAsync(string meterNo)
4. SmartMeterAdmin.Services/Store/StoreService.cs
   - 13 params -> proc UPDATE_REPLACEMENT_METER
   - HES proxy: GetHesApiKeyAsync() (login MZR/mzr@123 via appsettings HesUiConfig,
     apikey 22h cache, SemaphoreSlim thread-safe) + GetOldMeterReadingsFromHesAsync()
     (Bearer auth, 401 pe auto re-login + retry, raw JSON string return)
5. SmartMeterAdmin/appsettings.json
   - NEW section HesUiConfig: LoginUrl (6011/api/v1/auth/login), Email=MZR, Password=mzr@123
   - IMPORTANT: ye cookie approach NAHI hai - apikey (JWT Bearer) use hota hai jo
     existing HesMeter.cs pattern se mila. Cookie ki zaroorat hi nahi, kal bhi chalega.

### Angular (D:\WFM software\StoreUI - NOTE: nested path src/src/):
1. src/src/app/Model/replacement-meter.model.ts - new payload + HesDailyRow + grid model
2. src/src/app/Service/production.service.ts
   - updateReplacementMeter: FormData (multipart) bhejta hai
   - getOldMeterReadingsFromHes: BACKEND PROXY pe call (direct HES nahi)
   - extractLatestHesReading: last row = latest reading (format: [meterNo,date,mdas,ImpKWH,ImpKVAH,ExpKWH,ExpKVAH])
3. src/src/app/Views/MDM/meters-replacement/meters-replacement.component.ts
   - form model naye fields, onOldMeterBlur() -> HES autofill, photo handlers, validations
4. ...component.html - old/new readings sections, HES status messages, photo file inputs
5. ...component.scss - hes-status + file-input styles
6. Grid columns: OldMeterNo, NewMeterNo, UserName (Installed By), UserEmail (UserID hata)

## ================= SQL (ReplacementMeter_SQL_NOTES.sql - project root) =================
FINAL SCRIPT - DB restore ke baad YEHI run karna (PARSE_OK verified):
- [A] ReplacementMeter table me 6 columns add:
  OldInitialNetMeter{Import,Export}Reading{KWH,KVAH} VARCHAR(250) + OldMeterNo, NewMeterNo VARCHAR(50)
- [A] Backfill: purani rows me Old/New meter no bharne ke 2 UPDATE
- [B] UPDATE_REPLACEMENT_METER (13 params):
  * 3-STEP LOOKUP (user requirement): pehle NewSmartMeterSrNo=@AREA_VALUE,
    na mile to NewConsumerId=@AREA_VALUE, phir ConsumerId=@AREA_VALUE,
    tab bhi na mile to "Consumer not found"
  * Original logic preserved: history INSERT + survey update + readings/photos update
    + NewSmartMeterSrNo swap + IsReplacementMeter='3'
  * COALESCE guard on photos (photo na do to purani photo overwrite nahi hogi)
  * OldMeterNo=@AREA_VALUE, NewMeterNo=@NewAreaValue store hota hai history me
- [B2] GET_REPLACEMENT_METERS:
  * OldMeterNo fallback: ISNULL(NULLIF(rm.OldMeterNo,''), rm.NewSmartMeterSrNo)
  * NewMeterNo fallback: ISNULL(NULLIF(rm.NewMeterNo,''), cnm.NewSmartMeterSrNo) (join ConsumerNewMeterDetails)
  * NewConsumerId fallback: ISNULL(NULLIF(rm.NewConsumerId,''), rm.ConsumerId)
  * UserName = ISNULL(u.FullName, u.UserName) (Users join on UserID)
  * UserEmail = u.UserName
- [C] Verify queries (6 columns, 13 params dikhne chahiye)

## ================= LIVE TEST RESULTS (local StoreDB) =================
- Full E2E API test PASS: MZ1006146 -> MZ3009391, HES readings 1440.322/1564.685,
  photos upload, main table + history dono me reflect
- 3-step lookup PASS (ConsumerId se bhi replace hua)
- HES proxy PASS (apikey login + Bearer, MZ1006146/MZ2015932 dono test kiye)
- IMPORTANT BEHAVIOR: replace success hone ke baad old meter dobara se replace NAHI
  hota (DB me swap ho chuka) - "Consumer not found" aayega. Ye by-design hai.
- Local DB me test data RESTORE kiya gaya tha (consumer 02680427 = MZ1006146 wapas)

## ================= ENVIRONMENT NOTES =================
- API: https://localhost:60592 (x86/Debug build, launchSettings me SSL port)
- DB: StoreDB @ localhost, Windows Auth (-E) chalta hai; appsettings me sushil/Sushil@123
- User table = dbo.Users (UserID, UserName=email, FullName, Roletype)
- Angular: Angular ye purana webpack hai -> build/serve ke liye
  NODE_OPTIONS=--openssl-legacy-provider zaroori (package.json start script me already hai)
- Angular build: NODE_OPTIONS=--openssl-legacy-provider npx ng build --source-map=false
- If app bin folder se manually start ho to photo upload ke liye:
  --contentRoot="D:/WFM software/working/FINAL/New folder/StoreApi-main/SmartMeterAdmin"
  (warna WebRootPath null -> "path1" error)
- VS se run karne pe ye problem nahi aati

## ================= PENDING / TODO =================
1. Production DB pe ReplacementMeter_SQL_NOTES.sql run karna (restore ke baad)
2. Production publish me appsettings.json me HesUiConfig include karna
3. DT/DTC/Feeder/HTC replacement flows me bhi same changes chahiye to alag se karna
   (aapne bola tha sirf consumer wala karna) - unke tables/procs alag hain
4. Optional: grid me photo preview columns
5. Optional: fallback lookup me strictness (galat ID se galat consumer replace na ho)

## ================= KEY DECISIONS =================
- Cookie (APP_SESSION) approach DROP - apikey Bearer approach (project ke existing
  MZR service account se). Reason: cookie browser me ho hi nahi sakta + 24h expire.
- FormData (multipart) hi bhejna - JSON nahi chalega ([FromForm] hai)
- HES response last row = latest reading
- Photos optional hain (text fields required hain)

## ================= SESSION 16-Sep (EVENING): METER SWAP =================
Feature complete (SQL + backend), UI pending (user ne bola UI ka rahne do).

### MeterSwap_SQL_NOTES.sql (project root, PARSE-ready) - PRODUCTION PE RUN KARNA HAI
- SwapMeter table (IF NOT EXISTS guard) - swap history + full meter snapshot
  (consumer detail, old/new meter readings, installer, zone/circle/division, photos)
- SAVE_SWAP_METER_DETAIL proc - 3-step lookup (NewConsumerId -> NewSmartMeterSrNo -> ConsumerId)
- GET_SWAP_METER_LIST proc - history list, search + paging, latest first
- End me [4] VERIFY queries - expected: SwapMeterTable=1, SaveSwapProc=1, GetSwapListProc=1

### Backend changes (already in build)
- MeterController.MeterSwap - swap success ke BAAD snapshot save; fail ho to bhi swap
  success, response me snapshotSaved:false + error detail
- NEW endpoint: GET /api/Meter/GetSwapMeterList (search/pageSize)
- MeterServices.SaveSwapMeterDetail + GetSwapMeterList (Dapper procs)
- SwapMeterDetailViewModel + SwapMeterSaveResultDto viewmodels

## ================= SESSION 17-Sep: HES RATIO FIX + DEPLOY PREP =================

### 1. UI environment -> PRODUCTION switch kiya gaya
- File: D:\WFM software\StoreUI\src\src\environments\environment.ts (dev file, ng serve isko use karta hai)
- Ab production pe point karta hai (local values comments me saved hain):
  apiUrl   = https://wfm.mizopower.com:5032/api
  apiUrl2  = https://hesapi.mizopower.com:6011/api (WFM endpoints)
  apiUrl3  = https://wfm.mizopower.com:5032/api (MeterSwap endpoints isi se jate hain)
  imageUrl = https://wfm.mizopower.com:5032
- environment.prod.ts pehle se production pe tha, chheda nahi
- Wapas local karna ho to comments me values ready hain (uncomment/comment swap)
- meterPhotoUrl sirf environment.prod.ts me tha, koi component use nahi karta - skip

### 2. UPDATE_HES_SEND proc analysis (koi change NAHI kiya)
- Ye sirf HesSend status flag update karta hai (PENDING/COMPLETED + HesPushedBy/At=GETDATE())
- 5 branches: CONSUMER/FEEDER/DT/DTC/HTC - *NewMeterDetails tables me SET
- single/3-phase/CT/CTC/HT alag se exist NAHI karte - wo UI categories hain
- Auth check (Superadmin/Subdivision) commented out hai
- C# code: MeterServices.UpdateHesStatus sahi hai, koi change nahi chahiye

### 3. GET_PENDING_HES_METER_SYNC - ISSUE aur FIX
ISSUE: lineCtRatio/linePtRatio hardcoded '1' the (FEEDER me meter ratios real the,
line wale '1'), table me real data para tha - HES ko galat ratio ja raha tha.

FIX SCRIPT: GET_PENDING_HES_METER_SYNC_FIX.sql (project root + Desktop pe copy)
- Sirf line ratios change hue (aapke confirm kiye rules ke hisaab se):
  * lineCtRatio: table value (LineCTRatio) + A suffix GUARANTEE (200/5 -> 200/5A;
    pehle se A ho to as-is); NULL/empty -> '1/1A'
  * linePtRatio: table value (LinePTRatio) + V suffix GUARANTEE (240/240 -> 240/240V);
    NULL/empty -> '1/1V'
  * CONSUMER branch: hardcoded '1/1' -> '1/1A' / '1/1V' (aapne confirm kiya)
  * meterCTRatio/meterPTRatio: KAHIN HAATH NAHI (CONSUMER 1/1, DT/DTC/HTC 1,
    FEEDER real - FeederMeter.CtConnectedRatio/PtCorrectedRatio)
- UPDATE_HES_SEND + C# code untouched
- Script me USE [StoreDB] hai - production me DB naam adjust karna
- A/V suffix append logic CASE-based hai - NULLIF/LTRIM/RTRIM guards ke saath

### 4. Teeno meters ka data (17-Sep ki position)
| Meter | Table | DB LineCT/PTRatio | Status |
|---|---|---|---|
| MZ0007041 | DTNewMeterDetails (ConsumerId 105HBW0106) | 800/5 + 240/240 | LIVE RE-PUSH TEST DONE ✅ |
| MZ0001133 | DTCNewMeterDetails (ConsumerId 10702950) | 800/5 + 240/240 | COMPLETED (purane '1' ratio ke saath) |
| MZ0000033 | FeederNewMeterDetails (ConsumerId 10HBW21) | 600/5 + 11000/110V | COMPLETED (purane '1' ratio ke saath) |
- DT row me LTCTRating=800/5A alag field hai, HES payload me nahi jata - ignore

### 5. LIVE TEST (local, 17-Sep 20:31) - PASS
- Local API start kiya (dotnet run), Superadmin/P@ssword123 se login, UpdateHesStatus
  API se MZ0007041 (DT, ConsumerId 105HBW0106) PENDING kiya
- Hangfire SendToHes job ne push kiya -> HES COMPLETED -> log me payload confirm:
  meterCTRatio:1, meterPTRatio:1, lineCtRatio:800/5A, linePtRatio:240/240V ✅
- Test ke baad local API band kar diya (port 60592 free)
- Login flow note: password DB me encrypted hai (CryptoUtility), login API se hi token lena

### 6. PRODUCTION DEPLOY PACKAGE (READY)
- Publish files: C:\Users\sushi\OneDrive\Desktop\DONETAPI (93 files, build 17-Sep 16:56)
  * appsettings.json DONETAPI me HAI HI NAHI (production wala overwrite nahi hoga)
  * Deploy rule: production folder DELETE nahi - sirf copy/overwrite; app restart (IIS pool/service)
- SQL scripts (project root + Desktop pe copy):
  * MeterSwap_SQL_NOTES.sql (SwapMeter feature)
  * GET_PENDING_HES_METER_SYNC_FIX.sql (line ratio fix)
  * (ReplacementMeter_SQL_NOTES.sql - 16-Sep wala, agar pehle run nahi hua)
- PRODUCTION RE-PUSH PENDING (purane '1' ratio ke saath ja chuke hain):
  MZ0007041 (DT), MZ0001133 (DTC), MZ0000033 (FEEDER)
  -> script run hone ke baad UI/UpdateHesStatus se PENDING karo, Hangfire push kar dega
- HTC: production me bhi 0 rows - koi action nahi, future data automatic sahi jayega

## ================= PENDING (26-Sep: kuch nahi bacha - sab complete) =================
- 17-Sep ke sab items complete ho gaye (deploy, re-push, MeterSwap UI).
- 16-Sep ke optional items (DT/DTC/Feeder/HTC replacement flows, photo preview columns)
  bhi user ne "all done" bata diye (26-Sep).

## ================= KEY DECISIONS (17-Sep additions) =================
- HES ratio format LOCKED: lineCtRatio hamesha A suffix (800/5A), linePtRatio hamesha
  V suffix (240/240V); null fallback 1/1A / 1/1V - ye CONSUMER me bhi
- meterCTRatio/meterPTRatio ko kabhi chhedna nahi (FEEDER me real, baaki me '1')
- GET_PENDING_HES_METER_SYNC me hi fix hoga, UPDATE_HES_SEND sirf status ke liye hai
- Deploy DONETAPI se hota hai (folder overwrite, appsettings.json isme nahi rehta)

## ================= SESSION 24-Sep (EVENING): FEEDER 404 FIX + PRODUCTION DEPLOY COMPLETE =================

### 1. FEEDER 404 FIX (root cause + fix, production pe deploy ho gaya)
ISSUE: POST /api/Meter/GetFullNewFeederMeterRender 404 de raha tha (UI feeder render page khali).
ROOT CAUSE: MeterController.GetFullNewFeederMeterRender me sirf [HttpPost] tha, [Route] attribute MISSING.
  Controller route template "api/Meter" hai ({action} token nahi) -> action sirf bare POST /api/Meter pe map tha.
  (Compare: GetAllNewFeederMeterRender etc. sab me [Route] laga hai - sirf yehi ek chhoot gaya tha.)
FIX: [Route("GetFullNewFeederMeterRender")] add kiya -> rebuild 0 errors -> local verify (200 + data) -> production deploy DONE.
  Poore MeterController scan kiya - koi aur action affected nahi tha.

### 2. PRODUCTION DEPLOY STATUS (24-Sep evening) - SAB COMPLETE
- [x] ReplacementMeter_SQL_NOTES.sql (16-Sep)
- [x] MeterSwap_SQL_NOTES.sql + GET_PENDING_HES_METER_SYNC_FIX.sql (17-Sep)
- [x] LINE_RATIO_UI_UPDATE_SQL_NOTES.sql (19-Sep)
- [x] METER_SWAP_SWAPREMARK_SQL_NOTES.sql (24-Sep)
- [x] Backend publish -> DONETAPI -> production copy -> restart (appsettings.json skip hua)
- [x] Angular production build -> dist copy
- Ab production me live: replacement meter flow, meter swap + swap history, line ratio UI + bulk,
  SwapRemark, feeder render fix

### 3. VERIFY / FOLLOWUP (26-Sep: SAB DONE - user confirm kiya)
- [x] HES RE-PUSH: MZ0007041 (DT), MZ0001133 (DTC), MZ0000033 (FEEDER) - done
- [x] MZ2020643 (consumer) - HES me device dikh raha hai - done
- [x] Line ratio prefill DT/DTC/Feeder edit screens - verified
- [x] Swap modal me Swap Remark input + grid me value - verified

## ================= SESSION 24-Sep: METERSWAP SwapRemark (COMPLETE, DEPLOY PENDING) =================
Task: MeterSwap me user apna remark de sake (UI payload se). Column name = SwapRemark.
History grid ke existing "Remark" column me ab SwapRemark dikhana hai (purana CNMD-Remark hidden).

### 1. SQL SCRIPT: METER_SWAP_SWAPREMARK_SQL_NOTES.sql (project root) - PRODUCTION PE RUN KARNA HAI
- [A] SwapMeter table + SwapRemark VARCHAR(250) NULL (IF NOT EXISTS guard)
- [B] SAVE_SWAP_METER_DETAIL: +1 param @SwapRemark VARCHAR(250) = NULL (END me, positional-safe);
  INSERT me SwapRemark column, value NULLIF(LTRIM(RTRIM(@SwapRemark)),'') (empty->NULL).
  Stub-CREATE + ALTER pattern (fresh restore pe bhi chalega). CNMD.Remark copy as-is (varchar(20) status field).
- [C] GET_SWAP_METER_LIST: s.Remark AS Remark -> s.SwapRemark AS Remark (grid ka Remark ab user swap-remark)
- [D] Verify: HasSwapRemark=1, SAVE proc 5 params, alias check, purani rows SwapRemark=NULL
- LOCAL RUN + VERIFIED (24-Sep): sab PASS. E2E proc test bhi kiya (SwapId 9 trim-ke-sath save, fir delete).

### 2. BACKEND (4 files, build 0-errors)
- MeterController.cs: MeterSwapRequest DTO + SwapRemark property; SaveSwapMeterDetail ko pass
- IMeter.cs / MeterServices.cs: SaveSwapMeterDetail + optional string swapRemark = null;
  parameters.Add("@SwapRemark", null if whitespace else trim)
- SwapMeterDetailViewModel.cs: SwapRemark property add (Remark me bhi wahi value aati hai ab)

### 3. ANGULAR (D:\WFM software\StoreUI\src\src - 3 files)
- Model/meter-swap.model.ts: MeterSwapRequest + swapRemark; SwapMeter + remark comment + swapRemark
- Views/MeterSwap/meter-swap/component.ts: form model/reset me swapRemark; grid column header 'Remark'->'Swap Remark' (width 160)
- component.html: modal me optional 'Swap Remark' input (maxlength 250, ngModel swapRemark, required nahi)
- NOTE: Angular build nahi chalaya (user khud karega: NODE_OPTIONS=--openssl-legacy-provider npx ng build)

### 4. PRODUCTION DEPLOY ORDER (jab user bole)
1. SQL: METER_SWAP_SWAPREMARK_SQL_NOTES.sql (USE [StoreDB] naam check) -> verify output
2. Backend: publish -> DONETAPI folder copy/overwrite (appsettings.json skip) -> restart
3. Angular: build -> dist copy
4. Live verify: swap modal me Swap Remark input; swap ke baad history grid ke Swap Remark column me value

### KEY DECISIONS (24-Sep)
- Naya column SwapRemark (250) - CNMD.Remark (varchar 20, 'ACCEPT' jaisa status) ko touch nahi kiya
- SwapRemark optional hai - purana payload (3 fields) bhi chalega (proc param NULL default)
- Grid me alag column nahi - existing Remark column hi SwapRemark dikhayega (user requirement)
- Purani SwapMeter rows me SwapRemark NULL - grid me blank dikhega (backfill nahi kiya)

## ================= SESSION 19-Sep: LINE CT/PT RATIO UI FEATURE (COMPLETE, DEPLOY PENDING) =================
Task: DT/DTC/Feeder me LineCTRatio + LinePTRatio UI se edit ho sake + bulk Excel upload.
Sab code + SQL complete aur local pe E2E tested. Production pe kuch bhi run NAHI hua.

### 1. SQL SCRIPT: LINE_RATIO_UI_UPDATE_SQL_NOTES.sql (project root) - PRODUCTION PE RUN KARNA HAI
- [A] UpdateDTNewMeterDetails ALTER: +2 params @LineCTRatio/@LinePTRatio VARCHAR(50) NULL
  (END me rakhe, positional-safe) + SET me COALESCE(NULLIF(@x,''), col) guard
- [B] UpdateDTCNewMeterDetails ALTER: same 2 params, existing IF @Action='UPDATE' block ke andar
- [C] UpdateFeederNewMeterDetails ALTER: same 2 params (CASE-guard style) + AUDIT BUGFIX:
  pre-existing crash - jab koi audited column (BookNo/Readings) change na ho to audit string
  '[]' ban jata tha aur SYSTEM_AUDIT_LOG ke OPENJSON pe "']' at position 0" error aata tha.
  Fix: guard NOT IN ('', '[', ']', '[]') - real change pe audit abhi bhi lagta hai (verified)
- [E] NAYA proc BULK_UPDATE_LINE_RATIOS (4 params: MeterNo, LineCTRatio, LinePTRatio + extra):
  MeterNo pehle DTNewMeterDetails, phir DTCNewMeterDetails, phir FeederNewMeterDetails me
  dhundhta hai; jahan mile wahan guarded update. Output: UPDATED / NOT_FOUND / SKIPPED.
- [D] Verify queries - EXPECTED OUTPUT: DT=26 params, DTC=18, Feeder=14, sab RatioParams=2,
  BULK_UPDATE_LINE_RATIOS=4 params/2 ratio
- Tables me koi change NAHI (columns varchar(50) pehle se the). GET procs me change NAHI
  (ratio columns already return hote hain - prefill free me chala). Restart ki zaroorat NAHI.
- Script me USE [StoreDB] hai - production DB naam check karke run karna. SQL PEHLE run karo,
  naye params optional hain isliye purana UI kuch nahi tootega.

### 2. BACKEND CHANGES (3 files, build 0-errors, local E2E tested)
- SmartMeterAdmin.Services/Meter/MeterServices.cs:
  * UpdateDTNewMeterDetails / UpdateDTCNewMeterDetails / UpdateFeederNewMeterDetails me
    parameters.Add("@LineCTRatio", ...) + @LinePTRatio (2-2 lines each)
  * NAYA: BulkUpdateLineRatiosAsync() - proc call per row
- SmartMeterAdmin.Services/Meter/IMeter.cs: BulkUpdateLineRatiosAsync signature
- SmartMeterAdmin/Controllers/MeterController.cs - 2 NAYE endpoints:
  * POST /api/Meter/BulkUpdateLineRatios - Excel (NPOI) upload, parse, row-by-row proc,
    result summary {updated, notFound, skipped, failed, rows[]}; cap 5000 rows
  * GET /api/Meter/DownloadBulkLineRatioSample - NPOI se sample xlsx generate (koi static
    file dependency nahi; header MeterNo|LineCTRatio|LinePTRatio + 3 sample rows)

### 3. ANGULAR CHANGES (D:\WFM software\StoreUI\src\src - 10 files)
- Model/new-meter.ts: DtNewMeter, DtcNewMeter, FeederNewMeter me lineCTRatio/linePTRatio
- Service/feedersurvey.service.ts: NAYA BulkUpdateLineRatios() method
- update-dtnewmeter html+ts: 2 inputs (SMC Box Seal No ke baad) + formData.append 2
- update-dtcnewmeter html+ts: 2 inputs (CT Ratio ke baad) + formData.append
- update-feedernewmeter html+ts: 2 inputs (Book No ke baad) + formData.append
- htcnewmeter html+ts: HEADER me 2 naye icons - sample Excel download + bulk upload
  (Swal confirm -> upload -> result table popup -> OK pe grid refresh). BULK KA GHAR YAHI HAI.
- Shared/layout/menu.ts: "Bulk Line Ratio Update" sidebar entry REMOVE kar di (user ne bola
  alag screen nahi chahiye). Views/MeterInfoList/upload-line-ratio/ component files exist
  karti hain par ab unreachable hain (delete nahi ki) - chahiye to route+menu wapas jodna.

### 4. LOCAL TEST RESULTS (sab PASS)
- Teeno Update procs: value update + empty/NULL guard (purani value safe) + restore kar diya
- Bulk E2E (real Excel upload API se): 3 updated (DT/DTC/Feeder auto-detect sahi), 1 NOT_FOUND
- DTC + Feeder Update APIs curl se test: success:true, DB me values gayi
- Audit regression: real change (BookNo NULL->457D) log hota hai; ratio-only/no-change pe
  skip, crash nahi
- FINAL LOCAL DB VALUES: MZ0000845(DT)=10/5A+240/240V, MZ0000644(DTC)=150/5A+240/240V,
  MZ0000019(Feeder)=100/5A+11000/110V (user ki original 3 UPDATE queries ka target pura)

### 5. ENVIRONMENT / INFRA NOTES (is session ki)
- environment.ts (dev) ab LOCAL API pe point karta hai (localhost:60592) - production values
  comments me saved hain. Prod build environment.prod.ts use karta hai (untouched, production
  pe hi hai) - deploy pe asar nahi. Local ng serve ke liye comments swap karne honge.
- src/node_modules par JUNCTION banaya tha (pre-existing bug: angular.json sourceRoot=src/src
  nested hai, styles.scss ka ../node_modules resolve nahi hota tha) - ag-grid CSS isi se mila.
  Junction abhi pada hai; ager clean checkout ho to dobara banana padega:
  cd "D:/WFM software/StoreUI/src" && cmd //c "mklink /J node_modules ..\\node_modules"
- Session end pe local API (60592) + UI (4200) dono STOP kar diye - user live server pe khud
  test karega

### 6. PRODUCTION DEPLOY ORDER (jab user bole)
1. SQL: LINE_RATIO_UI_UPDATE_SQL_NOTES.sql (USE [StoreDB] naam check) -> verify output dekho
2. Backend: publish -> DONETAPI folder copy/overwrite (appsettings.json skip) -> restart
3. Angular: NODE_OPTIONS=--openssl-legacy-provider npx ng build --source-map=false -> dist copy
4. Live verify: edit screens me ratio prefill; New HTC Meter page ke header icons (sample
   download + upload); Feeder ratio-only update pe koi error nahi (audit bugfix ka proof)

### KEY DECISIONS (19-Sep)
- NULLIF/empty guard har proc me: UI blank bheje to purani value safe (approve/reject flows
  ratio bhejte hi nahi - unpe zero asar)
- Naye proc params END me + NULL default - purane positional callers break nahi honge
- Bulk me meter type (DT/DTC/Feeder) auto-detect - user alag-alag file nahi bharega
- Sample Excel API se generate hota hai (static file nahi) - dev+prod dono me chalega

## ============================================================ SESSION 21-Nov: NEW SERVICE CONNECTION - WFM BULK API + INSTALL FLOW (PLAN ONLY - KOI CHANGE NAHI KIYA) ============================================================

USER REQUIREMENT (21-Nov, Hinglish): New service connection ke liye ek naya API + web page chahiye.
Aaj data alag-alag API/Excel se 6 tables me jaata hai, user chahta hai ek hi jagah se control:
  [SurveyRecivedConsumer], [SurveyRecivedData], [SurveyRecivedMeter],
  [ConsumerSurvey], [ConsumerSurveyMeter], [ConsumerNewMeterDetails]
Pehla step: WFM bulk API se data laakar EK NAYI TABLE me insert karo. Us table me ek column
ho jo installation hone par "installed" mention kare. API + page dono naye, code abhi nahi chheda.

### CHECK JO MAINE KIYA (read-only, 21-Nov)
1. WFM endpoint LIVE call kiya (curl, 200 OK):
   POST https://hesapi.mizopower.com:6011/api/wfm/getMeterReplacementData
   Basic auth TVpSOm16ckAxMjM= = MZR:mzr@123 (project ke StoreService me bhi yahi creds hain)
   Body: {"levelName":"All","levelValue":""}
   RESPONSE SHAPE (IMPORTANT - normal array NAHI hai):
     { "result": true,
       "data": [ { "1": [29 column headers...], "2": [ ...first row values... ] } ],
       "message": "Meter Replacement retrieved successfully" }
   - Har data object me "1" = header array, "2"+ = data rows (numbered keys).
   - Abhi levelName=All pe sirf 1 row aayi (875 bytes total response).
   - 29 columns: Meter Replacement Transaction ID, Billing Initiated Replacement ID, Request ID,
     Account ID, Old Meter Srno, New Meter Srno, Meter Type, Meter Make, Meter Install Date,
     Latitude, Longitude, Old Meter Type, Old Meter Make, Replace Reason, Replacement Code,
     Consumer Name, Consumer Address, District, Zone, Circle Wise, Division, Subdivision,
     Substation, Substation Code, DT Feeder, DT Feeder Code, DT Name, DT Code, Created At.
   - SAMPLE ROW me New Meter Srno = "", Meter Install Date = null, Latitude/Longitude = "";
     matlab yeh WFM-side request data hai, install data WFM se nahi aa raha.
   - NOTE: endpoint ka naam meter-replacement hai, par user ise new-service-connection ke naam se
     chalana chahta hai. Table/namespace user ki terminology (NewServiceConnection) me rakhenge,
     par source data replacement-request wala hi rahega.
2. Existing single-account WFM call already hai:
   StoreService.GetMeterReplacementDataDynamicAsync -> POST /api/wfm/getnsc/accountId
   StoreController.FetchAndSaveMeterReplacementAccount -> sirf 3 procs chalate hain:
   INSERT_SURVEY_RECEIVED_METER / _DATA / _CONSUMER (RecivedFrom='HES_API').
   ConsumerSurvey / ConsumerSurveyMeter / ConsumerNewMeterDetails isme NAHI bharte - yahi
   user ki "alag alag API" wali pain hai.
3. Current 6-table flow (DB procs verified):
   - Excel survey -> TempConsumerSurvey -> SYNCCONSUMERSURVEY (INSERT-only, SurveyRecived*;
     sirf partial columns, ConsumerSurvey/ConsumerSurveyMeter ko touch NAHI karta)
   - Alag merged Excel -> TempSurveyAllTable -> ImportConsumerSurveyMerged ->
     ConsumerSurvey + ConsumerSurveyMeter (NOT EXISTS on ConsumerId)
   - Install Excel -> TempConsumerNewMeter -> SYNCCONSUMERNEWMETER -> ConsumerNewMeterDetails
     (+ ProductionMeter, temp truncate). ConsumerNewMeterDetails me DateOfInstallation,
     HesSend, Remark, IsReplacementMeter columns pehle se hain.
4. Local DB (StoreDB) counts: SurveyRecivedConsumer/Data/Meter = 306474 each,
   ConsumerSurvey = 91687, ConsumerSurveyMeter = 91671, ConsumerNewMeterDetails = 90305.
   ServiceRequest table exist karti hai par 0 rows aur columns unrelated (RequestType/To/Response)
   - ise reuse NAHI karenge, naya table banega.
5. WFM data me survey ke mandatory fields nahi aate: Latitude/Longitude blank, TarrifName,
   SanctionLoad, Mobile, Identity, Meter readings, photos kuch nahi. Isliye bulked WFM data se
   seedha saari 6 tables nahi bhar sakte - user/installer input ya existing survey screen se
   fill karna padega. Plan isi constraint ke hisaab se hai.

### PROPOSED DESIGN (plan - approval ke baad implement)

[A] NAYA TABLE: dbo.NewServiceConnectionRequest
  - Id INT IDENTITY PK
  - WfmTransactionId VARCHAR(100) NULL (unique index; "Meter Replacement Transaction ID")
  - WfmRequestId VARCHAR(50), BillingReplacementId VARCHAR(100), AccountId VARCHAR(50)
  - OldMeterSrNo / NewMeterSrNo VARCHAR(50), MeterType VARCHAR(100), MeterMake VARCHAR(100)
  - MeterInstallDate DATETIME NULL (WFM se aaye to), OldMeterType/Make VARCHAR(100)
  - ReplaceReason / ReplacementCode VARCHAR(100)
  - ConsumerName VARCHAR(255), ConsumerAddress VARCHAR(500), District/Zone/CircleWise/
    Division/Subdivision/Substation/SubstationCode/DTFeeder/DTFeederCode/DTName/DTCode
    VARCHAR(255) - WFM columns ke 1:1 map
  - Latitude / Longitude VARCHAR(50), WfmCreatedAt DATETIME
  - RawJson NVARCHAR(MAX) (future-proof; WFM response snapshot)
  - SyncedAt DATETIME NOT NULL (last time API se aaya)
  - IsInstalled BIT NOT NULL DEFAULT 0   <-- user ka "install hone par mention" column
  - InstalledAt DATETIME NULL, InstalledBy INT NULL, InstallRemarks VARCHAR(500)
  - Status VARCHAR(30) NOT NULL DEFAULT 'PENDING'  (PENDING / INSTALLED / FAILED)
  - CreatedAt DATETIME DEFAULT GETDATE(), UpdatedAt DATETIME NULL
  - Indexes: unique WfmTransactionId (filtered), nonclustered AccountId, Status
  - IMPORTANT: sync UPSERT sirf WFM columns update kare, IsInstalled/InstalledAt/InstalledBy/
    Status ko kabhi overwrite na kare (warna dobara sync pe installed row PENDING ho jayegi).

[B] NAYE APIS (naya NewServiceConnectionController + Service layer; StoreController na phulaye)
  1) POST /api/NewServiceConnection/SyncFromWfm  [body optional: levelName/levelValue]
     - WFM getMeterReplacementData call (Basic MZR:mzr@123, creds appsettings/HesUiConfig se,
       fallback built-in - StoreService ke existing pattern jaisa)
     - Columnar response parse: "1" = headers, baaki keys = rows (header-name -> value map)
     - Ek SQL proc SYNC_NEW_SERVICE_CONNECTION (JSON/TVP input) se set-based UPSERT
     - Return: { fetched, inserted, updated, skipped, errors[] }
     - Auth: existing JWT [Authorize] + role check (Superadmin/Admin - baaki APIs jaisa)
  2) POST /api/NewServiceConnection/GetList  [AgGridTable: search/from/to/page]
     - Grid ke liye paged list (Status/IsInstalled filter included)
  3) GET /api/NewServiceConnection/Details?accountId=  (ya ?id=)
     - Row + linked ConsumerNewMeterDetails / ConsumerSurvey data (jo mila ho)
  4) POST /api/NewServiceConnection/Install  (multipart/form-data, photos ke liye)
     - Ek hi transaction me 6 tables + status update (neeche [C])
     - Success par NewServiceConnectionRequest.IsInstalled=1, Status='INSTALLED',
       InstalledAt=GETDATE(), InstalledBy=token user
  5) Optional: GET /api/NewServiceConnection/FetchLive?accountId= (WFM se refresh, DB save nahi)

[C] EK "INSTALL" PROC (single transaction) - dbo.SAVE_NEW_SERVICE_CONNECTION_INSTALL
  SET XACT_ABORT ON + TRY/TRAN/CATCH/ROLLBACK/THROW (DT fix wala pattern)
  Inputs: AccountId, NewConsumerId, survey/customer fields, meter fields, install fields.
  Steps (idempotent, ConsumerId/AccountId key):
    1. SurveyRecivedData   - UPSERT on ConsumerId (Latitude/Longitude/NewConsumerId, RecivedFrom)
    2. SurveyRecivedConsumer - UPSERT on ConsumerId (zone/circle/division/.../address/district)
    3. SurveyRecivedMeter  - UPSERT on ConsumerId (tariff/load/meter make/no/type/readings/photos)
    4. ConsumerSurvey      - UPSERT on ConsumerId (survey fields + NewConsumerId)
    5. ConsumerSurveyMeter - UPSERT on ConsumerId (tariff/load/meter fields + readings)
    6. ConsumerNewMeterDetails - INSERT/UPDATE on ConsumerId+NewConsumerId (NewSmartMeterSrNo,
       BookNoOrSlipNo, DateOfInstallation, readings, photos, UserID, HesSend=NULL/PENDING)
    7. UPDATE NewServiceConnectionRequest SET IsInstalled=1, Status='INSTALLED', InstalledAt,
       InstalledBy, NewMeterSrNo (agar form me diya), InstallRemarks
  - Existing individual procs (INSERT_SURVEY_RECEIVED_*, SYNCCONSUMERNEWMETER) reuse ka option hai,
    par unme UPSERT/transaction nahi hai - isliye ek wrapper proc safer hai. Purane procs untouched.
  - SQL PEHLE deploy hoga, phir backend, phir UI (purane flows ko asar nahi).

[D] WEB PAGE (Angular, StoreUI)
  - Naya module: Views/MDM/new-service-connection (list + install form), menu entry
    "New Service Connection" (role ke hisaab se)
  - List grid: Request ID, Account ID, Consumer Name, Zone/Division, Meter Type, WFM Created At,
    Status badge (PENDING/INSTALLED), IsInstalled, Actions (View / Install)
  - Header: "Sync from WFM" button -> SyncFromWfm API -> summary toast -> refresh
  - Filters: search (AccountId/Name/RequestId), status, date range, pagination
  - Install form (prefilled from WFM row): consumer + survey fields jo WFM me nahi hain
    (mobile, identity, tariff, sanction load, lat/long, DT/feeder), new meter sr no, install date,
    readings, photos -> submit Install API -> row INSTALLED dikhne lage
  - Installed rows pe Install button disable/hide; View read-only.

### PHASES (jab user approve kare)
  Phase 1 (SQL only): NewServiceConnectionRequest table + indexes + SYNC proc + verify queries.
  Phase 2 (backend): WFM bulk fetch/parse + Sync/List/Details APIs. Local curl test.
  Phase 3 (SQL + backend): SAVE_NEW_SERVICE_CONNECTION_INSTALL proc + Install API; local E2E
    (sync -> install -> 6 tables + status verify -> dobara sync pe status safe).
  Phase 4 (UI): page + menu + API wiring; local build/serve verify.
  Phase 5: PROD deploy order - SQL -> backend publish (DONETAPI, appsettings skip) -> UI dist copy.

### OPEN POINTS / CONFIRM KARNA
  1. Table ka final naam: NewServiceConnectionRequest theek hai ya kuch aur?
  2. WFM filter: page pe levelName (Zone/Circle/Division) select chahiye ya hamesha "All"?
  3. Install form me kaunse fields mandatory hain (existing SaveSurveyDetails ki tarah
     lat/long/zone/circle/division/subdivision/substation/DT/sanction load mandatory kar dein)?
  4. Sync schedule: manual button hi kaafi hai ya Hangfire recurring job bhi chahiye?
  5. WFM se aane wali row ka WfmTransactionId blank ho to dedupe key kya - RequestId+AccountId?
  6. "Install hone par mention" - sirf Status/IsInstalled column ya ConsumerNewMeterDetails.HesSend
     bhi PENDING set karna hai (HES push flow ke liye)?

### [E] "new service connection" FOLDER KE 3 EXCEL - COLUMN MAPPING (21-Nov, read-only check)
Folder me 3 sample files hain (sirf headers + 1 sample row, real bulk data nahi):
  1. utility161_part(16-10-2026)1.xlsx  - 25 cols, legacy utility/account master snapshot
  2. Survey_(16-10-2026)12.xlsx        - 27 cols, survey data (TarrifName/SanctionLoad/DateOfSurvey ke saath)
  3. ConsumerNewMeterDataExcel12.xlsx  - 13 cols (11 real), sirf header row hai, install data
JOIN KEY: ConsumerId = account number (utility ka ConsumerAccountno). ConsumerNewMeterDetails me
bhi ConsumerId = account no aur NewConsumerId alag. IMPORTANT: survey Excel me ConsumerId column
NAHI hai, sirf NewConsumerId (2 baar: col0 aur col24). Sample me account no == new consumer id
(1000083371), par assume nahi karenge - WFM AccountId se match karke ConsumerId bharenge.

[E1] utility Excel -> SurveyRecivedConsumer / SurveyRecivedData / SurveyRecivedMeter
  ConsumerAccountno -> ConsumerId (all 3 tables)
  Zone -> Zone | Circle -> CircleWise | Division -> Division | Subdivision -> Subdivision
  33/11kvSubstationname -> Substation | 33/11kvSubstationcode -> SubstationCode
  11KVFeedername -> DTFeeder | 11KVFeedercode -> DTFeederCode
  11/0#440KVSubstation/DTRName -> DTName | 11/0#44KVSubstation/DTRCode -> DTCode
  ConsumerName -> ConsumerName | ConsumerResponse -> ConsumerResponse
  Father/Husband/ProprietorNameetc -> ConsumerRelativeName
  ConsumerIDType -> IdentityType | ConsumerIDCardNo -> AadharNo
  Consumermobilenumber -> ConsumerMobileNo | Address -> ConsumerAddress
  CorrectConsumerAddress -> CorrectConsumerAddress | DistrictName -> District
  TarrifName -> SurveyRecivedMeter.TarrifName | Sanctionload(INKW) -> SanctionLoad ("425.000 KVA"
    jaise string aate hain, parse karke store karna padega)
  Latitude/Longitude -> SurveyRecivedData.Latitude/Longitude
  NewConsumerId -> SurveyRecivedData.NewConsumerId (+ConsumerSurvey.NewConsumerId)
  RecivedFrom = 'WFM' / 'EXCEL' (constant hum set karenge)
  SurveyRecivedConsumer ke ZoneCode/CircleCode/DivisionCode/SubdivisionCode: kisi bhi Excel me
    source NAHI hai -> NULL (master lookup baad me).

[E2] Survey Excel -> ConsumerSurvey + ConsumerSurveyMeter (TempSurveyAllTable se 1:1 match)
  NewConsumerId(col0) -> ConsumerId? NAHI - ConsumerId WFM AccountId se, NewConsumerId = col0
  Latitude, Longitude, DateOfSurvey, Zone, Circle -> CircleWise, Division, Subdivision,
  Substation, SubstationCode, DTFeeder, DTFeederCode, DTName, DTCode, ConsumerName,
  ConsumerResponse, ConsumerRelativeName, IdentityType, AadharNo, ConsumerMobileNo,
  ConsumerAddress, CorrectConsumerAddress, District -> ConsumerSurvey (same names)
  SurveyAgency -> ConsumerSurvey.SurveyAgency | TarrifName -> ConsumerSurveyMeter.TarrifName
  SanctionLoad -> ConsumerSurveyMeter.SanctionLoad
  ConsumerSurvey.Latitude/Longitude NOT NULL hain -> survey/utility/install form me compulsory.
  ConsumerSurvey.CreatedDate = GETDATE(), UserId = logged-in user.
  NOTE: survey Excel me legacy meter fields nahi (MeterMake/MeterNo/MeterType/MeterReading/
  MeterBoxStatus/GPRS etc.) - new connection me old meter hota hi nahi, isliye NULL/NA chalega.

[E3] Install Excel -> ConsumerNewMeterDetails (+ ConsumerSurveyMeter)
  ConsumerId -> ConsumerId | NewConsumerId -> NewConsumerId
  NewSmartMeterSrNo -> NewSmartMeterSrNo (blank ho to row skip - existing proc ka rule)
  DateOfInstallation -> DateOfInstallation (TRY_CONVERT style 103)
  InitialReadingKwh -> InitialReadingKwh (NOT NULL) | InitialReadingKvah -> InitialReadingKvah (NOT NULL)
  NewMeterPhoto -> NewMeterPhoto | MeterPhotoWithConsumer -> MeterPhotoWithConsumer
  MeterType -> ConsumerNewMeterDetails me MeterType column NAHI hai -> ConsumerSurveyMeter.MeterType
  InitialReadingKwh/Kvah -> ConsumerSurveyMeter.NewSmartMeterKWH/KVAH bhi (decimal)
  InstallerName / InstallerMobileNo -> ConsumerNewMeterDetails me column NAHI (TempConsumerNewMeter
    me hai par insert proc use nahi karta). Option: 2 naye columns add karo, ya UserID/Remark me
    daalo, ya chhod do. => user se confirm karna hai (OPEN POINT 7).
  BookNoOrSlipNo/old meter readings/ExistingReturnMeter -> new connection me NA (old meter nahi)
  IsReplacementMeter = '0' (new connection) | HesSend = NULL ya 'PENDING' (OPEN POINT 6)

[E4] Ek line me source-of-truth
  WFM API   -> account id, consumer name, address, district, zone/circle/division/subdivision/
               substation/DT feeder + codes, request id/transaction id, created at (master row)
  utility   -> tariff, sanction load, lat/long, identity, mobile, reverify address (fallback master)
  survey    -> DateOfSurvey, SurveyAgency, corrected address/consumer response (survey ke baad)
  install   -> new meter sr no, install date, initial readings, photos, meter type
  form/manual -> jo kahin se na mile (installer name/mobile, remarks, missing mandatory fields)

### [F] USER CONFIRMATIONS (21-Nov, final review round) + NAYE FINDINGS
USER NE CONFIRM KIYA:
  1. ConsumerAccountno = NewConsumerId = ConsumerId - teeno SAME hain. Matlab ek hi key se
     saari 6 tables join/insert ho sakti hain (koi alag mapping nahi chahiye).
  2. SURVEY DATE = INSTALLATION DATE rakhna hai (dono ek hi value).
  3. ConsumerAddress = CorrectConsumerAddress = Address = CorrectConsumerAddress - sab same,
     koi conflict/preference logic nahi chahiye. Jo mile wahi dono columns me daal do.
  4. SanctionLoad "425.000 KVA" jaise string ko AS-IS rakhna hai (numeric parse NAHI),
     kyunki abhi bhi varchar me aise hi store hota hai.
  5. InstallerName / InstallerMobileNo ke liye naye columns NAHI add karne - existing
     /api/Survey/SaveSurveyDetails aur /api/Meter/SaveConsumerNewMeterDetails wale procs
     in dono fields ko store hi nahi karte (sirf UserID). Behaviour same rahega.

EXISTING SAVE PROCS KA REVIEW (dbo.SaveSurveyDetails / dbo.SaveConsumerNewMeterDetails):
  A. dbo.SaveSurveyDetails (INSERT): ConsumerSurvey + ConsumerSurveyMeter dono me insert karta hai.
     * DateOfSurvey SET NAHI karta (NULL rehta hai aaj) -> hum DateOfSurvey = install date set karenge.
     * NewConsumerId @NewConsumerId variable se aata hai jo SurveyRecivedData se lookup hota hai
       (ConsumerId ya NewConsumerId = @ConsumerId). SurveyRecivedData row pehle se na ho to
       ConsumerSurvey.NewConsumerId NULL chala jaata hai => hamare proc me ORDER matter karta hai
       (SurveyRecivedData sabse pehle).
     * "CONSUMER ALREADY SURVEYED" par return (INSERT-only, no update).
     * BUG mila: UPDATE branch me `@MeterPhotoUrlKVAH = CASE ...` likha hai (column nahi, variable
       assign ho raha hai) -> MeterPhotoUrlKVAH kabhi update nahi hota. Purane flow ko chhed nahi
       rahe, bas note kar rahe hain.
  B. dbo.SaveConsumerNewMeterDetails (INSERT):
     * DATEOFINSTALLATION = GETDATE() HARDCODED hai (posted date ignore hota hai).
     * Remark = 'PENDING' hardcoded; HesSend koi value set nahi hoti (NULL).
     * IsReplacementMeter @OldMeterStatusAtInstallation se: 'Meter Ok'/'Faulty' -> 1,
       'New Connection' -> 4, else 1. => new connection ke liye 'New Connection' bhejna zaroori hai
       warna 1 (replacement) mark ho jayega.
     * HARD GATE: ProductionMeter me MeterNo + CONTRACTORID = UserId (SUBCONTRACTOR ho to
       createdby) hona chahiye, warna 'PLEASE ENTER VALID METER NO.' return.
       ProductionMeter me 102271 rows hain. Hamare bulk install me yeh gate block karega.
     * Survey pehle hona chahiye ('PLEASE FIRST DO CONSUMER SURVEY'), aur NewConsumerId
       ConsumerSurveyMeter se resolve hota hai (ConsumerId OR NewConsumerId = @ConsumerId).
     * UPDATE branch tab hi chalta hai jab @Action='UPDATE' bheja jaye (UI se aaj INSERT hi jaata hai).
  => Isliye install ke liye EK NAYA proc banayenge jo in dono ka column logic mirror karega
     (same columns, same IsReplacementMeter/Remark rules), par: single transaction, explicit
     @InstallDate param, ProductionMeter gate nahi (ya optional), aur status update saath me.
     Purane do procs untouched rahenge, to purana UI flow bilkul same chalega.

WFM ENDPOINT FINAL REVIEW (curl dobara chalaya, 21-Nov):
  HTTP 200, 875 bytes, result=true, data me 1 object, keys ['1','2'], 29 headers, 1 row.
  Is row me khaali: Old/New Meter Srno, Meter Make, Meter Install Date, Latitude, Longitude,
  Old Meter Type/Make, Replace Reason, Billing Initiated Replacement ID, Substation,
  Substation Code, DT Feeder, DT Feeder Code, DT Name, DT Code.
  Bhare hue: Transaction ID (GUID), Request ID 619307, Account ID 1000358808, Meter Type 1-Phase,
  Replacement Code 04, Consumer Name/Address, District, Zone, Circle, Division, Subdivision,
  Created At (UTC ISO).
  * Sirf levelName="All" test kiya; Zone/Circle/Division ke valid levelName values confirm nahi
    hain -> filhaal "All" hi use karenge, filter UI baad me.
  * WFM me sirf EK address field hai (CorrectAddress alag nahi), identity/mobile/tariff/load nahi
    -> wahi user confirmation 3 ke hisaab se dono address columns me same value jayegi.

### [G] FINAL PLAN (locked decisions)
KEY: ConsumerId = AccountId = NewConsumerId (single key). Address fields same value.
DATES: ek hi @InstallDate -> ConsumerSurvey.DateOfSurvey + ConsumerNewMeterDetails.DateOfInstallation.
SANCTIONLOAD: varchar as-is. INSTALLER: koi naya column nahi, sirf UserID.

STEP 1 - dbo.NewServiceConnectionRequest (WFM master/staging table)
  AccountId (key), WfmTransactionId, RequestId, BillingReplacementId, Old/NewMeterSrNo, MeterType,
  MeterMake, MeterInstallDate, Latitude, Longitude, OldMeterType/Make, ReplaceReason,
  ReplacementCode, ConsumerName, ConsumerAddress, District, Zone, CircleWise, Division,
  Subdivision, Substation, SubstationCode, DTFeeder, DTFeederCode, DTName, DTCode,
  WfmCreatedAt, RawJson, SyncedAt, IsInstalled BIT default 0, InstalledAt, InstalledBy,
  NewMeterSrNo(install ke baad), InstallRemarks, Status ('PENDING'/'INSTALLED'/'FAILED')
  - UPSERT on AccountId + RequestId; WFM sync IsInstalled/Status ko kabhi overwrite nahi karega.

STEP 2 - WFM SYNC (POST /api/NewServiceConnection/SyncFromWfm)
  columnar parse ("1"=headers, "2"+=rows) -> bulk upsert -> {fetched, inserted, updated}

STEP 3 - EXCEL MERGE (POST /api/NewServiceConnection/ImportSurveyExcel | ImportInstallExcel)
  utility/survey Excel -> staging row me enrich (AccountId se match, ConsumerId hi NewConsumerId)
  survey Excel ka duplicate NewConsumerId header (col 0 aur col 24) -> pehla lega, doosra ignore.
  install Excel -> NewMeterSrNo/Date/Readings/Photos/MeterType staging me.

STEP 4 - dbo.SAVE_NEW_SERVICE_CONNECTION_INSTALL (1 transaction, XACT_ABORT + TRY/CATCH)
  Order (important):
   1. SurveyRecivedData (ConsumerId/Lat/Long/NewConsumerId, RecivedFrom)
   2. SurveyRecivedConsumer (zone..district, ConsumerId=NewConsumerId)
   3. SurveyRecivedMeter (TarrifName, SanctionLoad as-is, MeterType, photos/readings optional)
   4. ConsumerSurvey (DateOfSurvey = @InstallDate, NewConsumerId = ConsumerId)
   5. ConsumerSurveyMeter (TarrifName, SanctionLoad, MeterType, NewSmartMeterKWH/KVAH = initial
      readings cast decimal)
   6. ConsumerNewMeterDetails (DateOfInstallation=@InstallDate, readings, photos, UserID,
      HesSend=NULL, Remark='PENDING', IsReplacementMeter=4 ya 'New Connection' rule)
   7. NewServiceConnectionRequest status = INSTALLED + InstalledAt/By + NewMeterSrNo
  ProductionMeter gate NAHI (bulk me meter master row na hone se fail hota hai).

STEP 5 - APIs: SyncFromWfm, ImportSurveyExcel, ImportInstallExcel, GetList, Details, Install
STEP 6 - UI: Views/MDM/new-service-connection (grid + sync + excel upload + install form), menu
STEP 7 - PROD deploy: SQL -> backend -> UI dist.

### [H] USER ANSWERS (21-Nov, final) -> APPROACH BADAL GAYA (BETTER)
  Q1 ProductionMeter gate?   -> "METERNO agar production me hoga to sabhi detail aa jaise abhi tak jo
     api hai o dekh lo, otherwise 'PLEASE ENTER VALID METER NO.'" = gate HATAO NAHI, jaise hai waisa
     hi rakho. MeterNo ProductionMeter me mile to sab kuch chale, warna wahi error message.
  Q2 IsReplacementMeter?     -> "always IsReplacementMeter=4 hi jana chahiye", data
     ConsumerNewMeterDetails me hi save karna hai (koi nayi table nahi).
     => @OldMeterStatusAtInstallation = 'New Connection' pass karna hai (proc ka rule 4 deta hai).
  Q3 SaveSurveyDetails bug?  -> "purana flow dekho waise hi karna" = purana proc bilkul chhedna nahi.
  Q4 DateOfSurvey?           -> "old wala dekho fir batao" = purane proc me DateOfSurvey set hi nahi hota
     (NULL rehta hai) => same rahega. Hum GETDATE()/install date se override nahi karenge.
  Q5 Install ke time consumer id -> nayi table (NewServiceConnectionRequest.AccountId) se lega;
     hierarchy bhi nayi table se (jo WFM se aayi hai). Install hone par MiStatus DONE/INSTALLED,
     warna PENDING.
  Q6 WFM -> seedha ek table me insert + ek column MiStatus. Bas.

  => ISLIYE NAYA PROC LOGIC DUPLICATE NAHI KAREGA. Wrapper proc purane dono procs ko EXEC karega
     (INSERT..EXEC se unka SELECT message capture karke). Isse "jaise abhi hai waisa" 100% rehta hai:
     GETDATE(), Remark='PENDING', HesSend NULL, MeterPhotoUrlKVAH bug, sab as-is.

  VERIFIED: WFM hierarchy naam master/existing data se EXACT match karte hain ->
     WFM: Chief Engineer (SO) | Aizawl Power Circle | Distribution Division | Aizawl Distribution
          Sub-Division-I | District Aizawl
     SurveyRecivedConsumer: Chief Engineer (SO) | Aizawl Power Circle | Distribution Division |
          Aizawl Distribution Sub-Division-III | District 0
     => koi mapping/lookup table nahi chahiye, naam as-is jaayenge. (Note: District WFM me 'Aizawl',
        existing rows me '0' - WFM wala hi jaayega; Master/MasterFile tables khaali hain, 0 rows.)

### [G2] FINAL FLOW (LOCKED - yahi implement hoga)
TABLE dbo.NewServiceConnectionRequest:
  WFM ke 29 fields 1:1 (AccountId, WfmTransactionId, RequestId, BillingReplacementId, OldMeterSrNo,
  NewMeterSrNo, MeterType, MeterMake, MeterInstallDate, Latitude, Longitude, OldMeterType,
  OldMeterMake, ReplaceReason, ReplacementCode, ConsumerName, ConsumerAddress, District, Zone,
  CircleWise, Division, Subdivision, Substation, SubstationCode, DTFeeder, DTFeederCode, DTName,
  DTCode, WfmCreatedAt)
  + MiStatus VARCHAR(20) DEFAULT 'PENDING'   -- PENDING / INSTALLED / FAILED  (user ka column)
  + RawJson NVARCHAR(MAX), SyncedAt, InstalledAt, InstalledBy, InstallRemarks
  PK/UNIQUE: AccountId + RequestId. Sync kabhi MiStatus ko overwrite nahi karega.

API 1  POST /api/NewServiceConnection/SyncFromWfm
  WFM -> columnar parse ('1'=headers, '2'+=rows) -> UPSERT -> {fetched, inserted, updated}
API 2  GET /api/NewServiceConnection/List?miStatus=&search=&page=
  nayi table ka grid (hierarchy + MiStatus + date)
API 3  GET /api/NewServiceConnection/Details/{accountId}
API 4  POST /api/NewServiceConnection/Install  (multipart, photos existing pattern jaisa)
  body: AccountId + NewMeterSrNo + InitialReadingKwh/Kvah + OldMeterReadingKwh/Kvah +
        BookNoOrSlipNo + CtRatio + BalanceOfPrepaidMeter + ExistingReturnMeter +
        InitialNetMeterImport/ExportReading + NewMeterPhoto + MeterPhotoWithConsumer +
        OldMeterPhotoWithCUMkvah

PROC dbo.SAVE_NEW_SERVICE_CONNECTION_INSTALL (XACT_ABORT ON, TRY/CATCH, ek transaction):
  1. NewServiceConnectionRequest se row load (AccountId = @ConsumerId). Na mile -> 'NSC REQUEST NOT
     FOUND'. MiStatus='INSTALLED' -> 'ALREADY INSTALLED'.
  2. SurveyRecivedData row ensure (ConsumerId=NewConsumerId=AccountId, Lat/Long WFM se ya 0,
     RecivedFrom) -- zaroori, kyunki SaveSurveyDetails NewConsumerId SIRF yahan se lookup karta hai.
     Saath me SurveyRecivedConsumer + SurveyRecivedMeter bhi ensure/insert (WFM hierarchy + consumer,
     form ka meter data). Idempotent (NOT EXISTS pe insert).
  3. INSERT INTO @r EXEC dbo.SaveSurveyDetails ... @Action='INSERT'   (proc UNTOUCHED)
     message: '' (success) | 'CONSUMER ALREADY SURVEYED' -> idempotent, aage badho.
  4. INSERT INTO @r EXEC dbo.SaveConsumerNewMeterDetails ...
     @Action='INSERT', @OldMeterStatusAtInstallation='New Connection'  -> IsReplacementMeter = 4 always
     messages jaise hain waise: 'PLEASE ENTER VALID METER NO.' (ProductionMeter gate) /
     'PLEASE FIRST DO CONSUMER SURVEY FOR THIS CONSUMER' / 'METER OR CONSUMER ID ALREADY USED'
     -> message aaya to ROLLBACK + MiStatus='FAILED' + InstallRemarks=message + wahi message return.
  5. Success -> MiStatus='INSTALLED', InstalledAt=GETDATE(), InstalledBy=@UserId,
     NewMeterSrNo=form value. Return 'INSTALLED'.
  Purane dono procs me ek line bhi change nahi. Purana UI flow bilkul same.

UI: Views/MDM/new-service-connection  (grid + MiStatus filter + Sync button + Install form modal)
    + menu entry. Install success pe row MiStatus INSTALLED ho jaayegi.

PHASES: P1 table+sync proc  -> P2 sync API + list API (test)  -> P3 install proc+API  ->
        P4 Angular page+menu -> P5 build/deploy.

### [I] LOCAL-ONLY MODE + LAST 2 ANSWERS (21-Nov)
USER: "sab local karna hai - database, api, ui sab local, final testing ke baad server pe deploy karunga,
       live kuch mat karna".
  => Dev/test sirf local: DB = appsettings.json DevConnection (Server=localhost;Database=StoreDB) - already
     local hai. API = `dotnet run` (launchSettings: https://localhost:60592, swagger). UI = local page.
     Koi publish/deploy/server DB touch NAHI.
  => WFM call: sirf READ (data fetch, 200 OK). HES/prod me koi write nahi.
  VERIFIED env: dotnet SDK 9.0.306, runtime Microsoft.NETCore.App 6.0.36 + AspNetCore 6.0.36 present,
     project TargetFramework net6.0 -> local build/run possible.
  !! Angular source repo me NAHI hai: koi angular.json/package.json/index.html nahi mila; wwwroot me sirf
     build assets (assets/, bootstrap/, plugins/ + photo/excel upload folders). Isliye UI ka decision user se.


ANSWERS (final):
  1. ConsumerSurvey.DateOfSurvey -> "yes installation date dalo". Purana proc ise set nahi karta, isliye
     wrapper proc EXEC ke BAAD `UPDATE ConsumerSurvey SET DateOfSurvey=@InstallDate WHERE ConsumerId=@ConsumerId`
     karega (purana proc untouched rehta hai).
  2. Excel files -> IMPORT NAHI karna. "api se data dalna hai"; Excel sirf column reference ke liye tha.
     Aur "new service connection hai to OLD METER ka koi detail insert nahi karni" => Install form me
     OldMeterReadingKwh/Kvah, old meter photos, OldMeterStatusAtInstallation source = sirf
     'New Connection' (proc ke IsReplacementMeter=4 rule ke liye), baaki old-meter fields NULL.
     => STEP "Excel merge API" plan se HATA DIYA. ImportSurveyExcel/ImportInstallExcel nahi banenge.

### ABHI KA STATUS
- Koi DB/code/UI change NAHI hua. Sirf yeh plan + findings handoff me note kiye hain.
- Purane SaveSurveyDetails + SaveConsumerNewMeterDetails ka poora body dobara DB se padha (exact
  behaviour upar [F] me). Temporary sqlcmd dumps delete kar diye, repo clean.
- WFM live call read-only thi (2 baar chalayi, 200 OK, response sample upar documented hai).
- 3 Excel files ke headers/sample rows padhe (openpyxl), 6 tables ke actual columns
  INFORMATION_SCHEMA se verify kiye, SaveSurveyDetails + SaveConsumerNewMeterDetails procs
  ka poora body padha, ProductionMeter schema/count dekha. Mapping [E] + findings [F] me hai.

---

## [J] IMPLEMENTED (local)

- DB: `NEW_SERVICE_CONNECTION_SQL_NOTES.sql` (table + WFM sync proc + install wrapper proc) - local me run + test ho chuka hai.
- API: `NewServiceConnectionController` (Sync/List/Install) + `INewServiceConnection` service + ViewModels.
- UI (StoreUI): `new-consumer-connection` page par Sync button, MiStatus column aur install form.
- Deploy steps: `NEW_SERVICE_CONNECTION_DEPLOY_NOTES.md`.

---

## [K] SESSION 21-Nov-2026 (LATE) - NEW SERVICE CONNECTION FIXES (LOCAL, ISSUE ABHI BHI BAKI)

USER REPORT (latest): "NEW SERVICE CONNECTION ME OLD METER KA DETAIL NAHI CHAHIA ... E METER KO SAB
BLANK KAR DO FIR SE INSTALL KARKE DEKHUGA" - install ke baad JSON me `"oldMeterNo": "MH1014692",
"oldMeterType": "1-Phase"` dikh raha tha; user chahta hai new service connection me old meter
detail blank ho.

### CHANGES DONE (LOCAL)
1. WFM sync `NewServiceConnectionService.MapRow`: `OldMeterSrNo/OldMeterType/OldMeterMake` ab
   WFM "Old Meter Srno/Type/Make" se NAHI aate - empty string set. (source fix)
2. Install proc `SAVE_NEW_SERVICE_CONNECTION_INSTALL` (old procs untouched):
   - `@MeterType` param add kiya (production-meter type, UI se aata hai).
   - `SurveyRecivedMeter.MeterType` + `SaveSurveyDetails.@MeterType` ab `@MeterType` (production)
     use karte hain, WFM `@WfmMeterType` fallback HATA DIYA (blank if unavailable).
   - `@SaveUserId` workaround (Superadmin/Admin use meter's contractor id) retained.
3. Service + ViewModel: `NewServiceConnectionInstallRequest` + `MeterType` property + `@MeterType`
   param pass.
4. SQL notes (`NEW_SERVICE_CONNECTION_SQL_NOTES.sql`) + deploy notes updated with all of above.

### VERIFIED
- dotnet build 0 errors; API restart (swagger 200); test install "Meter installed successfully";
  `SurveyRecivedMeter` ab `MeterType = Single Phase` (production) instead of `1-Phase` (WFM).
- Test data rolled back to PENDING for user re-test.

### ISSUE ABHI BHI BAKI (user kal dekhega)
- User ne bola "abhi bhi issue hai" - exact field/endpoint jahan "oldMeterNo"/"oldMeterType"
  dikh raha hai, identify nahi hua. Possible sources to check next:
  * WFM Excel "Old Meter Srno" column (sync ke pehle data) - MapRow ab blank karta hai, lekin
    existing DB rows pe WFM values ho sakte hain (clear kar dena).
  * List/GetMeterDetails response - "meterNo"/"meterType" ko user "oldMeterNo"/"oldMeterType"
    bol raha ho sakta hai (production meter details).
  * TempConsumerNewMeter / ConsumerNewMeterDetails me old-meter columns.
- NEXT (kal): user re-install karega, exact JSON/DB screenshot de, phir fix.

### NOTE
- "live kuch mat karna" - prod deploy NAHI kiya. Local only. Proc manual run via SQL notes.

---

## [L] SESSION 23-Nov-2026 - EXPORT KVAH READING + OLD-METER FIELDS BLANK + INSTALL MODAL (LOCAL DONE, BUILD OK, USER TEST PENDING)

USER REPORT: 4 reading columns me se InitialReadingKwh/Kvah sahi aate the, InitialNetMeterExportReading
(+ KVAH twin) khaali; aur "new service connection me kisi bhi survey table me old meter ka no nahi jana
chahiye" (ExistingReturnMeter / MeterNo). Saath hi UI me checkbox click par proper popup chahiye.

### ROOT CAUSE / FINDINGS (code + DB read-only verify)
- `InitialNetMeterExportReading` ka path poora tha (UI field → controller → service → wrapper →
  SaveConsumerNewMeterDetails INSERT). UI default '' + `onInstall()` me empty-value skip (`value !== ''`)
  → bhara na ho to NULL. Kwh/Kvah default '0.00' isliye hamesha bachte the.
- `InitialNetMeterExportReadingKVAH`: na UI field, na ViewModel/Service param, na
  `SaveConsumerNewMeterDetails` ka param/INSERT — sirf UPDATE_REPLACEMENT_METER (±DT/DTC/FEEDER/HTC)
  likhte hain. → NSC me hamesha NULL.
- Wrapper proc file me 2 latent bugs mile: duplicate `@MeterType` param in EXEC + expression
  `ISNULL(NULLIF(...))` in EXEC param list (file ka apna rule: expression pre-compute karo).
  Is wajah se SQL file dobara run pe CREATE OR ALTER fail ho raha tha — dono fix kiye.

### CHANGES (local)
- SQL `NEW_SERVICE_CONNECTION_SQL_NOTES.sql` (idempotent, local DB pe run ho gaya):
  * wrapper me `@InitialNetMeterExportReadingKVAH` param + CNMD UPDATE (purana proc untouched)
  * `SurveyRecivedMeter.MeterNo/CorrectMeterNo = NULL`, `SaveSurveyDetails @MeterNo/@CorrectMeterNo = NULL`
    → ConsumerSurveyMeter.MeterNo bhi blank (old meter kahin nahi jata)
  * `@MeterTypeVal` pre-compute + duplicate line hataaya
- API: `NewServiceConnectionModels.cs` (+1 property), `NewServiceConnectionService.cs` (+1 param).
  `dotnet build` = 0 errors, API restart (swagger 200, http 60592/5102 dono up).
- UI (StoreUI): checkbox selection par install form **Bootstrap modal popup** (admin-user wala pattern),
  Close button + checkbox-uncheck se band, INSTALLED row pe warning. Naya field "Net Export Reading (KVAH)".
  ng serve 'Compiled successfully' (chunk 4.16 MB).
- Cleanup: NSC row ka leftover `InstalledMeterSrNo='MH1014692'` → NULL (row PENDING thi).
- `NEW_SERVICE_CONNECTION_DEPLOY_NOTES.md` updated with all prod steps.

### NSC KE LIYE BANI CHEEZEIN (user ke sawaal ka jawab)
- Sirf 1 nayi table: `dbo.NewServiceConnectionRequest` (WFM 29 cols + MiStatus/Installed*/RawJson/SyncedAt)
- 2 naye procs: `SAVE_NEW_SERVICE_CONNECTION_FROM_WFM`, `SAVE_NEW_SERVICE_CONNECTION_INSTALL`
- Install 6 EXISTING tables bharta hai: SurveyRecivedData/Consumer/Meter, ConsumerSurvey,
  ConsumerSurveyMeter, ConsumerNewMeterDetails. Koi aur nayi table nahi.

### STATUS / NEXT
- Sab local hai, PROD deploy NAHI (user khud karega). Local API https://localhost:60592, UI :4200 chal rahe.
- USER TEST (23-Nov 07:40) me error mila: `SaveSurveyDetails expects parameter '@MeterSealStatus'` —
  wrapper EXEC me ye param missing tha. FIX: `@MeterSealStatus = @MeterSealStatus` add, SQL dobara run,
  proc direct test = INSTALLED (transaction rollback ke saath), NSC row PENDING reset. Modal me scroll bhi
  add kiya (dialog max-height 96vh + modal-body overflow-y auto).
- USER TEST ke baad dobara complain: CSM me MeterType ('Single Phase') aa raha tha → wrapper se
  `SurveyRecivedMeter.MeterType = NULL` aur `SaveSurveyDetails @MeterType = NULL` kar diya (dono survey
  tables blank). Direct proc test (rollback ke saath) = INSTALLED + CSM/SRM me MeterNo+MeterType NULL verify.
  Test data delete karke NSC row PENDING reset kiya (user dobara test karega).
- User ko fresh test karna hai: export KWH=300 + KVAH=400 bharke install → CNMD me dono + ExistingReturnMeter
  NULL, CSM/SRM MeterNo + MeterType NULL, IsReplacementMeter=4, MiStatus=INSTALLED; dobara install → ALREADY INSTALLED.

---

## [M] SESSION 23-Nov (late) = KAL (24-Nov) PROD DEPLOY CHECKLIST - USER NE AAJ DEPLOY NAHI KIYA ("kal karunga")

### A. KYA KYA DEPLOY KARNA HAI - 3 LAYERS, ISI ORDER ME (SQL -> API -> UI)
> NOTE: NSC feature abhi PROD me HAHI gaya (sirf local hai). Isliye 3/no layers ka poora deploy karna hai.
> Koi "sirf changed files" wala shortcut nahi — production me NSC table/procs/controller/UI page kuch bhi nahi hai.

**1) SQL — sabse pehle (SSMS ya sqlcmd, DB = StoreDB, USE [StoreDB] verify karo)**
- File: `NEW_SERVICE_CONNECTION_SQL_NOTES.sql` (repo root) — **poora file** run karo (idempotent).
- Isme banega: `dbo.NewServiceConnectionRequest` table + 2 procs (`SAVE_NEW_SERVICE_CONNECTION_FROM_WFM`,
  `SAVE_NEW_SERVICE_CONNECTION_INSTALL`) + indexes.
- Final file me ye saare fixes already hain (alag se kuch apply mat karna):
  * `@MeterSealStatus` param wrapper EXEC me (iske bina install hamesha fail hota tha)
  * `InitialNetMeterExportReadingKVAH` param + CNMD UPDATE (export KVAH reading)
  * `SurveyRecivedMeter.MeterNo/CorrectMeterNo/MeterType = NULL` aur `SaveSurveyDetails @MeterNo/@CorrectMeterNo/@MeterType = NULL`
    (survey tables me koi meter detail nahi — old meter bhi nahi)
  * `ExistingReturnMeter = NULL` (pehle se tha), duplicate `@MeterType` + EXEC-expression bug fix
- sqlcmd se chalao to `-I` zaroori (QUOTED_IDENTIFIER ON); SSMS me default ON hota hai.
- Verify (file ke section [4] me queries hain): table + 2 procs exist, `SELECT COUNT(*) FROM dbo.NewServiceConnectionRequest`.
- Purane procs `SaveSurveyDetails` / `SaveConsumerNewMeterDetails` bilkul untouched → purana UI flow safe.

**2) API — SQL ke turant baad**
- Build/publish: `dotnet publish SmartMeterAdmin/SmartMeterAdmin.csproj -c Release -o ./publish_nsc` (0 errors verify).
- Deploy: publish output server ke DONETAPI folder me copy (purana deploy pattern), **appsettings.json/appsettings.Development.json skip/delete**
  (server ke apne appsettings rahenge — NSC ke liye koi nayi key nahi). IIS app pool restart.
- NSC ke saare pieces deploy hone chahiye: `Program.cs` (HttpClient DI), `NewServiceConnectionController.cs`,
  `INewServiceConnection.cs`, `NewServiceConnectionService.cs`, `NewServiceConnectionModels.cs`.
- Verify: Swagger me `api/NewServiceConnection` ke 4 endpoints dikhe: Sync, List, MeterDetails, Install.
- WFM URL + Basic auth code me hardcoded hai (existing StoreService pattern) — koi config change nahi.

**3) UI — aakhir me (dist copy)**
- Repo: `D:\WFM software\StoreUI` (Angular 11 + Node 22 → `NODE_OPTIONS=--openssl-legacy-provider` zaroori)
- Prod build: `set NODE_OPTIONS=--openssl-legacy-provider && npx ng build --configuration production`
  (`environment.prod.ts` me apiUrl = `https://wfmapi.mizopower.com/api` — verify)
- **dist/SmartMeterInstallation ke ANDAR KI FILES** us folder me copy karo jahan prod `index.html` pada hai
  (folder-in-folder copy mat karna — purana lesson; purane hashed js overwrite honge).
- Browser: Ctrl+Shift+R (hard refresh). Page route pehle se hai: `/manage-meter/new-service-connection`
  (menu entry "New Service Connect" bhi pehle se hai).

### B. DEPLOY KE BAAD TEST (user khud karega)
1. Page kholo → **Sync WFM** → ek row `PENDING` me aayegi.
2. Row ka **checkbox** click → install **modal popup** khulega (scroll kaam kare — form lambaa hai).
3. Valid ProductionMeter no + Sanction Load + readings bharo (Net Export KWH/KVAH dono), photos optional → **Install Meter**.
   - Gate: meter ProductionMeter me hona chahiye + contractor assigned (Superadmin/Admin kisi bhi contractor ka meter install kar sakte hain).
4. DB verify: 6 tables me 1-1 row; `ConsumerSurvey.DateOfSurvey` = install date; CNMD me `InitialNetMeterExportReading`
   (KWH) + `InitialNetMeterExportReadingKVAH` (KVAH), `IsReplacementMeter=4`, `ExistingReturnMeter=NULL`;
   **CSM + SRM me MeterNo + MeterType dono NULL**; NSC row `MiStatus=INSTALLED`, `InstalledMeterSrNo` set.
5. Dobara install → `METER ALREADY INSTALLED`.
6. Purana Consumer New Meter flow bhi check karo (purane procs untouched hain, phir bhi ek baar dekh lena).

### C. BAaki PENDING (NSC se alag — kal user se confirm karke decide karna)
- `DT_EXCEL_IMPORT_FIX_SQL_NOTES.sql` (30-Oct session) — SQL-only fix, PROD pending tha ("baad me karna hai").
- Purane 30-Sep SQL scripts (ADMIN_FULL_ACCESS / USER_MANAGE_TEMPLATE / ADMIN_USER_UI_FIX) — handoff me "baad me"
  likhe hue hain; file availability verify kar lena (kuch scripts user delete kar chuka tha).
- Local API (https://localhost:60592) + UI (:4200) abhi chal rahe hain — prod deploy confirm ke baad band kar sakte hain.

### D. KAL USER KO BOLNA (jab pooche "kya kya deploy karna hai")
"3 cheezein: 1) SQL file `NEW_SERVICE_CONNECTION_SQL_NOTES.sql` poora (table + 2 procs + aaj ke saare fixes),
2) API publish + IIS restart (swagger me 4 NSC endpoints), 3) UI prod build + dist copy + hard refresh.
Order SQL → API → UI. Baaki DT Excel fix aur 30-Sep wale scripts alag hain — unke baare me baad me."

## ============================================================ SESSION 24-Nov: NSC AUTO SYNC (Hangfire) + PROD WFM URL FIX — PROD DONE & VERIFIED ============================================================

USER REQUIREMENT: "jo bhi data hai wo new service connection table me aa jae automatic" — automatic sync,
interval **12 ghante** (user ne chuna: 5/15/60 min reject). Sync ke liye naya scheduler NAHI banaya,
project ka existing **Hangfire** use kiya. **DB me koi change nahi** (wahi `SAVE_NEW_SERVICE_CONNECTION_FROM_WFM`
MERGE proc; `MiStatus`/installed fields touch nahi hote).

### A. CHANGES (3 files, code-only)

1. `SmartMeterAdmin/Program.cs` (~line 192-197) — `app.Run()` se pehle:
   - `RecurringJob.AddOrUpdate<INewServiceConnection>("NSC-SyncFromWfm", s => s.SyncFromWfmAsync(), nscSyncCron);`
   - `BackgroundJob.Enqueue<INewServiceConnection>(s => s.SyncFromWfmAsync());` (deploy/restart pe turant ek run)
2. `SmartMeterAdmin/appsettings.json` (root) — `"NscSyncCron": "0 */12 * * *"` (code me same default fallback).
3. `SmartMeterAdmin.Services/NewServiceConnection/NewServiceConnectionService.cs`
   - `ILogger` inject + sync me try/catch/**rethrow** (warna Hangfire me blank error aata tha).
   - **line 22 `WfmUrl` (24-Nov ka prod fix):**
     `http://localhost:6005/api/wfm/getMeterReplacementData` (pehle `https://hesapi.mizopower.com:6011/...`)
   - `WfmBasicAuth` (line 23) unchanged = `TVpSOm16ckAxMjM=` (= MZR:mzr@123), body `{"levelName":"All","levelValue":""}`.

### B. PROD FAILURE #1 ka root cause (pehla deploy)
- UI/API 500 + `List` = `[]`. Local pe sab pass tha. Hangfire dashboard (`/smartmeter/job-dashboard`,
  Superadmin/P@ssword123) ke **Retries** page se asli error mila:
  `Retry attempt 9 of 10: A connection attempt failed because the connected...`
  -> prod IIS server se `hesapi.mizopower.com:6011` tak **TCP outbound block** (firewall). SQL/proc side theek.
- Diagnosis page note: `/succeeded`, `/processing`, `/details/<id>` = 404; `/recurring` aur `/retries` chalte hain
  (retries page ka "Reason" column hi error text deta hai).
- Halka insight: StoreUI (browser) direct `6011` call karta hai (`production.service.ts:119`,
  `environment.ts:14` `apiUrl2`) isliye browser me data dikhta hai — hamari API server-side call karti hai, wahi block tha.
- **FIX (user ne Postman se confirm kiya):** prod server pe HES/WFM `localhost:6005` par available hai
  (`http://localhost:6005/api/wfm/getMeterReplacementData`) -> `WfmUrl` wahi kar diya. Deploy scope:
  `SmartMeterAdmin.Services.dll` + `SmartMeterAdmin.dll` (1 line change, koi SQL/appsettings change nahi).

### C. PROD VERIFY (24-Nov-2026, deploy ke baad — PASS)
- `POST /api/Account/Login` (Superadmin) -> 200.
- `POST /api/NewServiceConnection/Sync` -> **200** `{"success":true,"message":"0 new, 1 updated"}`
  (`-H "Content-Length: 0"` zaroori hai).
- `GET /api/NewServiceConnection/List` -> **200, count 1**: `requestId=619307`, `accountId=1000358808`,
  `wfmTransactionId=8e1fc30e-67f6-426b-a852-42b1e2658044`, `consumerName=JOSEPH LALTHANMAWIA-I`,
  `district=Aizawl`, `miStatus=PENDING`, `syncedAt=2026-11-24T15:49:54`.
- Hangfire recurring page: `NSC-SyncFromWfm` | `0 */12 * * *` | UTC | `INewServiceConnection.SyncFromWfmAsync`
  | **Next execution 24-11-2026 12:00:00 UTC** (= 17:30 IST). Cron UTC me chalta hai (IST chahiye to
  `NscSyncCron` me `... , 5:30` timezone support karna padega — abhi UTC).
- WFM abhi **sirf 1 row** de raha hai, isliye table me 1 hi record (naye NSC aane par 12-ghante job add karegi).

### D. BAaki / PENDING (is deploy se alag, user ke decide karne par)
- Purana failed Hangfire job **#152248** retries page pe `Scheduled` pada hai (purana connection error) —
  agle retry pe naye URL se chalega, ya dashboard se **Delete** kar do (koi asar nahi).
- `SmartMeterAdmin.Services/Store/StoreService.cs:146` — `GetMeterReplacementDataDynamicAsync` me
  `https://hesapi.mizopower.com:6011/api/wfm/getnsc/accountId` **abhi bhi hardcoded** hai
  (caller: `StoreController.cs:200`). Prod pe yahi network error dega — chaho to `localhost:6005` karo.
- URL abhi bhi code me hardcoded hai (appsettings me shift karna optional pending) — local dev machine pe
  `localhost:6005` nahi hota, isliye **local pe NSC sync test nahi hoga** (prod pe hi verify karna).

## ============================================================ SESSION 25-Nov: ADMIN USERS + SUPERADMIN PASSWORD RESET + NSC ROW "INSTALLED" MARK (LOCAL DONE, PROD RUN USER KAREGA) ============================================================

USER REQUIREMENT: (1) 5 admin users banao + Superadmin ka password reset, SQL ke saath; (2) meter `MZ1038512`
jo `ConsumerNewMeterDetails` me pehle se install hai, uski `NewServiceConnectionRequest` row bhi INSTALLED
kar do + SQL do; (3) batao ye automatic hota hai ya nahi (pehle user ne manually kiya tha).

### A. FILE 1 - `ADMIN_USERS_CREATE_SQL_NOTES.sql` (repo root, IDEMPOTENT)
- Superadmin (UserName='Superadmin') ka password reset -> `P@ssword4321` (sirf password/active/access, role as-is).
- 5 Admin users upsert (`Roletype='Admin'`, `Access=1`, `IsActive=1`, `IsDelete=0`):
  * saurabhsati@satnamglobal.in  / SaurabhSati@123
  * harshpathak@satnamglobal.in  / HarshPathak@584
  * yashpathak@satnamglobal.in   / YashPathak@123   (FullName 'Yash Pathak', local UserID 621)
  * msbhardwaj510@gmail.com      / MSBhardwaj@874
  * sushil.kumar@satnamglobal.in / Sushil@1986
- Password `varbinary` hex values app ke `CryptoUtility` (TripleDES CBC, key = bytes 1..24, IV = 65,110,68,26,69,178,200,219, PKCS7) se banayi gayi hain -> local par purane hashes decrypt karke method verify kiya.
- `@SetRole` toggle (default 1): **DHYAN DO** - local pe saurabhsati/harshpathak/msbhardwaj pehle se Superadmin the; script `@SetRole=1` se unhe Admin bana degi. Superadmin hi rakhna ho to `@SetRole=0` kar do (sirf password/access set hoga).
- File me verify + rollback sections bhi hain.
- LOCAL VERIFY (API `POST /api/Account/Login`, `DeviceType:"web"`): Superadmin/P@ssword4321, sushil.kumar@satnamglobal.in/Sushil@1986 (naya UserID 620), harshpathak/HarshPathak@584, yashpathak@satnamglobal.in/YashPathak@123 (naya UserID 621, role Admin, access 1) - sab `Login Successfully`.
- Yash Pathak baad me add hua (user request) - script dobara chalane par idempotent hai: purane users ka sirf password/active/access refresh hota hai, duplicate insert nahi hota.

### B. FILE 2 - `NSC_MARK_INSTALLED_SQL_NOTES.sql` (repo root, IDEMPOTENT)
- `@NewMeterSrNo = 'MZ1038512'`. Matching: `ConsumerNewMeterDetails.ConsumerId = NewServiceConnectionRequest.AccountId`.
- Set karta hai: `MiStatus='INSTALLED'`, `InstalledMeterSrNo = NewSmartMeterSrNo`, `InstalledAt = DateOfInstallation`,
  `InstalledBy = UserID`, `InstallRemarks = 'Manually marked INSTALLED from ConsumerNewMeterDetails'`.
- Structure: dry-run SELECT -> transaction UPDATE (join) -> `RowsUpdated` -> verify -> rollback block.
- `SET QUOTED_IDENTIFIER ON / ANSI_NULLS ON` file me zaroori hain (DB me indexed view hai; warna sqlcmd pe `Msg 1934`).
- LOCAL RESULT: pehla run `RowsUpdated = 1` (MiStatus INSTALLED, InstalledMeterSrNo MZ1038512, InstalledAt 2026-11-17, InstalledBy 612); doosra run `RowsUpdated = 0` (idempotent).

### C. IMPORTANT FACT - NSC AUTO UPDATE **NAHI** HOTA
- Recurring Hangfire `NSC-SyncFromWfm` sirf WFM se data UPSERT karta hai (`SAVE_NEW_SERVICE_CONNECTION_FROM_WFM` MERGE) - `MiStatus`/`Installed*` ko **kabhi touch nahi karta** (design: sync status overwrite nahi karega).
- `MiStatus='INSTALLED'` sirf `SAVE_NEW_SERVICE_CONNECTION_INSTALL` (install API/UI) set karta hai, ya fail hone par `FAILED`.
- Matlab: meter kisi aur flow se install ho jaye (jaise yahan `ConsumerNewMeterDetails` me pehle se tha) to NSC row PENDING hi rehti hai - usko mark karna manual (upar wali script) ya install API se hi hoga.
- Future option (abhi implement NAHI): sync ke baad auto-heal - jis AccountId ka meter `ConsumerNewMeterDetails` me mil jaye uski row auto-INSTALLED kar dena.

### D. PROD RUN ORDER (user khud chalayega)
1. `ADMIN_USERS_CREATE_SQL_NOTES.sql` (pehle `@SetRole` decide karo) -> 2. users se login test (SQL ke baad purana JWT/localStorage invalid - dobara login) -> 3. `NSC_MARK_INSTALLED_SQL_NOTES.sql` (meter serial verify karo) -> 4. verify query.
- Koi build/deploy/restart nahi chahiye - dono pure SQL hain.

### E. SIDEBAR ISSUE - Admin login pe kam menu dikhta hai (ROOT CAUSE + 2 OPTIONS)
- User complaint: `sushil.kumar@satnamglobal.in` se login kiya to sidebar me Superadmin ke muqable kam items.
- ROOT CAUSE (UI code, `localhost:4200` ke served `main.js` se verify kiya): sidebar aur route guard role **string** se menu chunte hain -
  `RoleEnum.Superadmin -> superadminMenu` (63 items), `RoleEnum.Admin -> adminMenu` (60 items). Koi DB permission table use NAHI hota
  (`Permissions` table DB me hai par backend me kahin use nahi hoti - empty hai).
- Admin ke paas jo NAHI hai (Superadmin me hai):
  * User Management -> **Admin User List** (`/user/adminuser`)
  * MDM/UBS -> Tamper Alert, Meter Network Received, Meter Network Replacement (NSC SIM), **NSC** (`/manage-meter/new-service-connection`),
    Master Success Data, Master Error Data, WFM PUSH Data, Meters Replacements
  * Meter Info -> Meter Summery (`/user/metersummery`); Data Management -> Change Entity (`/master/dataupload`);
    Update Data -> Consumer Survey Update (`/meter/surveyupdate`)
- DOOSRA (alag) issue: dbo.GET_USER_ID sirf 'Superadmin'/'SurveyInspect' ko full data-scope deta hai - Admin ko 0 rows/counts.
  Fix ready tha par file delete ho gayi: `ADMIN_FULL_ACCESS_SQL_NOTES.sql` (CREATE OR ALTER GET_USER_ID, Admin bhi full scope).
- OPTION A (recommended, DB-only, INSTANT, koi deploy nahi): `ADMIN_USERS_CREATE_SQL_NOTES.sql` me
  `DECLARE @AdminRole varchar(20) = 'Admin'` -> `'Superadmin'` kar do. Isse sidebar + data-scope dono ek saath theek
  (Superadmin bypass pehle se DONO jagah hai). Trade-off: ye users asli Superadmin ban jayenge (Admin User List, user create/reset sab).
- OPTION B (Admin role hi rahe, sirf menu badhe): UI me `src/app/Shared/layout/menu.ts` ka `adminMenu` ko `superadminMenu` jaisa
  kar dena -> UI rebuild + prod dist copy. Par data-scope ke liye tab `ADMIN_FULL_ACCESS_SQL_NOTES.sql` (GET_USER_ID) alag se chalana padega.
- LOCAL TEST (25-Nov): sushil.kumar ka Roletype `Superadmin` karke login -> API response `"role":"Superadmin"` (yani UI superadminMenu render karega).
  Local DB me sushil abhi Superadmin chhoda gaya hai taaki user refresh karke sidebar verify kar sake - wapas karna ho to script `@AdminRole='Admin'` se dobara chala do.

### F. FUTURE ADMIN ADD - `ADMIN_USER_ADD.ps1` (naya user add karne ka proper way)
- `ADMIN_USERS_CREATE_SQL_NOTES.sql` fixed list hai (ek baar ke users). Naye admin ke liye repo root ka `ADMIN_USER_ADD.ps1` use karo -
  bas 3 value do: `-UserName`, `-Password`, `-Role` (Admin|Superadmin). FullName/Email optional (khaali chhodo to UserName se auto).
- Script andar se: (1) `CryptoUtility` jaisa TripleDES (CBC/PKCS7, key 1..24, IV 65,110,68,26,69,178,200,219) se password hex banata hai,
  (2) idempotent SQL banata hai - user mile to UPDATE (password/role/email/access/active), na mile to INSERT,
  (3) SQL console par print karta hai (SSMS me paste), (4) `-Execute` lagao to seedha DB par chala deta hai + verify row dikhata hai,
  (5) `-OutFile x.sql` se SQL file save.
- Prod: `powershell -ExecutionPolicy Bypass -File ADMIN_USER_ADD.ps1 -UserName 'x@y.in' -Password 'Pass@123' -Role Admin` -> printed SQL prod DB par run.
- Local apply: same command + `-Execute -SqlUser sushil -SqlPassword 'Sushil@123'` (`-SqlUser` na do to Windows Auth).
- VERIFIED (25-Nov, local): `P@ssword4321` ka hex `0xB9D70A20403C8B8A368C2B588FE77AFC` nikla (known value se match);
  test user `buffy.testadmin@satnamglobal.in` pehle INSERT (UserID 623, role Superadmin) phir UPDATE (role Admin, same pwd hex) hua;
  usi plain password se `POST /api/Account/Login` -> `Login Successfully, role=Admin`. Test row delete kar diya gaya.
- Dhyan: Role change hone par purana JWT/localStorage invalid hai - user ko dobara login karna hoga.

### G. GIT
- Is session ka commit: NSC feature code (`Program.cs` DI + Hangfire recurring, `appsettings.json` `NscSyncCron`, naye `NewServiceConnection` service/viewmodel/controller), nayi SQL notes files, deploy notes aur ye handoff notes.
- Source nahi hain isliye commit me nahi: `new service connection/*.xlsx` (user ke sample data, untracked) aur `SmartMeterAdmin/wwwroot/NewServiceConnection/*.jpeg` (test uploads, `.gitignore` me add kiye). `*.binlog` bhi ab ignore hai.

