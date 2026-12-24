//! Fuentes de música: feed de recomendaciones del algoritmo (:ytrec), radio
//! infinita (mix RD), resolve de clipboard y radios fijas de género.
//!
//! Modelo de cookies: Firefox sólo para listar el feed. Todo lo demás (streams,
//! búsqueda, parecidos, categorías) es anónimo, sin fallback a la cuenta.

use std::collections::hash_map::RandomState;
use std::collections::{HashMap, HashSet};
use std::fs;
use std::hash::{BuildHasher, Hasher};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::Mutex;
use std::thread;
use std::time::{Duration, SystemTime};

use crate::vault::VaultItem;

#[derive(Clone)]
pub struct Track {
    pub id: String,
    pub title: String,
    pub url: String,
    pub duration: Option<u64>,
    /// lista "Mix - …" del feed: `id` es su semilla y se abre como radio ∞
    pub is_mix: bool,
    /// categoría de YouTube; None si no se consultó o falló
    pub category: Option<String>,
    /// canal que lo subió; sólo viene en búsquedas y colas RD
    pub channel: Option<String>,
}

impl Track {
    /// Ante la duda (sin categoría) cuenta como música: mejor que sobre uno a
    /// que un corte de red vacíe el feed.
    pub fn is_music(&self) -> bool {
        self.is_mix
            || match self.category.as_deref() {
                None | Some("Music") => true,
                Some(_) => title_sounds_musical(&self.title),
            }
    }

