//! mpv como backend: audio-only por defecto (video toggleable con 'v'),
//! controlado por IPC unix socket. Muere con la TUI (quit en cleanup).

use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::sync::mpsc::Sender;
use std::thread;

pub enum IpcMsg {
    Line(String),
    Eof,
}

#[derive(Clone)]
pub struct PlayerState {
    pub title: String, // media-title reportado por mpv (ICY en radios)
    pub paused: bool,
    pub has_audio: bool,
    pub pos: f64,
    pub duration: f64,
    pub volume: i64,
    pub dead: bool,
    pub vid_on: bool,
}

impl Default for PlayerState {
    fn default() -> Self {
        PlayerState {
            title: String::new(),
            paused: false,
            has_audio: false,
            pos: 0.0,
            duration: 0.0,
            volume: 100,
            dead: true,
            vid_on: false,
        }
    }
}

pub struct Player {
    pub sock: PathBuf,
    stream: Option<UnixStream>,
    pub child: Option<Child>,
}

fn sock_path() -> PathBuf {
    let pid = std::process::id();
    std::env::temp_dir().join(format!("mixtape-mpv-{pid}.sock"))
}

impl Player {
    /// Spawnea mpv sin archivo (se carga con loadfile). `vid`: "no" para el
    /// viz audio-only; "auto" si el stream puede traer video.
    pub fn spawn(vid: &str) -> Result<Player, String> {
        let sock = sock_path();
        let _ = std::fs::remove_file(&sock);
        let child = Command::new("mpv")
            .args([
                "--idle=yes",
                "--no-terminal",
                "--force-window=no",
                format!("--vid={vid}").as_str(),
                format!("--input-ipc-server={}", sock.display()).as_str(),
            ])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(
                std::fs::File::create(std::env::temp_dir().join("mixtape-mpv.log"))
                    .map(Stdio::from)
                    .unwrap_or_else(|_| Stdio::null()),
            )
            .spawn()
            .map_err(|e| format!("mpv: {e}"))?;

        // mpv crea el socket async: retry ~2s
        let mut stream = None;
        for _ in 0..40 {
            if let Ok(s) = UnixStream::connect(&sock) {
                stream = Some(s);
                break;
            }
            thread::sleep(std::time::Duration::from_millis(50));
        }
        let stream = stream.ok_or_else(|| "mpv no abrió el socket IPC".to_string())?;

        Ok(Player {
            sock,
            stream: Some(stream),
            child: Some(child),
        })
    }

    /// Lanza un hilo lector del socket: manda cada línea de IPC al channel.
    /// Properties observadas: media-title, pause, time-pos, duration, volume.
    pub fn start_reader(&mut self, tx: Sender<IpcMsg>) {
        let Ok(sock_clone) = self.stream.as_ref().unwrap().try_clone() else {
            return;
        };
        thread::spawn(move || {
            let reader = BufReader::new(sock_clone);
            for line in reader.lines() {
                match line {
                    Ok(l) => {
                        if tx.send(IpcMsg::Line(l)).is_err() {
                            break;
                        }
                    }
                    Err(_) => break,
                }
            }
            let _ = tx.send(IpcMsg::Eof);
        });
        for (id, prop) in [
            (1, "media-title"),
            (2, "pause"),
            (3, "time-pos"),
            (4, "duration"),
            (5, "volume"),
            // presente solo cuando hay video RENDERIZANDO (distinto de vid=auto
            // sin track): sirve para el tag 󰈈video de la UI
            (6, "video-params"),
        ] {
            self.send(&format!(
                r#"{{"command":["observe_property",{id},"{prop}"]}}"#
            ));
        }
    }

    pub fn send(&mut self, json: &str) {
        if let Some(s) = self.stream.as_mut() {
            let _ = s.write_all(json.as_bytes());
            let _ = s.write_all(b"\n");
            let _ = s.flush();
        }
    }

    pub fn loadfile(&mut self, url: &str) {
        self.send(&format!(r#"{{"command":["loadfile","{url}"]}}"#));
    }

    /// Título humano para MPRIS. Empíricamente (2026-11): set_property
    /// inmediato tras loadfile aplica al archivo en carga; el 4º argumento de
    /// loadfile NO sirve — el parser de sub-options rompe con títulos con
    /// espacios/dos puntos. Se re-setea en file-loaded (a prueba de carreras).
    pub fn set_title(&mut self, title: &str) {
        let cmd = serde_json::json!({"command":["set_property","force-media-title", title]});
        self.send(&cmd.to_string());
    }

    pub fn toggle_pause(&mut self) {
        self.send(r#"{"command":["cycle","pause"]}"#);
    }

    pub fn seek(&mut self, secs: f64) {
        self.send(&format!(r#"{{"command":["seek",{secs},"relative"]}}"#));
    }

    pub fn volume(&mut self, delta: i64) {
        self.send(&format!(r#"{{"command":["add","volume",{delta}]}}"#));
    }

    pub fn toggle_video(&mut self) {
        // vid=no (audio only) ↔ vid=auto (abre ventanita mpv, la regla Hyprland
        // float class="mpv" ya existe en rules.lua)
        self.send(r#"{"command":["cycle-values","vid","auto","no"]}"#);
    }

    pub fn quit(&mut self) {
        self.send(r#"{"command":["quit"]}"#);
    }

    pub fn kill(&mut self) {
        if let Some(mut c) = self.child.take() {
            let _ = c.kill();
            let _ = c.wait();
        }
    }
}

impl Drop for Player {
    fn drop(&mut self) {
        self.quit();
        self.kill();
        let _ = std::fs::remove_file(&self.sock);
    }
}
