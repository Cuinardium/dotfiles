//! Escenas ASCII propias (ratatui, truecolor con el gradiente Matugen).
//! No son espectros: son "cosas lindas para mirar" que además respiran con
//! la música (graves, energía y beats sacados del mismo cava raw).
//!
//!   estrellas  starfield — la velocidad del viaje sigue a los graves
//!   donut      el donut.c 3D — gira con la energía, pulsa en cada beat
//!   plasma     plasma demoscene en half-blocks — fluye con los graves
//!   vida       Conway — los beats siembran planeadores
//!   lluvia     lluvia — la intensidad sigue al volumen
//!
//! Todas se adaptan al tamaño de la terminal (pensadas para la kitty viz
//! chica, ~100×30).

use ratatui::buffer::Buffer;
use ratatui::layout::{Position, Rect};
use ratatui::style::Color;

use crate::theme::Theme;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Scene {
    Starfield,
    Donut,
    Plasma,
    Life,
    Rain,
}

impl Scene {
    pub const ALL: [Scene; 5] = [
        Scene::Starfield,
        Scene::Donut,
        Scene::Plasma,
        Scene::Life,
        Scene::Rain,
    ];

    /// id estable (viz.tsv y `--style=scene:<id>`)
    pub fn id(self) -> &'static str {
        match self {
            Scene::Starfield => "starfield",
            Scene::Donut => "donut",
            Scene::Plasma => "plasma",
            Scene::Life => "life",
            Scene::Rain => "rain",
        }
    }

    /// nombre visible en el launcher
    pub fn label(self) -> &'static str {
        match self {
            Scene::Starfield => "estrellas",
            Scene::Donut => "donut",
            Scene::Plasma => "plasma",
            Scene::Life => "vida",
            Scene::Rain => "lluvia",
        }
    }

    pub fn from_id(s: &str) -> Option<Scene> {
        Scene::ALL
            .into_iter()
            .find(|sc| sc.id() == s || sc.label() == s)
    }
}

// ---------------- audio → features ----------------

/// Rasgos de la música por frame, derivados de las bandas suavizadas.
#[derive(Default)]
pub struct Audio {
    pub bass: f32,   // 0..1 promedio de las bandas graves
    pub energy: f32, // 0..1 promedio de todo el espectro
    pub beat: bool,  // golpe de graves este frame
    bass_avg: f32,
    cooldown: u32,
}

impl Audio {
    pub fn update(&mut self, bands: &[f32]) {
        if bands.is_empty() {
            return;
        }
        let nb = (bands.len() / 6).max(1);
        self.bass = bands[..nb].iter().sum::<f32>() / nb as f32;
        self.energy = bands.iter().sum::<f32>() / bands.len() as f32;
        self.bass_avg = self.bass_avg * 0.95 + self.bass * 0.05;
        self.cooldown = self.cooldown.saturating_sub(1);
        self.beat = false;
        if self.cooldown == 0 && self.bass > self.bass_avg * 1.3 + 0.06 {
            self.beat = true;
            self.cooldown = 12; // ~200ms a 60fps
        }
    }
}

// ---------------- utilidades ----------------

struct Rng(u64);

impl Rng {
    fn new() -> Rng {
        let seed = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_nanos() as u64)
            .unwrap_or(0x9E3779B97F4A7C15);
        Rng(seed | 1)
    }
    fn next(&mut self) -> u64 {
        // xorshift64*
        self.0 ^= self.0 >> 12;
        self.0 ^= self.0 << 25;
        self.0 ^= self.0 >> 27;
        self.0.wrapping_mul(0x2545F4914F6CDD1D)
    }
    /// [0,1)
    fn f(&mut self) -> f32 {
        (self.next() >> 40) as f32 / (1u64 << 24) as f32
    }
    fn range(&mut self, a: f32, b: f32) -> f32 {
        a + (b - a) * self.f()
    }
    fn below(&mut self, n: usize) -> usize {
        if n == 0 {
            0
        } else {
            (self.next() % n as u64) as usize
        }
    }
}

fn rgb(c: (u8, u8, u8)) -> Color {
    Color::Rgb(c.0, c.1, c.2)
}

fn clear(buf: &mut Buffer, area: Rect, theme: &Theme) {
    let bg = rgb(theme.bg);
    for y in area.y..area.y + area.height {
        for x in area.x..area.x + area.width {
            if let Some(c) = buf.cell_mut(Position { x, y }) {
                c.reset();
                c.set_char(' ').set_bg(bg).set_fg(bg);
            }
        }
    }
}

