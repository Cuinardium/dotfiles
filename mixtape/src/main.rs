//! mixtape — launcher de media + visualizers.
//!
//! `mixtape` (sin args): la TUI launcher — feed del algoritmo, vault, radios,
//! búsqueda. Al elegir un media se CIERRA y lanza al owner:
//!   - video → ventana mpv con el video (dueño del audio por naturaleza)
//!   - audio → `mixtape viz`: kitty con el visualizer (mpv child + espectro)
//!   Enter abre SIEMPRE el visualizer elegido con 'c' (default: video; si el
//!   stream no trae video, cae al espejado)
//!   - 'c'/'C' → cicla el visualizer: video, aleatorio, espejado, cava,
//!            escenas propias, visualizers de la comunidad (pool viz.tsv)
//!   - 'r'  → radio infinita (autoplay del algoritmo) en el viz espejado

mod cava;
mod player;
mod scenes;
mod sources;
mod theme;
mod tty_input;
mod ui;
mod vault;
mod viz;

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, Sender};
use std::sync::Arc;
use std::thread;
use std::time::Duration;

use ratatui::crossterm::event::KeyCode;
use ratatui::widgets::ListState;
use signal_hook::consts;

use sources::{Track, RADIOS};
use theme::Theme;
use ui::{active_items, selected, Item, Kind};
use vault::VaultItem;
use viz::{VizEntry, VizKind};

type ThumbMsg = (String, Result<image::DynamicImage, String>);
type StreamMsg = (String, Result<(String, bool), String>);

#[derive(Clone)]
struct Txs {
    thumb_tx: Sender<ThumbMsg>,
    stream_tx: Sender<StreamMsg>,
    rd_tx: Sender<Result<Vec<Track>, String>>,
    search_tx: Sender<Result<(String, Vec<Track>), String>>,
}

pub struct App {
    pub theme: Theme,
    pub tab: usize,
    pub list: ListState,
    pub feed: Vec<Track>,
    pub feed_loading: bool,
    pub feed_err: Option<String>,
    pub vault: Vec<VaultItem>,
    pub clip: Option<Track>,
    pub feed_mixes_only: bool,
    pub search_mode: Option<String>,
    pub search_pending: Option<String>,
    pub search_results: Option<(String, Vec<Track>)>,
    pub saved_searches: Vec<String>,

    // launch: qué va a abrirse al resolverse el stream
    pub now: Option<Track>, // selección a lanzar (resolviendo o por resolver)
    pub now_radio: Option<usize>, // o radio elegida
    pub rd_seed: Option<String>, // 'r': radio infinita desde ese id
    pub launch_pending: bool, // resolve en curso
    pub viz_pick: VizEntry, // 'c': default = video
    pub viz_entries: Vec<VizEntry>,

    // thumbnails del preview
    pub picker: ratatui_image::picker::Picker,
    pub thumb: Option<ratatui_image::protocol::Protocol>,
    pub thumb_for: Option<String>,
    pub thumb_req: Option<String>,
    pub thumb_img: Option<image::DynamicImage>,
    pub thumb_area: (u16, u16),
    pub built_area: (u16, u16),

    pub notice: String,
    pub quit: bool,
}

impl App {
    fn new(picker: ratatui_image::picker::Picker) -> App {
        let mut list = ListState::default();
        list.select(Some(0));
        let entries = viz::load();
        App {
            theme: Theme::load(),
            tab: 0,
            list,
            feed: Vec::new(),
            feed_loading: true,
            feed_err: None,
            vault: vault::load(),
            clip: None,
            feed_mixes_only: false,
            search_mode: None,
            search_pending: None,
            search_results: None,
            saved_searches: sources::searches_load(),
            now: None,
            now_radio: None,
            rd_seed: None,
            launch_pending: false,
            viz_pick: entries.first().cloned().unwrap_or_else(VizEntry::mirror),
            viz_entries: entries,
            picker,
            thumb: None,
            thumb_for: None,
            thumb_req: None,
            thumb_img: None,
            thumb_area: (0, 0),
            built_area: (0, 0),
            notice: String::new(),
            quit: false,
        }
    }
}

// ---------------- test en vivo ----------------

enum TestMsg {
    Key(KeyCode),
    Snapshot(Sender<String>),
    Die,
}

