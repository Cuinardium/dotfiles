//! Pool de visualizers: cada estilo es una entrada; el launcher abre el que
//! fijes con 'c' (default: video). Se suman / pisan / apagan desde un config
//! plano (~/.config/mixtape/viz.tsv) sin tocar código:
//!
//!   nombre<TAB>tipo<TAB>param
//!
//! Tipos:
//!   video                 ventanita mpv con el video (fallback: espejado)
//!   aleatorio             sorteo entre todo lo que no es video
//!   espejado              espectro espejado propio (ratatui + cava raw)
//!   escena<TAB>id         escena ASCII propia: starfield|donut|plasma|life|rain
//!   exec<TAB>comando      cualquier programa full-terminal (neo-matrix…);
//!                         {c0}..{c15} {fg} {bg} → hex del tema (rrggbb),
//!                         {#c4} → #rrggbb. Hot reload = restart con colores nuevos.
//!   video-embed<TAB>url   sakuga: mpv muted con ese video junto al espejado
//!   off                   apaga una entrada por nombre (p.ej. `acuario<TAB>off`)

use std::fs;
use std::path::PathBuf;

use crate::scenes::{self, Scene};

#[derive(Clone, PartialEq)]
pub enum VizKind {
    /// ventanita mpv con el video del stream (default)
    Video,
    /// sorteo entre los estilos no-video
    Random,
    Mirror,
    Scene(Scene),
    /// comando full-terminal (plantilla con colores del tema)
    Exec(String),
    /// mpv muted corriendo un video fijo como "visual" (sakuga MADs)
    VideoEmbed(String),
}

#[derive(Clone)]
pub struct VizEntry {
    pub name: String,
    pub kind: VizKind,
}

impl VizEntry {
    fn new(name: &str, kind: VizKind) -> VizEntry {
        VizEntry {
            name: name.into(),
            kind,
        }
    }
    pub fn mirror() -> VizEntry {
        VizEntry::new("espejado", VizKind::Mirror)
    }
}

/// Visualizers de la comunidad (full-terminal, aptos para la kitty viz chica).
/// Entran solos al pool si el binario está instalado. Probados y descartados
/// por el usuario: cava, cbonsai, pipes-rs, lavat, asciiquarium, astroterm.
const COMMUNITY: &[(&str, &str)] = &[
    // el paquete AUR instala el binario como neo-matrix (--program-suffix);
    // {neo_colors} = colorfile generado con el gradiente del tema
    (
        "matrix",
        "neo-matrix --colorfile={neo_colors} --charset=katakana --speed=10 --density=0.75",
    ),
];

fn config_path() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_else(|_| ".".into());
    let dir = PathBuf::from(home).join(".config/mixtape");
    let _ = fs::create_dir_all(&dir);
    dir.join("viz.tsv")
}

fn which(bin: &str) -> bool {
    if bin.contains('/') {
        return PathBuf::from(bin).exists();
    }
    std::env::var("PATH")
        .map(|p| p.split(':').any(|d| PathBuf::from(d).join(bin).exists()))
        .unwrap_or(false)
}

/// Primer token ejecutable de un comando (saltea asignaciones VAR=x).
fn cmd_bin(cmd: &str) -> &str {
    cmd.split_whitespace()
        .find(|t| !t.contains('='))
        .unwrap_or("")
}

fn kind_available(kind: &VizKind) -> bool {
    match kind {
        VizKind::Exec(cmd) => which(cmd_bin(cmd)),
        _ => true,
    }
}

const TSV_DOC: &str = "\
# mixtape visualizers — 'c' en el launcher cicla entre todos (default: video)
# formato:  nombre<TAB>tipo<TAB>param      (mismo nombre = pisa al default)
# tipos: video | aleatorio | espejado | escena <id> | exec <comando>
#        video-embed <url> | off
# escenas propias: starfield donut plasma life rain
# exec: {c0}..{c15} {fg} {bg} se reemplazan por el hex del tema (rrggbb);
#       {#c4} da #rrggbb. Al cambiar el wallpaper se reinicia con colores nuevos.
# ejemplos:
# matrix\toff
# relojito\texec\ttty-clock -c -C 5
# sakuga-mad\tvideo-embed\thttps://www.youtube.com/watch?v=XXXXXXXXXXX
";

