// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

use cosmic_text::{fontdb, Attrs, Family, Wrap, Buffer, Color, FontSystem, Metrics, Shaping, SwashCache};
use std::panic::{catch_unwind, AssertUnwindSafe};

fn font_system(db: &str) -> FontSystem {
    match db {
        "system" => FontSystem::new(),
        "empty" => FontSystem::new_with_locale_and_db("en-US".into(), fontdb::Database::new()),
        path => {
            let mut d = fontdb::Database::new();
            d.load_font_file(path).expect("load font");
            FontSystem::new_with_locale_and_db("en-US".into(), d)
        }
    }
}

fn run(db: &str, text: &str, width: Option<f32>, wrap: Wrap) {
    let mut fs = font_system(db);
    let mut swash = SwashCache::new();
    let mut buffer = Buffer::new(&mut fs, Metrics::new(14.0, 20.0));
    #[cfg(not(v019))]
    {
        buffer.set_wrap(&mut fs, wrap);
        buffer.set_size(&mut fs, width, Some(f32::INFINITY));
        buffer.set_text(&mut fs, text, &Attrs::new().family(Family::Monospace), Shaping::Advanced, None);
        buffer.shape_until_scroll(&mut fs, false);
    }
    #[cfg(v019)]
    {
        buffer.set_wrap(wrap);
        buffer.set_size(width, Some(f32::INFINITY));
        buffer.set_text(text, &Attrs::new().family(Family::Monospace), Shaping::Advanced, None);
        buffer.shape_until_scroll(&mut fs, false);
    }
    let glyphs = buffer
        .layout_runs()
        .flat_map(|r| r.glyphs.iter().map(|g| (r.line_w, g.x, g.w, g.font_id)).collect::<Vec<_>>())
        .collect::<Vec<_>>();
    let faces = fs.db().faces().count();
    println!("db={db} faces={faces} text={text:?} width={width:?} wrap={wrap:?} glyphs={}", glyphs.len());
    glyphs.iter().for_each(|(lw, x, w, id)| {
        let upem = fs.get_font(*id, fontdb::Weight::NORMAL).map(|f| (f.as_swash().metrics(&[]).units_per_em, f.metrics().units_per_em));
        let name = fs.db().face(*id).map(|f| f.post_script_name.clone()).unwrap_or_default();
        println!("  line_w={lw} x={x} w={w} font={name} units_per_em={upem:?}");
    });
    buffer.layout_runs().for_each(|r| {
        r.glyphs.iter().for_each(|g| {
            let p = g.physical((0.0, 0.0), 1.0);
            println!("  physical x={} y={} (debug_assertions={})", p.x, p.y, cfg!(debug_assertions));
        })
    });
    buffer.draw(&mut fs, &mut swash, Color::rgb(0, 0, 0), |_, _, _, _, _| {});
    println!("  draw ok");
}

fn main() {
    let db = std::env::args().nth(1).unwrap_or_else(|| "system".into());
    survey(&db);
    position();
    for text in ["abc", "\u{4e2d}\u{6587}", "1 \u{4e2d}\u{6587}"] {
        for (width, wrap) in [(None, Wrap::Word), (Some(100.0), Wrap::Word), (Some(f32::INFINITY), Wrap::Word), (Some(f32::INFINITY), Wrap::WordOrGlyph), (Some(f32::INFINITY), Wrap::Glyph), (Some(f32::INFINITY), Wrap::None)] {
            if let Err(e) = catch_unwind(AssertUnwindSafe(|| run(&db, text, width, wrap))) {
                println!("  PANIC: {:?}", e.downcast_ref::<String>());
            }
        }
    }
}

// Lists every monospaced face with its em width, the value cosmic-text divides by
#[allow(dead_code)]
fn survey(db: &str) {
    let mut fs = font_system(db);
    let ids = fs.db().faces().filter(|f| f.monospaced).map(|f| (f.id, f.post_script_name.clone())).collect::<Vec<_>>();
    ids.into_iter().for_each(|(id, name)| {
        let w = fs.get_font(id, cosmic_text::fontdb::Weight::NORMAL).and_then(|f| f.monospace_em_width());
        println!("mono face {name} em_width={w:?}");
    });
}

// The panic itself, with the position an infinite advance gives a glyph
#[allow(dead_code)]
fn position() {
    for pos in [f32::INFINITY, f32::NAN] {
        match catch_unwind(|| cosmic_text::SubpixelBin::new(pos)) {
            Ok(r) => println!("SubpixelBin::new({pos}) = {r:?}"),
            Err(_) => println!("SubpixelBin::new({pos}) PANIC"),
        }
    }
}