fn parse_key(name: &str) -> Option<KeyCode> {
    Some(match name {
        "enter" => KeyCode::Enter,
        "esc" => KeyCode::Esc,
        "tab" => KeyCode::Tab,
        "backtab" => KeyCode::BackTab,
        "up" => KeyCode::Up,
        "down" => KeyCode::Down,
        "left" => KeyCode::Left,
        "right" => KeyCode::Right,
        "space" => KeyCode::Char(' '),
        "pgup" => KeyCode::PageUp,
        "pgdn" => KeyCode::PageDown,
        "home" => KeyCode::Home,
        "end" => KeyCode::End,
        _ => {
            let rest = name.strip_prefix("char:")?;
            KeyCode::Char(rest.chars().next()?)
        }
    })
}

fn spawn_test_server(path: &str, tx: Sender<TestMsg>) {
    use std::io::{BufRead, BufReader, Write};
    use std::os::unix::net::{UnixListener, UnixStream};

    let _ = std::fs::remove_file(path);
    let Ok(listener) = UnixListener::bind(path) else {
        return;
    };
    std::thread::spawn(move || {
        for conn in listener.incoming() {
            let Ok(mut stream): Result<UnixStream, _> = conn else {
                continue;
            };
            let Ok(clone) = stream.try_clone() else {
                continue;
            };
            let reader = BufReader::new(clone);
            for line in reader.lines() {
                let Ok(line) = line else { break };
                // sin trim() completo: los espacios finales son significativos
                let line = line.trim_end_matches(['\r', '\n']).to_string();
                if line == "state" {
                    let (repl_tx, repl_rx) = mpsc::channel::<String>();
                    if tx.send(TestMsg::Snapshot(repl_tx)).is_err() {
                        break;
                    }
                    if let Ok(json) = repl_rx.recv_timeout(Duration::from_secs(5)) {
                        let _ = stream.write_all(json.as_bytes());
                        let _ = stream.write_all(b"\n");
                        let _ = stream.flush();
                    }
                } else if line == "quit" {
                    let _ = tx.send(TestMsg::Die);
                } else if let Some(name) = line.strip_prefix("key:") {
                    if let Some(code) = parse_key(name) {
                        let _ = tx.send(TestMsg::Key(code));
                    }
                }
            }
        }
    });
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = std::env::args().collect();
    // subcomando: mixtape viz --style=… (la ventana visualizer, dueña del audio)
    if args.get(1).map(String::as_str) == Some("viz") {
        let code = viz::viz_main(&args[2..]);
        std::process::exit(code);
    }
    launcher_main()
}

// ---------------- launcher ----------------

fn launcher_main() -> Result<(), Box<dyn std::error::Error>> {
    let quit_flag = Arc::new(AtomicBool::new(false));
    for sig in [consts::SIGINT, consts::SIGTERM, consts::SIGHUP] {
        signal_hook::flag::register(sig, Arc::clone(&quit_flag))?;
    }

    // picker ANTES de ratatui (kitty → kitty graphics para los thumbnails)
    let picker = ratatui_image::picker::Picker::from_query_stdio()
        .unwrap_or_else(|_| ratatui_image::picker::Picker::halfblocks());

    let mut terminal = ratatui::init();
    let result = run_launcher(&mut terminal, picker, quit_flag);
    ratatui::restore();
    result
}

fn selected_track(app: &App) -> Option<Track> {
    match selected(app) {
        Some(Item::Yt(t, _)) => Some(t),
        _ => None,
    }
}

// helpers de channels: un OnceLock global con los senders del turno actual
// (handle_key los necesita y no llegan por parámetro).
static TXS: std::sync::OnceLock<Txs> = std::sync::OnceLock::new();

fn move_sel(app: &mut App, delta: i32) {
    let len = active_items(app).len();
    if len == 0 {
        return;
    }
    let cur = app.list.selected().unwrap_or(0) as i32;
    let next = (cur + delta).clamp(0, len as i32 - 1) as usize;
    app.list.select(Some(next));
}