/// Defaults + entradas del tsv, en el orden del ciclo de 'c'.
pub fn load() -> Vec<VizEntry> {
    let mut entries = vec![
        VizEntry::new("video", VizKind::Video),
        VizEntry::new("aleatorio", VizKind::Random),
        VizEntry::mirror(),
    ];
    for sc in Scene::ALL {
        entries.push(VizEntry::new(sc.label(), VizKind::Scene(sc)));
    }
    for (name, cmd) in COMMUNITY {
        entries.push(VizEntry::new(name, VizKind::Exec((*cmd).into())));
    }

    let text = fs::read_to_string(config_path()).unwrap_or_default();
    let has_active = text
        .lines()
        .any(|l| !l.trim().is_empty() && !l.trim().starts_with('#'));
    for line in text.lines() {
        let l = line.trim();
        if l.is_empty() || l.starts_with('#') {
            continue;
        }
        let mut parts = l.splitn(3, '\t');
        let name = parts.next().unwrap_or("").trim().to_string();
        let kind = parts.next().unwrap_or("").trim().to_string();
        let param = parts.next().unwrap_or("").trim().to_string();
        if name.is_empty() {
            continue;
        }
        if kind == "off" {
            entries.retain(|e| e.name != name);
            continue;
        }
        let kind = match kind.as_str() {
            "video" => VizKind::Video,
            "aleatorio" | "random" => VizKind::Random,
            "espejado" | "tui-mirror" => VizKind::Mirror,
            "escena" | "scene" => match Scene::from_id(&param) {
                Some(sc) => VizKind::Scene(sc),
                None => continue,
            },
            "exec" if !param.is_empty() => VizKind::Exec(param),
            "video-embed" if !param.is_empty() => VizKind::VideoEmbed(param),
            _ => continue,
        };
        match entries.iter_mut().find(|e| e.name == name) {
            Some(e) => e.kind = kind,
            None => entries.push(VizEntry { name, kind }),
        }
    }
    entries.retain(|e| kind_available(&e.kind));

    // doc al día si el tsv no tiene entradas propias (no pisa tu config)
    if !has_active && text != TSV_DOC {
        let _ = fs::write(config_path(), TSV_DOC);
    }
    entries
}

/// Sorteo entre los estilos que no son video ni "aleatorio".
pub fn random_pick() -> Option<VizEntry> {
    let entries: Vec<VizEntry> = load()
        .into_iter()
        .filter(|e| !matches!(e.kind, VizKind::Video | VizKind::Random))
        .collect();
    if entries.is_empty() {
        return None;
    }
    let n = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.subsec_nanos() as usize)
        .unwrap_or(0);
    entries.get(n % entries.len()).cloned()
}

/// Traduce la selección del launcher a lo que efectivamente se abre:
/// video sin pista de video → espejado; aleatorio → sorteo.
pub fn resolve_pick(pick: &VizEntry, has_video: bool) -> VizEntry {
    match pick.kind {
        VizKind::Video if has_video => pick.clone(),
        VizKind::Video => VizEntry::mirror(),
        VizKind::Random => random_pick().unwrap_or_else(VizEntry::mirror),
        _ => pick.clone(),
    }
}

/// pidfile del proceso que "es dueño" del audio actual (mpv suelto o kitty-viz).
pub fn owner_pidfile() -> PathBuf {
    std::env::temp_dir().join("mixtape-media.pid")
}

/// Mata al owner anterior (si vive y es nuestro). "Siempre ventana nueva".
pub fn kill_previous_owner() {
    let path = owner_pidfile();
    let Ok(text) = fs::read_to_string(&path) else {
        return;
    };
    let Ok(pid) = text.trim().parse::<u32>() else {
        return;
    };
    let ours = fs::read_to_string(format!("/proc/{pid}/cmdline"))
        .map(|c| c.contains("mixtape") || c.contains("mpv"))
        .unwrap_or(false);
    if ours {
        let _ = kill_tree(pid);
    }
    let _ = fs::remove_file(&path);
}

fn kill_tree(pid: u32) -> Result<(), String> {
    use std::process::Command;
    // -TERM al pid (kitty muere → su mpv child recibe SIGHUP, como lofi.sh)
    Command::new("kill")
        .arg(pid.to_string())
        .output()
        .map_err(|e| e.to_string())?;
    std::thread::sleep(std::time::Duration::from_millis(150));
    let alive = PathBuf::from(format!("/proc/{pid}")).exists();
    if alive {
        Command::new("kill")
            .arg("-9")
            .arg(pid.to_string())
            .output()
            .map_err(|e| e.to_string())?;
    }
    Ok(())
}

pub fn write_owner(pid: u32) {
    let _ = fs::write(owner_pidfile(), pid.to_string());
}

// ================================================================
// ============ ejecución de la ventana visualizer ===============
// ================================================================

use std::collections::VecDeque;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

use crate::player::IpcMsg;
use crate::theme::Theme;
use crate::{cava, player, sources};

/// Desacopla el proceso de la sesión/tty del launcher: al cerrarse la kitty
/// launcher, el kernel SIGHUPea su grupo — el owner debe sobrevivir en su
/// propia sesión (mpv-video y la kitty viz).
fn detach_session(cmd: &mut Command) {
    use std::os::unix::process::CommandExt;
    unsafe {
        cmd.pre_exec(|| {
            // falla sólo si ya somos session leader — irrelevante acá
            let _ = libc::setsid();
            Ok(())
        });
    }
}

pub struct VizMedia {
    pub style: String,       // mirror | scene:<id> | exec
    pub cmd: Option<String>, // exec: plantilla del comando
    pub url: String,         // stream (resuelto si yt; directo si radio)
    pub title: String,
    pub duration: f64,
    pub rd_seed: Option<String>, // radio infinita: id del seed
    pub embed: Option<String>,   // video-visual (sakuga): url yt
}

