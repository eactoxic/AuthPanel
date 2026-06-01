# UserPanel

ASP.NET Core MVC application with user authentication and authorization.

## How to run

1. Start the SQL Server Docker container (port 1433)
2. Navigate to the project folder: `cd UserPanel`
3. Run: `dotnet run`
4. Open browser: `http://localhost:5104`

## Test users

**Admin user** (seeded automatically on startup):
- Email: `admin@test.com`
- Password: `Admin123!`

To create a normal user, go to `/Account/Register`.

## Where password hashing is

`Services/UserService.cs` - `RegisterAsync` method uses `BCrypt.Net.BCrypt.HashPassword()`, `LoginAsync` uses `BCrypt.Net.BCrypt.Verify()`.

## Where authentication is configured

`Program.cs` - `builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)`.

## Protected actions

- `[Authorize]` on `DashboardController` - requires login
- `[Authorize(Roles = "Admin")]` on `AdminController` - requires Admin role

## Questions

**Why not store passwords as plain text?**
If the database is leaked, all user passwords are exposed immediately.

**Why is SHA-256 not good for passwords?**
It is too fast. Attackers can try billions of hashes per second. BCrypt is slow by design.

**Why do we use salt?**
Salt makes every hash unique even if two users have the same password. Prevents rainbow table attacks.

**Salt vs pepper?**
Salt is stored in the database next to the hash. Pepper is a secret value stored outside the database (config/env). BCrypt handles salt automatically.

**Authentication vs authorization?**
Authentication = who are you (login). Authorization = what are you allowed to do (roles, permissions).

**Why is hiding a link not enough?**
The URL still works if someone types it directly. Real protection must be on the server side with `[Authorize]`.

**Why not say "user not found"?**
It tells attackers which emails exist in the system. Always show a generic message.
