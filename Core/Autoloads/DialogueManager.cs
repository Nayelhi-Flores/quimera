using Godot;
using System;
using System.Collections.Generic;

public partial class DialogueManager : CanvasLayer
{
    public static DialogueManager Instance { get; private set; }

    [Signal] public delegate void DialogueStartedEventHandler();
    [Signal] public delegate void DialogueFinishedEventHandler();
    [Signal] public delegate void LineAdvancedEventHandler(int index);

    private Control _dialogueBox;
    private Label _speakerLabel;
    private TextureRect _portrait;
    private VBoxContainer _textColumn;
    private Label _textLabel;
    private Label _memoryLabel;
    private ColorRect _memoryFilter;
    private ColorRect _screenFade;

    private List<DialogueLine> _currentLines = new List<DialogueLine>();
    private int _currentIndex = 0;
    private List<string> _pages = new List<string>();
    private int _pageIndex = 0;
    private bool _isActive = false;
    private TextureRect _continueKey;
    private bool _isTyping = false;
    private float _typeTimer = 0.0f;
    private int _targetCharCount = 0;
    private Action _onCompleteCallback;
    private Tween _fadeTween;
    private AudioStreamPlayer _voicePlayer;
    private VoiceProfile _voice = DefaultVoice;
    private ulong _closedAt = 0;

    /// Voz de cada hablante: color del nombre, tono del "blip" y segundos por letra.
    private readonly record struct VoiceProfile(Color Color, float Pitch, float TypeSpeed);

    private static readonly VoiceProfile DefaultVoice = new(new Color(1.0f, 0.84f, 0.4f), 1.0f, 0.025f);

    // Se busca por fragmento: "Náyade (herida)" usa la voz de "Náyade"
    private static readonly Dictionary<string, VoiceProfile> Voices = new()
    {
        ["LEÓN"] = new(new Color(1.0f, 0.45f, 0.15f), 0.65f, 0.028f),
        ["CABRA"] = new(new Color(0.45f, 0.85f, 0.45f), 1.25f, 0.022f),
        ["DRAGÓN"] = new(new Color(0.9f, 0.25f, 0.25f), 0.45f, 0.034f),
        ["Musa"] = new(new Color(0.85f, 0.7f, 1.0f), 1.4f, 0.040f),
        ["Equidna"] = new(new Color(0.3f, 0.8f, 0.85f), 0.8f, 0.036f),
        ["Náyade"] = new(new Color(0.4f, 0.7f, 1.0f), 1.6f, 0.032f),
        ["Arpía"] = new(new Color(0.9f, 0.85f, 0.95f), 2.2f, 0.014f),
        ["Xana"] = new(new Color(0.35f, 0.8f, 0.9f), 1.5f, 0.032f),
        ["Medusa"] = new(new Color(0.55f, 0.9f, 0.65f), 0.95f, 0.032f),
        ["Niña"] = new(new Color(1.0f, 0.75f, 0.8f), 1.9f, 0.030f),
        ["Banshee"] = new(new Color(0.9f, 0.85f, 0.95f), 2.2f, 0.014f),
        ["Belerofonte"] = new(new Color(1.0f, 0.85f, 0.3f), 0.9f, 0.026f),
    };

    private const int MaxTextLines = 2;
    private const float PortraitSize = 84.0f;
    private const float TextLeft = 24.0f;
    private const float TextLeftWithPortrait = 112.0f;

    /// Retratos de 84×84: para cambiar uno, sustituye su PNG conservando el nombre.
    /// Si el archivo no existe, el diálogo se muestra sin retrato.
    private const string PortraitFolder = "res://Assets/Sprites/Retratos/";
    private static readonly Dictionary<string, string> Portraits = new()
    {
        ["LEÓN"] = "leon",
        ["CABRA"] = "cabra",
        ["DRAGÓN"] = "dragon",
        ["Musa"] = "musa",
        ["Equidna"] = "equidna",
        ["Náyade"] = "nayade",
        ["Arpía"] = "arpia",
        ["Xana"] = "xana",
        ["Medusa"] = "medusa",
        ["Niña"] = "nina",
        ["Banshee"] = "banshee",
        ["Belerofonte"] = "belerofonte",
    };

    private static Texture2D GetPortrait(string speaker)
    {
        foreach (var (key, file) in Portraits)
        {
            if (string.IsNullOrEmpty(speaker) || !speaker.Contains(key)) continue;
            string path = $"{PortraitFolder}{file}.png";
            return ResourceLoader.Exists(path) ? GD.Load<Texture2D>(path) : null;
        }
        return null;
    }

