#!/bin/bash
set -e

mkdir -p Controllers

# Controllers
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
    public IActionResult Register()
    {
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> Register(RegisterDto dto)
    {
        if (!ModelState.IsValid)
            return View(dto);

        var user = await _userService.RegisterAsync(dto);

        if (user == null)
        {
            ModelState.AddModelError("", "An account with this email already exists.");
            return View(dto);
        }

        return RedirectToAction("Login");
    }

    [HttpGet]
    public IActionResult Login()
    {
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> Login(LoginDto dto)
    {
        if (!ModelState.IsValid)
            return View(dto);

        var user = await _userService.LoginAsync(dto);

        // dont reveal if email or password was wrong
        if (user == null)
        {
            ModelState.AddModelError("", "Invalid email or password.");
            return View(dto);
        }

        // create claims for the logged in user
        var claims = new List<Claim>
        {
            new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
            new Claim(ClaimTypes.Email, user.Email),
            new Claim(ClaimTypes.Role, user.Role)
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

    public IActionResult AccessDenied()
    {
        return View();
    }
}
EOF

cat > Controllers/DashboardController.cs << 'EOF'
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using UserPanel.DTOs;
using UserPanel.Services;

namespace UserPanel.Controllers;

// only logged in users can access this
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
        if (!ModelState.IsValid)
            return RedirectToAction("Index");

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

// only Admin role can access this controller
[Authorize(Roles = "Admin")]
public class AdminController : Controller
{
    public IActionResult Index()
    {
        return View();
    }
}
EOF
echo "[8/10] Controllers created"

# Views
mkdir -p Views/Account Views/Dashboard Views/Admin

cat > Views/Account/Register.cshtml << 'EOF'
@model UserPanel.DTOs.RegisterDto
@{ ViewData["Title"] = "Register"; }

<div class="row justify-content-center mt-5">
    <div class="col-md-5">
        <h2 class="mb-4">Create an Account</h2>
        <form asp-action="Register" method="post">
            <div asp-validation-summary="All" class="alert alert-danger"></div>
            <div class="mb-3">
                <label asp-for="Email" class="form-label">Email</label>
                <input asp-for="Email" class="form-control" placeholder="you@example.com" />
                <span asp-validation-for="Email" class="text-danger small"></span>
            </div>
            <div class="mb-3">
                <label asp-for="Password" class="form-label">Password</label>
                <input asp-for="Password" type="password" class="form-control" placeholder="Min. 8 characters" />
                <span asp-validation-for="Password" class="text-danger small"></span>
            </div>
            <button type="submit" class="btn btn-primary w-100">Register</button>
            <p class="mt-3 text-center">
                Already have an account? <a asp-action="Login">Login here</a>
            </p>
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
                <label asp-for="Email" class="form-label">Email</label>
                <input asp-for="Email" class="form-control" placeholder="you@example.com" />
                <span asp-validation-for="Email" class="text-danger small"></span>
            </div>
            <div class="mb-3">
                <label asp-for="Password" class="form-label">Password</label>
                <input asp-for="Password" type="password" class="form-control" />
                <span asp-validation-for="Password" class="text-danger small"></span>
            </div>
            <button type="submit" class="btn btn-primary w-100">Login</button>
            <p class="mt-3 text-center">
                Don't have an account? <a asp-action="Register">Register here</a>
            </p>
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
    <p>You don't have permission to view this page.</p>
    <a asp-controller="Dashboard" asp-action="Index" class="btn btn-secondary">Go to Dashboard</a>
</div>
EOF

cat > Views/Dashboard/Index.cshtml << 'EOF'
@model List<UserPanel.Models.UserNote>
@{ ViewData["Title"] = "Dashboard"; }

<h2 class="mb-4">My Dashboard</h2>

<div class="card mb-4">
    <div class="card-body">
        <h5 class="card-title">Add a New Note</h5>
        <form asp-action="AddNote" method="post">
            <div class="mb-3">
                <label class="form-label">Title</label>
                <input name="Title" class="form-control" required />
            </div>
            <div class="mb-3">
                <label class="form-label">Content</label>
                <textarea name="Content" class="form-control" rows="3" required></textarea>
            </div>
            <button type="submit" class="btn btn-success">Save Note</button>
        </form>
    </div>
</div>

<h4>My Notes</h4>

@if (Model.Count == 0)
{
    <p class="text-muted">You have no notes yet.</p>
}
else
{
    @foreach (var note in Model)
    {
        <div class="card mb-3">
            <div class="card-body">
                <h5 class="card-title">@note.Title</h5>
                <p class="card-text">@note.Content</p>
                <small class="text-muted">Created: @note.CreatedAt.ToString("yyyy-MM-dd HH:mm")</small>
            </div>
        </div>
    }
}
EOF

cat > Views/Admin/Index.cshtml << 'EOF'
@{ ViewData["Title"] = "Admin Panel"; }

<div class="mt-4">
    <h2>Admin Panel</h2>
    <p>This page is only visible to users with the Admin role.</p>
    <div class="alert alert-info">
        Logged in as: <strong>@User.FindFirst(System.Security.Claims.ClaimTypes.Email)?.Value</strong>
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
    <nav class="navbar navbar-expand-sm navbar-dark bg-dark mb-4">
        <div class="container">
            <a class="navbar-brand" asp-controller="Home" asp-action="Index">UserPanel</a>
            <ul class="navbar-nav me-auto">
                @if (User.Identity != null && User.Identity.IsAuthenticated)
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
                @if (User.Identity != null && User.Identity.IsAuthenticated)
                {
                    <li class="nav-item">
                        <span class="nav-link text-secondary">
                            @User.FindFirst(System.Security.Claims.ClaimTypes.Email)?.Value
                        </span>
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

    <div class="container">
        <main>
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
echo "[9/10] Views created"

# Program.cs and appsettings.json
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

// register db context with sql server
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseSqlServer(builder.Configuration.GetConnectionString("DefaultConnection")));

builder.Services.AddScoped<IUserService, UserService>();

// cookie authentication setup
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(options =>
    {
        options.LoginPath = "/Account/Login";
        options.LogoutPath = "/Account/Logout";
        options.AccessDeniedPath = "/Account/AccessDenied";
    });

var app = builder.Build();

// run migrations and seed admin user on startup
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    db.Database.Migrate();

    // create a test admin user if none exists
    bool adminExists = db.AppUsers.Any(u => u.Role == "Admin");
    if (!adminExists)
    {
        var adminUser = new AppUser
        {
            Email = "admin@test.com",
            PasswordHash = BCrypt.Net.BCrypt.HashPassword("Admin123!"),
            Role = "Admin",
            CreatedAt = DateTime.UtcNow
        };

        db.AppUsers.Add(adminUser);
        db.SaveChanges();
    }
}

if (!app.Environment.IsDevelopment())
    app.UseExceptionHandler("/Home/Error");

app.UseStaticFiles();
app.UseRouting();

// important: authentication must come before authorization
app.UseAuthentication();
app.UseAuthorization();

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Home}/{action=Index}/{id?}");

app.Run();
EOF
echo "[10/10] Program.cs and appsettings.json updated"

# Migration
echo ""
echo "=== Creating migration ==="
dotnet tool install --global dotnet-ef 2>/dev/null || true
export PATH="$PATH:$HOME/.dotnet/tools"
dotnet ef migrations add InitialCreate

echo ""
echo "=== DONE! Run: dotnet run ==="
