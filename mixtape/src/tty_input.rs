//! Teclado propio: poll(2) + read(2) sobre stdin, en vez de
//! `crossterm::event::{poll, read}`.
//!
//! Por qué: cuando la terminal muere (cerrar la kitty → la pty da HUP/EOF),
//! el `event::poll(timeout)` de crossterm entra en un loop ocupado al 100% de
//! CPU y NUNCA vuelve — ni respeta el timeout ni deja ver el flag de SIGHUP.
//! Resultado real (2026-11-18): 17 `mixtape viz` huérfanos girando al ~90%
//! cada uno, con su mpv zombie. Acá el HUP/EOF es explícito: `Hangup`.
//!
//! Sólo se habilita lo que usan el launcher y el viz: imprimibles (UTF-8),
//! Enter, Esc, Tab, BackTab, Backspace, flechas, Home/End, PgUp/PgDn, Supr.
//! ratatui::init() no activa el protocolo de teclado de kitty, así que llegan
//! las secuencias legacy (CSI/SS3).

use ratatui::crossterm::event::KeyCode;

pub enum Input {
    Keys(Vec<KeyCode>),
    /// la terminal se fue (ventana cerrada): hay que salir
    Hangup,
}

/// Espera hasta `timeout_ms` por teclas en stdin.
pub fn poll_keys(timeout_ms: i32) -> Input {
    let mut pfd = libc::pollfd {
        fd: 0,
        events: libc::POLLIN,
        revents: 0,
    };
    let r = unsafe { libc::poll(&mut pfd, 1, timeout_ms) };
    if r < 0 {
        return match std::io::Error::last_os_error().raw_os_error() {
            Some(libc::EINTR) => Input::Keys(Vec::new()), // señal: el caller ve su flag
            _ => Input::Hangup,
        };
    }
    if r == 0 {
        return Input::Keys(Vec::new());
    }
    let bad = libc::POLLHUP | libc::POLLERR | libc::POLLNVAL;
    if pfd.revents & bad != 0 && pfd.revents & libc::POLLIN == 0 {
        return Input::Hangup;
    }
    let mut buf = [0u8; 512];
    let n = unsafe { libc::read(0, buf.as_mut_ptr().cast(), buf.len()) };
    if n == 0 {
        return Input::Hangup; // EOF
    }
    if n < 0 {
        return match std::io::Error::last_os_error().raw_os_error() {
            Some(libc::EINTR) | Some(libc::EAGAIN) => Input::Keys(Vec::new()),
            _ => Input::Hangup,
        };
    }
    Input::Keys(parse(&buf[..n as usize]))
}

/// Bytes crudos (modo raw) → teclas.
pub fn parse(b: &[u8]) -> Vec<KeyCode> {
    let mut out = Vec::new();
    let mut i = 0;
    while i < b.len() {
        let c = b[i];
        match c {
            0x1b => {
                // ESC solo, o inicio de secuencia CSI (ESC [) / SS3 (ESC O)
                if i + 1 < b.len() && (b[i + 1] == b'[' || b[i + 1] == b'O') {
                    let start = i + 2;
                    let mut j = start;
                    while j < b.len() && !(0x40..=0x7e).contains(&b[j]) {
                        j += 1;
                    }
                    if j >= b.len() {
                        break; // secuencia cortada: se descarta
                    }
                    let params = std::str::from_utf8(&b[start..j]).unwrap_or("");
                    let key = match b[j] {
                        b'A' => Some(KeyCode::Up),
                        b'B' => Some(KeyCode::Down),
                        b'C' => Some(KeyCode::Right),
                        b'D' => Some(KeyCode::Left),
                        b'H' => Some(KeyCode::Home),
                        b'F' => Some(KeyCode::End),
                        b'Z' => Some(KeyCode::BackTab),
                        b'~' => match params.split(';').next().unwrap_or("") {
                            "1" | "7" => Some(KeyCode::Home),
                            "4" | "8" => Some(KeyCode::End),
                            "3" => Some(KeyCode::Delete),
                            "5" => Some(KeyCode::PageUp),
                            "6" => Some(KeyCode::PageDown),
                            _ => None,
                        },
                        _ => None,
                    };
                    out.extend(key);
                    i = j + 1;
                } else {
                    // ESC suelto (o Alt+tecla: se toma como Esc y se descarta la tecla)
                    out.push(KeyCode::Esc);
                    i += if i + 1 < b.len() { 2 } else { 1 };
                }
            }
            b'\r' | b'\n' => {
                out.push(KeyCode::Enter);
                i += 1;
            }
            b'\t' => {
                out.push(KeyCode::Tab);
                i += 1;
            }
            0x7f | 0x08 => {
                out.push(KeyCode::Backspace);
                i += 1;
            }
            0x00..=0x1f => i += 1, // otros controles (Ctrl-C incluido): ignorados
            _ => {
                // UTF-8: largo según el byte inicial
                let len = match c {
                    0xc0..=0xdf => 2,
                    0xe0..=0xef => 3,
                    0xf0..=0xf7 => 4,
                    _ => 1,
                };
                let end = (i + len).min(b.len());
                if let Ok(s) = std::str::from_utf8(&b[i..end]) {
                    out.extend(s.chars().map(KeyCode::Char));
                }
                i = end;
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn teclas() {
        assert_eq!(parse(b"q"), vec![KeyCode::Char('q')]);
        assert_eq!(parse(b"\x1b"), vec![KeyCode::Esc]);
        assert_eq!(parse(b"\x1b[C\x1b[D"), vec![KeyCode::Right, KeyCode::Left]);
        assert_eq!(parse(b"\x1bOA"), vec![KeyCode::Up]);
        assert_eq!(
            parse(b"\x1b[5~\x1b[6~"),
            vec![KeyCode::PageUp, KeyCode::PageDown]
        );
        assert_eq!(
            parse(b"\x1b[Z\t\r\x7f"),
            vec![
                KeyCode::BackTab,
                KeyCode::Tab,
                KeyCode::Enter,
                KeyCode::Backspace
            ]
        );
        assert_eq!(
            parse("ñá c".as_bytes()),
            vec![
                KeyCode::Char('ñ'),
                KeyCode::Char('á'),
                KeyCode::Char(' '),
                KeyCode::Char('c')
            ]
        );
        assert_eq!(parse(b"\x03"), vec![]);
    }
}