    private static VoiceProfile GetVoice(string speaker)
    {
        foreach (var (key, voice) in Voices)
        {
            if (!string.IsNullOrEmpty(speaker) && speaker.Contains(key)) return voice;
        }
        return DefaultVoice;
    }

    public bool IsActive => _isActive;

    /// Evita que la tecla que cierra el diálogo también haga saltar o atacar.
    public bool BlocksInput => _isActive || (_closedAt > 0 && Time.GetTicksMsec() - _closedAt < 150);

    public override void _Ready()
    {
        Instance = this;
        Layer = 100;
        ProcessMode = ProcessModeEnum.Always;

        BuildUI();
        _voicePlayer = new AudioStreamPlayer { Stream = BuildBlip(), VolumeDb = -16.0f };
        AddChild(_voicePlayer);
        HideDialogue();
    }

    private void BuildUI()
    {
        _screenFade = new ColorRect
        {
            Name = "ScreenFade",
            Color = new Color(0, 0, 0, 0),
            MouseFilter = Control.MouseFilterEnum.Ignore
        };
        _screenFade.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        AddChild(_screenFade);

        _memoryFilter = new ColorRect
        {
            Name = "MemoryFilter",
            Material = new ShaderMaterial { Shader = GD.Load<Shader>("res://Assets/Shaders/recuerdo.gdshader") },
            Visible = false,
            MouseFilter = Control.MouseFilterEnum.Ignore
        };
        _memoryFilter.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        AddChild(_memoryFilter);

        _dialogueBox = new Control
        {
            Name = "DialogueBox",
            Visible = false
        };
        _dialogueBox.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        AddChild(_dialogueBox);

        var panel = new Panel { Name = "Panel" };
        panel.SetAnchorsPreset(Control.LayoutPreset.BottomWide);
        panel.OffsetLeft = 28;
        panel.OffsetRight = -28;
        panel.OffsetTop = -80;
        panel.OffsetBottom = -12;

        var style = new StyleBoxFlat
        {
            BgColor = new Color(0.06f, 0.07f, 0.12f, 0.92f),
            BorderWidthLeft = 3, BorderWidthTop = 3, BorderWidthRight = 3, BorderWidthBottom = 3,
            BorderColor = new Color(0.8f, 0.65f, 0.4f),
            Skew = new Vector2(0.25f, 0.0f),
            ShadowColor = new Color(0, 0, 0, 0.35f), ShadowSize = 3
        };
        panel.AddThemeStyleboxOverride("panel", style);
        _dialogueBox.AddChild(panel);

        // Apoyado en el borde inferior: lo que no cabe en la caja sobresale por arriba
        _portrait = new TextureRect
        {
            Name = "Portrait",
            ExpandMode = TextureRect.ExpandModeEnum.IgnoreSize,
            StretchMode = TextureRect.StretchModeEnum.KeepAspectCentered,
            TextureFilter = CanvasItem.TextureFilterEnum.Nearest,
            MouseFilter = Control.MouseFilterEnum.Ignore
        };
        _portrait.SetAnchorsPreset(Control.LayoutPreset.BottomLeft);
        _portrait.OffsetLeft = 20;
        _portrait.OffsetRight = 20 + PortraitSize;
        _portrait.OffsetTop = -3 - PortraitSize;
        _portrait.OffsetBottom = -3;
        panel.AddChild(_portrait);

        _textColumn = new VBoxContainer();
        _textColumn.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        _textColumn.OffsetLeft = TextLeft; _textColumn.OffsetRight = -44; _textColumn.OffsetTop = 5; _textColumn.OffsetBottom = -5;
        _textColumn.AddThemeConstantOverride("separation", 0);
        panel.AddChild(_textColumn);

        _memoryLabel = new Label
        {
            Name = "MemoryLabel", Text = "", Visible = false, HorizontalAlignment = HorizontalAlignment.Center
        };
        _memoryLabel.AddThemeColorOverride("font_color", new Color(0.95f, 0.85f, 0.5f));
        _memoryLabel.ThemeTypeVariation = "Subtitulo";
        _memoryLabel.AddThemeConstantOverride("outline_size", 4);
        _memoryLabel.AddThemeColorOverride("font_outline_color", new Color(0.06f, 0.07f, 0.12f));
        _memoryLabel.SetAnchorsPreset(Control.LayoutPreset.TopWide);
        _memoryLabel.OffsetTop = -28;
        _memoryLabel.OffsetBottom = -6;
        panel.AddChild(_memoryLabel);


        _speakerLabel = new Label
        {
            Name = "SpeakerLabel", Text = "Hablante", SizeFlagsHorizontal = Control.SizeFlags.ExpandFill
        };
        _speakerLabel.AddThemeColorOverride("font_color", new Color(1.0f, 0.84f, 0.4f));
        _speakerLabel.AddThemeConstantOverride("outline_size", 2);
        _textColumn.AddChild(_speakerLabel);

        _textLabel = new Label
        {
            Name = "TextLabel", Text = "", AutowrapMode = TextServer.AutowrapMode.WordSmart,
            SizeFlagsVertical = Control.SizeFlags.ExpandFill
        };
        _textLabel.AddThemeColorOverride("font_color", new Color(0.95f, 0.95f, 0.95f));
        _textLabel.AddThemeConstantOverride("outline_size", 1);
        _textLabel.AddThemeConstantOverride("line_spacing", 0);
        _textColumn.AddChild(_textLabel);

        // La tecla aparece cuando el texto terminó de escribirse
        _continueKey = new TextureRect
        {
            Name = "ContinueKey",
            Texture = new AtlasTexture { Atlas = GD.Load<Texture2D>("res://Assets/Sprites/UI/E_chica.png"), Region = new Rect2(0, 0, 16, 16) },
            TextureFilter = CanvasItem.TextureFilterEnum.Nearest
        };
        _continueKey.SetAnchorsPreset(Control.LayoutPreset.BottomRight);
        _continueKey.OffsetLeft = -32;
        _continueKey.OffsetRight = -16;
        _continueKey.OffsetTop = -24;
        _continueKey.OffsetBottom = -8;
        panel.AddChild(_continueKey);
    }

