using Godot;

/// El Jinete. Fase 1: combate real hasta el 50 % de vida. Fase 2: lo mueve la escena.
public partial class Belerofonte : EnemyBase
{
    [Signal] public delegate void HalfHealthReachedEventHandler();

    [Export] public AnimatedSprite2D Pegasus { get; set; }

    private bool _phaseTwo = false;
    private Vector2 _riderBase;

    protected override bool KeepsTarget => true;
    protected override bool Flinches => false;

    public override void _Ready()
    {
        base._Ready();
        Pegasus ??= GetNodeOrNull<AnimatedSprite2D>("Pegaso");
        Pegasus.Visible = false;
        _riderBase = DisplaySprite.Position;
        Health.MinHealth = Health.MaxHealth / 2;
        Health.HealthChanged += OnBossHealthChanged;
        _state = State.Scripted; // espera a que termine el diálogo inicial
        Face(-1);
        PlayAnim("idle");
    }

    public override void _ExitTree()
    {
        if (Health != null) Health.HealthChanged -= OnBossHealthChanged;
        base._ExitTree();
    }

    public void StartFight(PlayerController player)
    {
        _target = player;
        _state = State.Chase;
    }

    public void Face(int direction)
    {
        _facing = direction < 0 ? -1 : 1;
        DisplaySprite.FlipH = _facing < 0;
        if (Pegasus != null) Pegasus.FlipH = _facing < 0;
    }

    public void Mount()
    {
        Pegasus.Visible = true;
        Pegasus.Play("volar");
        DisplaySprite.Position = _riderBase + new Vector2(0, -14);
        PlayAnim("idle");
    }

    public void PlayWindup() => DisplaySprite.Play(AnimAttackPrep);

    public void PlayStrike() => DisplaySprite.Play(AnimAttack);

    private void OnBossHealthChanged(int current, int max)
    {
        if (_phaseTwo) return;

        // Destello: acusa el golpe sin detener el ataque
        DisplaySprite.SelfModulate = new Color(3, 3, 3);
        CreateTween().TweenProperty(DisplaySprite, "self_modulate", Colors.White, 0.15);

        if (current > Health.MinHealth) return;
        _phaseTwo = true;
        _state = State.Scripted;
        _target = null;
        Velocity = Vector2.Zero;
        DisableAttack();
        Hurtbox.SetDeferred(Area2D.PropertyName.Monitoring, false);
        Hurtbox.SetDeferred(Area2D.PropertyName.Monitorable, false);
        EmitSignal(SignalName.HalfHealthReached);
    }
}
