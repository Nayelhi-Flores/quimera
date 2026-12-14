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
	[Export] public float AttackActiveTime { get; set; } = 0.15f;   // tiempo con el hitbox activo
	[Export] public float AttackRecoveryTime { get; set; } = 0.10f; // cooldown antes de poder atacar otra vez

	[ExportGroup("Referencias")]
	[Export] public AnimatedSprite2D DisplaySprite { get; private set; }
	[Export] public HealthComponent Health { get; private set; }

	public float Gravity = ProjectSettings.GetSetting("physics/2d/default_gravity").AsSingle();
	public bool CanTakeHit => !_isInvulnerable && Health.CurrentHealth > 0;

	private static readonly StringName AnimIdle = "idle";
	private static readonly StringName AnimRun = "run";
	private static readonly StringName AnimJump = "jump";
	private static readonly StringName AnimAttack = "attack";
	private static readonly StringName AnimAttack2 = "attack2";

	private bool _isAttacking = false;
	private bool _useSecondAttack = false;
	private bool _isInvulnerable = false;
	private float _invulnerabilityTimer = 0.0f;
	private float _knockbackVelocityX = 0.0f;
	private int _lastHealth;

	public override void _Ready()
	{
		// Respaldo por si la referencia se perdió
		DisplaySprite ??= GetNodeOrNull<AnimatedSprite2D>("DisplaySprite");

		if (Health != null)
		{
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

		DisplaySprite.Play(AnimIdle);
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
				DisplaySprite.Modulate = new Color(1, 1, 1, 1);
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
			DisplaySprite.FlipH = direction < 0;
		}
		else
		{
			velocity.X = Mathf.MoveToward(Velocity.X, 0, Speed) + _knockbackVelocityX;
		}

		Velocity = velocity;
		MoveAndSlide();

		UpdateAnimation(direction);
	}

	private void UpdateAnimation(float direction)
	{
		// Durante el ataque la animación la controla Attack()
		if (_isAttacking) return;

		if (!IsOnFloor())
		{
			if (DisplaySprite.Animation != AnimJump)
			{
				DisplaySprite.Play(AnimJump);

				// Si cae sin haber saltado (o termina un ataque en el aire), empezar desde la fase de caída
				if (Velocity.Y > 0)
				{
					DisplaySprite.Frame = DisplaySprite.SpriteFrames.GetFrameCount(AnimJump) / 2;
				}
			}
		}
		else
		{
			StringName next = direction != 0 ? AnimRun : AnimIdle;
			if (DisplaySprite.Animation != next)
			{
				DisplaySprite.Play(next);
			}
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

		if (AttackHitbox != null)
		{
			AttackHitbox.Position = Vector2.Zero;
		}

		if (AttackCollision != null)
		{
			AttackCollision.Position = new Vector2(Mathf.Abs(AttackOffset) * direction, AttackCollision.Position.Y);
			AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, false);
		}

		// Alternar entre "attack" y "attack2"
		StringName anim = _useSecondAttack ? AnimAttack2 : AnimAttack;
		_useSecondAttack = !_useSecondAttack;

		// Ajustar la velocidad para que la animación completa dure lo mismo que el ataque
		float total = AttackActiveTime + AttackRecoveryTime;
		float animLength = DisplaySprite.SpriteFrames.GetFrameCount(anim) / (float)DisplaySprite.SpriteFrames.GetAnimationSpeed(anim);
		DisplaySprite.SpeedScale = animLength / total;
		DisplaySprite.Play(anim);

		await ToSignal(GetTree().CreateTimer(AttackActiveTime), SceneTreeTimer.SignalName.Timeout);

		if (AttackCollision != null)
		{
			AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, true);
		}

		await ToSignal(GetTree().CreateTimer(AttackRecoveryTime), SceneTreeTimer.SignalName.Timeout);

		DisplaySprite.SpeedScale = 1.0f;
		_isAttacking = false;
	}

	private void OnHealthChanged(int currentHealth, int maxHealth)
	{
		bool tookDamage = currentHealth < _lastHealth;
		_lastHealth = currentHealth;
		EventBus.Instance?.EmitSignal(EventBus.SignalName.PlayerHealthChanged, currentHealth, maxHealth);
		if (!tookDamage || currentHealth == 0) return;

		GD.Print($"[DEBUG PLAYER] Vida restante: {currentHealth} / {maxHealth}");

		_isInvulnerable = true;
		_invulnerabilityTimer = InvulnerabilityTime;

		float knockbackDir = DisplaySprite.FlipH ? 1.0f : -1.0f;
		_knockbackVelocityX = knockbackDir * KnockbackForce;
		Velocity = new Vector2(Velocity.X, -150.0f);
	}

	private void OnDied()
	{
		AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, true);
		EventBus.Instance?.EmitSignal(EventBus.SignalName.PlayerDied);
	}
}
