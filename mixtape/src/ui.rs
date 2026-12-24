//! Render: tabs Feed / Vault / Radios, lista con origen coloreado, panel de
//! preview con el thumbnail (kitty graphics via ratatui-image) y now-playing
//! con espectro. Todo pintado con la paleta Matugen vigente.

use ratatui::layout::{Constraint, Layout, Rect};
use ratatui::style::{Modifier, Style};
use ratatui::text::{Line, Span};
use ratatui::widgets::{Block, List, ListItem, Paragraph};
use ratatui::Frame;
use ratatui_image::Image;

use crate::sources::{Track, RADIOS};
use crate::App;

#[derive(Clone)]
pub enum Kind {
    Feed,
    Rec,
    Vault,
    Clip,
    Search,
}

#[derive(Clone)]
pub enum Item {
    Yt(Track, Kind),
    Radio(usize),
}

/// Tab Feed con sus filtros: clip pendiente, el feed de la cuenta (si se pidió
/// con y) y las recomendaciones del vault.
pub fn feed_items(app: &App) -> Vec<Item> {
    let mut items = Vec::new();
    if let Some(clip) = &app.clip {
        items.push(Item::Yt(clip.clone(), Kind::Clip));
    }
    let long = |t: &&Track| !app.feed_mixes_only || t.is_long();
    items.extend(
        app.feed
            .iter()
            .filter(|t| !app.feed_music_only || t.is_music())
            .filter(long)
            .map(|t| Item::Yt(t.clone(), Kind::Feed)),
    );
    items.extend(
        app.recs
            .iter()
            .filter(|t| !app.feed.iter().any(|f| f.id == t.id))
            .filter(long)
            .map(|t| Item::Yt(t.clone(), Kind::Rec)),
    );
    items
}

/// Items visibles del tab activo. En Feed: clipboard pendiente arriba, vista
/// de búsqueda (esc vuelve) o el feed con filtro "solo mixes" activable.
pub fn active_items(app: &App) -> Vec<Item> {
    match app.tab {
        0 => {
            if let Some((_, results)) = &app.search_results {
                results
                    .iter()
                    .filter(|t| !app.feed_mixes_only || t.is_long())
                    .map(|t| Item::Yt(t.clone(), Kind::Search))
                    .collect()
            } else {
                feed_items(app)
            }
        }
        1 => app
            .vault
            .iter()
            .map(|v| Item::Yt(v.into(), Kind::Vault))
            .collect(),
        _ => (0..RADIOS.len()).map(Item::Radio).collect(),
    }
}

