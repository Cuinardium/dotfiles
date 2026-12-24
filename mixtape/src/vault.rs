//! Vault: tus mixes guardados, y las semillas de las recomendaciones.
//! Un TSV plano y git-diffable; grupo y duración son opcionales:
//!   ~/.config/mixtape/mixes.tsv →  id, title, url, agregado, grupo, segundos

use std::fs;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use crate::sources::Track;

#[derive(Clone)]
pub struct VaultItem {
    pub id: String,
    pub title: String,
    pub url: String,
    pub added: u64,
    /// género a mano ("dnb", "synthwave"…): las semillas se sortean por grupo
    pub group: String,
    pub duration: Option<u64>,
}

impl From<&VaultItem> for Track {
    fn from(v: &VaultItem) -> Track {
        Track {
            id: v.id.clone(),
            title: v.title.clone(),
            url: v.url.clone(),
            duration: v.duration,
            is_mix: false,
            category: None,
            channel: None,
        }
    }
}

impl From<&Track> for VaultItem {
    fn from(track: &Track) -> VaultItem {
        VaultItem {
            id: track.id.clone(),
            title: track.title.clone(),
            url: track.url.clone(),
            added: SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .map(|d| d.as_secs())
                .unwrap_or(0),
            group: String::new(),
            duration: track.duration,
        }
    }
}

fn path() -> PathBuf {
    config_file("mixes.tsv")
}

fn history_path() -> PathBuf {
    config_file("history.tsv")
}

fn config_file(name: &str) -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_else(|_| ".".into());
    let dir = PathBuf::from(home).join(".config/mixtape");
    let _ = fs::create_dir_all(&dir);
    dir.join(name)
}

pub fn load() -> Vec<VaultItem> {
    read(&path())
}

/// Lo que abriste, de lo más viejo a lo más nuevo (mismo formato que el vault).
/// Vive sólo en esta máquina.
pub fn history() -> Vec<VaultItem> {
    read(&history_path())
}

const HISTORY_MAX: usize = 200;

/// Anota que se abrió un track: así las recomendaciones aprenden solas.
pub fn record_play(track: &Track) {
    write(&history_path(), &with_play(history(), track));
}

fn with_play(mut items: Vec<VaultItem>, track: &Track) -> Vec<VaultItem> {
    items.retain(|v| v.id != track.id);
    items.push(track.into());
    let extra = items.len().saturating_sub(HISTORY_MAX);
    items.drain(..extra);
    items
}

fn read(path: &Path) -> Vec<VaultItem> {
    let Ok(text) = fs::read_to_string(path) else {
        return Vec::new();
    };
    text.lines()
        .filter(|l| !l.trim().is_empty())
        .filter_map(|l| {
            let mut parts = l.split('\t');
            let id = parts.next()?.to_string();
            let title = parts.next()?.to_string();
            let url = parts.next()?.to_string();
            let added = parts.next().and_then(|a| a.parse().ok()).unwrap_or(0);
            Some(VaultItem {
                id,
                title,
                url,
                added,
                group: parts.next().unwrap_or("").trim().to_string(),
                duration: parts
                    .next()
                    .and_then(|d| d.trim().parse().ok())
                    .filter(|d| *d > 0),
            })
        })
        .collect()
}

fn save(items: &[VaultItem]) {
    write(&path(), items);
}

fn write(path: &Path, items: &[VaultItem]) {
    let body: String = items
        .iter()
        .map(|v| {
            format!(
                "{}\t{}\t{}\t{}\t{}\t{}",
                v.id,
                v.title,
                v.url,
                v.added,
                v.group,
                v.duration.unwrap_or(0)
            )
        })
        .collect::<Vec<_>>()
        .join("\n");
    let _ = fs::write(path, body + "\n");
}

/// Agrega (dedupe por id). Devuelve el nuevo listado.
pub fn add(track: &Track) -> Vec<VaultItem> {
    let mut items = load();
    if items.iter().any(|v| v.id == track.id) {
        return items;
    }
    items.push(track.into());
    save(&items);
    items
}

/// Borra por id. Devuelve el nuevo listado.
pub fn remove(id: &str) -> Vec<VaultItem> {
    let mut items = load();
    items.retain(|v| v.id != id);
    save(&items);
    items
}

pub fn contains(items: &[VaultItem], id: &str) -> bool {
    items.iter().any(|v| v.id == id)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn historial_sin_repetidos_y_acotado() {
        let item = |id: &str| VaultItem {
            id: id.into(),
            title: id.into(),
            url: String::new(),
            added: 0,
            group: String::new(),
            duration: None,
        };
        let items = with_play(vec![item("a"), item("b")], &(&item("a")).into());
        let ids: Vec<&str> = items.iter().map(|v| v.id.as_str()).collect();
        assert_eq!(ids, ["b", "a"]);

        let full: Vec<VaultItem> = (0..HISTORY_MAX).map(|i| item(&i.to_string())).collect();
        let items = with_play(full, &(&item("nuevo")).into());
        assert_eq!(items.len(), HISTORY_MAX);
        assert_eq!(items[0].id, "1");
        assert_eq!(items.last().unwrap().id, "nuevo");
    }
}
