using Godot;

public partial class GameCamera : Camera2D
{
    [ExportGroup("Seguimiento")]
    [Export] private Node2D _target;
    [Export] private float _followSpeed = 5.0f;

    [ExportGroup("Camera Shake")]
    [Export] private float _shakeDecay = 5.0f;

    private float _shakeIntensity = 0.0f;
    private float _lockedY;
    private bool _isYLocked = false;
    private readonly RandomNumberGenerator _rng = new();

    public override void _Ready()
    {
        _rng.Randomize();

        ProcessCallback = Camera2DProcessCallback.Physics;
        PositionSmoothingEnabled = false;

        if (EventBus.Instance != null)
        {
            EventBus.Instance.CameraShakeRequested += OnCameraShakeRequested;
        }

        _lockedY = GlobalPosition.Y;
        _isYLocked = true;
    }

    public override void _ExitTree()
    {
        if (EventBus.Instance != null)
        {
            EventBus.Instance.CameraShakeRequested -= OnCameraShakeRequested;
        }
    }

    public override void _PhysicsProcess(double delta)
    {
        if (_target == null) return;

        CheckTargetOutOfBounds();

        float targetY = _isYLocked ? _lockedY : _target.GlobalPosition.Y;
        Vector2 desiredPosition = new Vector2(_target.GlobalPosition.X, targetY);

        // Interpolación exponencial: estable e independiente del framerate
        float weight = 1.0f - Mathf.Exp(-_followSpeed * (float)delta);
        Vector2 newPos = GlobalPosition.Lerp(desiredPosition, weight);

        // Evitar el "arrastre infinito" de micro-movimientos cuando ya casi llegó
        if (newPos.DistanceTo(desiredPosition) < 0.05f)
        {
            newPos = desiredPosition;
        }
        GlobalPosition = newPos;

        if (!_isYLocked && Mathf.Abs(GlobalPosition.Y - _target.GlobalPosition.Y) < 5.0f)
        {
            _lockedY = _target.GlobalPosition.Y;
            _isYLocked = true;
        }

        // Shake
        if (_shakeIntensity > 0.0f)
        {
            _shakeIntensity = Mathf.Max(0.0f, _shakeIntensity - (float)delta * _shakeDecay);
            Offset = new Vector2(
                _rng.RandfRange(-_shakeIntensity, _shakeIntensity),
                _rng.RandfRange(-_shakeIntensity, _shakeIntensity)
            );
        }
        else if (Offset != Vector2.Zero)
        {
            Offset = Vector2.Zero;
        }
    }

    /// Cinemáticas: encuadrar otro nodo.
    public void SetTarget(Node2D target) => _target = target;

    private void CheckTargetOutOfBounds()
    {
        float halfScreenHeight = GetViewportRect().Size.Y / (2.0f * Zoom.Y);
        float topEdge = GlobalPosition.Y - halfScreenHeight;
        float bottomEdge = GlobalPosition.Y + halfScreenHeight;

        if (_target.GlobalPosition.Y < topEdge || _target.GlobalPosition.Y > bottomEdge)
        {
            _isYLocked = false;
        }
    }

    private void OnCameraShakeRequested(float intensity)
    {
        _shakeIntensity = Mathf.Max(_shakeIntensity, intensity);
    }
}