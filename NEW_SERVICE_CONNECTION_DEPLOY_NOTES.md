# New Service Connection - Deploy Notes (DB + API + UI)

Sab kuch **local** par bana aur test hua hai. Neeche server deploy ke steps hain.

---

## 1. DB (server par ye karna hai)

Script file: `NEW_SERVICE_CONNECTION_SQL_NOTES.sql` (repo root me hai)

Script me kya hai:
- `[1]` table `dbo.NewServiceConnectionRequest` (WFM 29 columns + MiStatus/Installed* /RawJson)
- `[2]` proc `dbo.SAVE_NEW_SERVICE_CONNECTION_FROM_WFM` (WFM JSON -> table upsert)
- `[3]` proc `dbo.SAVE_NEW_SERVICE_CONNECTION_INSTALL` (install -> 6 tables, ek transaction)
- `[4]` verification queries (comment me hain, copy karke chala sakte ho)
- `[5]` rollback (appendix, comment me)

Run karne ka tarika (SSMS me poora file open karke Execute, ya command se):

```
sqlcmd -S <server> -d StoreDB -U <user> -P <password> -C -I -b -i NEW_SERVICE_CONNECTION_SQL_NOTES.sql
```

**`-I` zaroori hai** (`QUOTED_IDENTIFIER ON`). SSMS me by default ON hi hota hai, to wahan `-I` ki zarurat nahi.

Script idempotent hai: table/procs pehle se ho to dobara chalane par error nahi dega (proc `CREATE OR ALTER`).

Deploy ke baad verification (server par):

```sql
SELECT COUNT(*) FROM dbo.NewServiceConnectionRequest;
SELECT MiStatus, COUNT(*) FROM dbo.NewServiceConnectionRequest GROUP BY MiStatus;
SELECT TOP 20 AccountId, RequestId, ConsumerName, Zone, CircleWise, Division,
       Subdivision, MiStatus, InstalledMeterSrNo, InstalledAt, InstallRemarks
FROM dbo.NewServiceConnectionRequest ORDER BY Id DESC;
```

Note:
- Purane procs `SaveSurveyDetails` / `SaveConsumerNewMeterDetails` **touch nahi kiye gaye**. Wrapper proc unhe hi call karta hai.
- `MiStatus` values: `PENDING` (default) / `INSTALLED` / `FAILED`. Sync kabhi `MiStatus` aur `Installed*` ko overwrite nahi karta.

---

## 2. API (build karke deploy)

Nayi files (local API repo me):
- `SmartMeterAdmin.ViewModel/NewServiceConnection/NewServiceConnectionModels.cs`
- `SmartMeterAdmin.Services/NewServiceConnection/INewServiceConnection.cs`
- `SmartMeterAdmin.Services/NewServiceConnection/NewServiceConnectionService.cs`
- `SmartMeterAdmin/Controllers/NewServiceConnectionController.cs`
- `SmartMeterAdmin/Program.cs` (2 line: using + `AddHttpClient<INewServiceConnection, NewServiceConnectionService>()`)
- `NEW_SERVICE_CONNECTION_SQL_NOTES.sql`

23-Nov me inme se 2 files change hue (deploy me ye bhi include hain):
- `SmartMeterAdmin.ViewModel/NewServiceConnection/NewServiceConnectionModels.cs` (+`InitialNetMeterExportReadingKVAH`)
- `SmartMeterAdmin.Services/NewServiceConnection/NewServiceConnectionService.cs` (+`@InitialNetMeterExportReadingKVAH` param)

Build: `dotnet build SmartMeterAdmin/SmartMeterAdmin.csproj` → 0 errors. Controller me change nahi.

Endpoints (`[Authorize]` JWT, prefix `api/NewServiceConnection`):

| Method | Route | Kaam |
|---|---|---|
| POST | `/api/NewServiceConnection/Sync` | WFM se data laakar table me upsert |
| GET | `/api/NewServiceConnection/List?search=&status=` | table ki list |
| GET | `/api/NewServiceConnection/MeterDetails?meterSrNo=` | ProductionMeter detail + contractor assignment check |
| POST (multipart/form-data) | `/api/NewServiceConnection/Install` | meter install -> 6 tables |