/// `mixtape viz --style=… --url=… --title=… [--dur=] [--rd-seed=] [--embed=] [--cmd=]`
pub fn viz_main(args: &[String]) -> i32 {
    let mut media = VizMedia {
        style: "mirror".into(),
        cmd: None,
        url: String::new(),
        title: "Mixtape".into(),
        duration: 0.0,
        rd_seed: None,
        embed: None,
    };
    for a in args {
        if let Some(v) = a.strip_prefix("--style=") {
            media.style = v.into();
        } else if let Some(v) = a.strip_prefix("--url=") {
            media.url = v.into();
        } else if let Some(v) = a.strip_prefix("--title=") {
            media.title = v.into();
        } else if let Some(v) = a.strip_prefix("--dur=") {
            media.duration = v.parse().unwrap_or(0.0);
        } else if let Some(v) = a.strip_prefix("--rd-seed=") {
            media.rd_seed = Some(v.into());
        } else if let Some(v) = a.strip_prefix("--embed=") {
            media.embed = Some(v.into());
        } else if let Some(v) = a.strip_prefix("--cmd=") {
            media.cmd = Some(v.into());
        }
    }
    if media.url.is_empty() {
        eprintln!("viz: falta --url");
        return 1;
    }
    let result = match media.style.as_str() {
        "mirror" => run_tui(&media, VizKind::Mirror),
        "exec" => match media.cmd.clone() {
            Some(tpl) => run_tui(&media, VizKind::Exec(tpl)),
            None => Err("exec sin --cmd".into()),
        },
        s => match s.strip_prefix("scene:").and_then(Scene::from_id) {
            Some(sc) => run_tui(&media, VizKind::Scene(sc)),
            None => {
                eprintln!("viz: estilo desconocido {s}");
                Err("estilo desconocido".into())
            }
        },
    };
    match result {
        Ok(()) => 0,
        Err(e) => {
            eprintln!("viz: {e}");
            1
        }
    }
}

/// Kitty que corre `mixtape viz` con el estilo elegido. Devuelve el pid
/// (owner: cerrar la kitty → SIGHUP → mpv child muere).
pub fn spawn_viz_kitty(
    entry: &VizEntry,
    url: &str,
    title: &str,
    dur: f64,
    rd_seed: Option<&str>,
) -> Option<u32> {
    let (style, cmd_tpl, embed) = match &entry.kind {
        VizKind::Mirror => ("mirror".to_string(), None, None),
        // el sakuga suena como espejado (es la UI que maneja extras)
        VizKind::VideoEmbed(u) => ("mirror".to_string(), None, Some(u.clone())),
        VizKind::Scene(sc) => (format!("scene:{}", sc.id()), None, None),
        VizKind::Exec(c) => ("exec".to_string(), Some(c.clone()), None),
        // los resuelve resolve_pick antes de llegar acá
        VizKind::Video | VizKind::Random => return None,
    };
    let mut cmd = Command::new("kitty");
    // sin ligaduras: el ASCII art (donut, acuario…) se rompe con != → ≠ etc.
    cmd.args([
        "--class",
        "mixtape.viz",
        "--title=Mixtape Viz",
        "-o",
        "disable_ligatures=always",
        "-e",
        "mixtape",
        "viz",
    ]);
    cmd.arg(format!("--style={style}"));
    cmd.arg(format!("--url={url}"));
    cmd.arg(format!("--title={title}"));
    cmd.arg(format!("--dur={dur}"));
    if let Some(seed) = rd_seed {
        cmd.arg(format!("--rd-seed={seed}"));
    }
    if let Some(e) = embed {
        cmd.arg(format!("--embed={e}"));
    }
    if let Some(c) = cmd_tpl {
        cmd.arg(format!("--cmd={c}"));
    }
    cmd.stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null());
    detach_session(&mut cmd);
    let child = cmd.spawn().ok()?;
    Some(child.id())
}

/// VIDEO: mpv en su ventanita — dueño absoluto (cerrarla = para la música).
pub fn spawn_mpv_video(url: &str, title: &str) -> Option<u32> {
    let mut cmd = Command::new("mpv");
    cmd.arg(format!("--force-media-title={title}"))
        .arg("--title=Mixtape")
        .arg("--no-terminal")
        // --no-terminal también calla los errores: van al log
        .arg(format!(
            "--log-file={}",
            std::env::temp_dir().join("mixtape-mpv-owner.log").display()
        ))
        .arg(url);
    cmd.stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null());
    detach_session(&mut cmd);
    let child = cmd.spawn().ok()?;
    Some(child.id())
}

fn quit_on_signals() -> Result<Arc<AtomicBool>, Box<dyn std::error::Error>> {
    let quit_flag = Arc::new(AtomicBool::new(false));
    for sig in [
        signal_hook::consts::SIGINT,
        signal_hook::consts::SIGTERM,
        signal_hook::consts::SIGHUP,
    ] {
        signal_hook::flag::register(sig, Arc::clone(&quit_flag))?;
    }
    Ok(quit_flag)
}

