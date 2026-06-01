using System.ComponentModel.DataAnnotations;

namespace UserPanel.DTOs;

public class AddNoteDto
{
    [Required]
    public string Title { get; set; } = null!;

    [Required]
    public string Content { get; set; } = null!;
}
