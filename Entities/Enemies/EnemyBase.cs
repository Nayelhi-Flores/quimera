using Godot;

public partial class EnemyBase : CharacterBody2D
{
	protected enum State { Patrol, Chase, Attack, Hurt, Dead, Scripted }

	[Export] public string DisplayName { get; set; } = "Enemigo";

	/// Lo consulta el HUD: las barras de vida solo se ven en combate.
	public bool InCombat => _target != null && _state != State.Dead && _state != State.Scripted;

	[ExportGroup("Movimiento")]
	[Export] public float PatrolSpeed { get; set; } = 40.0f;
	[Export] public float ChaseSpeed { get; set; } = 85.0f;
	[Export] public float PatrolPauseTime { get; set; } = 0.8f;

	[ExportGroup("Combate")]
	[Export] public float AttackRange { get; set; } = 40.0f;
	[Export] public float AttackCooldown { get; set; } = 1.2f;
	[Export] public float KnockbackForce { get; set; } = 140.0f;

	[ExportGroup("Referencias")]
	[Export] public AnimatedSprite2D DisplaySprite { get; set; }
	[Export] public HealthComponent Health { get; set; }
	[Export] public HurtboxComponent Hurtbox { get; set; }
	[Export] public HitboxComponent Hitbox { get; set; }
	[Export] public CollisionShape2D AttackCollision { get; set; }
	[Export] public Area2D DetectionArea { get; set; }
	[Export] public RayCast2D FloorDetector { get; set; }

	private static readonly StringName AnimIdle = "idle";
	private static readonly StringName AnimRun = "run";
	// El ataque son tres animaciones seguidas. El golpe solo daña durante "attack":
	// se pueden añadir fotogramas a cualquiera sin tocar el código (sin "loop").
	protected static readonly StringName AnimAttackPrep = "attack_prep";
	protected static readonly StringName AnimAttack = "attack";
	protected static readonly StringName AnimAttackEnd = "attack_end";
	private static readonly StringName AnimHurt = "hurt";
	private static readonly StringName AnimDeath = "death";

	protected State _state = State.Patrol;
	protected PlayerController _target;
	protected int _facing = 1;
	/// Los jefes no pierden a su presa al salir del área de detección.
	protected virtual bool KeepsTarget => false;

	/// Si es false, los golpes restan vida pero no interrumpen sus ataques.
	protected virtual bool Flinches => true;
	private int _appliedFacing = 0;
	private float _frozenTimer = 0.0f;
	private uint _thawedLayer;
	private float _gravity;
	private float _attackTimer = 0.0f;
	private float _waitTimer = 0.0f;
	private int _lastHealth;
	private Vector2 _attackShapeBase;
	private Vector2 _floorDetectorBase;

	public override void _Ready()
    {
        // Fallback: si la instancia en el nivel no tiene el export asignado, buscar el nodo por nombre
        DisplaySprite ??= GetNodeOrNull<AnimatedSprite2D>("DisplaySprite");
        Health ??= GetNodeOrNull<HealthComponent>("HealthComponent");
        Hurtbox ??= GetNodeOrNull<HurtboxComponent>("HurtboxComponent");
        Hitbox ??= GetNodeOrNull<HitboxComponent>("Hitbox");
        AttackCollision ??= GetNodeOrNull<CollisionShape2D>("Hitbox/CollisionShape2D");
        DetectionArea ??= GetNodeOrNull<Area2D>("DetectionArea");
        FloorDetector ??= GetNodeOrNull<RayCast2D>("FloorDetector");

        _gravity = ProjectSettings.GetSetting("physics/2d/default_gravity").AsSingle();
        _attackShapeBase = AttackCollision.Position;
        _floorDetectorBase = FloorDetector.Position;
        _lastHealth = Health.CurrentHealth;

        AttackCollision.Disabled = true;
        AddToGroup("freezable");
        AddToGroup("enemies");

        Health.HealthChanged += OnHealthChanged;
        Health.Died += OnDied;
        DetectionArea.BodyEntered += OnBodyEntered;
        DetectionArea.BodyExited += OnBodyExited;
        DisplaySprite.AnimationFinished += OnAnimationFinished;
    }

