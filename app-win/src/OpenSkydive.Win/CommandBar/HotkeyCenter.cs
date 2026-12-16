namespace OpenSkydive.CommandBar;

/// <summary>
/// Global hotkey manager using Win32 <c>RegisterHotKey</c> + <c>SetWindowSubclass</c>.
/// Detects Ctrl+Space collisions with CJK input-method toggles and exposes a warning message.
/// </summary>
public sealed class HotkeyCenter : IDisposable
{
    public const int SummonId = 1;
    public const int StopId = 2;
    const uint VkSpace = 0x20;
    const uint VkEscape = 0x1B;
    const nuint SubclassId = 0x4F534B44; // 'OSKD'

    readonly nint hwnd;
    readonly HudWin32.SubclassProc subclassProc;
    readonly Dictionary<int, Action> actions = new();
    bool disposed;

    public string? ImeCollisionWarning { get; private set; }
    public bool SummonRegistered { get; private set; }
    public bool StopRegistered { get; private set; }

    public HotkeyCenter(nint hwnd)
    {
        this.hwnd = hwnd;
        subclassProc = WndProc;
        HudWin32.SetWindowSubclass(hwnd, subclassProc, SubclassId, 0);
    }

    /// <summary>Registers default hotkeys: Ctrl+Space (summon) and Ctrl+Alt+Esc (stop).</summary>
    public void RegisterDefaults(Action onSummon, Action onStop, uint summonModifiers = HudWin32.MOD_CONTROL, uint summonVk = VkSpace)
    {
        UnregisterAll();
        ImeCollisionWarning = null;

        var isCtrlSpace = summonModifiers == HudWin32.MOD_CONTROL && summonVk == VkSpace;
        SummonRegistered = Register(SummonId, summonModifiers | HudWin32.MOD_NOREPEAT, summonVk, onSummon);
        if (isCtrlSpace)
        {
            if (!SummonRegistered)
                ImeCollisionWarning = "Ctrl+Space is in use by your input-method switch; change the shortcut in Settings.";
            else if (HudWin32.HasCjkInputMethod())
                ImeCollisionWarning = "Ctrl+Space may collide with your CJK IME switch.";
        }

        StopRegistered = Register(StopId, HudWin32.MOD_CONTROL | HudWin32.MOD_ALT | HudWin32.MOD_NOREPEAT, VkEscape, onStop);
    }

    public bool Register(int id, uint modifiers, uint vk, Action action)
    {
        if (!HudWin32.RegisterHotKey(hwnd, id, modifiers, vk)) return false;
        actions[id] = action;
        return true;
    }

    public void UnregisterAll()
    {
        foreach (var id in actions.Keys) HudWin32.UnregisterHotKey(hwnd, id);
        actions.Clear();
    }

    nint WndProc(nint hWnd, uint uMsg, nint wParam, nint lParam, nuint uIdSubclass, nuint dwRefData)
    {
        if (uMsg == HudWin32.WM_HOTKEY && actions.TryGetValue((int)wParam, out var action))
        {
            action();
            return 0;
        }
        return HudWin32.DefSubclassProc(hWnd, uMsg, wParam, lParam);
    }

    public void Dispose()
    {
        if (disposed) return;
        disposed = true;
        UnregisterAll();
        HudWin32.RemoveWindowSubclass(hwnd, subclassProc, SubclassId);
    }
}
