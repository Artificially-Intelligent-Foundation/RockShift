using System.Runtime.InteropServices;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// Where the tray icon is on screen, in physical pixels: the Windows counterpart of the macOS Dock tile the command
/// bar flies out of (PanelFlight.swift). Shell_NotifyIconGetRect answers for the icon on the taskbar and in the
/// open overflow flyout; when it cannot, the pointer that just clicked the icon stands in.
/// </summary>
internal static class TrayAnchor
{
    [StructLayout(LayoutKind.Sequential)]
    struct NOTIFYICONIDENTIFIER { public uint cbSize; public nint hWnd; public uint uID; public Guid guidItem; }

    [StructLayout(LayoutKind.Sequential)]
    struct RECT { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    struct POINT { public int X, Y; }

    [DllImport("shell32.dll")] static extern int Shell_NotifyIconGetRect(ref NOTIFYICONIDENTIFIER identifier, out RECT iconLocation);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT point);

    public static (int X, int Y)? Centre(nint hwnd, uint id)
    {
        var ident = new NOTIFYICONIDENTIFIER { cbSize = (uint)Marshal.SizeOf<NOTIFYICONIDENTIFIER>(), hWnd = hwnd, uID = id };
        if (Shell_NotifyIconGetRect(ref ident, out var r) == 0 && r.Right > r.Left && r.Bottom > r.Top)
            return ((r.Left + r.Right) / 2, (r.Top + r.Bottom) / 2);
        return GetCursorPos(out var p) ? (p.X, p.Y) : null;
    }
}