fn handle_key(app: &mut App, code: KeyCode) {
    // modo búsqueda: capturamos texto hasta Enter/Esc
    if let Some(text) = app.search_mode.as_mut() {
        match code {
            KeyCode::Enter => {
                let q = text.trim().to_string();
                app.search_mode = None;
                if q.is_empty() {
                    return;
                }
                sources::searches_add(&q);
                app.saved_searches = sources::searches_load();
                app.search_pending = Some(q.clone());
                app.tab = 0;
                app.list.select(Some(0));
                if let Some(txs) = TXS.get() {
                    let tx = txs.search_tx.clone();
                    thread::spawn(move || {
                        let _ = tx.send(sources::fetch_search(&q).map(|items| (q, items)));
                    });
                }
            }
            KeyCode::Esc => app.search_mode = None,
            KeyCode::Backspace => {
                text.pop();
            }
            KeyCode::Char(c) => {
                if text.len() < 60 {
                    text.push(c);
                }
            }
            _ => {}
        }
        return;
    }

    match code {
        KeyCode::Char('q') => app.quit = true,
        KeyCode::Char('1') => {
            app.tab = 0;
            app.list.select(Some(0));
        }
        KeyCode::Char('2') => {
            app.tab = 1;
            app.list.select(Some(0));
        }
        KeyCode::Char('3') => {
            app.tab = 2;
            app.list.select(Some(0));
        }
        KeyCode::Tab => {
            app.tab = (app.tab + 1) % 3;
            app.list.select(Some(0));
        }
        KeyCode::Down | KeyCode::Char('j') => move_sel(app, 1),
        KeyCode::Up | KeyCode::Char('k') => move_sel(app, -1),

        // lanzar con el visualizer elegido (default: video)
        KeyCode::Enter => match selected(app) {
            Some(Item::Yt(t, Kind::Clip)) => {
                app.vault = vault::add(&t);
                begin_resolve(app, t, None);
            }
            Some(Item::Yt(t, _)) => begin_resolve(app, t, None),
            Some(Item::Radio(i)) => {
                launch_radio_viz(app, i);
                app.quit = true;
            }
            None => {}
        },
        // radio infinita del algoritmo desde el item
        KeyCode::Char('r') => {
            if let Some(t) = selected_track(app) {
                let id = t.id.clone();
                begin_resolve(app, t, Some(id));
            }
        }
        // ciclar el visualizer (C = hacia atrás)
        KeyCode::Char('c') | KeyCode::Char('C') => {
            let entries = &app.viz_entries;
            if !entries.is_empty() {
                let n = entries.len();
                let cur = entries
                    .iter()
                    .position(|e| e.name == app.viz_pick.name)
                    .unwrap_or(0);
                let idx = if code == KeyCode::Char('C') {
                    (cur + n - 1) % n
                } else {
                    (cur + 1) % n
                };
                app.viz_pick = entries[idx].clone();
            }
            app.notice = format!("visualizer: {}", app.viz_pick.name);
        }
        KeyCode::Char('a') => {
            if let Some(Item::Yt(t, kind)) = selected(app) {
                if matches!(kind, Kind::Feed | Kind::Clip | Kind::Search) {
                    let already = vault::contains(&app.vault, &t.id);
                    app.vault = vault::add(&t);
                    app.notice = if already {
                        "ya estaba en el vault".into()
                    } else {
                        "guardado en el vault".into()
                    };
                }
            }
        }
        KeyCode::Char('d') => {
            if let Some(Item::Yt(t, Kind::Vault)) = selected(app) {
                app.vault = vault::remove(&t.id);
                app.notice = "borrado del vault".into();
            }
        }
        KeyCode::Char('f') => {
            app.feed_mixes_only = !app.feed_mixes_only;
            app.list.select(Some(0));
        }
        KeyCode::Char('s') => {
            app.search_mode = Some(String::new());
        }
        KeyCode::Esc => {
            if app.search_results.is_some() {
                app.search_results = None;
                app.list.select(Some(0));
            }
        }
        _ => {}
    }
}

/// Resolve en bg del yt elegido; el drain del stream lanza el owner y cierra.
fn begin_resolve(app: &mut App, t: Track, rd_seed: Option<String>) {
    app.now = Some(t.clone());
    app.now_radio = None;
    app.rd_seed = rd_seed;
    app.launch_pending = true;
    app.notice = "resolviendo…".into();
    if let Some(txs) = TXS.get() {
        let tx = txs.stream_tx.clone();
        let url = t.url.clone();
        let id = t.id.clone();
        thread::spawn(move || {
            let _ = tx.send((id, sources::resolve_stream_url(&url)));
        });
    }
}

/// Radio: lanza el viz directamente (stream reproducible por mpv tal cual).
fn launch_radio_viz(app: &mut App, i: usize) {
    viz::kill_previous_owner();
    // las radios no traen video: "video" cae al espejado
    let entry = viz::resolve_pick(&app.viz_pick, false);
    let pid = viz::spawn_viz_kitty(&entry, RADIOS[i].url, RADIOS[i].name, 0.0, None);
    if let Some(pid) = pid {
        viz::write_owner(pid);
    }
    app.notice = format!("{} en {}", RADIOS[i].name, entry.name);
}