Build + publish:

```
dotnet publish SmartMeterAdmin/SmartMeterAdmin.csproj -c Release -o ./publish_nsc
```

`publish_nsc` ka content server par deploy karo (jaise baaki API deploy karte ho), IIS app pool restart kar do.
`appsettings.json` me sirf ek naya key chahiye: root me `"NscSyncCron": "0 */12 * * *"` (na ho to code ka same
default chal jaata hai). WFM URL + Basic auth code me hardcoded hai (existing `StoreService` pattern ke jaise):
`NewServiceConnectionService.cs` line 22 `WfmUrl` / line 23 `WfmBasicAuth`.

**24-Nov-2026 (PROD VERIFIED) — auto sync + URL fix:**
- **Automatic sync** Hangfire se: recurring job **`NSC-SyncFromWfm`**, cron `0 */12 * * *` UTC (= 05:30 aur 17:30 IST)
  + app start pe ek immediate run (`BackgroundJob.Enqueue`). `Program.cs` me `app.Run()` se pehle register hota hai.
  Dashboard: `https://wfmapi.mizopower.com/smartmeter/job-dashboard` (Superadmin / P@ssword123).
- **URL:** prod IIS se `hesapi.mizopower.com:6011` reachable nahi tha (Hangfire error: "A connection attempt failed..."),
  isliye `WfmUrl` ab **`http://localhost:6005/api/wfm/getMeterReplacementData`** hai. Prod server pe WFM 6005 par milta hai
  (user ne Postman se verify kiya). Local dev machine pe 6005 nahi hota — local pe sync test nahi hoga.
- **Koi SQL change nahi.** DB me wahi `SAVE_NEW_SERVICE_CONNECTION_FROM_WFM` MERGE proc; `MiStatus`/installed fields safe.
- Prod verify: `POST Sync` -> 200 `"0 new, 1 updated"`, `GET List` -> 200 with 1 row (Request `619307` / Account `1000358808`).
- PENDING: `StoreService.cs:146` (`getnsc/accountId`) me purana `6011` URL abhi bhi hai (alag endpoint, `StoreController.cs:200`).

Install request ke fields (form-data, sab optional except AccountId + NewMeterSrNo):
`AccountId, NewMeterSrNo, InstallDate, InitialReadingKwh, InitialReadingKvah, TarrifName, SanctionLoad, ConsumerMobileNo, IdentityType, AadharNo, ConsumerRelativeName, MeterMake, MeterLocation, MeterBoxStatus, MeterStatus, MeterSealStatus, MeterBoxSealNo, MeterTerminalSealNo, MeterReading, MeterMode, BookNoOrSlipNo, CtRatio, InitialNetMeterImportReading, InitialNetMeterExportReading, NetMeterImportReading, NetMeterExportReading, Zone, CircleWise, Division, Subdivision, Substation, DTFeeder, DTName, Latitude, Longitude, NewMeterPhoto (file), MeterPhotoWithConsumer (file)`

Note: `MeterLocation` aur `BookNoOrSlipNo` backend me supported hain lekin UI par nahi dikhaye jaate (optional, khaali chale jaate hain). `Latitude`/`Longitude` UI par user bhar sakta hai aur WFM value ko override karte hain.

`Zone ... DTName` UI ke hierarchy dropdowns se aate hain. Ye WFM value ko override karte hain (proc me `@Form*` params); khaali chhodne par WFM/`NewServiceConnectionRequest` ki value hi use hoti hai.

**Proc change:** `SAVE_NEW_SERVICE_CONNECTION_INSTALL` me 9 naye optional params (`@FormZone, @FormCircleWise, @FormDivision, @FormSubdivision, @FormSubstation, @FormDTFeeder, @FormDTName, @FormLatitude, @FormLongitude`) add hue hain. Server par `NEW_SERVICE_CONNECTION_SQL_NOTES.sql` dobara run karna zaroori hai (proc `CREATE OR ALTER` hai, safe hai).

