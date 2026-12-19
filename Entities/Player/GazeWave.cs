using Godot;

/// Onda visual y sonora de la Mirada de piedra. Se borra sola.
public partial class GazeWave : Node2D
{
    public float MaxRadius { get; set; } = 230.0f;
    private const float Duration = 0.45f;
    private float _time = 0.0f;

    public override void _Ready()
    {
        ZIndex = 6;
        var sound = new AudioStreamPlayer { Stream = GD.Load<AudioStream>("res://Assets/Audio/mirada.wav"), VolumeDb = -6.0f };
        AddChild(sound);
        sound.Finished += QueueFree;
        sound.Play();
    }

    public override void _Process(double delta)
    {
        _time += (float)delta;
        QueueRedraw();
    }

    public override void _Draw()
    {
        float t = _time / Duration;
        if (t >= 1.0f) return;
        var color = new Color(0.7f, 1.0f, 0.8f, 1.0f - t);
        DrawArc(Vector2.Zero, MaxRadius * t, 0, Mathf.Tau, 64, color, 3.0f);
        DrawCircle(Vector2.Zero, MaxRadius * t, new Color(color, 0.15f * (1.0f - t)));
    }
}
