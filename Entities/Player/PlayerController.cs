using Godot;

public partial class PlayerController : CharacterBody2D
{
	[ExportGroup("Movimiento Base")]
	[Export] public float Speed { get; set; } = 250.0f;
	[Export] public float JumpVelocity { get; set; } = -400.0f;

	[ExportGroup("Daño")]
	[Export] public float KnockbackForce { get; set; } = 150.0f;
	[Export] public float InvulnerabilityTime { get; set; } = 0.8f;

	[ExportGroup("Ataque")]
	[Export] public Area2D AttackHitbox { get; private set; }
	[Export] public CollisionShape2D AttackCollision { get; private set; }
	[Export] public float AttackOffset { get; set; } = 48.0f;

	private bool _isAttacking = false;
    private float _animationTime;
    private int _animationStart = -1;
    private int _lastHealth;
    public bool CanTakeHit => !_isInvulnerable && Health.CurrentHealth > 0;

	[ExportGroup("Referencias")]
	[Export] public Sprite2D DisplaySprite { get; private set; }
	[Export] public HealthComponent Health { get; private set; }
	[Export] public AnimationPlayer AnimPlayer { get; private set; }
	[Export] public AnimationTree AnimTree { get; private set; }

	public float Gravity = ProjectSettings.GetSetting("physics/2d/default_gravity").AsSingle();

	private bool _isInvulnerable = false;
	private float _invulnerabilityTimer = 0.0f;
	private float _knockbackVelocityX = 0.0f;

	public override void _Ready()
	{
		if (Health != null)
		{
			// Suscribirse a las señales de vida para responder al daño
			_lastHealth = Health.CurrentHealth;
            Health.HealthChanged += OnHealthChanged;
			Health.Died += OnDied;

			if (EventBus.Instance != null)
			{
				EventBus.Instance.EmitSignal(
					EventBus.SignalName.PlayerHealthChanged, 
					Health.CurrentHealth, 
					Health.MaxHealth
				);
			}
		}
	}

	public override void _ExitTree()
	{
		if (Health != null)
		{
			Health.HealthChanged -= OnHealthChanged;
			Health.Died -= OnDied;
		}
	}

	public override void _PhysicsProcess(double delta)
	{
		if (Health.CurrentHealth == 0) return;
        Vector2 velocity = Velocity;

		// Manejar tiempo de invulnerabilidad y parpadeo
		if (_isInvulnerable)
		{
			_invulnerabilityTimer -= (float)delta;
			DisplaySprite.Modulate = new Color(1, 1, 1, Mathf.PingPong((float)Time.GetTicksMsec() / 100.0f, 1.0f));

			if (_invulnerabilityTimer <= 0.0f)
			{
				_isInvulnerable = false;
				DisplaySprite.Modulate = new Color(1, 1, 1, 1); // Restablecer opacidad
			}
		}

		// Gravedad
		if (!IsOnFloor())
		{
			velocity.Y += Gravity * (float)delta;
		}

		// Salto
		if (Input.IsActionJustPressed("jump") && IsOnFloor())
		{
			velocity.Y = JumpVelocity;
		}

		// Movimiento horizontal + Desaceleración del Knockback
		float direction = Input.GetAxis("move_left", "move_right");
		_knockbackVelocityX = Mathf.MoveToward(_knockbackVelocityX, 0, Speed * 2.0f * (float)delta);

		if (direction != 0)
		{
			velocity.X = (direction * Speed) + _knockbackVelocityX;
			
			if (DisplaySprite != null)
			{
				DisplaySprite.FlipH = direction < 0;
			}
		}
		else
		{
			velocity.X = Mathf.MoveToward(Velocity.X, 0, Speed) + _knockbackVelocityX;
		}

		Velocity = velocity;
		MoveAndSlide();
        if (!IsOnFloor())
        {
            // Select the jump pose from vertical speed so landing cannot restart the ascent.
            DisplaySprite.Frame = 24 + Mathf.Clamp(Mathf.RoundToInt((Velocity.Y - JumpVelocity) / (-2 * JumpVelocity) * 7), 0, 7);
            _animationStart = -1;
        }
        else
        {
            int first = _isAttacking ? 16 : direction != 0 ? 8 : 0;
            if (first != _animationStart)
            {
                _animationStart = first;
                _animationTime = 0;
            }
            _animationTime += (float)delta;
            DisplaySprite.Frame = first + ((int)(_animationTime * (_isAttacking ? 28 : 10)) % 7);
        }
	}

	public override void _UnhandledInput(InputEvent @event)
	{
		if (Health.CurrentHealth > 0 && @event.IsActionPressed("attack") && !_isAttacking)
		{
			Attack();
		}
	}

	private async void Attack()
	{
		_isAttacking = true;

		float direction = DisplaySprite.FlipH ? -1.0f : 1.0f;

		// Mantener el área en el origen y mover solo la forma
		if (AttackHitbox != null)
		{
			AttackHitbox.Position = Vector2.Zero;
		}

		if (AttackCollision != null)
		{
			AttackCollision.Position = new Vector2(Mathf.Abs(AttackOffset) * direction, AttackCollision.Position.Y);
			AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, false);
		}

		// Al activarse la colisión, el HurtboxComponent del enemigo detecta el AreaEntered y aplica el daño
		await ToSignal(GetTree().CreateTimer(0.15f), SceneTreeTimer.SignalName.Timeout);

		if (AttackCollision != null)
		{
			AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, true);
		}

		await ToSignal(GetTree().CreateTimer(0.10f), SceneTreeTimer.SignalName.Timeout);
		_isAttacking = false;
	}

	private void OnHealthChanged(int currentHealth, int maxHealth)
	{
		bool tookDamage = currentHealth < _lastHealth;
        _lastHealth = currentHealth;
        EventBus.Instance?.EmitSignal(EventBus.SignalName.PlayerHealthChanged, currentHealth, maxHealth);
        if (!tookDamage || currentHealth == 0) return;

		GD.Print($"[DEBUG PLAYER] Vida restante: {currentHealth} / {maxHealth}");

		// Aplicar Invulnerabilidad
		_isInvulnerable = true;
		_invulnerabilityTimer = InvulnerabilityTime;

		// Empujón hacia atrás según la orientación del sprite
		float knockbackDir = DisplaySprite.FlipH ? 1.0f : -1.0f;
		_knockbackVelocityX = knockbackDir * KnockbackForce;
		Velocity = new Vector2(Velocity.X, -150.0f); // Pequeño salto al recibir impacto
	}

	private void OnDied()
	{
		AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, true);
        EventBus.Instance?.EmitSignal(EventBus.SignalName.PlayerDied);
	}
}
