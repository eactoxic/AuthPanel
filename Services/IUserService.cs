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
