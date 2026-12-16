//! Background input: click, drag, scroll, type, key. Owned by the input work stream
//! (docs/windows-executor.md, "Parts and owners"); this stub fixes the interface the router
//! calls and answers `unsupported: <op>` until the real module replaces it.

use serde_json::{Map, Value};
use windows::Win32::UI::Accessibility::IUIAutomationElement;

/// The target window: HWND, owner pid and its DWM extended frame bounds (x, y, w, h) in
/// physical pixels, the same rect `window` reports and frames cover.
pub struct Win {
    pub hwnd: isize,
    pub pid: u32,
    pub rect: (i32, i32, i32, i32),
}

pub type Reply = Result<Map<String, Value>, String>;

fn unsupported(op: &str) -> Reply {
    Err(format!("unsupported: {op}"))
}

pub fn click_element(_el: &IUIAutomationElement, _win: &Win, _button: &str, _count: u32) -> Reply {
    unsupported("click")
}

pub fn click_point(
    _win: &Win,
    _size: Option<(f64, f64)>,
    _pt: (f64, f64),
    _button: &str,
    _count: u32,
    _hold_ms: u32,
    _mods: &[String],
) -> Reply {
    unsupported("click")
}

pub fn drag(_win: &Win, _size: Option<(f64, f64)>, _from: (f64, f64), _to: (f64, f64), _mods: &[String]) -> Reply {
    unsupported("drag")
}

pub fn scroll_element(_el: &IUIAutomationElement, _direction: &str, _pages: f64) -> Reply {
    unsupported("scroll")
}

pub fn scroll_point(_win: &Win, _size: Option<(f64, f64)>, _pt: (f64, f64), _direction: &str, _pages: f64) -> Reply {
    unsupported("scroll")
}

pub fn type_text(_win: &Win, _text: &str) -> Reply {
    unsupported("type")
}

pub fn key(_win: &Win, _spec: &str) -> Reply {
    unsupported("key")
}

/// Releases anything held (keys, buttons). Called by the `reset` op.
pub fn reset() {}
