//! Espectro integrado: cava en modo raw (stdout binario), leído desde un hilo.
//! Captura el monitor del sink (todo lo que suena en el sistema, igual que tu
//! config actual de cava).
//!
//! OJO cava 1.0: `raw_target = stdout` NO es la salida estándar — crea un
//! archivo/FIFO literal llamado `stdout` en el cwd (y bloquea esperando
//! lector). Hay que pasar la ruta `/dev/stdout`. Ese era el bug de "el
//! espejado no muestra barras" (0 bytes leídos).

use std::fs;
use std::io::Read;
use std::process::{Child, Command, Stdio};
use std::sync::mpsc::Sender;
use std::thread;

pub const BARS: usize = 64;

pub struct CavaProc {
    pub child: Child,
}

/// Spawnea cava con config propia (raw → /dev/stdout) y un hilo lector que
/// manda BARS samples u16 LE por frame (~60fps).
pub fn spawn(tx: Sender<Vec<u16>>) -> Option<CavaProc> {
    let conf = format!(
        "[general]\nframerate = 60\nbars = {BARS}\n\
         [input]\nmethod = pulse\nsource = auto\n\
         [output]\nmethod = raw\ndata_format = binary\nchannels = mono\n\
         raw_target = /dev/stdout\nbit_format = 16bit\n\
         [smoothing]\nnoise_reduction = 70\n"
    );
    let path = std::env::temp_dir().join(format!("mixtape-cava-{}.conf", std::process::id()));
    fs::write(&path, conf).ok()?;

    let mut child = Command::new("cava")
        .arg("-p")
        .arg(&path)
        .current_dir(std::env::temp_dir())
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let stdout = child.stdout.take()?;
    thread::spawn(move || {
        let mut stdout = stdout;
        let mut buf = vec![0u8; BARS * 2];
        loop {
            if stdout.read_exact(&mut buf).is_err() {
                break;
            }
            let bars: Vec<u16> = buf
                .chunks_exact(2)
                .map(|c| u16::from_le_bytes([c[0], c[1]]))
                .collect();
            if tx.send(bars).is_err() {
                break;
            }
        }
    });
    Some(CavaProc { child })
}

impl CavaProc {
    pub fn kill(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}