fn put(buf: &mut Buffer, area: Rect, x: i32, y: i32, ch: char, fg: Color) {
    if x < 0 || y < 0 || x >= area.width as i32 || y >= area.height as i32 {
        return;
    }
    let p = Position {
        x: area.x + x as u16,
        y: area.y + y as u16,
    };
    if let Some(c) = buf.cell_mut(p) {
        c.set_char(ch).set_fg(fg);
    }
}

/// Half-block: dos "píxeles" verticales por celda (▀ con fg arriba, bg abajo).
fn put2(buf: &mut Buffer, area: Rect, x: u16, y: u16, top: Color, bottom: Color) {
    let p = Position {
        x: area.x + x,
        y: area.y + y,
    };
    if let Some(c) = buf.cell_mut(p) {
        c.set_char('▀').set_fg(top).set_bg(bottom);
    }
}

// ---------------- estado por escena ----------------

pub struct SceneState {
    scene: Scene,
    rng: Rng,
    t: f32,
    // starfield: (x, y, z, sx_prev, sy_prev)
    stars: Vec<[f32; 5]>,
    warp: f32,
    // donut
    rot_a: f32,
    rot_b: f32,
    pulse: f32,
    zbuf: Vec<f32>,
    lum: Vec<f32>,
    // life
    grid: Vec<u16>,  // edad (0 = muerta)
    ghost: Vec<f32>, // rastro de células muertas
    next: Vec<u16>,
    gdim: (usize, usize),
    life_acc: f32,
    stale_steps: u32,
    last_pop: usize,
    // rain: (x, y, speed, len)
    drops: Vec<[f32; 4]>,
    splashes: Vec<[f32; 3]>, // (x, y, vida)
    rain_acc: f32,
}

impl SceneState {
    pub fn new(scene: Scene) -> SceneState {
        SceneState {
            scene,
            rng: Rng::new(),
            t: 0.0,
            stars: Vec::new(),
            warp: 0.0,
            rot_a: 0.0,
            rot_b: 0.0,
            pulse: 0.0,
            zbuf: Vec::new(),
            lum: Vec::new(),
            grid: Vec::new(),
            ghost: Vec::new(),
            next: Vec::new(),
            gdim: (0, 0),
            life_acc: 0.0,
            stale_steps: 0,
            last_pop: 0,
            drops: Vec::new(),
            splashes: Vec::new(),
            rain_acc: 0.0,
        }
    }

    /// Avanza `dt` segundos y dibuja en `area`.
    pub fn render(&mut self, buf: &mut Buffer, area: Rect, theme: &Theme, au: &Audio, dt: f32) {
        clear(buf, area, theme);
        if area.width < 4 || area.height < 3 {
            return;
        }
        let dt = dt.clamp(0.0, 0.1);
        self.t += dt;
        match self.scene {
            Scene::Starfield => self.starfield(buf, area, theme, au, dt),
            Scene::Donut => self.donut(buf, area, theme, au, dt),
            Scene::Plasma => self.plasma(buf, area, theme, au, dt),
            Scene::Life => self.life(buf, area, theme, au, dt),
            Scene::Rain => self.rain(buf, area, theme, au, dt),
        }
    }

    // ---------- estrellas ----------
    fn starfield(&mut self, buf: &mut Buffer, area: Rect, theme: &Theme, au: &Audio, dt: f32) {
        let n = (area.width as usize * area.height as usize / 16).clamp(60, 400);
        while self.stars.len() < n {
            let s = self.new_star(true);
            self.stars.push(s);
        }
        self.stars.truncate(n);

        // warp: sube instantáneo con los graves, baja lento
        let target = au.bass * 1.6 + if au.beat { 0.6 } else { 0.0 };
        self.warp = if target > self.warp {
            target
        } else {
            self.warp * 0.94 + target * 0.06
        };
        let speed = 0.12 + self.warp * 1.1;

        let (w, h) = (area.width as f32, area.height as f32);
        let (cx, cy) = (w / 2.0, h / 2.0);
        // las celdas son ~2:1 → el eje y proyecta a la mitad
        let fx = w * 0.32;
        let fy = h * 0.32 * (w / h / 2.0).clamp(0.6, 1.8);

        for i in 0..self.stars.len() {
            let [x, y, z, px, py] = self.stars[i];
            let nz = z - dt * speed;
            let sx = cx + x / nz * fx;
            let sy = cy + y / nz * fy;
            if nz <= 0.03 || sx < 0.0 || sy < 0.0 || sx >= w || sy >= h {
                self.stars[i] = self.new_star(false);
                continue;
            }
            self.stars[i] = [x, y, nz, sx, sy];
            let near = (1.0 - nz).clamp(0.0, 1.0);
            let b = near.powf(1.6);
            // estela sólo con warp alto y si la estrella se movió de verdad
            let (dx, dy) = (sx - px, sy - py);
            if self.warp > 0.55 && px >= 0.0 && dx.abs() + dy.abs() >= 1.5 {
                let ch = if dx.abs() > dy.abs() * 2.0 {
                    '─'
                } else if dy.abs() > dx.abs() * 2.0 {
                    '│'
                } else if (dx > 0.0) == (dy > 0.0) {
                    '╲'
                } else {
                    '╱'
                };
                put(
                    buf,
                    area,
                    px as i32,
                    py as i32,
                    ch,
                    theme.ramp_c(0.2 + b * 0.45),
                );
            }
            let ch = if b > 0.75 {
                '✦'
            } else if b > 0.45 {
                '•'
            } else if b > 0.2 {
                '·'
            } else {
                '.'
            };
            put(
                buf,
                area,
                sx as i32,
                sy as i32,
                ch,
                theme.ramp_c(0.25 + b * 0.75),
            );
        }
    }

