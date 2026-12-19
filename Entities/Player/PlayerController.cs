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
	[Export] public bool FireSealed { get; set; } = false;
	[Export] public Area2D AttackHitbox { get; private set; }
	[Export] public CollisionShape2D AttackCollision { get; private set; }
	[Export] public float AttackOffset { get; set; } = 48.0f;
	[Export] public float AttackActiveTime { get; set; } = 0.15f;   // tiempo con el hitbox activo
	[Export] public float AttackRecoveryTime { get; set; } = 0.10f; // cooldown antes de poder atacar otra vez

	[ExportGroup("Eco: Mirada de piedra")]
	[Export] public float GazeRange { get; set; } = 290.0f;
	[Export] public float GazeDuration { get; set; } = 3.0f;
	[Export] public float GazeCooldown { get; set; } = 3.5f;
	[Export] public float GazeMissCooldown { get; set; } = 0.6f; // si no petrificó nada
	public bool GazeUnlocked { get; private set; } = false;
	public bool GazeReady => GazeUnlocked && _gazeTimer <= 0.0f;
	private float _gazeTimer = 0.0f;

	/// La rueda del ratón cambió de ataque, o se intentó usar uno sellado: el HUD enseña la lista.
	[Signal] public delegate void AttackWheelEventHandler();

	/// Ataques del juego, en el orden de la rueda. Para añadir uno: su línea aquí, su caso en
	/// HasAttack y UseAttack, y un icono de 24×24 con el mismo nombre en Assets/Sprites/UI/Ataques.
	private static readonly (string Id, string Name)[] Attacks =
	{
		("fuego", "Zarpazo de fuego"),
		("mirada", "Mirada de piedra"),
	};
	public string EquippedAttack { get; private set; } = "fuego";

	[ExportGroup("Referencias")]
	[Export] public AnimatedSprite2D DisplaySprite { get; private set; }
	[Export] public HealthComponent Health { get; private set; }

	public float Gravity = ProjectSettings.GetSetting("physics/2d/default_gravity").AsSingle();
	public bool CanTakeHit => !_isInvulnerable && !ControlsLocked && Health.CurrentHealth > 0;

	/// Escenas guionizadas: el jugador no controla a Kímaira ni recibe golpes.
	public bool ControlsLocked { get; set; } = false;
	private static bool DialogueBlocksInput => DialogueManager.Instance?.BlocksInput ?? false;

	private static readonly StringName AnimIdle = "idle";
	private static readonly StringName AnimRun = "run";
	private static readonly StringName AnimJump = "jump";
	private static readonly StringName AnimFall = "fall";
	private static readonly StringName AnimAttack = "attack";
	private static readonly StringName AnimAttack2 = "attack2";

	private const float StepInterval = 0.24f;
	private float _stepTimer = 0.0f;
	private bool _isAttacking = false;
	private bool _useSecondAttack = false;
	private bool _isInvulnerable = false;
	private float _invulnerabilityTimer = 0.0f;
	private float _knockbackVelocityX = 0.0f;
	private int _lastHealth;
	private float _hitSourceX = float.NaN;

	public override void _Ready()
	{
		// Respaldo por si la referencia se perdió
		DisplaySprite ??= GetNodeOrNull<AnimatedSprite2D>("DisplaySprite");

		FireSealed |= GameState.Instance?.FireSealed ?? false;
		GazeUnlocked = GameState.Instance?.GazeUnlocked ?? false;
		EquippedAttack = GameState.Instance?.EquippedAttack ?? EquippedAttack;
		if (!CanUse(EquippedAttack)) EquipNext(1);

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
		if (_gazeTimer > 0.0f) _gazeTimer -= (float)delta;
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
		bool canAct = !ControlsLocked && !DialogueBlocksInput;
		if (canAct && Input.IsActionJustPressed("jump") && IsOnFloor())
		{
			velocity.Y = JumpVelocity;
			Sfx.Instance?.Play("salto");
		}

		// Movimiento horizontal + Desaceleración del Knockback
		float direction = ControlsLocked ? 0.0f : Input.GetAxis("move_left", "move_right");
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
		bool wasOnFloor = IsOnFloor();
		MoveAndSlide();
		UpdateStepSounds(wasOnFloor, velocity.Y, direction, (float)delta);

		UpdateAnimation(direction);
	}

	private void UpdateStepSounds(bool wasOnFloor, float fallSpeed, float direction, float delta)
	{
		if (!wasOnFloor && IsOnFloor() && fallSpeed > 150.0f) Sfx.Instance?.Play("aterrizaje");

		_stepTimer -= delta;
		if (!IsOnFloor() || direction == 0)
		{
			_stepTimer = Mathf.Min(_stepTimer, 0.05f);
		}
		else if (_stepTimer <= 0.0f)
		{
			_stepTimer = StepInterval;
			Sfx.Instance?.Play("paso", 0.15f);
		}
	}

	private void UpdateAnimation(float direction)
	{
		// Durante el ataque la animación la controla Attack()
		if (_isAttacking) return;

		if (!IsOnFloor())
		{
			StringName air = Velocity.Y < 0 ? AnimJump : AnimFall;
			if (DisplaySprite.Animation != air) DisplaySprite.Play(air);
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
		if (ControlsLocked || DialogueBlocksInput) return;
		if (Health.CurrentHealth <= 0) return;

		if (@event.IsActionPressed("attack_next")) TurnAttackWheel(1);
		else if (@event.IsActionPressed("attack_prev")) TurnAttackWheel(-1);
		else if (@event.IsActionPressed("attack")) UseAttack();
	}

	// ───────── Ataques equipables ─────────

	/// Lo que Kímaira lleva encima, aunque no pueda usarlo ahora.
	private bool HasAttack(string id) => id switch
	{
		"fuego" => true,
		"mirada" => GazeUnlocked,
		_ => false,
	};

	private bool CanUse(string id) => HasAttack(id) && !(id == "fuego" && FireSealed);

	/// Para el HUD: id, name, sealed y equipped de cada ataque que se tiene.
	public Godot.Collections.Array GetAttacks()
	{
		var list = new Godot.Collections.Array();
		foreach (var (id, name) in Attacks)
		{
			if (!HasAttack(id)) continue;
			list.Add(new Godot.Collections.Dictionary
			{
				["id"] = id, ["name"] = name, ["sealed"] = !CanUse(id), ["equipped"] = id == EquippedAttack,
			});
		}
		return list;
	}

	private void UseAttack()
	{
		if (!CanUse(EquippedAttack)) EmitSignal(SignalName.AttackWheel);
		else if (EquippedAttack == "fuego" && !_isAttacking) Attack();
		else if (EquippedAttack == "mirada" && GazeReady) Gaze();
	}

	private void TurnAttackWheel(int step)
	{
		if (EquipNext(step)) Sfx.Instance?.Play("tecla");
		EmitSignal(SignalName.AttackWheel);
	}

	/// Equipa el siguiente ataque utilizable; los sellados se saltan.
	private bool EquipNext(int step)
	{
		int current = System.Array.FindIndex(Attacks, a => a.Id == EquippedAttack);
		for (int i = 1; i < Attacks.Length; i++)
		{
			string id = Attacks[Mathf.PosMod(current + step * i, Attacks.Length)].Id;
			if (!CanUse(id)) continue;
			EquippedAttack = id;
			if (GameState.Instance != null) GameState.Instance.EquippedAttack = id;
			return true;
		}
		return false;
	}

	public void UnlockGaze()
	{
		GazeUnlocked = true;
		if (GameState.Instance != null) GameState.Instance.GazeUnlocked = true;
	}

	/// Petrifica todo lo del grupo "freezable" que esté al alcance.
	private void Gaze()
	{
		_gazeTimer = GazeMissCooldown;
		GetParent().AddChild(new GazeWave { Position = Position + new Vector2(0, 12), MaxRadius = GazeRange });

		foreach (Node node in GetTree().GetNodesInGroup("freezable"))
		{
			if (node is Node2D target && target.GlobalPosition.DistanceTo(GlobalPosition) <= GazeRange)
			{
				target.Call("Freeze", GazeDuration);
				_gazeTimer = GazeCooldown;
			}
		}
	}

	private async void Attack()
	{
		_isAttacking = true;
		Sfx.Instance?.Play("zarpazo");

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
		float animLength = AnimationLength(anim);
		DisplaySprite.SpeedScale = animLength / total;
		DisplaySprite.Play(anim);

		await ToSignal(GetTree().CreateTimer(AttackActiveTime), SceneTreeTimer.SignalName.Timeout);
		if (!IsInstanceValid(this) || !IsInsideTree()) return; // la escena cambió durante el ataque

		if (AttackCollision != null)
		{
			AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, true);
		}

		await ToSignal(GetTree().CreateTimer(AttackRecoveryTime), SceneTreeTimer.SignalName.Timeout);
		if (!IsInstanceValid(this) || !IsInsideTree()) return;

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

		Sfx.Instance?.Play("golpe");
		_isInvulnerable = true;
		_invulnerabilityTimer = InvulnerabilityTime;

		// Alejarse de quien golpeó; si no se conoce, retroceder respecto a la mirada
		float knockbackDir = float.IsNaN(_hitSourceX)
			? (DisplaySprite.FlipH ? 1.0f : -1.0f)
			: (GlobalPosition.X >= _hitSourceX ? 1.0f : -1.0f);
		_hitSourceX = float.NaN;
		_knockbackVelocityX = knockbackDir * KnockbackForce;
		Velocity = new Vector2(Velocity.X, -150.0f);
	}

	/// Segundos que dura una animación, con los fotogramas y duraciones que tenga en el editor.
	private float AnimationLength(StringName anim)
	{
		SpriteFrames frames = DisplaySprite.SpriteFrames;
		float units = 0.0f;
		for (int i = 0; i < frames.GetFrameCount(anim); i++) units += frames.GetFrameDuration(anim, i);
		return units / (float)frames.GetAnimationSpeed(anim);
	}

	public void SetHitSource(float globalX) => _hitSourceX = globalX;

	/// La lanza de plomo apaga el fuego: queda sellado también para los cantos siguientes.
	public void SealFire()
	{
		FireSealed = true;
		if (GameState.Instance != null) GameState.Instance.FireSealed = true;
	}

	private void OnDied()
	{
		AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, true);
		EventBus.Instance?.EmitSignal(EventBus.SignalName.PlayerDied);
	}
}
