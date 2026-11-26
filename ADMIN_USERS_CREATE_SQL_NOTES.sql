/* =====================================================================
   ADMIN USERS CREATE / RESET  (idempotent - dobara chalane par safe)
   ---------------------------------------------------------------------
   Kya karta hai:
     1) Superadmin ka password reset -> P@ssword4321
     2) 5 Admin users banao / update karo:
          - saurabhsati@satnamglobal.in  / SaurabhSati@123
          - harshpathak@satnamglobal.in  / HarshPathak@584
          - yashpathak@satnamglobal.in   / YashPathak@123
          - msbhardwaj510@gmail.com      / MSBhardwaj@874
          - sushil.kumar@satnamglobal.in / Sushil@1986
   ---------------------------------------------------------------------
   Password column varbinary hai aur app TripleDES se decrypt karta hai
   (CryptoUtility: key = bytes 1..24, IV = 65,110,68,26,69,178,200,219,
    CBC + PKCS7). Yahan diye hex values usi method se bane hain, yani
   app in users se seedha login kar sakta hai.

   Users me Access = 1 zaroori hai (Admin ko full scope deta hai).
   Roletype: 'Admin' ya 'Superadmin' (case as-is rakho).

   >>> SIDEBAR ISSUE: UI sidebar/route-guard role STRING se menu chunta hai -
       'Superadmin' -> superadminMenu (63 items), 'Admin' -> adminMenu (60 items,
       Admin User List, NSC/Tamper/Network meter, Change Entity, Meter Summery,
       Consumer Survey Update jaise 11 items isme NAHI hain). Node.js data-scope
       (GET_USER_ID) bhi 'Admin' ko full scope nahi deta (dashboard counts 0).
       Agar in users ko Superadmin jaisa poora sidebar + poora data chahiye to
       neeche @AdminRole = 'Superadmin' kar do (DB-only, instant, koi deploy nahi).
       Admin hi rakhna ho par menu badhana ho to UI me adminMenu edit karna padega
       (src/app/Shared/layout/menu.ts) + UI build/dist copy.

   NOTE: @SetRole = 0 karo to Roletype touch nahi hoga (sirf password /
   active / access set hoga). Agar in users ko Superadmin hi rakhna hai
   to @SetRole = 0 kar dena.

   >>> FUTURE ME NAYA ADMIN ADD KARNA HO: is file me user add na karo,
       ADMIN_USER_ADD.ps1 use karo - 3 value do (UserName, Password, Role)
       aur password encryption + idempotent insert/update + verify sab
       khud ho jayega:
         powershell -ExecutionPolicy Bypass -File ADMIN_USER_ADD.ps1 `
             -UserName 'new@satnamglobal.in' -Password 'Pass@123' -Role Admin
   ===================================================================== */

SET NOCOUNT ON;

DECLARE @SetRole   bit = 1;     -- 1 = role bhi set karo, 0 = role chhodo
DECLARE @Actor     int = 3;     -- Superadmin (UpdatedBy / CreatedBy)
DECLARE @AdminRole varchar(20) = 'Admin';  -- 'Admin' (default) ya 'Superadmin' (full sidebar + full data)

/* ---------------------------------------------------------------------
   1) MASTER SUPERADMIN  (UserID 3) - sirf password reset, role as-is
   --------------------------------------------------------------------- */
UPDATE dbo.Users
   SET Password  = 0xB9D70A20403C8B8A368C2B588FE77AFC,   -- P@ssword4321
       IsActive  = 1,
       IsDelete  = 0,
       Access    = 1,
       Updated   = GETDATE(),
       UpdatedBy = @Actor
 WHERE UserName = 'Superadmin';

/* ---------------------------------------------------------------------
   2) ADMIN USERS (upsert)
   --------------------------------------------------------------------- */