    fn new_star(&mut self, anywhere: bool) -> [f32; 5] {
        let z = if anywhere {
            self.rng.range(0.1, 1.0)
        } else {
            self.rng.range(0.85, 1.0)
        };
        [
            self.rng.range(-1.0, 1.0),
            self.rng.range(-1.0, 1.0),
            z,
            -1.0,
            -1.0,
        ]
    }

    // ---------- donut ----------
    fn donut(&mut self, buf: &mut Buffer, area: Rect, theme: &Theme, au: &Audio, dt: f32) {
        let (w, h) = (area.width as usize, area.height as usize);
        self.zbuf.clear();
        self.zbuf.resize(w * h, 0.0);
        self.lum.clear();
        self.lum.resize(w * h, -1.0);

        if au.beat {
            self.pulse = 1.0;
        }
        self.pulse *= 0.9;
        self.rot_a += dt * (0.7 + au.energy * 2.5);
        self.rot_b += dt * (0.35 + au.energy * 1.2);

        let (r1, r2, k2) = (1.0f32, 2.0f32, 5.0f32);
        let scale = 1.0 + 0.14 * self.pulse;
        // 0.85: margen para el pulso y la perspectiva (si no, corta arriba)
        let k1 = (w as f32).min(2.0 * h as f32) * k2 * 3.0 / (8.0 * (r1 + r2)) * scale * 0.85;
        let (sa, ca) = self.rot_a.sin_cos();
        let (sb, cb) = self.rot_b.sin_cos();

        let mut theta = 0.0f32;
        while theta < std::f32::consts::TAU {
            let (st, ct) = theta.sin_cos();
            let mut phi = 0.0f32;
            while phi < std::f32::consts::TAU {
                let (sp, cp) = phi.sin_cos();
                let cxr = r2 + r1 * ct;
                let cyr = r1 * st;
                let x = cxr * (cb * cp + sa * sb * sp) - cyr * ca * sb;
                let y = cxr * (sb * cp - sa * cb * sp) + cyr * ca * cb;
                let z = k2 + ca * cxr * sp + cyr * sa;
                let ooz = 1.0 / z;
                let xp = (w as f32 / 2.0 + k1 * ooz * x) as i32;
                let yp = (h as f32 / 2.0 - k1 * ooz * y * 0.5) as i32;
                let l = cp * ct * sb - ca * ct * sp - sa * st + cb * (ca * st - ct * sa * sp);
                if xp >= 0 && yp >= 0 && (xp as usize) < w && (yp as usize) < h {
                    let idx = yp as usize * w + xp as usize;
                    if ooz > self.zbuf[idx] {
                        self.zbuf[idx] = ooz;
                        self.lum[idx] = l;
                    }
                }
                phi += 0.02;
            }
            theta += 0.07;
        }

        const SHADES: &[char] = &['.', ',', '-', '~', ':', ';', '=', '!', '*', '#', '$', '@'];
        for yy in 0..h {
            for xx in 0..w {
                let l = self.lum[yy * w + xx];
                if l < -0.5 {
                    continue; // vacío
                }
                let ln = (l.max(0.0) / std::f32::consts::SQRT_2).clamp(0.0, 1.0);
                let ch = SHADES[((ln * 11.0).round() as usize).min(11)];
                let c = theme.ramp_c(0.3 + ln * 0.7 + self.pulse * 0.1);
                put(buf, area, xx as i32, yy as i32, ch, c);
            }
        }
    }