    /// Para el filtro 'f': ≥ 20 min, o una lista sin fin.
    pub fn is_long(&self) -> bool {
        self.is_mix || self.duration.unwrap_or(0) >= 1200
    }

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

/// `firefox` se usa SOLO para el feed. Los streams van siempre sin cookies:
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

/// Cuánto falta para que la URL sirva. Si al video le toca un anuncio, YouTube
/// la entrega enseguida pero responde 403 hasta que pasa lo que dura (~6 s):
/// abrir mpv antes = ventana que se cierra sola.
fn wait_until(available_at: &str, now: SystemTime) -> Duration {
    let Ok(at) = available_at.trim().parse::<f64>() else {
        return Duration::ZERO; // "NA": sin espera
    };
    let now = now
        .duration_since(SystemTime::UNIX_EPOCH)
        .map(|d| d.as_secs_f64())
        .unwrap_or(at);
    let wait = at + 1.0 - now;
    Duration::from_secs_f64(wait.clamp(0.0, 60.0))
}

/// Resuelve un stream, siempre anónimo: reproducir nunca usa la cuenta. Si
/// YouTube frena la IP se avisa y listo, no se reintenta con cookies.
fn resolve_anonymous<T>(
    url: &str,
    format: &str,
    print: &str,
    parse: impl Fn(&str) -> Result<T, String>,
) -> Result<T, String> {
    let print = format!("%(available_at)s\t{print}");
    run_ytdlp(&["-f", format, "--no-playlist", "--print", &print, url])
        .and_then(|out| {
            let (available_at, rest) = out
                .lines()
                .last()
                .and_then(|l| l.split_once('\t'))
                .ok_or("yt-dlp no devolvió un stream")?;
            let value = parse(rest)?;
            thread::sleep(wait_until(available_at, SystemTime::now()));
            Ok(value)
        })
        .map_err(|e| {
            if e.contains("not a bot") {
                "YouTube frenó a esta IP por un rato: probá más tarde (o una radio)".into()
            } else {
                e
            }
        })
}

fn is_video_id(id: &str) -> bool {
    id.len() == 11
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

/// Los "Mix - …" del feed no son videos sino listas RD (`RD<id>`, `RDMM<id>`,
/// `RDAMVM<id>`): devuelve el video semilla.
fn mix_seed(id: &str) -> Option<&str> {
    ["RDAMVM", "RDMM", "RD"]
        .iter()
        .filter_map(|p| id.strip_prefix(p))
        .find(|rest| is_video_id(rest))
}

/// Parsea las líneas "id\ttitle\tduration" (tab real en argv). Lo que no es un
/// video ni un mix con semilla (playlists, canales) se descarta.
fn parse_lines(text: &str) -> Vec<Track> {
    text.lines()
        .filter_map(|l| {
            let mut parts = l.splitn(4, '\t');
            let raw = parts.next()?.trim();
            let (id, is_mix) = if is_video_id(raw) {
                (raw.to_string(), false)
            } else {
                (mix_seed(raw)?.to_string(), true)
            };
            let title = parts.next().unwrap_or("(sin título)").trim().to_string();
            let duration = parts
                .next()
                .and_then(|d| d.trim().parse::<f64>().ok())
                .map(|d| d as u64);
            let channel = parts
                .next()
                .map(|c| c.trim().to_string())
                .filter(|c| !c.is_empty() && c != "NA");
            Some(Track {
                channel,
                url: yt_url(&id),
                id,
                title,
                duration,
                is_mix,
                category: None,
            })
        })
        .collect()
}

fn write_tracks(path: &Path, items: &[Track]) {
    let _ = fs::create_dir_all(cache_dir());
    let body: String = items
        .iter()
        .map(|t| {
            let prefix = if t.is_mix { "RD" } else { "" };
            format!(
                "{prefix}{}\t{}\t{}\n",
                t.id,
                t.title,
                t.duration.unwrap_or(0)
            )
        })
        .collect();
    let _ = fs::write(path, body);
}

/// Cache de tracks si existe, no está vacío y no venció: (items, cuándo).
fn read_fresh(path: &Path) -> Option<(Vec<Track>, SystemTime)> {
    let at = fs::metadata(path).ok()?.modified().ok()?;
    if at.elapsed().map(|age| age >= FEED_TTL).unwrap_or(false) {
        return None;
    }
    let items = parse_lines(&fs::read_to_string(path).ok()?);
    (!items.is_empty()).then_some((items, at))
}

fn yt_url(id: &str) -> String {
    format!("https://www.youtube.com/watch?v={id}")
}

const FEED_TTL: Duration = Duration::from_secs(1800);
/// El feed es lo único que usa la cuenta: apretar y seguido no la martilla.
const FEED_MIN_INTERVAL: Duration = Duration::from_secs(120);

/// Tu home feed del algoritmo, con cache de 30 min (`force` la saltea), ya
/// clasificado. Devuelve también cuándo se bajó.
/// Cookies de firefox SOLO acá: es un listado, como abrir la home en el browser.
pub fn fetch_feed(force: bool) -> Result<(Vec<Track>, SystemTime), String> {
    let cache = feed_cache_path();
    if let Some((mut items, at)) = read_fresh(&cache) {
        let recent = at
            .elapsed()
            .map(|age| age < FEED_MIN_INTERVAL)
            .unwrap_or(false);
        if !force || recent {
            classify(&mut items);
            return Ok((items, at));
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
    let mut items = parse_lines(&out);
    if items.is_empty() {
        return Err("feed vacío (¿cookies de firefox expiradas?)".into());
    }
    write_tracks(&cache, &items);
    classify(&mut items);
    Ok((items, SystemTime::now()))
}

/// Pocos a propósito: ~200 páginas en minutos bastaron para que YouTube pidiera
/// captcha a la IP, y eso también corta los streams anónimos.
const CLASSIFY_THREADS: usize = 2;
const BLOCK_PAUSE: Duration = Duration::from_secs(12 * 3600);

/// Completa la categoría que YouTube le asigna a cada video. No viene en el
/// listado plano: sale de la página del video (anónimo) y se cachea por id.
/// Sólo se consultan los nuevos cuyo título no alcanza para decidir, y ante un
/// captcha se corta todo por 12 h.
fn classify(items: &mut [Track]) {
    let path = cache_dir().join("categories.tsv");
    let mut known: HashMap<String, String> = fs::read_to_string(&path)
        .unwrap_or_default()
        .lines()
        .filter_map(|l| l.split_once('\t'))
        .map(|(id, cat)| (id.to_string(), cat.to_string()))
        .collect();

    let missing: Vec<String> = items
        .iter()
        .filter(|t| !t.is_mix && !known.contains_key(&t.id) && !title_sounds_musical(&t.title))
        .map(|t| t.id.clone())
        .collect();
    if !missing.is_empty() && !categories_blocked() {
        let blocked = AtomicBool::new(false);
        let next = AtomicUsize::new(0);
        let found = Mutex::new(Vec::new());
        thread::scope(|s| {
            for _ in 0..CLASSIFY_THREADS.min(missing.len()) {
                s.spawn(|| {
                    while !blocked.load(Ordering::Relaxed) {
                        let Some(id) = missing.get(next.fetch_add(1, Ordering::Relaxed)) else {
                            break;
                        };
                        match fetch_category(id) {
                            Category::Found(cat) => found.lock().unwrap().push((id.clone(), cat)),
                            Category::Missing => {}
                            Category::Blocked => blocked.store(true, Ordering::Relaxed),
                        }
                    }
                });
            }
        });
        let found = found.into_inner().unwrap();
        let body: String = found.iter().map(|(id, c)| format!("{id}\t{c}\n")).collect();
        let _ = fs::create_dir_all(cache_dir());
        if blocked.into_inner() {
            let _ = fs::write(blocked_path(), "");
        }
        if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(&path) {
            let _ = f.write_all(body.as_bytes());
        }
        known.extend(found);
    }

    for t in items {
        t.category = known.get(&t.id).cloned();
    }
}

enum Category {
    Found(String),
    Missing,
    /// YouTube pide captcha a esta IP: hay que dejar de consultar
    Blocked,
}

fn fetch_category(id: &str) -> Category {
    let Ok(out) = Command::new("curl")
        .args(["-s", "--compressed", "--max-time", "10"])
        .args(["-w", "\n%{http_code}"])
        // sin esta cookie, algunas regiones devuelven la pantalla de consentimiento
        .args(["-H", "Cookie: SOCS=CAI"])
        .arg(yt_url(id))
        .output()
    else {
        return Category::Missing;
    };
    parse_category(&String::from_utf8_lossy(&out.stdout))
}

/// Página del video con el código HTTP en la última línea. El captcha llega
/// como 302 a google.com/sorry (o 429).
fn parse_category(response: &str) -> Category {
    let (html, status) = response.rsplit_once('\n').unwrap_or(("", response));
    if matches!(status, "302" | "403" | "429") {
        return Category::Blocked;
    }
    html.split_once("\"category\":\"")
        .and_then(|(_, rest)| rest.split_once('"'))
        .filter(|(cat, _)| !cat.is_empty())
        .map_or(Category::Missing, |(cat, _)| {
            Category::Found(cat.to_string())
        })
}

fn blocked_path() -> PathBuf {
    cache_dir().join("categories.blocked")
}

/// ¿Estamos en la pausa que sigue a un captcha? Mientras tanto el filtro sólo
/// esconde lo que ya tenía categoría.
pub fn categories_blocked() -> bool {
    fs::metadata(blocked_path())
        .and_then(|m| m.modified())
        .map(|at| at.elapsed().map(|age| age < BLOCK_PAUSE).unwrap_or(true))
        .unwrap_or(false)
}

/// Señales de música en el título, para los mixes subidos como "Gaming" o
/// "People & Blogs". Se comparan por palabra entera ("remix" no es "mix").
const MUSIC_HINTS: &[&str] = &[
    "dnb",
    "drum and bass",
    "drum n bass",
    "breakcore",
    "techno",
    "deep house",
    "house mix",
    "synthwave",
    "chillsynth",
    "vaporwave",
    "eurobeat",
    "phonk",
    "lofi",
    "lo fi",
    "city pop",
    "shoegaze",
    "songs",
    "soundtrack",
    "ost",
    "playlist",
    "music mix",
    "jungle mix",
    "dj set",
    "full album",
    "official audio",
    "music video",
];

/// Minúsculas, sólo palabras, con un espacio a cada lado: permite buscar
/// palabras enteras con `contains`.
fn normalize(text: &str) -> String {
    let words = text
        .to_lowercase()
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| !w.is_empty())
        .collect::<Vec<_>>()
        .join(" ");
    format!(" {words} ")
}

fn title_sounds_musical(title: &str) -> bool {
    let title = normalize(title);
    MUSIC_HINTS
        .iter()
        .any(|hint| title.contains(&format!(" {hint} ")))
}

const RECS_SEEDS: usize = 4;
const RECS_PER_SEED: usize = 12;

/// De las semillas, cuántas salen de lo último que abriste, y de cuánto atrás.
const RECENT_SEEDS: usize = 2;
const RECENT_POOL: usize = 10;

/// Recomendaciones: parecidos a 4 semillas, 2 de lo que abriste hace poco y el
/// resto del vault, de grupos distintos. No repite lo guardado ni lo ya abierto. Un pedido anónimo por semilla, cache de
/// 30 min; `force` sortea de nuevo.
pub fn fetch_recs(
    vault: &[VaultItem],
    history: &[VaultItem],
    force: bool,
) -> Result<(Vec<Track>, SystemTime), String> {
    let cache = cache_dir().join("recs.tsv");
    if !force {
        if let Some(fresh) = read_fresh(&cache) {
            return Ok(fresh);
        }
    }
    let recent = &history[history.len().saturating_sub(RECENT_POOL)..];
    let mut seeds = pick_seeds(recent, RECENT_SEEDS);
    let rest: Vec<VaultItem> = vault
        .iter()
        .filter(|v| !seeds.iter().any(|s| s.id == v.id))
        .cloned()
        .collect();
    seeds.extend(pick_seeds(&rest, RECS_SEEDS - seeds.len()));
    if seeds.is_empty() {
        return Err("todavía no sé qué te gusta — buscá algo con s y abrilo".into());
    }

    let results: Vec<Result<Vec<Track>, String>> = thread::scope(|s| {
        let jobs: Vec<_> = seeds
            .iter()
            .map(|seed| s.spawn(move || fetch_similar(&(*seed).into(), &seed.group)))
            .collect();
        jobs.into_iter()
            .map(|j| j.join().unwrap_or_else(|_| Err("falló un pedido".into())))
            .collect()
    });

    // intercaladas, para que no salgan en bloque por semilla
    let mut seen: HashSet<&str> = vault.iter().chain(history).map(|v| v.id.as_str()).collect();
    let mut items = Vec::new();
    for i in 0..RECS_PER_SEED {
        for t in results.iter().flatten().filter_map(|q| q.get(i)) {
            if seen.insert(&t.id) {
                items.push(t.clone());
            }
        }
    }
    if items.is_empty() {
        let err = results.into_iter().find_map(Result::err);
        return Err(err.unwrap_or_else(|| "sin recomendaciones nuevas".into()));
    }
    write_tracks(&cache, &items);
    Ok((items, SystemTime::now()))
}

/// Hasta `n` semillas al azar, una por grupo; si hay menos grupos que `n`, se
/// da otra vuelta.
fn pick_seeds(vault: &[VaultItem], n: usize) -> Vec<&VaultItem> {
    let mut pool: Vec<&VaultItem> = vault.iter().filter(|v| is_video_id(&v.id)).collect();
    let mut out: Vec<&VaultItem> = Vec::new();
    let mut used: HashSet<&str> = HashSet::new();
    while out.len() < n && !pool.is_empty() {
        let mut groups: Vec<&str> = pool.iter().map(|v| v.group.as_str()).collect();
        groups.sort_unstable();
        groups.dedup();
        groups.retain(|g| !used.contains(g));
        if groups.is_empty() {
            used.clear();
            continue;
        }
        let group = groups[random_below(groups.len())];
        used.insert(group);
        let members: Vec<usize> = (0..pool.len())
            .filter(|&i| pool[i].group == group)
            .collect();
        out.push(
            pool.swap_remove(members[random_below(members.len())])
                .into(),
        );
    }
    out
}

/// RandomState trae semilla al azar: alcanza sin sumar la crate rand.
fn random_below(n: usize) -> usize {
    RandomState::new().build_hasher().finish() as usize % n
}

/// Radio infinita: la cola del autoplay del algoritmo a partir de un seed.
/// Anónimo, sin cookies. El item 0 del RD es el seed mismo → se saltea.
pub fn fetch_rd(seed: &str) -> Result<Vec<Track>, String> {
    let url = format!("https://www.youtube.com/watch?v={seed}&list=RD{seed}");
    let print = "%(id)s\t%(title)s\t%(duration)s\t%(channel)s";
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
/// Igual que Enter: siempre anónimo.
pub fn resolve_audio_url(url: &str) -> Result<(String, bool), String> {
    resolve_anonymous(url, "bestaudio[ext=m4a]/bestaudio/best", "%(url)s", |out| {
        let line = out.lines().last().unwrap_or("").trim().to_string();
        if line.starts_with("http") {
            Ok((line, false))
        } else {
            Err("no pude resolver el audio".into())
        }
    })
}

/// Palabras de título que dicen a qué suena…
const GENRE_WORDS: &[&str] = &[
    "dnb",
    "drum",
    "bass",
    "jungle",
    "liquid",
    "breakcore",
    "breaks",
    "atmospheric",
    "ambient",
    "ambience",
    "techno",
    "house",
    "deep",
    "progressive",
    "melodic",
    "organic",
    "afro",
    "minimal",
    "dub",
    "trance",
    "acid",
    "garage",
    "electro",
    "electronica",
    "disco",
    "funk",
    "soul",
    "jazz",
    "bossa",
    "synthwave",
    "chillsynth",
    "chillwave",
    "retrowave",
    "vaporwave",
    "darkwave",
    "sovietwave",
    "eurobeat",
    "phonk",
    "lofi",
    "rock",
    "shoegaze",
    "indie",
    "metal",
    "punk",
    "piano",
    "classical",
    "nintendo",
    "pokémon",
    "pokemon",
    "nostalgic",
    "soundtrack",
];
/// …y en qué formato viene.
const FORMAT_WORDS: &[&str] = &[
    "mix", "set", "dj", "live", "vinyl", "boiler", "living", "room", "rooftop", "sunset", "music",
];

/// Búsqueda que describe el estilo de un mix sin nombrar al artista:
/// "ANA - Living room mix // Deep House" → "living room mix deep house". Si el
/// título sólo dice el formato, el género sale del grupo del vault. None si no
/// hay con qué.
fn style_query(title: &str, group: &str) -> Option<String> {
    let title = normalize(title);
    let mut words: Vec<&str> = Vec::new();
    for w in title.split_whitespace() {
        if (GENRE_WORDS.contains(&w) || FORMAT_WORDS.contains(&w)) && !words.contains(&w) {
            words.push(w);
        }
    }
    let group = normalize(group);
    if !words.iter().any(|w| GENRE_WORDS.contains(w)) {
        if words.is_empty() {
            return None;
        }
        let genre = group.split_whitespace().find(|w| GENRE_WORDS.contains(w))?;
        words.insert(0, genre);
    }
    if !words.iter().any(|w| ["mix", "set", "boiler"].contains(w)) {
        words.push("mix");
    }
    Some(words.join(" "))
}

/// Artista (o nombre del mix) al principio del título, normalizado. None si
/// esa parte ya describe el género ("Deep Techno Mix | …").
fn leading_name(title: &str) -> Option<String> {
    let end = [" - ", " – ", " | ", " // ", " / ", " [", " (", ": "]
        .iter()
        .filter_map(|sep| title.find(sep))
        .min()?;
    let name = normalize(&title[..end]);
    let generic = name
        .split_whitespace()
        .any(|w| GENRE_WORDS.contains(&w) || FORMAT_WORDS.contains(&w));
    (!generic && !name.trim().is_empty()).then_some(name)
}

/// Saca la semilla, lo de su mismo artista o canal, y deja a lo sumo
/// `per_channel` por canal.
fn other_artists(seed: &Track, items: Vec<Track>, per_channel: usize) -> Vec<Track> {
    let name = leading_name(&seed.title);
    let seed_channel = seed.channel.clone().or_else(|| {
        let found = items.iter().find(|t| t.id == seed.id)?;
        found.channel.clone()
    });
    let mut count: HashMap<String, usize> = HashMap::new();
    items
        .into_iter()
        .filter(|t| {
            let channel = t.channel.as_deref().unwrap_or("");
            let same_name = name.as_ref().is_some_and(|n| {
                normalize(&t.title).starts_with(n) || normalize(channel).contains(n)
            });
            if t.id == seed.id || same_name || (t.channel.is_some() && t.channel == seed_channel) {
                return false;
            }
            if channel.is_empty() {
                return true;
            }
            let n = count.entry(channel.to_string()).or_default();
            *n += 1;
            *n <= per_channel
        })
        .collect()
}

/// Parecidos a un track pero de otros artistas, en un solo pedido anónimo.
/// Para mixes busca otros mixes del mismo estilo (la cola RD de un mix
/// devuelve temas sueltos de cualquier género); para temas, la cola RD.
/// `group` es el grupo del vault, si tiene.
pub fn fetch_similar(t: &Track, group: &str) -> Result<Vec<Track>, String> {
    // lo guardado antes de dic 2026 no tiene duración: sin dato, se trata como largo
    let long = !t.is_mix && t.duration.is_none_or(|d| d >= 1200);
    let query = long.then(|| style_query(&t.title, group)).flatten();
    let items = if let Some(query) = query {
        let mut found = search(&query, 40)?;
        found.retain(|other| other.id == t.id || other.is_long());
        other_artists(t, found, 1)
    } else {
        other_artists(t, fetch_rd(&t.id)?, 2)
    };
    if items.is_empty() {
        return Err("sin parecidos".into());
    }
    Ok(items)
}

/// Búsqueda de género: ytsearch anónimo (sin cookies, sin sesión) — fresco y
/// programático. Los resultados entran al tab Feed como vista temporal.
pub fn fetch_search(query: &str) -> Result<Vec<Track>, String> {
    search(query, 20)
}

fn search(query: &str, limit: usize) -> Result<Vec<Track>, String> {
    let target = format!("ytsearch{limit}:{query}");
    let print = "%(id)s\t%(title)s\t%(duration)s\t%(channel)s";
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

/// Resuelve la URL de stream + si trae video, siempre anónimo. Video-first: progresivo combinado (itag 18/22) si existe; si no,
/// audio puro. mpv abre la ventanita solo si el stream trae video.
pub fn resolve_stream_url(url: &str) -> Result<(String, bool), String> {
    resolve_anonymous(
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

#[cfg(test)]
mod tests {
    use super::*;

    fn track(title: &str, category: Option<&str>) -> Track {
        let mut t = parse_lines(&format!("aaaaaaaaaaa\t{title}\t100")).remove(0);
        t.category = category.map(String::from);
        t
    }

    #[test]
    fn ids_del_listado() {
        let items = parse_lines(
            "-abc_efghij\tvideo\t61.0\nRDabcdefghijk\tMix - algo\tNA\nRDMMabcdefghijk\tMi mix\tNA\nPLabcdefghijklmnop\tplaylist\tNA\n",
        );
        assert_eq!(items.len(), 3);
        assert_eq!(
            (items[0].id.as_str(), items[0].is_mix),
            ("-abc_efghij", false)
        );
        assert_eq!(items[0].duration, Some(61));
        for mix in &items[1..] {
            assert!(mix.is_mix);
            assert_eq!(mix.id, "abcdefghijk");
            assert_eq!(mix.url, yt_url("abcdefghijk"));
        }
    }

    #[test]
    fn respuesta_de_categoria() {
        let ok = "<html>{\"category\":\"Music\",\"x\":1}\n</html>\n200";
        assert!(matches!(parse_category(ok), Category::Found(c) if c == "Music"));
        assert!(matches!(
            parse_category("<HTML>302 Moved\n302"),
            Category::Blocked
        ));
        assert!(matches!(parse_category("\n429"), Category::Blocked));
        assert!(matches!(parse_category("\n000"), Category::Missing));
        assert!(matches!(
            parse_category("<html></html>\n200"),
            Category::Missing
        ));
    }

    #[test]
    fn semillas_de_grupos_distintos() {
        let item = |id: &str, group: &str| VaultItem {
            id: id.into(),
            title: id.into(),
            url: yt_url(id),
            added: 0,
            group: group.into(),
            duration: None,
        };
        let vault = [
            item("aaaaaaaaaa1", "a"),
            item("aaaaaaaaaa2", "a"),
            item("aaaaaaaaaa3", "a"),
            item("bbbbbbbbbb1", "b"),
        ];
        for _ in 0..50 {
            let two = pick_seeds(&vault, 2);
            assert_ne!(two[0].id[..1], two[1].id[..1]);
            let ids: HashSet<String> = pick_seeds(&vault, 9)
                .into_iter()
                .map(|t| t.id.clone())
                .collect();
            assert_eq!(ids.len(), 4);
        }
        assert!(pick_seeds(&[], 4).is_empty());
    }

    #[test]
    fn estilo_sin_artista() {
        let q = |title, group| style_query(title, group);
        assert_eq!(
            q("ANA - Morning living room mix // Coffee // Deep House", "").as_deref(),
            Some("living room mix deep house")
        );
        assert_eq!(
            q("just another day (atmospheric ambient)", "").as_deref(),
            Some("atmospheric ambient mix")
        );
        assert_eq!(
            q("Someone | Boiler Room: Tokyo", "house").as_deref(),
            Some("house boiler room")
        );
        assert_eq!(q("Someone. - Private (2000)", "rock"), None);
        assert_eq!(leading_name("ANA - Deep House").as_deref(), Some(" ana "));
        assert_eq!(leading_name("Deep Techno Mix | Tokyo"), None);
    }

    #[test]
    fn parecidos_de_otros_artistas() {
        let items = parse_lines(
            "aaaaaaaaaa0\tANA - Deep House\t4000\tAna (DE)\naaaaaaaaaa1\tAna - Sunset\t4000\tOtro\naaaaaaaaaa2\tSunset\t4000\tAna (DE)\naaaaaaaaaa3\tMix 1\t4000\tBeto\naaaaaaaaaa4\tMix 2\t4000\tBeto\naaaaaaaaaa5\tBanana set\t4000\tCarla\n",
        );
        let ids: Vec<String> = other_artists(&items[0].clone(), items, 1)
            .into_iter()
            .map(|t| t.id)
            .collect();
        assert_eq!(ids, ["aaaaaaaaaa3", "aaaaaaaaaa5"]);
    }

    /// Contra YouTube (anónimo, un pedido):
    /// SEED="<título>" cargo test -- --ignored --nocapture
    #[test]
    #[ignore]
    fn parecidos_en_vivo() {
        let t = track(&std::env::var("SEED").unwrap(), None);
        let t = Track {
            duration: None,
            ..t
        };
        println!("busca: {:?}", style_query(&t.title, ""));
        for x in fetch_similar(&t, "").unwrap() {
            println!("{} | {}", x.channel.unwrap_or_default(), x.title);
        }
    }

    #[test]
    fn espera_del_anuncio() {
        let now = SystemTime::UNIX_EPOCH + Duration::from_secs(1000);
        assert_eq!(wait_until("1005", now), Duration::from_secs(6));
        assert_eq!(wait_until("990", now), Duration::ZERO);
        assert_eq!(wait_until("NA", now), Duration::ZERO);
    }

    #[test]
    #[ignore]
    fn stream_en_vivo() {
        let t0 = SystemTime::now();
        let (url, _) = resolve_stream_url(&yt_url(&std::env::var("ID").unwrap())).unwrap();
        println!("espera total: {:?}", t0.elapsed().unwrap());
        println!("{url}");
    }

    #[test]
    fn que_es_musica() {
        assert!(track("cualquier cosa", Some("Music")).is_music());
        assert!(track("Atmospheric DnB / 1 hour", Some("People")).is_music());
        assert!(track("Some Game | Full Soundtrack", Some("Gaming")).is_music());
        // sin categoría (falló la consulta) no se esconde
        assert!(track("cualquier cosa", None).is_music());
        assert!(!track("How to play jungle", Some("Gaming")).is_music());
        assert!(!track("The most lost player", Some("Gaming")).is_music());
    }
}
