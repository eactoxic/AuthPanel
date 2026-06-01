#!/bin/bash
set -e

echo "=== UserPanel Setup ==="

# ── 1. global.json ──────────────────────────────────────────────
cat > global.json << 'EOF'
{
  "sdk": {
    "version": "10.0.201",
    "rollForward": "latestMinor"
  }
}
EOF
echo "[1/10] global.json guncellendi"

# ── 2. NuGet packages ───────────────────────────────────────────
dotnet add package Microsoft.EntityFrameworkCore.SqlServer --version 9.0.0
dotnet add package Microsoft.EntityFrameworkCore.Tools --version 9.0.0
dotnet add package BCrypt.Net-Next
echo "[2/10] NuGet paketleri eklendi"

# ── 3. Klasorler ────────────────────────────────────────────────
mkdir -p Models Data DTOs Services
mkdir -p Views/Account Views/Dashboard Views/Admin
echo "[3/10] Klasorler olusturuldu"

# ── 4. Models ───────────────────────────────────────────────────
cat > Models/AppUser.cs << 'EOF'
namespace UserPanel.Models;

public class AppUser
{
    public int Id { get; set; }
    public string Email { get; set; } = null!;
    public string PasswordHash { get; set; } = null!;
    public string Role { get; set; } = "User";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public ICollection<UserNote> Notes { get; set; } = new List<UserNote>();
}
EOF

cat > Models/UserNote.cs << 'EOF'
namespace UserPanel.Models;

public class UserNote
{
    public int Id { get; set; }
    public int AppUserId { get; set; }
    public string Title { get; set; } = null!;
    public string Content { get; set; } = null!;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public AppUser AppUser { get; set; } = null!;
}
EOF
echo "[4/10] Models olusturuldu"

# ── 5. Data ─────────────────────────────────────────────────────
cat > Data/AppDbContext.cs << 'EOF'
using Microsoft.EntityFrameworkCore;
using UserPanel.Models;

namespace UserPanel.Data;

public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) { }

    public DbSet<AppUser> AppUsers { get; set; }
    public DbSet<UserNote> UserNotes { get; set; }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<UserNote>()
            .HasOne(n => n.AppUser)
            .WithMany(u => u.Notes)
            .HasForeignKey(n => n.AppUserId);
    }
}
EOF
echo "[5/10] DbContext olusturuldu"

# ── 6. DTOs ─────────────────────────────────────────────────────
cat > DTOs/RegisterDto.cs << 'EOF'
using System.ComponentModel.DataAnnotations;

namespace UserPanel.DTOs;

public class RegisterDto
{
    [Required]
    [EmailAddress]
    public string Email { get; set; } = null!;

    [Required]
    [MinLength(8, ErrorMessage = "Password must be at least 8 characters.")]
    public string Password { get; set; } = null!;
}
EOF

cat > DTOs/LoginDto.cs << 'EOF'
using System.ComponentModel.DataAnnotations;

namespace UserPanel.DTOs;

public class LoginDto
{
    [Required]
    [EmailAddress]
    public string Email { get; set; } = null!;

    [Required]
    public string Password { get; set; } = null!;
}
EOF

cat > DTOs/AddNoteDto.cs << 'EOF'
using System.ComponentModel.DataAnnotations;

namespace UserPanel.DTOs;

public class AddNoteDto
{
    [Required]
    public string Title { get; set; } = null!;

    [Required]
    public string Content { get; set; } = null!;
}
EOF
echo "[6/10] DTOs olusturuldu"

# ── 7. Services ─────────────────────────────────────────────────
cat > Services/IUserService.cs << 'EOF'
using UserPanel.DTOs;
using UserPanel.Models;

namespace UserPanel.Services;

public interface IUserService
{
    Task<AppUser?> RegisterAsync(RegisterDto dto);
    Task<AppUser?> LoginAsync(LoginDto dto);
    Task<List<UserNote>> GetNotesAsync(int userId);
    Task AddNoteAsync(int userId, AddNoteDto dto);
}
EOF

cat > Services/UserService.cs << 'EOF'
using Microsoft.EntityFrameworkCore;
using UserPanel.Data;
using UserPanel.DTOs;
using UserPanel.Models;

namespace UserPanel.Services;

public class UserService : IUserService
{
    private readonly AppDbContext _context;