**23-Nov updates (production me bhi yahi file dobara run karna — poora file, idempotent):**
- Wrapper proc me naya optional param `@InitialNetMeterExportReadingKVAH varchar(250) = NULL` — install ke baad `ConsumerNewMeterDetails.InitialNetMeterExportReadingKVAH` me **export ki KVAH value** update hoti hai (purana `SaveConsumerNewMeterDetails` proc is param ko support nahi karta, isliye wrapper alag se UPDATE karta hai — purana proc untouched).
- **Survey tables me meter ki koi detail nahi jati** (new connection me old meter hota hi nahi): `SurveyRecivedMeter.MeterNo/CorrectMeterNo/MeterType = NULL` aur `SaveSurveyDetails` ko `@MeterNo = NULL, @CorrectMeterNo = NULL, @MeterType = NULL` — yani `ConsumerSurveyMeter.MeterNo` aur `MeterType` dono blank. `ConsumerNewMeterDetails.ExistingReturnMeter` pehle se NULL hai. Naya meter sirf `ConsumerNewMeterDetails.NewSmartMeterSrNo` (aur NSC row ke `InstalledMeterSrNo`) me save hota hai.
- Purane procs me ek line bhi change nahi. `@MeterType` expression ko pre-compute kiya gaya (T-SQL EXEC param list me expression allowed nahi hota) — ye fix bhi isi file me hai.
- **USER TEST ME ERROR MILA** (23-Nov): `SaveSurveyDetails expects parameter '@MeterSealStatus'` — wrapper ke EXEC me `@MeterSealStatus = @MeterSealStatus` missing tha. Add kar diya gaya. Iske bina install hamesha fail hota tha. File dobara run karna zaroori hai (prod me bhi yahi package chalana). Purane proc me change nahi.

Photos `wwwroot/NewServiceConnection` folder me jaati hain.

Install par jo hota hai (ek transaction):
1. `SurveyRecivedData` / `SurveyRecivedConsumer` / `SurveyRecivedMeter` insert (row pehle se ho to skip)
2. `EXEC dbo.SaveSurveyDetails` (ConsumerSurvey + ConsumerSurveyMeter)
3. `ConsumerSurvey.DateOfSurvey` = installation date
4. `EXEC dbo.SaveConsumerNewMeterDetails` (`IsReplacementMeter = 4`, old meter fields NULL, `OldMeterStatusAtInstallation = 'New Connection'`)
5. `NewServiceConnectionRequest.MiStatus = INSTALLED`

Meter validation: `ProductionMeter` me meter milega tabhi install hoga, warna `PLEASE ENTER VALID METER NO.`

Contractor/surveyor ke liye meter usi ko assigned hona chahiye (warna `PLEASE ENTER VALID METER NO. (assigned to <name>)`). **Superadmin/Admin** kisi bhi contractor ka meter install kar sakte hain — controller (`MeterDetails`) aur wrapper proc (`@SaveUserId` = meter ka contractor id) dono jagah bypass hota hai. Purane proc `SaveConsumerNewMeterDetails` ko touch nahi kiya gaya.

---

## 3. UI (StoreUI)

Path: `D:\WFM software\StoreUI`

Files:
- naya: `src/src/app/Service/new-service-connection.service.ts`
- modified: `src/src/app/Views/MDM/new-consumer-connection/new-consumer-connection.component.ts`
- modified: `src/src/app/Views/MDM/new-consumer-connection/new-consumer-connection.component.html`

Page route pehle se hai: `/manage-meter/new-service-connection` (menu entry bhi pehle se hai).

