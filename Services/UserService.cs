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