    public UserService(AppDbContext context)
    {
        _context = context;
    }

    public async Task<AppUser?> RegisterAsync(RegisterDto dto)
    {
        var exists = await _context.AppUsers.AnyAsync(u => u.Email == dto.Email);
        if (exists) return null;

        var user = new AppUser
        {
            Email = dto.Email,
            PasswordHash = BCrypt.Net.BCrypt.HashPassword(dto.Password),
            Role = "User",
            CreatedAt = DateTime.UtcNow
        };

        _context.AppUsers.Add(user);
        await _context.SaveChangesAsync();
        return user;
    }

    public async Task<AppUser?> LoginAsync(LoginDto dto)
    {
        var user = await _context.AppUsers
            .FirstOrDefaultAsync(u => u.Email == dto.Email);
        if (user == null) return null;

        return BCrypt.Net.BCrypt.Verify(dto.Password, user.PasswordHash) ? user : null;
    }

    public async Task<List<UserNote>> GetNotesAsync(int userId)
    {
        return await _context.UserNotes
            .Where(n => n.AppUserId == userId)
            .OrderByDescending(n => n.CreatedAt)
            .ToListAsync();
    }

    public async Task AddNoteAsync(int userId, AddNoteDto dto)
    {
        _context.UserNotes.Add(new UserNote
        {
            AppUserId = userId,
            Title = dto.Title,
            Content = dto.Content,
            CreatedAt = DateTime.UtcNow
        });
        await _context.SaveChangesAsync();
    }
}
EOF
echo "[7/10] Services olusturuldu"

# ── 8. Controllers ──────────────────────────────────────────────
cat > Controllers/AccountController.cs << 'EOF'
using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Mvc;
using UserPanel.DTOs;
using UserPanel.Services;

namespace UserPanel.Controllers;

public class AccountController : Controller
{
    private readonly IUserService _userService;

    public AccountController(IUserService userService)
    {
        _userService = userService;
    }

    [HttpGet]
    public IActionResult Register() => View();

    [HttpPost]
    public async Task<IActionResult> Register(RegisterDto dto)
    {
        if (!ModelState.IsValid) return View(dto);

        var user = await _userService.RegisterAsync(dto);
        if (user == null)
        {
            ModelState.AddModelError("", "This email is already registered.");
            return View(dto);
        }

        return RedirectToAction("Login");
    }

    [HttpGet]
    public IActionResult Login() => View();

    [HttpPost]
    public async Task<IActionResult> Login(LoginDto dto)
    {
        if (!ModelState.IsValid) return View(dto);

        var user = await _userService.LoginAsync(dto);
        if (user == null)
        {
            ModelState.AddModelError("", "Invalid email or password.");
            return View(dto);
        }

        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, user.Id.ToString()),
            new(ClaimTypes.Email, user.Email),
            new(ClaimTypes.Role, user.Role)
        };

        var identity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        var principal = new ClaimsPrincipal(identity);

        await HttpContext.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, principal);

        return RedirectToAction("Index", "Dashboard");
    }

    [HttpPost]
    public async Task<IActionResult> Logout()
    {
        await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
        return RedirectToAction("Login");
    }

    public IActionResult AccessDenied() => View();
}
EOF

cat > Controllers/DashboardController.cs << 'EOF'
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using UserPanel.DTOs;
using UserPanel.Services;

namespace UserPanel.Controllers;

[Authorize]
public class DashboardController : Controller
{
    private readonly IUserService _userService;

    public DashboardController(IUserService userService)
    {
        _userService = userService;
    }

    public async Task<IActionResult> Index()
    {
        var userId = int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        var notes = await _userService.GetNotesAsync(userId);
        return View(notes);
    }

    [HttpPost]
    public async Task<IActionResult> AddNote(AddNoteDto dto)
    {
        if (!ModelState.IsValid) return RedirectToAction("Index");

        var userId = int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        await _userService.AddNoteAsync(userId, dto);
        return RedirectToAction("Index");
    }
}
EOF

cat > Controllers/AdminController.cs << 'EOF'
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace UserPanel.Controllers;

[Authorize(Roles = "Admin")]
public class AdminController : Controller
{
    public IActionResult Index() => View();
}
EOF
echo "[8/10] Controllers olusturuldu"