/// mpv audio-only como child del viz (cerrar la kitty = para el audio).
fn start_player(
    media: &VizMedia,
) -> Result<(player::Player, std::sync::mpsc::Receiver<IpcMsg>), Box<dyn std::error::Error>> {
    let mut player = player::Player::spawn("no")?;
    let (ipc_tx, ipc_rx) = std::sync::mpsc::channel::<IpcMsg>();
    player.start_reader(ipc_tx);
    player.loadfile(&media.url);
    player.set_title(&media.title);
    player.send(r#"{"command":["set_property","pause",false]}"#);
    Ok((player, ipc_rx))
}

// ---------------- TUI propia: espejado + escenas ----------------

struct TuiState {
    title: String,
    pos: f64,
    duration: f64,
    paused: bool,
    volume: i64,
    has_audio: bool,
    dead: bool,
    rd_queue: VecDeque<sources::Track>,
    rd_active: bool,
    rd_pending: bool,
    rd_loading: bool,
    rd_last: Option<String>,
    bands: Vec<f32>,
    peaks: Vec<f32>,
    audio: scenes::Audio,
    embed_done: bool,
    /// 'h' oculta/muestra la barra de estado en las escenas
    hud: bool,
}

fn run_tui(media: &VizMedia, initial: VizKind) -> Result<(), Box<dyn std::error::Error>> {
    let quit_flag = quit_on_signals()?;
    let mut terminal = ratatui::init();
    let res = tui_loop(&mut terminal, media, initial, quit_flag);
    ratatui::restore();
    let _ = fs::remove_file(
        std::env::temp_dir().join(format!("mixtape-neo-{}.colors", std::process::id())),
    );
    res
}

/// Ciclo de 'c' dentro del viz: espejado, escenas y externos (exec) del
/// pool, en el orden del launcher. La radio ∞ no entra a los externos: su
/// cola avanza en este loop, que queda en pausa mientras corre el programa.
fn viz_cycle(initial: &VizKind, radio: bool) -> (Vec<VizEntry>, usize) {
    let mut cycle: Vec<VizEntry> = load()
        .into_iter()
        .filter(|e| match e.kind {
            VizKind::Mirror | VizKind::Scene(_) => true,
            VizKind::Exec(_) => !radio,
            _ => false,
        })
        .collect();
    let idx = match cycle.iter().position(|e| &e.kind == initial) {
        Some(i) => i,
        None => {
            // estilo fuera del pool (p.ej. sakuga → espejado): entra primero
            cycle.insert(0, VizEntry::new("espejado", initial.clone()));
            0
        }
    };
    (cycle, idx)
}

/// Externo inline: suspende la TUI, le presta la terminal al programa y
/// vuelve cuando sale (q). mpv sigue sonando. Hot reload de colores:
/// cambio de wallpaper → se reinicia con la paleta nueva.
fn run_exec_inline(
    terminal: &mut ratatui::DefaultTerminal,
    tpl: &str,
    theme: &mut Theme,
    quit_flag: &AtomicBool,
) -> Result<(), Box<dyn std::error::Error>> {
    let spawn = |th: &Theme| {
        Command::new("sh")
            .arg("-c")
            .arg(format!("exec {}", fill_colors(tpl, th)))
            .current_dir(std::env::temp_dir())
            .spawn()
    };
    ratatui::restore();
    let mut child = spawn(theme);
    if let Ok(c) = child.as_mut() {
        loop {
            if quit_flag.load(Ordering::Relaxed) {
                let _ = c.kill();
                let _ = c.wait();
                break;
            }
            if c.try_wait()?.is_some() {
                break;
            }
            if theme.stale() {
                *theme = Theme::load();
                let _ = c.kill();
                let _ = c.wait();
                print!("\x1b[0m\x1b[2J\x1b[H");
                match spawn(theme) {
                    Ok(n) => *c = n,
                    Err(_) => break,
                }
            }
            std::thread::sleep(std::time::Duration::from_millis(150));
        }
    }
    // cerrando (ventana cerrada / SIGTERM): no tiene sentido rearmar la TUI
    if !quit_flag.load(Ordering::Relaxed) {
        *terminal = ratatui::init();
        // OJO: NO usar terminal.clear() — consulta la posición del cursor
        // (ESC[6n) y crossterm lee stdin esperando la respuesta: se traga
        // las teclas que lleguen y, sin respuesta, bloquea 2s. El backend
        // borra la pantalla sin consultar nada.
        ratatui::backend::Backend::clear(terminal.backend_mut())?;
    }
    child.map(|_| ()).map_err(|e| e.into())
}

fn tui_loop(
    terminal: &mut ratatui::DefaultTerminal,
    media: &VizMedia,
    initial: VizKind,
    quit_flag: Arc<AtomicBool>,
) -> Result<(), Box<dyn std::error::Error>> {
    let mut theme = Theme::load();
    let (mut player, ipc_rx) = start_player(media)?;
    let (cycle, mut cur) = viz_cycle(&initial, media.rd_seed.is_some());
    let mut scene_st: Option<scenes::SceneState> = None;
    let mut pending_exec: Option<String> = None;
    // cartel "viz: nombre" unos segundos tras ciclar
    let mut viz_notice: Option<(String, std::time::Instant)> = None;
    let apply = |idx: usize,
                 scene_st: &mut Option<scenes::SceneState>,
                 pending_exec: &mut Option<String>| {
        match &cycle[idx].kind {
            VizKind::Scene(sc) => *scene_st = Some(scenes::SceneState::new(*sc)),
            VizKind::Exec(cmd) => *pending_exec = Some(cmd.clone()),
            _ => *scene_st = None,
        }
    };
    apply(cur, &mut scene_st, &mut pending_exec);

    let mut st = TuiState {
        title: media.title.clone(),
        pos: 0.0,
        duration: media.duration,
        paused: false,
        volume: 100,
        has_audio: false,
        dead: false,
        rd_queue: VecDeque::new(),
        rd_active: media.rd_seed.is_some(),
        rd_pending: false,
        rd_loading: false,
        rd_last: media.rd_seed.clone(),
        bands: vec![0.0; cava::BARS],
        peaks: Vec::new(),
        audio: scenes::Audio::default(),
        embed_done: false,
        hud: true,
    };

    // radio infinita: cola del autoplay del algoritmo
    let (rd_tx, rd_rx) = std::sync::mpsc::channel::<Result<Vec<sources::Track>, String>>();
    let (stream_tx, stream_rx) =
        std::sync::mpsc::channel::<(String, Result<(String, bool), String>)>();
    if let Some(seed) = &media.rd_seed {
        st.rd_loading = true;
        let seed = seed.clone();
        let tx = rd_tx.clone();
        std::thread::spawn(move || {
            let _ = tx.send(sources::fetch_rd(&seed));
        });
    }

    // espectro: cava en modo raw capturando el monitor del sink
    let (cava_tx, cava_rx) = std::sync::mpsc::channel::<Vec<u16>>();
    let mut cava_proc = cava::spawn(cava_tx);

    let mut exit = false;
    let mut tick: u32 = 0;
    let mut last = std::time::Instant::now();
    loop {
        if exit || quit_flag.load(Ordering::Relaxed) {
            break;
        }

        // input (propio: crossterm se cuelga al 100% si la kitty se cierra)
        use ratatui::crossterm::event::KeyCode;
        let keys = match crate::tty_input::poll_keys(14) {
            crate::tty_input::Input::Hangup => break, // ventana cerrada
            crate::tty_input::Input::Keys(k) => k,
        };
        {
            for code in keys {
                {
                    match code {
                        KeyCode::Char('q') | KeyCode::Esc => exit = true,
                        KeyCode::Char(' ') => player.toggle_pause(),
                        KeyCode::Char('h') => st.hud = !st.hud,
                        KeyCode::Char(ch @ ('c' | 'C')) if cycle.len() > 1 => {
                            let n = cycle.len();
                            cur = if ch == 'c' {
                                (cur + 1) % n
                            } else {
                                (cur + n - 1) % n
                            };
                            apply(cur, &mut scene_st, &mut pending_exec);
                            viz_notice = Some((cycle[cur].name.clone(), std::time::Instant::now()));
                        }
                        KeyCode::Right if st.duration > 0.0 => player.seek(10.0),
                        KeyCode::Left if st.duration > 0.0 => player.seek(-10.0),
                        KeyCode::Char('-') | KeyCode::Char('_') => player.volume(-5),
                        KeyCode::Char('+') | KeyCode::Char('=') => player.volume(5),
                        _ => {}
                    }
                }
            }
        }

        // ipc de mpv
        while let Ok(msg) = ipc_rx.try_recv() {
            match msg {
                IpcMsg::Eof => st.dead = true,
                IpcMsg::Line(l) => {
                    let Ok(v) = serde_json::from_str::<serde_json::Value>(&l) else {
                        continue;
                    };
                    let Some(ev) = v.get("event").and_then(|e| e.as_str()) else {
                        continue;
                    };
                    match ev {
                        "property-change" => {
                            let name = v.get("name").and_then(|n| n.as_str()).unwrap_or("");
                            let data = v.get("data");
                            match name {
                                "media-title" => {
                                    if let Some(t) = data.and_then(|d| d.as_str()) {
                                        if !t.is_empty() {
                                            st.title = t.to_string();
                                        }
                                    }
                                }
                                "pause" => {
                                    st.paused = data.and_then(|d| d.as_bool()).unwrap_or(false)
                                }
                                "time-pos" => st.pos = data.and_then(|d| d.as_f64()).unwrap_or(0.0),
                                "duration" => {
                                    st.duration = data.and_then(|d| d.as_f64()).unwrap_or(0.0)
                                }
                                "volume" => {
                                    st.volume = data.and_then(|d| d.as_i64()).unwrap_or(100)
                                }
                                _ => {}
                            }
                        }
                        "file-loaded" => st.has_audio = true,
                        "end-file" => {
                            let reason = v.get("reason").and_then(|r| r.as_str()).unwrap_or("");
                            if reason == "eof" && st.rd_active {
                                if st.rd_queue.is_empty() {
                                    st.rd_pending = true;
                                } else {
                                    rd_advance(&mut st, &stream_tx, &rd_tx);
                                }
                            }
                        }
                        _ => {}
                    }
                }
            }
        }

        // cola RD
        while let Ok(res) = rd_rx.try_recv() {
            st.rd_loading = false;
            if let Ok(items) = res {
                let last_id = st.rd_last.clone();
                st.rd_queue = items
                    .into_iter()
                    .skip_while(|t| Some(t.id.clone()) == last_id)
                    .collect();
                if st.rd_pending {
                    st.rd_pending = false;
                    rd_advance(&mut st, &stream_tx, &rd_tx);
                }
            }
        }

        // siguiente track de la radio ∞ (resolve audio-only)
        while let Ok((_id, res)) = stream_rx.try_recv() {
            if let Ok((url, _has_video)) = res {
                let title = st
                    .rd_queue
                    .front()
                    .map(|t| t.title.clone())
                    .unwrap_or_default();
                player.loadfile(&url);
                if !title.is_empty() {
                    player.set_title(&title);
                    st.title = title;
                    let _ = st.rd_queue.pop_front();
                }
                player.send(r#"{"command":["set_property","pause",false]}"#);
                st.pos = 0.0;
                st.has_audio = false;
            }
        }

        // espectro: attack directo, decay suave
        while let Ok(bars) = cava_rx.try_recv() {
            for (i, v) in bars.iter().enumerate().take(st.bands.len()) {
                let norm = *v as f32 / 65535.0;
                st.bands[i] = if norm > st.bands[i] {
                    norm
                } else {
                    st.bands[i] * 0.82 + norm * 0.18
                };
            }
        }
        // en pausa el monitor sigue capturando otras apps: que la escena se calme
        if st.paused {
            for b in st.bands.iter_mut() {
                *b *= 0.9;
            }
        }
        st.audio.update(&st.bands);

        // sakuga embed: mpv muted con el video-visual, muere con el viz
        if let Some(embed) = &media.embed {
            if !st.embed_done {
                st.embed_done = true;
                let url = embed.clone();
                std::thread::spawn(move || {
                    if let Ok((vurl, has_video)) = sources::resolve_stream_url(&url) {
                        if has_video {
                            let _ = Command::new("mpv")
                                .arg("--mute=yes")
                                .arg("--loop-file=inf")
                                .arg("--no-terminal")
                                .arg(vurl)
                                .stdin(Stdio::null())
                                .spawn();
                        }
                    }
                });
            }
        }

        // hot reload del tema
        if tick % 25 == 0 && theme.stale() {
            theme = Theme::load();
        }

        // externo del ciclo: corre en la terminal hasta que sale (q) y el
        // ciclo sigue en el próximo estilo
        if let Some(cmd) = pending_exec.take() {
            let _ = run_exec_inline(terminal, &cmd, &mut theme, &quit_flag);
            if quit_flag.load(Ordering::Relaxed) {
                break;
            }
            if cycle.len() > 1 {
                cur = (cur + 1) % cycle.len();
            }
            apply(cur, &mut scene_st, &mut pending_exec);
            viz_notice = Some((cycle[cur].name.clone(), std::time::Instant::now()));
            while cava_rx.try_recv().is_ok() {} // frames viejos
            last = std::time::Instant::now();
            continue;
        }
        if viz_notice
            .as_ref()
            .is_some_and(|(_, t)| t.elapsed().as_secs_f32() > 2.5)
        {
            viz_notice = None;
        }

        let now = std::time::Instant::now();
        let dt = now.duration_since(last).as_secs_f32();
        last = now;
        let notice = viz_notice.as_ref().map(|(n, _)| n.as_str());
        terminal.draw(|f| {
            match scene_st.as_mut() {
                Some(sc) => draw_scene(f, &st, &theme, media, sc, dt),
                None => draw_mirror(f, &mut st, &theme, media, dt),
            }
            if let Some(name) = notice {
                draw_viz_notice(f, name, &theme);
            }
        })?;
        tick = tick.wrapping_add(1);
    }

    if let Some(p) = cava_proc.as_mut() {
        p.kill();
    }
    player.quit();
    player.kill();
    Ok(())
}

fn rd_advance(
    st: &mut TuiState,
    stream_tx: &std::sync::mpsc::Sender<(String, Result<(String, bool), String>)>,
    rd_tx: &std::sync::mpsc::Sender<Result<Vec<sources::Track>, String>>,
) {
    if let Some(next) = st.rd_queue.front().cloned() {
        st.rd_last = Some(next.id.clone());
        let id = next.id.clone();
        let url = next.url.clone();
        let tx = stream_tx.clone();
        std::thread::spawn(move || {
            let _ = tx.send((id, sources::resolve_audio_url(&url)));
        });
    } else if !st.rd_loading {
        st.rd_loading = true;
        if let Some(last) = st.rd_last.clone() {
            let tx = rd_tx.clone();
            std::thread::spawn(move || {
                let _ = tx.send(sources::fetch_rd(&last));
            });
        }
    }
}

/// Spans del estado: ▶ título  pos/dur · vol · ∞ cola · visual
fn status_spans<'a>(
    st: &TuiState,
    theme: &Theme,
    media: &VizMedia,
) -> Vec<ratatui::text::Span<'a>> {
    use ratatui::style::{Modifier, Style};
    use ratatui::text::Span;
    let fg = theme.rgb(&theme.fg);
    let state = if !st.has_audio && !st.dead {
        "◌ resolviendo… "
    } else if st.paused || st.dead {
        "⏸ "
    } else {
        "▶ "
    };
    let mut spans = vec![
        Span::styled(state, Style::default().fg(theme.c(4))),
        Span::styled(
            st.title.clone(),
            Style::default().fg(fg).add_modifier(Modifier::BOLD),
        ),
    ];
    if st.duration > 0.0 {
        spans.push(Span::styled(
            format!("  {} / {}", fmt_time(st.pos), fmt_time(st.duration)),
            Style::default().fg(theme.c(6)),
        ));
    }
    spans.push(Span::styled(
        format!("  · vol {}%", st.volume),
        Style::default().fg(theme.c(8)),
    ));
    if st.rd_active {
        spans.push(Span::styled(
            format!("  · ∞ cola {}", st.rd_queue.len()),
            Style::default().fg(theme.c(13)),
        ));
    }
    if media.embed.is_some() {
        spans.push(Span::styled("  · 󰈈visual", Style::default().fg(theme.c(3))));
    }
    spans
}