    public override void _Process(double delta)
    {
        _continueKey.Visible = !_isTyping;
        if (!_isActive || !_isTyping) return;

        _typeTimer += (float)delta;
        while (_isTyping && _typeTimer >= _voice.TypeSpeed)
        {
            _typeTimer -= _voice.TypeSpeed;
            int shown = ++_textLabel.VisibleCharacters;
            if (shown % 3 == 1) _voicePlayer.Play();
            if (shown >= _targetCharCount) _isTyping = false;
        }
    }

    /// Blip breve generado por código; cada voz lo reproduce con su tono.
    private static AudioStreamWav BuildBlip()
    {
        const int rate = 22050;
        int count = rate / 25;
        var data = new byte[count * 2];
        for (int i = 0; i < count; i++)
        {
            float envelope = Mathf.Sin(Mathf.Pi * i / count);
            short sample = (short)(Mathf.Sin(Mathf.Tau * 330.0f * i / rate) * envelope * 9000.0f);
            data[i * 2] = (byte)(sample & 0xff);
            data[i * 2 + 1] = (byte)(sample >> 8);
        }
        return new AudioStreamWav { Format = AudioStreamWav.FormatEnum.Format16Bits, MixRate = rate, Data = data };
    }

    public override void _Input(InputEvent @event)
    {
        if (!_isActive) return;

        if (@event.IsActionPressed("interact"))
        {
            GetViewport().SetInputAsHandled();
            AdvanceDialogue();
        }
    }

    public void ShowDialogueGD(Godot.Collections.Array lines, Callable onComplete = default)
    {
        var list = new List<DialogueLine>();
        foreach (var item in lines)
        {
            if (item.VariantType == Variant.Type.Dictionary)
            {
                var dict = item.AsGodotDictionary();
                string speaker = dict.ContainsKey("speaker") ? dict["speaker"].AsString() : "";
                string text = dict.ContainsKey("text") ? dict["text"].AsString() : "";
                bool isMemory = dict.ContainsKey("is_memory") ? dict["is_memory"].AsBool() : false;
                string memTitle = dict.ContainsKey("memory_title") ? dict["memory_title"].AsString() : "";
                list.Add(new DialogueLine(speaker, text, isMemory, memTitle));
            }
        }

        // Callable no expone IsValid() en C#: se comprueba su destino
        Action callback = null;
        if (onComplete.Delegate != null || onComplete.Target != null)
        {
            callback = () => onComplete.Call();
        }

        StartDialogue(list, callback);
    }

    /// Versión sin callback para GDScript: `await DialogueManager.DialogueFinished`.
    public void PlayLines(Godot.Collections.Array lines) => ShowDialogueGD(lines);

    /// Filtro de recuerdo sin diálogo, para escenificar antes de la primera línea.
    public void SetMemoryFilter(bool enabled) => _memoryFilter.Visible = enabled;

    /// Funde la pantalla a negro (1) o la descubre (0). Persiste entre escenas.
    public void FadeScreen(float alpha, float duration)
    {
        _fadeTween?.Kill();
        _fadeTween = CreateTween();
        _fadeTween.TweenProperty(_screenFade, "color:a", alpha, duration);
    }