/// Llega el stream resuelto: lanzar el owner (mpv video / viz) y cerrar.
fn launch_resolved(app: &mut App, stream_url: String, has_video: bool) {
    viz::kill_previous_owner();
    let title = app
        .now
        .as_ref()
        .map(|t| t.title.clone())
        .unwrap_or_default();
    let dur = app.now.as_ref().and_then(|t| t.duration).unwrap_or(0) as f64;
    let rd_seed = app.rd_seed.clone();

    // radio infinita: siempre el espejado (es la UI que maneja la cola ∞);
    // si no, lo que esté elegido con 'c' (video sin pista → espejado)
    let entry = if rd_seed.is_some() {
        VizEntry::mirror()
    } else {
        viz::resolve_pick(&app.viz_pick, has_video)
    };

    let pid = if entry.kind == VizKind::Video {
        // VIDEO: mpv en su ventanita — el propio video es el visualizer y la
        // ventana es dueña de su audio (cerrarla = para la música)
        viz::spawn_mpv_video(&stream_url, &title)
    } else {
        viz::spawn_viz_kitty(&entry, &stream_url, &title, dur, rd_seed.as_deref())
    };
    if let Some(pid) = pid {
        viz::write_owner(pid);
    }
    app.notice = format!("visualizer: {}", entry.name);
}

fn run_launcher(
    terminal: &mut ratatui::DefaultTerminal,
    picker: ratatui_image::picker::Picker,
    quit_flag: Arc<AtomicBool>,
) -> Result<(), Box<dyn std::error::Error>> {
    let mut app = App::new(picker);

    let (_feed_tx, feed_rx) = mpsc::channel::<Result<Vec<Track>, String>>();
    let (rd_tx, rd_rx) = mpsc::channel::<Result<Vec<Track>, String>>();
    let (_clip_tx, clip_rx) = mpsc::channel::<Result<Track, String>>();
    let (thumb_tx, thumb_rx) = mpsc::channel::<ThumbMsg>();
    let (stream_tx, stream_rx) = mpsc::channel::<StreamMsg>();
    let (search_tx, search_rx) = mpsc::channel::<Result<(String, Vec<Track>), String>>();
    let (test_tx, test_rx) = mpsc::channel::<TestMsg>();

    // feed del algoritmo (cookies de firefox SOLO para listar)
    {
        let feed_tx = _feed_tx.clone();
        thread::spawn(move || {
            let _ = feed_tx.send(sources::fetch_feed());
        });
    }
    // clipboard: si copiaste un link de YT, entra como "clip"
    if let Some(url) = sources::clipboard_yt_url() {
        let clip_tx = _clip_tx.clone();
        thread::spawn(move || {
            let _ = clip_tx.send(sources::resolve_url(&url));
        });
    }

    let txs = Txs {
        thumb_tx,
        stream_tx,
        rd_tx,
        search_tx,
    };
    let _ = TXS.set(txs.clone());

    // test en vivo (e2e.sh)
    for arg in std::env::args() {
        if let Some(path) = arg.strip_prefix("--test-sock=") {
            spawn_test_server(path, test_tx.clone());
        }
    }

    let mut tick: u32 = 0;
    loop {
        if app.quit || quit_flag.load(Ordering::Relaxed) {
            break;
        }

        // input propio (tty_input): crossterm se cuelga al 100% de CPU si la
        // ventana se cierra
        match tty_input::poll_keys(20) {
            tty_input::Input::Hangup => break,
            tty_input::Input::Keys(keys) => {
                for code in keys {
                    handle_key(&mut app, code);
                }
            }
        }

        while let Ok(res) = feed_rx.try_recv() {
            app.feed_loading = false;
            match res {
                Ok(items) => app.feed = items,
                Err(e) => app.feed_err = Some(e),
            }
        }
        while let Ok(res) = clip_rx.try_recv() {
            match res {
                Ok(t) => {
                    if !vault::contains(&app.vault, &t.id) {
                        app.notice = "clip nuevo arriba del feed — enter lo guarda y abre".into();
                    }
                    app.clip = Some(t);
                    if app.tab == 0 {
                        app.list.select(Some(0));
                    }
                }
                Err(e) => app.notice = format!("clipboard: {e}"),
            }
        }
        while let Ok(res) = rd_rx.try_recv() {
            let _ = res; // la cola RD vive en el viz ahora
        }
        while let Ok((id, res)) = stream_rx.try_recv() {
            app.launch_pending = false;
            let playing_now = app.now.as_ref().map(|n| n.id.clone());
            if playing_now.as_deref() != Some(id.as_str()) {
                continue;
            }
            match res {
                Ok((stream_url, has_video)) => {
                    launch_resolved(&mut app, stream_url, has_video);
                    app.quit = true; // el launcher se cierra al elegir
                }
                Err(e) => app.notice = format!("stream: {e}"),
            }
        }
        while let Ok(res) = search_rx.try_recv() {
            app.search_pending = None;
            match res {
                Ok((q, items)) => {
                    app.search_results = Some((q, items));
                    app.list.select(Some(0));
                }
                Err(e) => app.notice = format!("search: {e}"),
            }
        }
        while let Ok((id, res)) = thumb_rx.try_recv() {
            if app.thumb_req.as_deref() == Some(id.as_str()) {
                app.thumb_req = None;
            }
            if let Ok(img) = res {
                let sel_id = match selected(&app) {
                    Some(Item::Yt(t, _)) => Some(t.id),
                    _ => None,
                };
                if sel_id.as_deref() == Some(id.as_str()) {
                    app.thumb_img = Some(img);
                    app.thumb_for = Some(id);
                    rebuild_protocol(&mut app);
                }
            }
        }
        while let Ok(msg) = test_rx.try_recv() {
            match msg {
                TestMsg::Key(code) => handle_key(&mut app, code),
                TestMsg::Die => app.quit = true,
                TestMsg::Snapshot(repl) => {
                    let now = app.now.as_ref();
                    let s = serde_json::json!({
                        "tab": app.tab,
                        "sel": app.list.selected(),
                        "feed_len": app.feed.len(),
                        "feed_loading": app.feed_loading,
                        "vault_len": app.vault.len(),
                        "clip": app.clip.is_some(),
                        "now_id": now.map(|n| n.id.clone()),
                        "now_title": now.map(|n| n.title.clone()),
                        "launch_pending": app.launch_pending,
                        "notice": app.notice,
                        "mixes_only": app.feed_mixes_only,
                        "search_len": app.search_results.as_ref().map(|(_, v)| v.len()),
                        "search_label": app.search_results.as_ref().map(|(q, _)| q.clone()),
                        "search_pending": app.search_pending,
                        "thumb_for": app.thumb_for,
                        "viz": app.viz_pick.name,
                        "viz_all": app.viz_entries.iter().map(|v| v.name.clone()).collect::<Vec<_>>(),
                        "rd_seed": app.rd_seed,
                        "sel_title": match selected(&app) {
                            Some(Item::Yt(t, _)) => Some(t.title.clone()),
                            Some(Item::Radio(i)) => Some(RADIOS[i].name.to_string()),
                            None => None,
                        },
                    })
                    .to_string();
                    let _ = repl.send(s);
                }
            }
        }

        // hot reload del tema Matugen (~cada 500ms)
        if tick % 25 == 0 && app.theme.stale() {
            app.theme = Theme::load();
        }

        // thumbnail del item seleccionado
        ensure_thumb(&mut app, &txs);
        if let Some(for_id) = app.thumb_for.clone() {
            if app.built_area != app.thumb_area && app.thumb_img.is_some() {
                let sel_id = match selected(&app) {
                    Some(Item::Yt(t, _)) => Some(t.id),
                    _ => None,
                };
                if sel_id.as_deref() == Some(for_id.as_str()) {
                    rebuild_protocol(&mut app);
                }
            }
        }

        terminal.draw(|f| ui::draw(f, &mut app))?;
        tick = tick.wrapping_add(1);
    }
    Ok(())
}