fn draw_mirror(
    f: &mut ratatui::Frame,
    st: &mut TuiState,
    theme: &Theme,
    media: &VizMedia,
    dt: f32,
) {
    use ratatui::layout::{Constraint, Layout};
    use ratatui::style::Style;
    use ratatui::text::{Line, Span};
    use ratatui::widgets::Paragraph;

    let bg = theme.rgb(&theme.bg);
    let area = f.area();
    f.render_widget(Paragraph::new("").style(Style::default().bg(bg)), area);

    let rows = Layout::vertical([
        Constraint::Length(2),
        Constraint::Min(6),
        Constraint::Length(1),
    ])
    .split(area);

    f.render_widget(
        Paragraph::new(Line::from(status_spans(st, theme, media)).centered())
            .wrap(ratatui::widgets::Wrap { trim: true }),
        rows[0],
    );

    // espectro espejado (protagonista, sin thumbnail)
    draw_spectrum(f.buffer_mut(), rows[1], &st.bands, &mut st.peaks, theme, dt);

    f.render_widget(
        Paragraph::new(
            Line::from(Span::styled(
                "espacio pausa · ←→ seek · -/+ vol · c/C viz · q salir",
                Style::default().fg(theme.fade(theme.colors[8], 0.6)),
            ))
            .centered(),
        ),
        rows[2],
    );
}