	public override void _ExitTree()
	{
		if (Health != null)
		{
			Health.HealthChanged -= OnHealthChanged;
			Health.Died -= OnDied;
		}
		if (DetectionArea != null)
		{
			DetectionArea.BodyEntered -= OnBodyEntered;
			DetectionArea.BodyExited -= OnBodyExited;
		}
		if (DisplaySprite != null)
		{
			DisplaySprite.AnimationFinished -= OnAnimationFinished;
		}
	}

	public override void _PhysicsProcess(double delta)
	{
		if (_state == State.Scripted) return; // lo mueve la escena

		float dt = (float)delta;
		if (_frozenTimer > 0.0f)
		{
			_frozenTimer -= dt;
			if (_frozenTimer <= 0.0f) Thaw();
			return;
		}
		ApplyFacing();

		Vector2 v = Velocity;
		if (!IsOnFloor()) v.Y += _gravity * dt;
		if (_attackTimer > 0.0f) _attackTimer -= dt;

		switch (_state)
		{
			case State.Patrol: DoPatrol(ref v, dt); break;
			case State.Chase: DoChase(ref v); break;
			case State.Attack: v.X = 0.0f; break;
			case State.Hurt: v.X = Mathf.MoveToward(v.X, 0.0f, KnockbackForce * 4.0f * dt); break;
			case State.Dead: v.X = Mathf.MoveToward(v.X, 0.0f, 400.0f * dt); break;
		}

		Velocity = v;
		MoveAndSlide();
	}

	// ───────── Mirada de piedra ─────────

	/// Petrificado: no se mueve ni daña, y su cuerpo sirve de plataforma.
	public void Freeze(float seconds)
	{
		if (_state == State.Dead || _state == State.Scripted) return;
		if (_frozenTimer <= 0.0f)
		{
			_thawedLayer = CollisionLayer;
			CollisionLayer |= 1;
			if (_state == State.Attack) _state = _target != null ? State.Chase : State.Patrol;
		}
		_frozenTimer = seconds;
		Velocity = Vector2.Zero;
		DisableAttack();
		DisplaySprite.Pause();
		DisplaySprite.SelfModulate = new Color(2.6f, 2.8f, 2.6f);
	}

	private void Thaw()
	{
		_frozenTimer = 0.0f;
		CollisionLayer = _thawedLayer;
		DisplaySprite.SelfModulate = Colors.White;
		DisplaySprite.Play();
	}

	// ───────── Estados ─────────

	private void DoPatrol(ref Vector2 v, float dt)
	{
		if (_waitTimer > 0.0f)
		{
			_waitTimer -= dt;
			v.X = 0.0f;
			PlayAnim(AnimIdle);
			return;
		}

		bool edge = IsOnFloor() && !FloorDetector.IsColliding();
		if (edge || IsOnWall())
		{
			_waitTimer = PatrolPauseTime;
			v.X = 0.0f;
			_facing = -_facing;
			DisplaySprite.FlipH = _facing < 0;
			PlayAnim(AnimIdle);
			return;
		}

		v.X = _facing * PatrolSpeed;
		PlayAnim(AnimRun);
	}

	private void DoChase(ref Vector2 v)
	{
		if (_target == null || !IsInstanceValid(_target))
		{
			_target = null;
			_state = State.Patrol;
			return;
		}

		float dx = _target.GlobalPosition.X - GlobalPosition.X;
		if (Mathf.Abs(dx) > 4.0f)
		{
			_facing = dx > 0 ? 1 : -1;
			DisplaySprite.FlipH = _facing < 0;
		}

		if (Mathf.Abs(dx) <= AttackRange)
		{
			v.X = 0.0f;
			if (_attackTimer <= 0.0f) StartAttack();
			else PlayAnim(AnimIdle);
			return;
		}

		bool edge = IsOnFloor() && !FloorDetector.IsColliding();
		if (edge || IsOnWall())
		{
			v.X = 0.0f;
			PlayAnim(AnimIdle);
			return;
		}

		v.X = _facing * ChaseSpeed;
		PlayAnim(AnimRun);
	}

