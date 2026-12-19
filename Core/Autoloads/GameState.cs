using Godot;

/// Estado que sobrevive a los cambios y recargas de escena.
public partial class GameState : Node
{
    public static GameState Instance { get; private set; }

    /// La lanza de plomo de Belerofonte selló el fuego de Kímaira.
    public bool FireSealed { get; set; } = false;

    /// Primer Eco: la Mirada de piedra que deja Medusa.
    public bool GazeUnlocked { get; set; } = false;

    /// Ataque elegido con la rueda del ratón (ver PlayerController.Attacks).
    public string EquippedAttack { get; set; } = "fuego";

    public bool HasCheckpoint { get; private set; } = false;
    public Vector2 CheckpointPosition { get; private set; }

    /// Región del mapa en la que está Kímaira: "licia", "egeo"...
    public string Region { get; private set; } = "licia";

    /// Lo vivido en cada región (piezas, recuerdos, diálogos vistos). No se borra al salir:
    /// el mundo es un solo mapa y se puede volver.
    private Godot.Collections.Dictionary _regions = new();
    public Godot.Collections.Dictionary Progress => Entry(_regions, Region);

    /// Controles ya enseñados (ver tutorial.gd).
    public Godot.Collections.Array Learned { get; private set; } = new();

    /// Para el mapa: casillas recorridas, y fogatas y pasos, de cada región.
    private Godot.Collections.Dictionary _visited = new();
    private Godot.Collections.Dictionary _marks = new();
    public Godot.Collections.Dictionary Visited(string region) => Entry(_visited, region);
    public Godot.Collections.Dictionary Marks(string region) => Entry(_marks, region);

    private static Godot.Collections.Dictionary Entry(Godot.Collections.Dictionary all, string key)
    {
        if (!all.ContainsKey(key)) all[key] = new Godot.Collections.Dictionary();
        return all[key].AsGodotDictionary();
    }

    /// Cada eco abre una región. Al añadir un eco nuevo, su caso va aquí.
    public bool HasEcho(string echo) => echo switch
    {
        "" => true,
        "mirada" => GazeUnlocked,
        _ => false,
    };

    public override void _Ready()
    {
        Instance = this;
    }

    public void SetCheckpoint(Vector2 position)
    {
        HasCheckpoint = true;
        CheckpointPosition = position;
    }

    /// Cambia de región. El punto de control era de la anterior, así que se olvida.
    public void EnterRegion(string region)
    {
        if (region == Region) return;
        Region = region;
        HasCheckpoint = false;
    }

    /// Cruzar un paso del mapa: se aparece en el punto indicado de la región vecina.
    public void Travel(string region, Vector2 arrival)
    {
        EnterRegion(region);
        SetCheckpoint(arrival);
    }

    public void NewGame()
    {
        Region = "licia";
        HasCheckpoint = false;
        _regions = new();
        _visited = new();
        _marks = new();
        Learned = new();
        FireSealed = false;
        GazeUnlocked = false;
        EquippedAttack = "fuego";
    }
}