fn draw_scene(
    f: &mut ratatui::Frame,
    st: &TuiState,
    theme: &Theme,
    media: &VizMedia,
    sc: &mut scenes::SceneState,
    dt: f32,
) {
    use ratatui::layout::Rect;
    use ratatui::style::Style;
    use ratatui::text::{Line, Span};
    use ratatui::widgets::Paragraph;

    let area = f.area();
    // la escena ocupa todo menos la fila de estado (si está visible)
    let hud = st.hud && area.height > 2;
    let scene_area = if hud {
        Rect {
            height: area.height - 1,
            ..area
        }
    } else {
        area
    };
    if hud {
        let bg = theme.rgb(&theme.bg);
        let y = area.y + area.height - 1;
        for x in area.x..area.x + area.width {
            if let Some(c) = f.buffer_mut().cell_mut(ratatui::layout::Position { x, y }) {
                c.reset();
                c.set_char(' ').set_bg(bg);
            }
        }
    }
    sc.render(f.buffer_mut(), scene_area, theme, &st.audio, dt);
    if hud {
        let bar = Rect {
            x: area.x,
            y: area.y + area.height - 1,
            width: area.width,
            height: 1,
        };
        let mut spans = vec![Span::raw(" ")];
        spans.extend(status_spans(st, theme, media));
        spans.push(Span::styled(
            "  · c/C viz · h oculta · q salir ",
            Style::default().fg(theme.fade(theme.colors[8], 0.6)),
        ));
        f.render_widget(
            Paragraph::new(Line::from(spans)).style(Style::default().bg(theme.rgb(&theme.bg))),
            bar,
        );
    }
}