Page par kya hai:
- **Sync WFM** button -> WFM se data laakar `NewServiceConnectionRequest` me daalta hai
- Status filter (All/Pending/Installed/Failed) + search (Account ID / Request ID / Name / Meter)
- Table me `Status` aur `Installed Meter` column
- Row select karne par neeche **Install form** khulta hai (meter no, install date, tariff, sanction load, readings, seals, photos) -> **Install Meter** button
- **Hierarchy dropdowns** (existing master APIs se: `GetZoneList`, `GetAllCircle`, `GetAllDivision`, `GetAllSubdivision`, `GetAllSubstation`, `GetAllFeeder`, `GetAllDT`): Zone, Circle, Division, Subdivision, Substation, DT Feeder, DT. Har level apne parent se filter hota hai; **DT select karte hi Zone se Feeder tak sab auto-fill** ho jata hai. Latitude/Longitude user bhar sakta hai (WFM value prefill hoti hai, user badal sakta hai), District/Substation Code/Replacement Code readonly rehte hain (WFM se).
- **Meter No** field par Tab/blur -> `ProductionMeter` se detail (type, make, mode, SIM, seals, store) aa jati hai aur form me auto-fill hoti hai. Meter logged-in contractor ko assigned na ho to `PLEASE ENTER VALID METER NO.`

23-Nov UI updates:
- Grid me **row checkbox click** karte hi Install form **modal popup** me khulta hai (pehle neeche inline tha). Close button ya checkbox uncheck se popup band hota hai; INSTALLED row select karne par warning aati hai.
- Form me naya field **"Net Export Reading (KVAH)"** (`initialNetMeterExportReadingKVAH`) — Net Import/Export KWH ke saath.

Local environment already local API par set hai:
`src/src/environments/environment.ts` -> `apiUrl: 'https://localhost:60592/api'`

Local chalane ke liye:
```
cd "D:\WFM software\StoreUI"
set NODE_OPTIONS=--openssl-legacy-provider
npx ng serve
```
(Node 22 ke saath purana Angular 11 hai, isliye `--openssl-legacy-provider` chahiye.)

Production build:
```
cd "D:\WFM software\StoreUI"
set NODE_OPTIONS=--openssl-legacy-provider
npx ng build --configuration production
```
`environment.prod.ts` me `apiUrl: 'https://wfmapi.mizopower.com/api'` already set hai. Build output `dist/` ka content server par deploy karo.

---

## 4. Local par kya test hua (server par bhi same flow)

- WFM API call: 200 OK, 1 row, 29 columns
- `Sync` endpoint: row `PENDING` ke saath insert hui; dobara sync -> update (duplicate nahi)
- `Install` endpoint (multipart, real `ProductionMeter` MZ0000061): success
  - 6 tables me 1-1 row bani: `SurveyRecivedData`, `SurveyRecivedConsumer`, `SurveyRecivedMeter`, `ConsumerSurvey`, `ConsumerSurveyMeter`, `ConsumerNewMeterDetails`
  - `ConsumerSurvey.DateOfSurvey` = install date
  - `ConsumerNewMeterDetails.IsReplacementMeter = 4`, `OldMeterStatusAtInstallation = 'New Connection'`
  - `MiStatus = INSTALLED`, `InstalledMeterSrNo` set
  - dobara install -> `ALREADY INSTALLED`
- API build: 0 errors. UI build: successful (sirf purane CommonJS warnings).

Local test ke baad wo test rows **delete** kar diye gaye aur row wapas `PENDING` kar di gayi hai, taaki aap apna fresh test kar sako.

---

## 5. Aapka test checklist (server deploy ke baad)

1. DB script run -> table + 2 procs bane
2. API deploy -> Swagger me `api/NewServiceConnection` ke 4 endpoints dikhne chahiye (Sync, List, MeterDetails, Install)
3. UI: menu -> New Connection -> **Sync WFM** -> row + status PENDING dikhna chahiye
4. Row select -> install form -> valid meter no + Sanction Load -> Install
5. 6 tables me data + `ConsumerSurvey.DateOfSurvey` + `MiStatus=INSTALLED` check karo
6. Dobara install karne par `METER ALREADY INSTALLED` aana chahiye
