//! Paleta dinámica desde el tema Matugen de kitty (~/.config/kitty/current-theme.conf).
//! La TUI vigila el mtime del archivo: al cambiar de wallpaper, Matugen lo reescribe
//! y la paleta se recarga en caliente al frame siguiente.

use std::fs;
use std::path::PathBuf;
use std::time::SystemTime;

#[derive(Clone)]
pub struct Theme {
    pub fg: (u8, u8, u8),
    pub bg: (u8, u8, u8),
    pub sel: (u8, u8, u8),
    /// color0..color15
    pub colors: [(u8, u8, u8); 16],
    pub mtime: Option<SystemTime>,
}

fn parse_hex(s: &str) -> Option<(u8, u8, u8)> {
    let s = s.trim_start_matches('#');
    if s.len() != 6 {
        return None;
    }
    let r = u8::from_str_radix(&s[0..2], 16).ok()?;
    let g = u8::from_str_radix(&s[2..4], 16).ok()?;
    let b = u8::from_str_radix(&s[4..6], 16).ok()?;
    Some((r, g, b))
}

fn color_from(parts: &[&str]) -> Option<(u8, u8, u8)> {
    parts.get(1).and_then(|p| parse_hex(p))
}

impl Default for Theme {
    fn default() -> Self {
        Theme {
            fg: (235, 225, 220),
            bg: (20, 12, 9),
            sel: (231, 190, 175),
            colors: [
                (26, 26, 26),
                (255, 119, 114),
                (151, 255, 127),
                (255, 229, 114),
                (242, 157, 127),
                (118, 55, 32),
                (255, 170, 140),
                (168, 158, 156),
                (165, 156, 153),
                (255, 162, 159),
                (182, 255, 165),
                (255, 238, 165),
                (255, 192, 169),
                (255, 203, 184),
                (140, 220, 215),
                (240, 234, 230),
            ],
            mtime: None,
        }
    }
}

impl Theme {
    pub fn file() -> Option<PathBuf> {
        std::env::var("HOME")
            .ok()
            .map(|h| PathBuf::from(h).join(".config/kitty/current-theme.conf"))
    }

    pub fn load() -> Theme {
        let mut theme = Theme::default();
        let Some(path) = Theme::file() else {
            return theme;
        };
        let Ok(meta) = fs::metadata(&path) else {
            return theme;
        };
        theme.mtime = meta.modified().ok();
        let Ok(text) = fs::read_to_string(&path) else {
            return theme;
        };

        for line in text.lines() {
            let parts: Vec<&str> = line.split_whitespace().collect();
            if parts.is_empty() {
                continue;
            }
            match parts[0] {
                "foreground" => {
                    if let Some(c) = color_from(&parts) {
                        theme.fg = c
                    }
                }
                "background" => {
                    if let Some(c) = color_from(&parts) {
                        theme.bg = c
                    }
                }
                "selection_background" => {
                    if let Some(c) = color_from(&parts) {
                        theme.sel = c
                    }
                }
                _ => {
                    let name = parts[0];
                    if let Some(num) = name.strip_prefix("color") {
                        if let Ok(i) = num.parse::<usize>() {
                            if (0..16).contains(&i) {
                                if let Some(c) = color_from(&parts) {
                                    theme.colors[i] = c;
                                }
                            }
                        }
                    }
                }
            }
        }
        theme
    }

    /// True si el archivo de tema cambió en disco (hot reload).
    pub fn stale(&self) -> bool {
        let Some(path) = Theme::file() else {
            return false;
        };
        let Ok(meta) = fs::metadata(&path) else {
            return false;
        };
        match (self.mtime, meta.modified().ok()) {
            (Some(a), Some(b)) => a != b,
            _ => false,
        }
    }

    pub fn c(&self, i: usize) -> ratatui::style::Color {
        let (r, g, b) = self.colors[i];
        ratatui::style::Color::Rgb(r, g, b)
    }

    pub fn rgb(&self, t: &(u8, u8, u8)) -> ratatui::style::Color {
        ratatui::style::Color::Rgb(t.0, t.1, t.2)
    }

    /// Gradiente continuo del tema para los visualizers: fondo → acento
    /// oscuro (c5) → primario (c4) → claro (c6) → casi blanco (c7).
    /// `t` en [0,1]; 0 = fondo (invisible), 1 = brillo máximo.
    pub fn ramp(&self, t: f32) -> (u8, u8, u8) {
        let stops = [
            self.bg,
            self.colors[5],
            self.colors[4],
            self.colors[6],
            self.colors[7],
        ];
        let t = t.clamp(0.0, 1.0) * (stops.len() - 1) as f32;
        let i = (t.floor() as usize).min(stops.len() - 2);
        lerp(stops[i], stops[i + 1], t - i as f32)
    }

    pub fn ramp_c(&self, t: f32) -> ratatui::style::Color {
        let (r, g, b) = self.ramp(t);
        ratatui::style::Color::Rgb(r, g, b)
    }

    /// Mezcla un color hacia el fondo (`k` = cuánto queda del color).
    pub fn fade(&self, c: (u8, u8, u8), k: f32) -> ratatui::style::Color {
        let (r, g, b) = lerp(self.bg, c, k);
        ratatui::style::Color::Rgb(r, g, b)
    }
}

pub fn lerp(a: (u8, u8, u8), b: (u8, u8, u8), t: f32) -> (u8, u8, u8) {
    let t = t.clamp(0.0, 1.0);
    let m = |x: u8, y: u8| (x as f32 + (y as f32 - x as f32) * t).round() as u8;
    (m(a.0, b.0), m(a.1, b.1), m(a.2, b.2))
}
