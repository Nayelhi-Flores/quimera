using Godot;

public partial class HurtboxComponent : Area2D
{
	[Export] private HealthComponent _healthComponent;

	public override void _Ready()
	{
		AreaEntered += OnAreaEntered;
	}

	public override void _ExitTree()
	{
		AreaEntered -= OnAreaEntered;
	}

	private void OnAreaEntered(Area2D area)
	{
		CheckAndTakeDamage(area);
	}

	public void CheckAndTakeDamage(Area2D area)
	{
		if (area is HitboxComponent hitbox)
		{
			if (GetParent() is PlayerController player)
			{
				if (!player.CanTakeHit) return;
				player.SetHitSource(hitbox.GlobalPosition.X);
			}
            GD.Print($"[HURTBOX] {GetParent().Name} recibió {hitbox.Damage} de daño desde {hitbox.Name}.");
			_healthComponent?.TakeDamage(hitbox.Damage);

			// Shake solo cuando quien recibe el daño es el jugador
			if (GetParent() is PlayerController)
			{
				EventBus.Instance?.EmitSignal(EventBus.SignalName.CameraShakeRequested, 8.0f);
			}
		}
	}
}
