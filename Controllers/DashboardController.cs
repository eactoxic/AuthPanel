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
