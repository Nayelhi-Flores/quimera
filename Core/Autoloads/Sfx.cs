using Godot;
using System.Collections.Generic;

/// Efectos de sonido cortos. Uso desde GDScript: Sfx.Play("pieza", 0.0), siempre con los dos valores. El volumen de cada uno se ajusta aquí.
public partial class Sfx : Node
{
    public static Sfx Instance { get; private set; }

    private static readonly Dictionary<string, float> Volumes = new()
    {
        ["paso"] = -22.0f,
        ["salto"] = -16.0f,
        ["aterrizaje"] = -18.0f,
        ["zarpazo"] = -14.0f,
        ["golpe"] = -12.0f,
        ["pieza"] = -12.0f,
        ["quemar"] = -10.0f,
        ["descanso"] = -14.0f,
        ["tecla"] = -16.0f,
        ["caida"] = -10.0f,
    };

    private const int Voices = 8;
    private readonly List<AudioStreamPlayer> _players = new();
    private int _next = 0;

    public override void _Ready()
    {
        Instance = this;
        ProcessMode = ProcessModeEnum.Always;
        for (int i = 0; i < Voices; i++)
        {
            var player = new AudioStreamPlayer();
            AddChild(player);
            _players.Add(player);
        }
    }

    /// El tono varía un poco en cada reproducción para que no suene repetitivo.
    public void Play(string name, float variation = 0.06f)
    {
        var player = _players[_next];
        _next = (_next + 1) % Voices;
        player.Stream = GD.Load<AudioStream>($"res://Assets/Audio/{name}.wav");
        player.VolumeDb = Volumes.GetValueOrDefault(name, -14.0f);
        player.PitchScale = 1.0f + (float)GD.RandRange(-variation, variation);
        player.Play();
    }
}