    // ---------- plasma ----------
    fn plasma(&mut self, buf: &mut Buffer, area: Rect, theme: &Theme, au: &Audio, dt: f32) {
        // el tiempo propio avanza más rápido con los graves
        self.rot_a += dt * (0.5 + au.bass * 2.2);
        if au.beat {
            self.pulse = 1.0;
        }
        self.pulse *= 0.92;
        let t = self.rot_a;
        let (w, h) = (area.width, area.height);
        let (cx, cy) = (w as f32 / 2.0, h as f32); // en píxeles (2 por celda)
                                                   // oscuro por defecto: las crestas sólo se encienden con energía/beats
        let gain = 0.5 + 0.25 * au.energy.min(1.0) + 0.2 * self.pulse;
        let px = |x: f32, y: f32| -> Color {
            let v = (x * 0.14 + t).sin()
                + (y * 0.19 + t * 0.7).sin()
                + ((x * 0.1 + y * 0.15) + t * 0.45).sin()
                + (((x - cx).powi(2) + (y - cy).powi(2)).sqrt() * 0.17 - t * 1.2).sin();
            // cíclico: 0..1 sin caer nunca al fondo puro; potencia → más
            // superficie oscura y crestas finas
            let k = (0.5 + 0.5 * (v * std::f32::consts::FRAC_PI_2).sin()).powf(1.8);
            theme.ramp_c((0.08 + k * 0.92) * gain)
        };
        for y in 0..h {
            for x in 0..w {
                let fx = x as f32;
                let top = px(fx, y as f32 * 2.0);
                let bot = px(fx, y as f32 * 2.0 + 1.0);
                put2(buf, area, x, y, top, bot);
            }
        }
    }

    // ---------- vida ----------
    fn life(&mut self, buf: &mut Buffer, area: Rect, theme: &Theme, au: &Audio, dt: f32) {
        let (gw, gh) = (area.width as usize, area.height as usize * 2);
        if self.gdim != (gw, gh) {
            self.gdim = (gw, gh);
            self.grid = vec![0; gw * gh];
            self.next = vec![0; gw * gh];
            self.ghost = vec![0.0; gw * gh];
            self.life_seed(0.22);
        }
        if au.beat {
            let n = 1 + (au.bass * 3.0) as usize;
            for _ in 0..n {
                self.life_glider();
            }
        }
        // paso de simulación (más rápido con energía)
        self.life_acc += dt;
        let step = 0.11 - au.energy.min(1.0) * 0.05;
        if self.life_acc >= step {
            self.life_acc = 0.0;
            self.life_step();
        }
        for g in self.ghost.iter_mut() {
            *g *= 0.93;
        }

        let bg = rgb(theme.bg);
        let color = |s: &SceneState, i: usize| -> Color {
            let age = s.grid[i];
            if age > 0 {
                // recién nacida = brillante; vieja = primario estable
                let k = 1.0 - (age.min(30) as f32 / 30.0) * 0.45;
                theme.ramp_c(0.5 + k * 0.5)
            } else if s.ghost[i] > 0.04 {
                theme.ramp_c(s.ghost[i] * 0.35)
            } else {
                bg
            }
        };
        for y in 0..area.height as usize {
            for x in 0..gw {
                let top = color(self, (y * 2) * gw + x);
                let bot = color(self, (y * 2 + 1) * gw + x);
                put2(buf, area, x as u16, y as u16, top, bot);
            }
        }
    }

    fn life_seed(&mut self, density: f32) {
        for i in 0..self.grid.len() {
            self.grid[i] = if self.rng.f() < density { 1 } else { 0 };
        }
    }

    fn life_glider(&mut self) {
        let (gw, gh) = self.gdim;
        if gw < 5 || gh < 5 {
            return;
        }
        const SHAPES: [&[(usize, usize)]; 3] = [
            &[(1, 0), (2, 1), (0, 2), (1, 2), (2, 2)], // planeador
            &[(1, 0), (2, 0), (0, 1), (1, 1), (1, 2)], // R-pentomino
            &[(0, 0), (1, 0), (2, 0), (0, 1), (3, 1), (0, 2)], // semilla rara
        ];
        let shape = SHAPES[self.rng.below(SHAPES.len())];
        let flip_x = self.rng.f() < 0.5;
        let flip_y = self.rng.f() < 0.5;
        let ox = self.rng.below(gw);
        let oy = self.rng.below(gh);
        for &(dx, dy) in shape {
            let dx = if flip_x { 3 - dx } else { dx };
            let dy = if flip_y { 2 - dy.min(2) } else { dy };
            let x = (ox + dx) % gw;
            let y = (oy + dy) % gh;
            self.grid[y * gw + x] = 1;
        }
    }