	private void StartAttack()
	{
		_state = State.Attack;
		DisplaySprite.Play(AnimAttackPrep);
	}

	// ───────── Señales ─────────

	private void OnAnimationFinished()
	{
		StringName anim = DisplaySprite.Animation;

		if (anim == AnimAttackPrep && _state == State.Attack)
		{
			AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, false);
			DisplaySprite.Play(AnimAttack);
		}
		else if (anim == AnimAttack && _state == State.Attack)
		{
			DisableAttack();
			DisplaySprite.Play(AnimAttackEnd);
		}
		else if (anim == AnimAttackEnd && _state == State.Attack)
		{
			_attackTimer = AttackCooldown;
			_state = _target != null ? State.Chase : State.Patrol;
		}
		else if (anim == AnimHurt && _state == State.Hurt)
		{
			_state = _target != null ? State.Chase : State.Patrol;
		}
		else if (anim == AnimDeath && _state == State.Dead)
		{
			QueueFree();
		}
	}

	private void OnHealthChanged(int currentHealth, int maxHealth)
	{
		if (_state == State.Dead || _state == State.Scripted) return;

		bool tookDamage = currentHealth < _lastHealth;
		_lastHealth = currentHealth;
		if (tookDamage) Sfx.Instance?.Play("golpe", 0.2f);
		if (!tookDamage || currentHealth <= 0) return; // si muere, lo maneja OnDied

		if (!Flinches || _frozenTimer > 0.0f) return;

		DisableAttack();
		_state = State.Hurt;

		int away = _target != null
			? (GlobalPosition.X >= _target.GlobalPosition.X ? 1 : -1)
			: -_facing;

		_facing = -away; // mirar hacia quien lo golpeó
		DisplaySprite.FlipH = _facing < 0;
		Velocity = new Vector2(away * KnockbackForce, Velocity.Y);
		DisplaySprite.Play(AnimHurt);
	}

	private void OnDied()
	{
		if (_frozenTimer > 0.0f) Thaw();
		_state = State.Dead;
		DisableAttack();

		Hurtbox.SetDeferred(Area2D.PropertyName.Monitorable, false);
		Hurtbox.SetDeferred(Area2D.PropertyName.Monitoring, false);
		DetectionArea.SetDeferred(Area2D.PropertyName.Monitoring, false);

		_target = null;
		DisplaySprite.Play(AnimDeath);
	}

	private void OnBodyEntered(Node2D body)
	{
		if (_state == State.Dead || _state == State.Scripted) return;
		if (body is PlayerController player)
		{
			_target = player;
			if (_state == State.Patrol) _state = State.Chase;
		}
	}

	private void OnBodyExited(Node2D body)
	{
		if (body == _target && !KeepsTarget)
		{
			_target = null;
			if (_state == State.Chase) _state = State.Patrol;
		}
	}

	// ───────── Utilidades ─────────

	protected void DisableAttack()
	{
		AttackCollision.SetDeferred(CollisionShape2D.PropertyName.Disabled, true);
	}

	protected void PlayAnim(StringName anim)
	{
		if (DisplaySprite.Animation != anim || !DisplaySprite.IsPlaying())
			DisplaySprite.Play(anim);
	}

	// Refleja hitbox y detector de suelo según hacia dónde mira (se hace aquí, fuera de callbacks de física)
	private void ApplyFacing()
	{
		if (_appliedFacing == _facing) return;
		_appliedFacing = _facing;

		AttackCollision.Position = new Vector2(Mathf.Abs(_attackShapeBase.X) * _facing, _attackShapeBase.Y);
		FloorDetector.Position = new Vector2(Mathf.Abs(_floorDetectorBase.X) * _facing, _floorDetectorBase.Y);
		FloorDetector.ForceRaycastUpdate();
	}
}