# ── 9. Views ────────────────────────────────────────────────────
cat > Views/Account/Register.cshtml << 'EOF'
@model UserPanel.DTOs.RegisterDto
@{ ViewData["Title"] = "Register"; }

<div class="row justify-content-center mt-5">
    <div class="col-md-5">
        <h2 class="mb-4">Register</h2>
        <form asp-action="Register" method="post">
            <div asp-validation-summary="All" class="alert alert-danger"></div>
            <div class="mb-3">
                <label asp-for="Email" class="form-label"></label>
                <input asp-for="Email" class="form-control" />
                <span asp-validation-for="Email" class="text-danger small"></span>
            </div>
            <div class="mb-3">
                <label asp-for="Password" class="form-label"></label>
                <input asp-for="Password" type="password" class="form-control" />
                <span asp-validation-for="Password" class="text-danger small"></span>
            </div>
            <button type="submit" class="btn btn-primary w-100">Register</button>
            <p class="mt-3 text-center">Already have an account? <a asp-action="Login">Login</a></p>
        </form>
    </div>
</div>

@section Scripts {
    @await Html.PartialAsync("_ValidationScriptsPartial")
}
EOF

cat > Views/Account/Login.cshtml << 'EOF'
@model UserPanel.DTOs.LoginDto
@{ ViewData["Title"] = "Login"; }

<div class="row justify-content-center mt-5">
    <div class="col-md-5">
        <h2 class="mb-4">Login</h2>
        <form asp-action="Login" method="post">
            <div asp-validation-summary="All" class="alert alert-danger"></div>
            <div class="mb-3">
                <label asp-for="Email" class="form-label"></label>
                <input asp-for="Email" class="form-control" />
                <span asp-validation-for="Email" class="text-danger small"></span>
            </div>
            <div class="mb-3">
                <label asp-for="Password" class="form-label"></label>
                <input asp-for="Password" type="password" class="form-control" />
                <span asp-validation-for="Password" class="text-danger small"></span>
            </div>
            <button type="submit" class="btn btn-primary w-100">Login</button>
            <p class="mt-3 text-center">No account yet? <a asp-action="Register">Register</a></p>
        </form>
    </div>
</div>

@section Scripts {
    @await Html.PartialAsync("_ValidationScriptsPartial")
}
EOF

cat > Views/Account/AccessDenied.cshtml << 'EOF'
@{ ViewData["Title"] = "Access Denied"; }

<div class="text-center mt-5">
    <h2 class="text-danger">Access Denied</h2>
    <p>You do not have permission to view this page.</p>
    <a asp-controller="Dashboard" asp-action="Index" class="btn btn-secondary">Back to Dashboard</a>
</div>
EOF

cat > Views/Dashboard/Index.cshtml << 'EOF'
@model List<UserPanel.Models.UserNote>
@{ ViewData["Title"] = "Dashboard"; }

<h2 class="mb-4">My Dashboard</h2>

<div class="card mb-4">
    <div class="card-body">
        <h5 class="card-title">Add a Note</h5>
        <form asp-action="AddNote" method="post">
            <div class="mb-3">
                <input name="Title" placeholder="Title" class="form-control" required />
            </div>
            <div class="mb-3">
                <textarea name="Content" placeholder="Write your note..." class="form-control" rows="3" required></textarea>
            </div>
            <button type="submit" class="btn btn-success">Add Note</button>
        </form>
    </div>
</div>

<h4>My Notes</h4>
@if (!Model.Any())
{
    <p class="text-muted">No notes yet. Add one above.</p>
}
else
{
    @foreach (var note in Model)
    {
        <div class="card mb-2">
            <div class="card-body">
                <h5 class="card-title">@note.Title</h5>
                <p class="card-text">@note.Content</p>
                <small class="text-muted">@note.CreatedAt.ToString("yyyy-MM-dd HH:mm")</small>
            </div>
        </div>
    }
}
EOF

cat > Views/Admin/Index.cshtml << 'EOF'
@{ ViewData["Title"] = "Admin Panel"; }

<div class="mt-4">
    <h2 class="text-danger">Admin Panel</h2>
    <p>Welcome, Admin. This page is restricted to admin users only.</p>
    <div class="alert alert-success">
        You are authenticated as an administrator.
    </div>
</div>
EOF

