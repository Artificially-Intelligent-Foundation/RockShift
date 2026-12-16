//! The focus invariant: foreground window, keyboard focus and cursor position before and after
//! an op, and a best-effort restore of the foreground when something took it.

use windows::Win32::Foundation::{HWND, POINT};
use windows::Win32::System::Threading::GetCurrentThreadId;
use windows::Win32::UI::WindowsAndMessaging::{
    GetCursorPos, GetForegroundWindow, GetGUIThreadInfo, GetWindowThreadProcessId, SetForegroundWindow, GUITHREADINFO,
};
use windows::Win32::System::Threading::AttachThreadInput;

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Snapshot {
    pub foreground: isize,
    pub focus: isize,
    pub cursor: (i32, i32),
}

pub fn snapshot() -> Snapshot {
    unsafe {
        let fg = GetForegroundWindow();
        let tid = GetWindowThreadProcessId(fg, None);
        let mut gti = GUITHREADINFO { cbSize: std::mem::size_of::<GUITHREADINFO>() as u32, ..Default::default() };
        let focus = if GetGUIThreadInfo(tid, &mut gti).is_ok() { gti.hwndFocus.0 as isize } else { 0 };
        let mut p = POINT::default();
        let _ = GetCursorPos(&mut p);
        Snapshot { foreground: fg.0 as isize, focus, cursor: (p.x, p.y) }
    }
}

impl Snapshot {
    /// What changed between `self` (before) and `after`, as short words.
    pub fn diff(&self, after: &Snapshot) -> Vec<&'static str> {
        let mut out = Vec::new();
        if self.foreground != after.foreground {
            out.push("foreground");
        }
        if self.focus != after.focus {
            out.push("focus");
        }
        if self.cursor != after.cursor {
            out.push("cursor");
        }
        out
    }
}

/// Gives the foreground back to `prev`. A background process may not set the foreground on
/// its own, so it borrows the input queue of the window that now holds it.
pub fn restore_foreground(prev: isize) -> bool {
    if prev == 0 {
        return false;
    }
    let prev = HWND(prev as *mut core::ffi::c_void);
    unsafe {
        if GetForegroundWindow() == prev {
            return true;
        }
        let now = GetForegroundWindow();
        let fg_tid = GetWindowThreadProcessId(now, None);
        let me = GetCurrentThreadId();
        let attached = fg_tid != 0 && fg_tid != me && AttachThreadInput(me, fg_tid, true).as_bool();
        let ok = SetForegroundWindow(prev).as_bool();
        if attached {
            let _ = AttachThreadInput(me, fg_tid, false);
        }
        ok && GetForegroundWindow() == prev
    }
}