    fn life_step(&mut self) {
        let (gw, gh) = self.gdim;
        let mut pop = 0usize;
        for y in 0..gh {
            let ym = (y + gh - 1) % gh;
            let yp = (y + 1) % gh;
            for x in 0..gw {
                let xm = (x + gw - 1) % gw;
                let xp = (x + 1) % gw;
                let alive = |xx: usize, yy: usize| (self.grid[yy * gw + xx] > 0) as u8;
                let n = alive(xm, ym)
                    + alive(x, ym)
                    + alive(xp, ym)
                    + alive(xm, y)
                    + alive(xp, y)
                    + alive(xm, yp)
                    + alive(x, yp)
                    + alive(xp, yp);
                let i = y * gw + x;
                let cur = self.grid[i];
                self.next[i] = match (cur > 0, n) {
                    (true, 2) | (true, 3) => cur.saturating_add(1),
                    (false, 3) => 1,
                    _ => {
                        if cur > 0 {
                            self.ghost[i] = 1.0;
                        }
                        0
                    }
                };
                if self.next[i] > 0 {
                    pop += 1;
                }
            }
        }
        std::mem::swap(&mut self.grid, &mut self.next);

        // estancada (población fija o casi vacía) → resembrar
        let total = gw * gh;
        if pop.abs_diff(self.last_pop) <= 2 {
            self.stale_steps += 1;
        } else {
            self.stale_steps = 0;
        }
        self.last_pop = pop;
        if pop < total / 60 || self.stale_steps > 90 {
            self.stale_steps = 0;
            for _ in 0..(total / 120).max(4) {
                self.life_glider();
            }
            // salpicón aleatorio extra para no morir de nuevo enseguida
            for _ in 0..total / 12 {
                let i = self.rng.below(total);
                self.grid[i] = 1;
            }
        }
    }

    // ---------- lluvia ----------
    fn rain(&mut self, buf: &mut Buffer, area: Rect, theme: &Theme, au: &Audio, dt: f32) {
        let (w, h) = (area.width as f32, area.height as f32);
        // gotas por segundo: base tranquila + intensidad con el volumen
        let rate =
            (w / 100.0) * (25.0 + au.energy.min(1.0) * 260.0 + if au.beat { 40.0 } else { 0.0 });
        self.rain_acc += rate * dt;
        while self.rain_acc >= 1.0 {
            self.rain_acc -= 1.0;
            let speed = self.rng.range(14.0, 30.0) * (1.0 + au.bass * 0.6);
            let len = self.rng.range(2.0, 6.0);
            self.drops.push([
                self.rng.range(0.0, w),
                self.rng.range(-4.0, 0.0),
                speed,
                len,
            ]);
        }
        let mut splashes = std::mem::take(&mut self.splashes);
        self.drops.retain_mut(|d| {
            d[1] += d[2] * dt;
            if d[1] >= h - 1.0 {
                splashes.push([d[0], h - 1.0, 1.0]);
                false
            } else {
                true
            }
        });
        for d in &self.drops {
            let x = d[0] as i32;
            let head = d[1];
            let len = d[3] as i32;
            let depth = (d[2] - 14.0) / 16.0; // gotas rápidas = más cerca = más brillantes
            for k in 0..=len {
                let y = head as i32 - k;
                let fade = 1.0 - k as f32 / (len as f32 + 1.0);
                let ch = if k == 0 { '│' } else { '╎' };
                let c = theme.ramp_c((0.25 + depth * 0.35 + fade * 0.4) * fade.max(0.35));
                put(buf, area, x, y, ch, c);
            }
        }
        for s in splashes.iter_mut() {
            s[2] -= dt * 3.0;
            let life = s[2].max(0.0);
            let (x, y) = (s[0] as i32, s[1] as i32);
            let spread = ((1.0 - life) * 3.0) as i32;
            let c = theme.ramp_c(0.25 + life * 0.6);
            if spread == 0 {
                put(buf, area, x, y, 'o', c);
            } else {
                put(buf, area, x - spread, y, '.', c);
                put(buf, area, x + spread, y, '.', c);
                if spread == 1 {
                    put(buf, area, x, y - 1, '\'', c);
                }
            }
        }
        splashes.retain(|s| s[2] > 0.0);
        self.splashes = splashes;
    }
}
