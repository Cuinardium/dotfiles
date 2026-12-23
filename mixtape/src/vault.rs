//! Vault: tus mixes guardados. Un TSV plano y git-diffable.
//!   ~/.config/mixtape/mixes.tsv →  <id>\t<title>\t<url>\t<agregado-iso>

use std::fs;
use std::path::PathBuf;
use std::time::{SystemTime, UNIX_EPOCH};

use crate::sources::Track;

#[derive(Clone)]
pub struct VaultItem {
    pub id: String,
    pub title: String,
    pub url: String,
    pub added: u64,
}

impl From<&VaultItem> for Track {
    fn from(v: &VaultItem) -> Track {
        Track {
            id: v.id.clone(),
            title: v.title.clone(),
            url: v.url.clone(),
            duration: None,
        }
    }
}

fn path() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_else(|_| ".".into());
    let dir = PathBuf::from(home).join(".config/mixtape");
    let _ = fs::create_dir_all(&dir);
    dir.join("mixes.tsv")
}

pub fn load() -> Vec<VaultItem> {
    let Ok(text) = fs::read_to_string(path()) else {
        return Vec::new();
    };
    text.lines()
        .filter(|l| !l.trim().is_empty())
        .filter_map(|l| {
            let mut parts = l.splitn(4, '\t');
            let id = parts.next()?.to_string();
            let title = parts.next()?.to_string();
            let url = parts.next()?.to_string();
            let added = parts.next().and_then(|a| a.parse().ok()).unwrap_or(0);
            Some(VaultItem {
                id,
                title,
                url,
                added,
            })
        })
        .collect()
}

fn save(items: &[VaultItem]) {
    let body: String = items
        .iter()
        .map(|v| format!("{}\t{}\t{}\t{}", v.id, v.title, v.url, v.added))
        .collect::<Vec<_>>()
        .join("\n");
    let _ = fs::write(path(), body + "\n");
}

/// Agrega (dedupe por id). Devuelve el nuevo listado.
pub fn add(track: &Track) -> Vec<VaultItem> {
    let mut items = load();
    if items.iter().any(|v| v.id == track.id) {
        return items;
    }
    items.push(VaultItem {
        id: track.id.clone(),
        title: track.title.clone(),
        url: track.url.clone(),
        added: SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|d| d.as_secs())
            .unwrap_or(0),
    });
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
