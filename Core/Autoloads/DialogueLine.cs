using Godot;

public partial class DialogueLine : GodotObject
{
    public string Speaker { get; set; } = "";
    public string Text { get; set; } = "";
    public bool IsMemory { get; set; } = false;
    public string MemoryTitle { get; set; } = "";

    public DialogueLine() { }

    public DialogueLine(string speaker, string text, bool isMemory = false, string memoryTitle = "")
    {
        Speaker = speaker;
        Text = text;
        IsMemory = isMemory;
        MemoryTitle = memoryTitle;
    }
}