fn rebuild_protocol(app: &mut App) {
    if app.thumb_area.0 < 4 || app.thumb_area.1 < 3 {
        return;
    }
    let Some(img) = app.thumb_img.clone() else {
        return;
    };
    let size = ratatui::layout::Size::new(app.thumb_area.0, app.thumb_area.1);
    match app
        .picker
        .new_protocol(img, size, ratatui_image::Resize::Fit(None))
    {
        Ok(prot) => {
            app.thumb = Some(prot);
            app.built_area = app.thumb_area;
        }
        Err(_) => app.notice = "no pude renderizar el thumbnail".into(),
    }
}

fn ensure_thumb(app: &mut App, txs: &Txs) {
    let Some(Item::Yt(t, _)) = selected(app) else {
        return;
    };
    if app.thumb_for.as_deref() == Some(t.id.as_str()) {
        return;
    }
    if app.thumb_req.as_deref() == Some(t.id.as_str()) {
        return;
    }
    app.thumb_req = Some(t.id.clone());
    let id = t.id.clone();
    let tx = txs.thumb_tx.clone();
    thread::spawn(move || {
        let res = sources::thumb_path(&id).and_then(|p| {
            image::ImageReader::open(&p)
                .map_err(|e| e.to_string())?
                .decode()
                .map_err(|e| e.to_string())
        });
        let _ = tx.send((id, res));
    });
}