pub fn selected(app: &App) -> Option<Item> {
    let items = active_items(app);
    let idx = app.list.selected().unwrap_or(0);
    items.get(idx).cloned()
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

pub fn draw(f: &mut Frame, app: &mut App) {
    let th = &app.theme;
    let bg = th.rgb(&th.bg);
    let fg = th.rgb(&th.fg);
    let dim = th.c(8);

    // fondo global con el color del tema
    let area = f.area();
    f.render_widget(Paragraph::new("").style(Style::default().bg(bg)), area);

    let rows = Layout::vertical([
        Constraint::Length(3),
        Constraint::Min(8),
        Constraint::Length(3),
    ])
    .split(area);

    draw_tabs(f, app, rows[0]);
    let main =
        Layout::horizontal([Constraint::Percentage(57), Constraint::Percentage(43)]).split(rows[1]);
    draw_list(f, app, main[0]);
    draw_preview(f, app, main[1]);
    draw_now(f, app, rows[2]);
    let _ = (fg, dim);
}

fn draw_tabs(f: &mut Frame, app: &App, area: Rect) {
    let th = &app.theme;
    let fg = th.rgb(&th.fg);
    let sel = th.rgb(&th.sel);
    let bg = th.rgb(&th.bg);

    let feed_n = feed_items(app).len();
    let tabs: Vec<(String, bool, usize)> = vec![
        (format!("󰹧 Feed {feed_n}"), app.tab == 0, feed_n),
        (
            format!("󰥠 Vault {}", app.vault.len()),
            app.tab == 1,
            app.vault.len(),
        ),
        (
            format!("󰓃 Radios {}", RADIOS.len()),
            app.tab == 2,
            RADIOS.len(),
        ),
    ];

    let mut spans = vec![Span::styled(
        " Mixtape ",
        Style::default().fg(sel).add_modifier(Modifier::BOLD),
    )];
    for (label, active, _) in &tabs {
        let style = if *active {
            Style::default().fg(bg).bg(sel).add_modifier(Modifier::BOLD)
        } else {
            Style::default().fg(fg).bg(bg)
        };
        spans.push(Span::raw("  "));
        spans.push(Span::styled(format!(" {label} "), style));
    }

    let block = Block::bordered()
        .border_style(Style::default().fg(th.c(0)))
        .title(Line::from(spans))
        .style(Style::default().bg(bg));
    f.render_widget(block, area);
}

fn draw_list(f: &mut Frame, app: &mut App, area: Rect) {
    let th = &app.theme;
    let fg = th.rgb(&th.fg);
    let sel_bg = th.rgb(&th.sel);
    let bg = th.rgb(&th.bg);

    let items = active_items(app);
    let list_items: Vec<ListItem> = items
        .iter()
        .map(|item| match item {
            Item::Radio(i) => {
                let r = &RADIOS[*i];
                ListItem::new(Line::from(vec![
                    Span::raw("  "),
                    Span::styled(r.name, Style::default().fg(th.c(14)).bg(bg)),
                    Span::styled(format!("  {}", r.tag), Style::default().fg(th.c(5)).bg(bg)),
                    Span::styled(
                        format!("  · {}", r.desc),
                        Style::default().fg(th.c(8)).bg(bg),
                    ),
                ]))
            }
            Item::Yt(t, kind) => {
                let playing = app.now.as_ref().map(|n| n.id == t.id).unwrap_or(false);
                let mark = if playing {
                    Span::styled("▶ ", Style::default().fg(th.c(2)).bg(bg))
                } else {
                    Span::raw("  ")
                };
                let (tag, tag_col, saved): (&str, _, _) = match kind {
                    Kind::Feed => {
                        let saved = crate::vault::contains(&app.vault, &t.id);
                        (if t.is_mix { "radio ∞" } else { "feed" }, th.c(13), saved)
                    }
                    Kind::Rec => {
                        let saved = crate::vault::contains(&app.vault, &t.id);
                        ("reco", th.c(5), saved)
                    }
                    Kind::Search => {
                        let saved = crate::vault::contains(&app.vault, &t.id);
                        ("search", th.c(4), saved)
                    }
                    Kind::Vault => {
                        let group = app
                            .vault
                            .iter()
                            .find(|v| v.id == t.id)
                            .map(|v| v.group.as_str());
                        (
                            group.filter(|g| !g.is_empty()).unwrap_or("vault"),
                            th.c(2),
                            true,
                        )
                    }
                    Kind::Clip => ("clip", th.c(3), false),
                };
                let mut line = vec![
                    mark,
                    Span::styled(t.title.clone(), Style::default().fg(fg).bg(bg)),
                ];
                if saved {
                    line.push(Span::styled(" ✓", Style::default().fg(th.c(2)).bg(bg)));
                }
                if let Some(d) = t.duration {
                    if d > 0 {
                        line.push(Span::styled(
                            format!("  · {}", Track::fmt_duration(t)),
                            Style::default().fg(th.c(6)).bg(bg),
                        ));
                    }
                }
                line.push(Span::styled(
                    format!("  {tag}"),
                    Style::default().fg(tag_col).bg(bg),
                ));
                ListItem::new(Line::from(line))
            }
        })
        .collect();

    if items.is_empty() {
        let msg = if app.tab == 0 && app.feed_loading {
            "buscando parecidos a tu vault…".to_string()
        } else if app.tab == 0 {
            app.feed_err
                .clone()
                .unwrap_or_else(|| "nada con estos filtros — m muestra todo · R refresca".into())
        } else {
            "vacío — guardá semillas con 'a'".into()
        };
        f.render_widget(
            Paragraph::new(msg).style(Style::default().fg(th.c(8))),
            area,
        );
        return;
    }

    // clamp selección al rango real
    if app.list.selected().unwrap_or(0) >= items.len() {
        app.list.select(Some(items.len().saturating_sub(1)));
    }

    let loading = if app.tab == 0 {
        app.feed_loading
    } else {
        false
    };
    let title = if app.tab == 0 {
        if let Some((q, _)) = &app.search_results {
            format!(" esc vuelve · {q} ")
        } else if app.search_pending.is_some() {
            " buscando… ".to_string()
        } else {
            let mut t = String::from(" Feed");
            if !app.feed.is_empty() {
                t += if app.feed_music_only {
                    " · con tu cuenta (música)"
                } else {
                    " · con tu cuenta (todo)"
                };
            }
            if app.feed_mixes_only {
                t += " · solo mixes";
            }
            if loading {
                t += " · actualizando…";
            } else if let Some(age) = app.recs_at.and_then(|at| at.elapsed().ok()) {
                t += &match age.as_secs() / 60 {
                    0 => " · recién".to_string(),
                    m => format!(" · hace {m} min"),
                };
            }
            t + " "
        }
    } else if app.tab == 1 {
        " Vault ".to_string()
    } else {
        " Radios ".to_string()
    };

    let list = List::new(list_items)
        .block(
            Block::bordered()
                .title(title)
                .border_style(Style::default().fg(th.c(0)))
                .style(Style::default().bg(bg)),
        )
        .highlight_style(Style::default().bg(sel_bg).fg(bg))
        .highlight_symbol("▸ ");
    f.render_stateful_widget(list, area, &mut app.list);
}

fn draw_preview(f: &mut Frame, app: &mut App, area: Rect) {
    let th = &app.theme;
    let bg = th.rgb(&th.bg);
    let fg = th.rgb(&th.fg);

    let block = Block::bordered()
        .title(" Preview ")
        .border_style(Style::default().fg(th.c(0)))
        .style(Style::default().bg(bg));

    let inner = block.inner(area);
    f.render_widget(block, area);

    // área útil para el thumbnail (dejando ~7 filas abajo para el texto)
    let meta_rows = 7.min(inner.height.saturating_sub(3));
    let img_h = inner.height.saturating_sub(meta_rows);
    let img_area = Rect {
        x: inner.x,
        y: inner.y,
        width: inner.width,
        height: img_h,
    };
    app.thumb_area = (img_area.width, img_area.height);

    let sel = selected(app);
    let Some(item) = sel else { return };

    let mut text_lines: Vec<Line> = Vec::new();
    match &item {
        Item::Radio(i) => {
            let r = &RADIOS[*i];
            text_lines.push(Line::from(Span::styled(
                r.name,
                Style::default().fg(th.c(14)).add_modifier(Modifier::BOLD),
            )));
            text_lines.push(Line::from(Span::styled(
                r.desc,
                Style::default().fg(th.c(8)),
            )));
            text_lines.push(Line::from(Span::styled(
                format!("en vivo · {}", r.tag),
                Style::default().fg(th.c(3)),
            )));
        }
        Item::Yt(t, kind) => {
            // imagen si ya está lista para ESTE item
            let show_img = app.thumb_for.as_deref() == Some(t.id.as_str());
            if show_img && app.thumb.is_some() {
                let image = Image::new(app.thumb.as_ref().unwrap());
                f.render_widget(image, img_area);
            } else if app.thumb_req.as_deref() == Some(t.id.as_str()) {
                f.render_widget(
                    Paragraph::new("descargando thumbnail…").style(Style::default().fg(th.c(8))),
                    img_area,
                );
            } else {
                f.render_widget(Paragraph::new("").style(Style::default().bg(bg)), img_area);
            }

            // título + meta, con wrap, en las filas restantes
            let meta_area = Rect {
                x: inner.x,
                y: inner.y + img_h,
                width: inner.width,
                height: meta_rows,
            };
            let saved = crate::vault::contains(&app.vault, &t.id);
            let status = match kind {
                Kind::Clip => "clip nuevo",
                _ if saved => "en vault ✓",
                _ => "no guardado",
            };
            let text = vec![
                Line::from(Span::styled(
                    t.title.clone(),
                    Style::default().fg(fg).add_modifier(Modifier::BOLD),
                )),
                Line::from(vec![
                    Span::styled(t.fmt_duration(), Style::default().fg(th.c(6))),
                    Span::styled(format!("  ·  {status}"), Style::default().fg(th.c(3))),
                ]),
                Line::from(Span::styled(t.id.clone(), Style::default().fg(th.c(8)))),
            ];
            f.render_widget(
                Paragraph::new(text).wrap(ratatui::widgets::Wrap { trim: false }),
                meta_area,
            );
            return;
        }
    }

    let meta_area = Rect {
        x: inner.x,
        y: inner.y + img_h,
        width: inner.width,
        height: meta_rows,
    };
    f.render_widget(
        Paragraph::new(text_lines).wrap(ratatui::widgets::Wrap { trim: false }),
        meta_area,
    );
}

fn draw_now(f: &mut Frame, app: &App, area: Rect) {
    let th = &app.theme;
    let bg = th.rgb(&th.bg);
    let fg = th.rgb(&th.fg);

    let block = Block::bordered()
        .title(" Listo ")
        .border_style(Style::default().fg(th.c(0)))
        .style(Style::default().bg(bg));
    let inner = block.inner(area);
    f.render_widget(block, area);

    let mut lines: Vec<Line> = Vec::new();

    // línea 1: qué se abre (resolviendo) o qué abriría con enter
    let mut spans: Vec<Span> = Vec::new();
    if app.launch_pending {
        let title = app
            .now
            .as_ref()
            .map(|t| t.title.clone())
            .unwrap_or_default();
        spans.push(Span::styled("◌ ", Style::default().fg(th.c(3))));
        spans.push(Span::styled(
            format!("resolviendo… {title}"),
            Style::default().fg(fg),
        ));
    } else {
        match selected(app) {
            Some(Item::Radio(i)) => {
                spans.push(Span::styled("󰓃 ", Style::default().fg(th.c(14))));
                spans.push(Span::styled(RADIOS[i].name, Style::default().fg(fg)));
            }
            Some(Item::Yt(t, kind)) => {
                let icon = if matches!(kind, Kind::Vault) {
                    "󰥠 "
                } else {
                    "▶ "
                };
                spans.push(Span::styled(icon, Style::default().fg(th.c(2))));
                spans.push(Span::styled(t.title.clone(), Style::default().fg(fg)));
                if let Some(d) = t.duration {
                    if d > 0 {
                        spans.push(Span::styled(
                            format!("  · {}", t.fmt_duration()),
                            Style::default().fg(th.c(6)),
                        ));
                    }
                }
            }
            None => spans.push(Span::styled(
                "nada seleccionado",
                Style::default().fg(th.c(8)),
            )),
        }
    }
    spans.push(Span::styled(
        format!("  · viz: {}", app.viz_pick.name),
        Style::default().fg(th.c(13)),
    ));
    lines.push(Line::from(spans));

    // línea 2: notice o hints
    if let Some(text) = &app.search_mode {
        let sugg = app
            .saved_searches
            .iter()
            .take(3)
            .cloned()
            .collect::<Vec<_>>()
            .join(" · ");
        lines.push(Line::from(Span::styled(
            format!("buscar: {text}_ · enter busca · esc cancela · guardadas: {sugg}"),
            Style::default().fg(th.c(3)),
        )));
    } else if !app.notice.is_empty() {
        lines.push(Line::from(Span::styled(
            app.notice.clone(),
            Style::default().fg(th.c(3)),
        )));
    } else {
        lines.push(Line::from(Span::styled(
            "enter abrir · c/C visualizer · a guardar · d borrar · r radio ∞ · x parecidos · R refrescar · y feed de tu cuenta · m música/todo · f solo mixes · s buscar · 1/2/3 tabs · q salir",
            Style::default().fg(th.c(8)),
        )));
    }

    f.render_widget(
        Paragraph::new(lines).wrap(ratatui::widgets::Wrap { trim: true }),
        inner,
    );
}