/// Cartel flotante arriba al centro tras ciclar: "◆ viz: nombre".
fn draw_viz_notice(f: &mut ratatui::Frame, name: &str, theme: &Theme) {
    use ratatui::layout::Rect;
    use ratatui::style::{Modifier, Style};
    use ratatui::text::{Line, Span};
    use ratatui::widgets::Paragraph;
    let area = f.area();
    let text = format!(" ◆ viz: {name} ");
    let w = (text.chars().count() as u16).min(area.width);
    let r = Rect {
        x: area.x + (area.width - w) / 2,
        y: area.y + 1.min(area.height),
        width: w,
        height: 1,
    };
    f.render_widget(
        Paragraph::new(Line::from(Span::styled(
            text,
            Style::default()
                .fg(theme.rgb(&theme.bg))
                .bg(theme.c(4))
                .add_modifier(Modifier::BOLD),
        ))),
        r,
    );
}

const BLOCKS: [char; 8] = ['▁', '▂', '▃', '▄', '▅', '▆', '▇', '█'];

/// Espejado: barras de 2 columnas que crecen hacia arriba desde una línea
/// de horizonte (resolución de 1/8 de celda, gradiente continuo del tema),
/// reflejo tenue hacia abajo y "caps" de pico que caen con gravedad.
fn draw_spectrum(
    buf: &mut ratatui::buffer::Buffer,
    area: ratatui::layout::Rect,
    bands: &[f32],
    peaks: &mut Vec<f32>,
    theme: &Theme,
    dt: f32,
) {
    use ratatui::layout::Position;
    let bg = theme.rgb(&theme.bg);
    for y in area.y..area.y + area.height {
        for x in area.x..area.x + area.width {
            if let Some(c) = buf.cell_mut(Position { x, y }) {
                c.set_char(' ').set_fg(bg).set_bg(bg);
            }
        }
    }
    if bands.is_empty() || area.width < 6 || area.height < 4 {
        return;
    }

    // barras visibles según el ancho (2 cols + 1 de aire), remuestreando cava
    let nb = (area.width as usize / 3).clamp(8, 128);
    let x0 = area.x + (area.width - (nb * 3 - 1) as u16) / 2;
    let up = ((area.height as f32) * 0.68).round() as u16; // filas sobre el horizonte
    let down = area.height - up; // filas del reflejo
    let horizon = area.y + up; // primera fila del reflejo
    if peaks.len() != nb {
        *peaks = vec![0.0; nb];
    }
    let n = bands.len();
    let sample = |i: usize| -> f32 {
        let p = i as f32 * (n - 1) as f32 / (nb - 1).max(1) as f32;
        let a = p.floor() as usize;
        let b = (a + 1).min(n - 1);
        let t = p - a as f32;
        bands[a] * (1.0 - t) + bands[b] * t
    };

    for i in 0..nb {
        let v = sample(i).clamp(0.0, 1.0);
        let x = x0 + (i * 3) as u16;
        // pico con gravedad
        peaks[i] = if v >= peaks[i] {
            v
        } else {
            (peaks[i] - dt * 0.45).max(v)
        };

        let eighths = (v * up as f32 * 8.0).round() as u32;
        let full = (eighths / 8) as u16;
        let rem = (eighths % 8) as usize;
        for r in 0..up {
            let y = horizon - 1 - r;
            let col = theme.ramp((r as f32 + 1.0) / up as f32 * 0.7 + 0.3);
            let ch = if r < full {
                '█'
            } else if r == full && rem > 0 {
                BLOCKS[rem - 1]
            } else {
                continue;
            };
            for dx in 0..2 {
                if let Some(c) = buf.cell_mut(Position { x: x + dx, y }) {
                    c.set_char(ch).set_fg(theme.rgb(&col));
                }
            }
        }
        // cap del pico (sólo si quedó por encima de la barra)
        let prow = (peaks[i] * up as f32).floor() as u16;
        if peaks[i] > 0.02 && prow > full && prow < up {
            let y = horizon - 1 - prow;
            for dx in 0..2 {
                if let Some(c) = buf.cell_mut(Position { x: x + dx, y }) {
                    c.set_char('▔').set_fg(theme.rgb(&theme.colors[7]));
                }
            }
        }
        // reflejo: más corto y apagándose hacia abajo
        let rh = (v * down as f32 * 0.85 * 2.0).round() as u16; // medias celdas
        for r in 0..down {
            let halves = rh.saturating_sub(r * 2);
            if halves == 0 {
                break;
            }
            let ch = if halves >= 2 { '█' } else { '▀' };
            let col = theme.ramp(0.3 + 0.7 * (r as f32 + 1.0) / up as f32);
            let k = 0.32 * (1.0 - r as f32 / down as f32);
            for dx in 0..2 {
                if let Some(c) = buf.cell_mut(Position {
                    x: x + dx,
                    y: horizon + r,
                }) {
                    c.set_char(ch).set_fg(theme.fade(col, k));
                }
            }
        }
    }
}