    public void StartDialogue(List<DialogueLine> lines, Action onComplete = null)
    {
        if (lines == null || lines.Count == 0)
        {
            onComplete?.Invoke();
            return;
        }

        _currentLines = lines;
        _currentIndex = 0;
        _onCompleteCallback = onComplete;
        _isActive = true;

        GetTree().Paused = true;
        _dialogueBox.Visible = true;
        EmitSignal(SignalName.DialogueStarted);

        DisplayCurrentLine();
    }

    public void ShowMemory(string memoryTitle, List<DialogueLine> memoryLines, Action onComplete = null)
    {
        foreach (var line in memoryLines)
        {
            line.IsMemory = true;
            line.MemoryTitle = memoryTitle;
        }
        StartDialogue(memoryLines, onComplete);
    }

    private void DisplayCurrentLine()
    {
        if (_currentIndex < 0 || _currentIndex >= _currentLines.Count)
        {
            EndDialogue();
            return;
        }

        var line = _currentLines[_currentIndex];

        _memoryFilter.Visible = line.IsMemory;
        if (line.IsMemory)
        {
            _memoryLabel.Text = string.IsNullOrEmpty(line.MemoryTitle) ? "« Recuerdo »" : line.MemoryTitle;
            _memoryLabel.Visible = true;
        }
        else
        {
            _memoryLabel.Visible = false;
        }

        _speakerLabel.Text = line.Speaker;
        _voice = GetVoice(line.Speaker);
        _voicePlayer.PitchScale = _voice.Pitch;
        _speakerLabel.AddThemeColorOverride("font_color", _voice.Color);

        _portrait.Texture = GetPortrait(line.Speaker);
        _textColumn.OffsetLeft = _portrait.Texture != null ? TextLeftWithPortrait : TextLeft;

        _pages = SplitIntoPages(line.Text);
        _pageIndex = 0;
        ShowPage();

        EmitSignal(SignalName.LineAdvanced, _currentIndex);
    }

    private void ShowPage()
    {
        _textLabel.Text = _pages[_pageIndex];
        _textLabel.VisibleCharacters = 0;
        _targetCharCount = _textLabel.Text.Length;
        _isTyping = _targetCharCount > 0;
        _typeTimer = 0.0f;
    }

    private bool FitsInBox(string text)
    {
        var font = _textLabel.GetThemeFont("font");
        int size = _textLabel.GetThemeFontSize("font_size");
        float width = _dialogueBox.GetNode<Control>("Panel").Size.X + _textColumn.OffsetRight - _textColumn.OffsetLeft;
        float height = font.GetMultilineStringSize(text, HorizontalAlignment.Left, width, size).Y;
        return height <= font.GetHeight(size) * (MaxTextLines + 0.5f);
    }

    /// Reparte un texto en cajas de dos líneas, cortando entre frases siempre que se pueda.
    private List<string> SplitIntoPages(string text)
    {
        var pages = new List<string>();
        string page = "";
        foreach (string sentence in System.Text.RegularExpressions.Regex.Split(text, @"(?<=[.!?…])\s+"))
        {
            string joined = page == "" ? sentence : $"{page} {sentence}";
            if (FitsInBox(joined))
            {
                page = joined;
                continue;
            }

            if (page != "") pages.Add(page);
            page = "";
            foreach (string word in sentence.Split(' '))
            {
                joined = page == "" ? word : $"{page} {word}";
                if (page != "" && !FitsInBox(joined))
                {
                    pages.Add(page);
                    joined = word;
                }
                page = joined;
            }
        }
        pages.Add(page);
        return pages;
    }

    public void AdvanceDialogue()
    {
        if (!_isActive) return;

        if (_isTyping)
        {
            _textLabel.VisibleCharacters = _targetCharCount;
            _isTyping = false;
            return;
        }

        if (_pageIndex + 1 < _pages.Count)
        {
            _pageIndex++;
            ShowPage();
            return;
        }

        _currentIndex++;
        if (_currentIndex >= _currentLines.Count)
        {
            EndDialogue();
        }
        else
        {
            DisplayCurrentLine();
        }
    }

    private void EndDialogue()
    {
        HideDialogue();
        var callback = _onCompleteCallback;
        _onCompleteCallback = null;

        EmitSignal(SignalName.DialogueFinished);
        callback?.Invoke();
    }

    /// Corta el diálogo sin avisar a nadie: la escena que lo pidió se va a recargar.
    public void Cancel()
    {
        _onCompleteCallback = null;
        HideDialogue();
    }

    private void HideDialogue()
    {
        _isActive = false;
        _dialogueBox.Visible = false;
        _memoryFilter.Visible = false;
        if (GetTree().Paused) _closedAt = Time.GetTicksMsec();
        GetTree().Paused = false;
    }

    public static Color GetSpeakerColor(string speaker) => GetVoice(speaker).Color;
}
