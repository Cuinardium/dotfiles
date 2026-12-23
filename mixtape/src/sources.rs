//! Fuentes de música: feed de recomendaciones del algoritmo (:ytrec), radio
//! infinita (mix RD), resolve de clipboard y radios fijas de género.
//!
//! Modelo de cookies: Firefox sólo para listar el feed. Los streams prueban
//! primero sin cookies y usan Firefox únicamente como fallback.

use std::fs;
use std::path::PathBuf;
use std::process::Command;
use std::time::{Duration, SystemTime};

#[derive(Clone)]
pub struct Track {
    pub id: String,
    pub title: String,
    pub url: String,
    pub duration: Option<u64>,
}

impl Track {
    pub fn fmt_duration(&self) -> String {
        match self.duration {
            Some(d) => {
                let h = d / 3600;
                let m = (d % 3600) / 60;
                let s = d % 60;
                if h > 0 {
                    format!("{}:{:02}:{:02}", h, m, s)
                } else {
                    format!("{}:{:02}", m, s)
                }
            }
            None => "—".into(),
        }
    }
}

pub struct Radio {
    pub name: &'static str,
    pub desc: &'static str,
    pub url: &'static str,
    pub tag: &'static str,
}

/// Streams verificados 2026-11-18 (HEAD 200 / m3u oficial).
pub const RADIOS: &[Radio] = &[
    Radio {
        name: "DNBRADIO Main",
        desc: "drum & bass / jungle 24/7 — Denver, desde 2003 (MP3 320)",
        url: "https://azura.drmnbss.org/listen/dnbradio/web.mp3",
        tag: "dnb",
    },
    Radio {
        name: "Nightwave Plaza",
        desc: "vaporwave / synthwave 24/7, sin cortes publicitarios",
        url: "https://plaza.one/mp3",
        tag: "synth",
    },
    Radio {
        name: "SomaFM Groove Salad",
        desc: "ambient / chill — la clásica para trabajar",
        url: "https://ice1.somafm.com/groovesalad-128-mp3",
        tag: "chill",
    },
    Radio {
        name: "SomaFM DEF CON",
        desc: "electrónica / synth, música del hacker congreso",
        url: "https://ice1.somafm.com/defcon-128-mp3",
        tag: "electro",
    },
];

fn cache_dir() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_else(|_| ".".into());
    PathBuf::from(home).join(".cache/mixtape")
}

fn feed_cache_path() -> PathBuf {
    cache_dir().join("feed.tsv")
}

fn run_ytdlp(args: &[&str]) -> Result<String, String> {
    run_ytdlp_with_auth(args, false)
}