cat > Views/Shared/_Layout.cshtml << 'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>@ViewData["Title"] - UserPanel</title>
    <link rel="stylesheet" href="~/lib/bootstrap/dist/css/bootstrap.min.css" />
    <link rel="stylesheet" href="~/css/site.css" asp-append-version="true" />
</head>
<body>
    <nav class="navbar navbar-expand-sm navbar-dark bg-dark">
        <div class="container">
            <a class="navbar-brand" asp-controller="Home" asp-action="Index">UserPanel</a>
            <ul class="navbar-nav me-auto">
                @if (User.Identity?.IsAuthenticated == true)
                {
                    <li class="nav-item">
                        <a class="nav-link" asp-controller="Dashboard" asp-action="Index">Dashboard</a>
                    </li>
                    if (User.IsInRole("Admin"))
                    {
                        <li class="nav-item">
                            <a class="nav-link" asp-controller="Admin" asp-action="Index">Admin</a>
                        </li>
                    }
                }
            </ul>
            <ul class="navbar-nav">
                @if (User.Identity?.IsAuthenticated == true)
                {
                    <li class="nav-item">
                        <span class="nav-link text-secondary">@User.FindFirst(System.Security.Claims.ClaimTypes.Email)?.Value</span>
                    </li>
                    <li class="nav-item">
                        <form asp-controller="Account" asp-action="Logout" method="post" style="display:inline">
                            <button type="submit" class="btn btn-link nav-link text-light">Logout</button>
                        </form>
                    </li>
                }
                else
                {
                    <li class="nav-item">
                        <a class="nav-link" asp-controller="Account" asp-action="Login">Login</a>
                    </li>
                    <li class="nav-item">
                        <a class="nav-link" asp-controller="Account" asp-action="Register">Register</a>
                    </li>
                }
            </ul>
        </div>
    </nav>

    <div class="container mt-4">
        <main role="main">
            @RenderBody()
        </main>
    </div>

    <script src="~/lib/jquery/dist/jquery.min.js"></script>
    <script src="~/lib/bootstrap/dist/js/bootstrap.bundle.min.js"></script>
    <script src="~/js/site.js" asp-append-version="true"></script>
    @await RenderSectionAsync("Scripts", required: false)
</body>
</html>
EOF
echo "[9/10] Views olusturuldu"

# ── 10. Program.cs & appsettings.json ───────────────────────────
cat > appsettings.json << 'EOF'
{
  "ConnectionStrings": {
    "DefaultConnection": "Server=localhost,1433;Database=UserPanelDb;User Id=sa;Password=YourStrong!Pass123;TrustServerCertificate=True"
  },
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Warning"
    }
  },
  "AllowedHosts": "*"
}
EOF

cat > Program.cs << 'EOF'
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.EntityFrameworkCore;
using UserPanel.Data;
using UserPanel.Models;
using UserPanel.Services;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllersWithViews();

builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseSqlServer(builder.Configuration.GetConnectionString("DefaultConnection")));

builder.Services.AddScoped<IUserService, UserService>();

builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(options =>
    {
        options.LoginPath = "/Account/Login";
        options.LogoutPath = "/Account/Logout";
        options.AccessDeniedPath = "/Account/AccessDenied";
    });

var app = builder.Build();

// Seed: Admin user olustur (yoksa)
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    db.Database.Migrate();

    if (!db.AppUsers.Any(u => u.Role == "Admin"))
    {
        db.AppUsers.Add(new AppUser
        {
            Email = "admin@test.com",
            PasswordHash = BCrypt.Net.BCrypt.HashPassword("Admin123!"),
            Role = "Admin",
            CreatedAt = DateTime.UtcNow
        });
        db.SaveChanges();
    }
}

if (!app.Environment.IsDevelopment())
    app.UseExceptionHandler("/Home/Error");

app.UseStaticFiles();
app.UseRouting();
app.UseAuthentication();
app.UseAuthorization();

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Home}/{action=Index}/{id?}");

app.Run();
EOF
echo "[10/10] Program.cs ve appsettings.json guncellendi"

# ── Migration ────────────────────────────────────────────────────
echo ""
echo "=== Migration olusturuluyor ==="
dotnet tool install --global dotnet-ef 2>/dev/null || true
export PATH="$PATH:$HOME/.dotnet/tools"
dotnet ef migrations add InitialCreate

echo ""
echo "=== SETUP TAMAMLANDI ==="
echo "Simdi: dotnet run"