fn fmt_time(sec: f64) -> String {
    if !sec.is_finite() || sec < 0.0 {
        return "0:00".into();
    }
    let s = sec as u64;
    let m = s / 60;
    let h = m / 60;
    if h > 0 {
        format!("{}:{:02}:{:02}", h, m % 60, s % 60)
    } else {
        format!("{}:{:02}", m, s % 60)
    }
}

// ---------------- full-terminal externos (exec) ----------------

/// Reemplaza {cN} {fg} {bg} (rrggbb) y {#cN} {#fg} {#bg} (#rrggbb).
fn fill_colors(tpl: &str, th: &Theme) -> String {
    let hex = |c: &(u8, u8, u8)| format!("{:02x}{:02x}{:02x}", c.0, c.1, c.2);
    let mut out = tpl.to_string();
    let mut keys: Vec<(String, (u8, u8, u8))> =
        (0..16).map(|i| (format!("c{i}"), th.colors[i])).collect();
    keys.push(("fg".into(), th.fg));
    keys.push(("bg".into(), th.bg));
    for (k, c) in keys {
        out = out.replace(&format!("{{#{k}}}"), &format!("#{}", hex(&c)));
        out = out.replace(&format!("{{{k}}}"), &hex(&c));
    }
    // {neo_colors}: colorfile de neo-matrix con el gradiente del tema
    // (fondo = el de la terminal; 8 tonos de oscuro a brillante)
    if out.contains("{neo_colors}") {
        let path = std::env::temp_dir().join(format!("mixtape-neo-{}.colors", std::process::id()));
        let mut file = String::from("neo_color_version 1\n-1\n");
        for i in 0..8 {
            let (r, g, b) = th.ramp(0.2 + 0.8 * i as f32 / 7.0);
            let k = |v: u8| v as u32 * 1000 / 255;
            file.push_str(&format!("{}, {}, {}, {}\n", 240 + i, k(r), k(g), k(b)));
        }
        let _ = fs::write(&path, file);
        out = out.replace("{neo_colors}", &path.display().to_string());
    }
    out
}