/// `firefox` se usa para el feed. Los streams prueban primero sin cookies:
/// desde 2026-11 la cuenta de Firefox está en un experimento SABR de YouTube
/// que devuelve sólo storyboards, mientras la extracción anónima sí da URLs
/// directas reproducibles. Los flags negativos también evitan que una config
/// futura de yt-dlp vuelva a inyectar cookies en el intento anónimo.
fn run_ytdlp_with_auth(args: &[&str], firefox: bool) -> Result<String, String> {
    let mut argv: Vec<&str> = Vec::with_capacity(args.len() + 2);
    if firefox {
        argv.extend(["--cookies-from-browser", "firefox"]);
    } else {
        argv.extend(["--no-cookies-from-browser", "--no-cookies"]);
    }
    argv.extend_from_slice(args);

    let out = Command::new("yt-dlp")
        .args(argv)
        .output()
        .map_err(|e| format!("yt-dlp: {e}"))?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(err.lines().last().unwrap_or("yt-dlp falló").to_string());
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

/// Resuelve primero sin cookies y reintenta con Firefox sólo si falla. El
/// parseo forma parte del intento: una salida vacía o inválida también dispara
/// el fallback, no sólo un exit code distinto de cero.
fn resolve_with_fallback<T>(
    url: &str,
    format: &str,
    print: &str,
    parse: impl Fn(&str) -> Result<T, String>,
) -> Result<T, String> {
    let args = ["-f", format, "--no-playlist", "--print", print, url];
    match run_ytdlp_with_auth(&args, false).and_then(|out| parse(&out)) {
        Ok(value) => Ok(value),
        Err(anonymous_err) => run_ytdlp_with_auth(&args, true)
            .and_then(|out| parse(&out))
            .map_err(|cookies_err| {
                format!("stream anónimo: {anonymous_err}; con cookies: {cookies_err}")
            }),
    }
}

/// Parsea las líneas "id\ttitle\tduration" (tab real en argv).
fn parse_lines(text: &str) -> Vec<Track> {
    text.lines()
        .filter(|l| !l.trim().is_empty() && !l.starts_with("WARNING") && !l.starts_with("ERROR"))
        .filter_map(|l| {
            let mut parts = l.splitn(3, '\t');
            let id = parts.next()?.trim().to_string();
            if id.is_empty()
                || !id
                    .chars()
                    .next()
                    .map(|c| c.is_ascii_alphanumeric())
                    .unwrap_or(false)
            {
                return None;
            }
            let title = parts.next().unwrap_or("(sin título)").trim().to_string();
            let duration = parts
                .next()
                .and_then(|d| d.trim().parse::<f64>().ok())
                .map(|d| d as u64);
            Some(Track {
                url: yt_url(&id),
                id,
                title,
                duration,
            })
        })
        .collect()
}

fn yt_url(id: &str) -> String {
    format!("https://www.youtube.com/watch?v={id}")
}

const FEED_TTL: Duration = Duration::from_secs(1800);

/// Tu home feed del algoritmo, con cache de 30 min.
/// Cookies de firefox SOLO acá: es un listado, como abrir la home en el browser.
pub fn fetch_feed() -> Result<Vec<Track>, String> {
    let cache = feed_cache_path();
    if let Ok(meta) = fs::metadata(&cache) {
        let fresh = meta
            .modified()
            .ok()
            .and_then(|m| m.elapsed().ok())
            .map(|age| age < FEED_TTL)
            .unwrap_or(false);
        if fresh {
            if let Ok(text) = fs::read_to_string(&cache) {
                let items = parse_lines(&text);
                if !items.is_empty() {
                    return Ok(items);
                }
            }
        }
    }

    let print = "%(id)s\t%(title)s\t%(duration)s";
    let out = run_ytdlp_with_auth(
        &[
            "--flat-playlist",
            "--playlist-end",
            "60",
            "--print",
            print,
            ":ytrec",
        ],
        true,
    )?;
    let items = parse_lines(&out);
    if items.is_empty() {
        return Err("feed vacío (¿cookies de firefox expiradas?)".into());
    }
    let _ = fs::create_dir_all(cache_dir());
    let body: String = items
        .iter()
        .map(|t| format!("{}\t{}\t{}", t.id, t.title, t.duration.unwrap_or(0)))
        .collect::<Vec<_>>()
        .join("\n");
    let _ = fs::write(&cache, body);
    Ok(items)
}

/// Radio infinita: la cola del autoplay del algoritmo a partir de un seed.
/// Anónimo, sin cookies. El item 0 del RD es el seed mismo → se saltea.
pub fn fetch_rd(seed: &str) -> Result<Vec<Track>, String> {
    let url = format!("https://www.youtube.com/watch?v={seed}&list=RD{seed}");
    let print = "%(id)s\t%(title)s\t%(duration)s";
    let out = run_ytdlp(&[
        "--flat-playlist",
        "--playlist-items",
        "1-25",
        "--print",
        print,
        &url,
    ])?;
    let items = parse_lines(&out);
    if items.is_empty() {
        return Err("el algoritmo no devolvió cola para ese seed".into());
    }
    // saltear el seed mismo si viene primero
    let items = items
        .into_iter()
        .skip_while(|t| t.id == seed)
        .collect::<Vec<_>>();
    if items.is_empty() {
        return Err("cola RD con un solo item".into());
    }
    Ok(items)
}

/// Resuelve una URL de YouTube pegada (clipboard) a un Track.
/// Sin cookies — videos públicos.
pub fn resolve_url(url: &str) -> Result<Track, String> {
    let print = "%(id)s\t%(title)s\t%(duration)s";
    let out = run_ytdlp(&["--no-playlist", "--skip-download", "--print", print, url])?;
    let items = parse_lines(&out);
    items
        .into_iter()
        .next()
        .ok_or_else(|| "no pude resolver esa URL".to_string())
}

/// Resuelve AUDIO-only (radio infinita del viz, embeds): siempre bestaudio.
/// Igual que Enter: anónimo primero, cookies sólo como fallback.
pub fn resolve_audio_url(url: &str) -> Result<(String, bool), String> {
    resolve_with_fallback(url, "bestaudio[ext=m4a]/bestaudio/best", "%(url)s", |out| {
        let line = out.lines().last().unwrap_or("").trim().to_string();
        if line.starts_with("http") {
            Ok((line, false))
        } else {
            Err("no pude resolver el audio".into())
        }
    })
}

/// Búsqueda de género: ytsearch anónimo (sin cookies, sin sesión) — fresco y
/// programático. Los resultados entran al tab Feed como vista temporal.
pub fn fetch_search(query: &str) -> Result<Vec<Track>, String> {
    let target = format!("ytsearch20:{query}");
    let print = "%(id)s\t%(title)s\t%(duration)s";
    let out = run_ytdlp(&["--flat-playlist", "--print", print, &target])?;
    let items = parse_lines(&out);
    if items.is_empty() {
        return Err("sin resultados".into());
    }
    Ok(items)
}

pub const DEFAULT_SEARCHES: &[&str] = &[
    "dnb jungle mix 1 hour",
    "synthwave mix 1 hour",
    "2000s dance mix",
    "liquid drum and bass mix",
];

fn searches_path() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_else(|_| ".".into());
    let dir = PathBuf::from(home).join(".config/mixtape");
    let _ = fs::create_dir_all(&dir);
    dir.join("searches.tsv")
}