DECLARE @U TABLE
(
    UserName varchar(200)    NOT NULL,
    Email    varchar(300)    NOT NULL,
    FullName varchar(250)    NOT NULL,
    Roletype varchar(200)    NOT NULL,
    Pw       varbinary(max)  NOT NULL
);

INSERT INTO @U (UserName, Email, FullName, Roletype, Pw) VALUES
 ('saurabhsati@satnamglobal.in', 'saurabhsati@satnamglobal.in', 'Saurabh Sati',
  @AdminRole, 0xF6BDF26EBAE9EC612FFDD2BDCE6BA771),   -- SaurabhSati@123
 ('harshpathak@satnamglobal.in', 'harshpathak@satnamglobal.in', 'Harsh Pathak',
  @AdminRole, 0x7778DBAD8F90BCCEC515EF0936E33CEE),   -- HarshPathak@584
 ('yashpathak@satnamglobal.in', 'yashpathak@satnamglobal.in', 'Yash Pathak',
  @AdminRole, 0x2081EB143EA9384A7D9A5C9F09420FE9),   -- YashPathak@123
 ('msbhardwaj510@gmail.com', 'msbhardwaj510@gmail.com', 'M S Bhardwaj',
  @AdminRole, 0x2AA9D0F74F60BC9690626839DD5E69C5),   -- MSBhardwaj@874
 ('sushil.kumar@satnamglobal.in', 'sushil.kumar@satnamglobal.in', 'Sushil Kumar',
  @AdminRole, 0x63783DC53B444C12BBA75B4717566FD0);   -- Sushil@1986

/* --- existing rows: password / active / access update --- */
UPDATE u
   SET u.Password  = s.Pw,
       u.IsActive  = 1,
       u.IsDelete  = 0,
       u.Access    = 1,
       u.Roletype  = CASE WHEN @SetRole = 1 THEN s.Roletype ELSE u.Roletype END,
       u.FullName  = CASE WHEN ISNULL(LTRIM(RTRIM(u.FullName)), '') = '' THEN s.FullName ELSE u.FullName END,
       u.Updated   = GETDATE(),
       u.UpdatedBy = @Actor
  FROM dbo.Users u
  JOIN @U s ON s.UserName = u.UserName;

/* --- new rows: insert --- */
INSERT INTO dbo.Users
    (UserName, Email, FullName, Password, Roletype, Access,
     IsActive, IsDelete, IsSuspended, Created, CreatedBy)
SELECT s.UserName, s.Email, s.FullName, s.Pw, s.Roletype, 1,
       1, 0, 0, GETDATE(), @Actor
  FROM @U s
 WHERE NOT EXISTS (SELECT 1 FROM dbo.Users u WHERE u.UserName = s.UserName);

/* ---------------------------------------------------------------------
   3) VERIFY  (password plain text nahi dikhega, bas set hona check hoga)
   --------------------------------------------------------------------- */
SELECT UserID, UserName, Email, Roletype, Access, IsActive, IsDelete,
       CONVERT(varchar(64), Password, 2) AS PasswordHex,
       DATEDIFF(SECOND, ISNULL(Updated, Created), GETDATE()) AS AgeSeconds
  FROM dbo.Users
 WHERE UserName IN ('Superadmin', 'saurabhsati@satnamglobal.in',
                    'harshpathak@satnamglobal.in', 'yashpathak@satnamglobal.in',
                    'msbhardwaj510@gmail.com',
                    'sushil.kumar@satnamglobal.in')
 ORDER BY UserID;
GO

/* =====================================================================
   ROLLBACK (zarurat pade to) - sirf role wapas Superadmin karna ho:
   UPDATE dbo.Users SET Roletype = 'Superadmin'
    WHERE UserName IN ('saurabhsati@satnamglobal.in','harshpathak@satnamglobal.in',
                       'yashpathak@satnamglobal.in','msbhardwaj510@gmail.com',
                       'sushil.kumar@satnamglobal.in');
   ===================================================================== */