/// Búsquedas guardadas: defaults + las que fuiste buscando (se autocompletan).
pub fn searches_load() -> Vec<String> {
    let mut list: Vec<String> = DEFAULT_SEARCHES.iter().map(|s| s.to_string()).collect();
    if let Ok(text) = fs::read_to_string(searches_path()) {
        for line in text.lines() {
            let l = line.trim();
            if !l.is_empty() && !list.iter().any(|s| s == l) {
                list.push(l.to_string());
            }
        }
    }
    list
}

/// Persiste una búsqueda nueva (si no existe).
pub fn searches_add(q: &str) {
    let q = q.trim();
    if q.is_empty() {
        return;
    }
    let existing = fs::read_to_string(searches_path()).unwrap_or_default();
    if existing.lines().any(|l| l.trim() == q) {
        return;
    }
    let _ = fs::write(searches_path(), format!("{existing}{q}\n"));
}

/// Resuelve la URL de stream + si trae video. Anónimo primero, Firefox como
/// fallback. Video-first: progresivo combinado (itag 18/22) si existe; si no,
/// audio puro. mpv abre la ventanita solo si el stream trae video.
pub fn resolve_stream_url(url: &str) -> Result<(String, bool), String> {
    resolve_with_fallback(
        url,
        "best[vcodec!=none][acodec!=none][height<=720]/bestaudio[ext=m4a]/bestaudio/best",
        "%(url)s\t%(vcodec)s",
        |out| {
            let line = out.lines().last().unwrap_or("");
            let mut parts = line.trim().splitn(2, '\t');
            let url = parts.next().unwrap_or("").to_string();
            let vcodec = parts.next().unwrap_or("none").trim().to_string();
            if url.starts_with("http") {
                Ok((url, vcodec != "none"))
            } else {
                Err("no pude resolver el stream".into())
            }
        },
    )
}

/// ¿Hay una URL de YouTube en el clipboard de Wayland?
pub fn clipboard_yt_url() -> Option<String> {
    if std::env::var("WAYLAND_DISPLAY").is_err() {
        return None;
    }
    let out = Command::new("wl-paste").arg("--no-newline").output().ok()?;
    let text = String::from_utf8_lossy(&out.stdout).trim().to_string();
    if text.is_empty() || text.contains('\n') || text.len() > 120 {
        return None;
    }
    let is_yt = text.starts_with("https://www.youtube.com/watch?v=")
        || text.starts_with("https://youtube.com/watch?v=")
        || text.starts_with("https://youtu.be/")
        || text.starts_with("https://music.youtube.com/watch?v=");
    if !is_yt {
        return None;
    }
    Some(text)
}

/// Extrae el id de 11 chars de una URL de YouTube (formatos watch / youtu.be / music).
pub fn yt_id_from_url(url: &str) -> Option<String> {
    if let Some(rest) = url.strip_prefix("https://youtu.be/") {
        return Some(rest.split('&').next()?.to_string());
    }
    for prefix in [
        "https://www.youtube.com/watch?v=",
        "https://youtube.com/watch?v=",
        "https://music.youtube.com/watch?v=",
    ] {
        if let Some(rest) = url.strip_prefix(prefix) {
            return Some(rest.split('&').next()?.to_string());
        }
    }
    None
}

/// Thumbnail en cache (jpg), descargándolo si falta. Bloquea: llamar desde un hilo.
pub fn thumb_path(id: &str) -> Result<PathBuf, String> {
    let dir = cache_dir().join("thumbs");
    let _ = fs::create_dir_all(&dir);
    let path = dir.join(format!("{id}.jpg"));
    if path.exists() {
        return Ok(path);
    }
    let url = format!("https://i.ytimg.com/vi/{id}/hqdefault.jpg");
    let ok = Command::new("curl")
        .args(["-sf", "--max-time", "10", "-o"])
        .arg(&path)
        .arg(&url)
        .status()
        .map(|s| s.success())
        .unwrap_or(false);
    if ok && path.exists() {
        Ok(path)
    } else {
        let _ = fs::remove_file(&path);
        Err("sin thumbnail".into())
    }
}

/// Para logs/debug: edad del cache del feed.
#[allow(dead_code)]
pub fn feed_cache_age() -> Option<Duration> {
    fs::metadata(feed_cache_path())
        .ok()?
        .modified()
        .ok()?
        .elapsed()
        .ok()
        .map(|d| d.max(Duration::ZERO))
}

// silencia warning de SystemTime import no usado en algunos builds
#[allow(dead_code)]
fn _unused(_: SystemTime) {}
