// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the frames of a large show

use std::{
    hint::black_box,
    time::{Duration, Instant},
};

use iced::Size;
use iced_runtime::user_interface::{Cache, UserInterface};

use super::{
    cells::{Names, name_text, state_lines},
    fitting::fitting,
    heights::heights,
    layout::Layout,
};
use crate::{
    back::{Advance, Cue, CueId, Kind, Workspace},
    front::{
        App,
        fixtures::app_of,
        view::{view, widget::probe},
    },
    testing::{GO, fresh, loaded, sound},
};

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

/// Returns `count` audio cues in a chain, named in plain ASCII or with an
/// accented letter, loaded, and fired where `running`
fn show(count: u32, accented: bool, running: bool) -> Workspace {
    let name = |id: u32| {
        if accented {
            format!("Gl\u{f6}ckchen {id}")
        } else {
            format!("Bells {id}")
        }
    };
    let cues = (1..=count)
        .map(|id| {
            let cue = Cue::new(CueId(id), id.to_string(), Kind::Audio, name(id))
                .file(format!("sound{id}.wav"))
                .build();
            Cue {
                advance: if id < count {
                    Advance::Continue
                } else {
                    cue.advance
                },
                ..cue
            }
        })
        .collect();
    let loaded = (1..=count).fold(fresh(cues), |at, id| {
        at.apply(loaded(id, &format!("sound{id}.wav"), sound(600.0)))
    });
    if running { loaded.apply(GO) } else { loaded }
}

fn frame(app: &App, renderer: &mut iced::Renderer) -> Duration {
    let began = Instant::now();
    let interface =
        UserInterface::build(view(app), Size::new(1920.0, 1080.0), Cache::new(), renderer);
    let took = began.elapsed();
    drop(interface);
    took
}

fn heights_at(app: &App, room: f32) -> Duration {
    let began = Instant::now();
    let layout = Layout::of(&app.workspace, app.current());
    let columns = fitting(app, &layout, room);
    let names = Names::of(&columns);
    black_box(heights(app, &layout, &columns, room, names).map(|heights| heights.count()));
    began.elapsed()
}

/// Time of the texts that decide the heights of the rows, without measuring them
fn texts_at(app: &App, room: f32) -> Duration {
    let began = Instant::now();
    let layout = Layout::of(&app.workspace, app.current());
    let columns = fitting(app, &layout, room);
    let names = Names::of(&columns);
    let failing = crate::front::faults::failing(app);
    let total: usize = layout
        .numbered()
        .into_iter()
        .map(|(_, cue)| {
            name_text(app, &layout, cue, names).len()
                + state_lines(app, &layout, cue, &failing).len()
        })
        .sum();
    black_box(total);
    began.elapsed()
}

#[test]
#[ignore = "timing"]
fn perf_frames_of_a_large_show() {
    let width = crate::front::view::char_width();
    eprintln!("PERF char width {width} bits {:#010x}", width.to_bits());
    let mut renderer = probe::renderer();
    let report: String = [
        (5_000, false, true),
        (5_000, true, true),
        (5_000, false, false),
        (9_000, true, false),
        (9_000, false, false),
        (9_000, true, true),
    ]
    .into_iter()
    .map(|(count, accented, running)| {
        let app = app_of(show(count, accented, running));
        // Warm the memory of measured texts
        let _ = frame(&app, &mut renderer);
        let whole = best(5, || frame(&app, &mut renderer));
        let warm = best(5, || heights_at(&app, 1300.0));
        let cold = (0..5)
            .map(|step| heights_at(&app, 1301.0 + step as f32))
            .min()
            .unwrap_or_default();
        let texts = best(5, || texts_at(&app, 1300.0));
        let layout = best(5, || {
            let began = Instant::now();
            black_box(Layout::of(&app.workspace, app.current()));
            began.elapsed()
        });
        let columns = best(5, || {
            let began = Instant::now();
            let layout = Layout::of(&app.workspace, app.current());
            black_box(fitting(&app, &layout, 1300.0));
            began.elapsed()
        });
        format!(
            "PERF frame {count} accented {accented} running {running} ({} active): \
             whole frame {whole:?}, heights warm {warm:?}, heights at a new width {cold:?}, \
             layout {layout:?}, layout and columns {columns:?}, \
             layout, columns, and texts of names and states {texts:?}\n",
            app.workspace.active().len()
        )
    })
    .collect();
    eprintln!("\n{report}");
}

/// Returns `count` loaded audio cues whose first `chained` continue to the
/// next, with standby on the first
fn chained(count: u32, chained: u32) -> Workspace {
    let cues = (1..=count)
        .map(|id| {
            let cue = Cue::new(
                CueId(id),
                id.to_string(),
                Kind::Audio,
                format!("Bells {id}"),
            )
            .file(format!("sound{id}.wav"))
            .build();
            Cue {
                advance: if id < chained {
                    Advance::Continue
                } else {
                    cue.advance
                },
                ..cue
            }
        })
        .collect();
    (1..=count).fold(fresh(cues), |at, id| {
        at.apply(loaded(id, &format!("sound{id}.wav"), sound(600.0)))
    })
}

#[test]
#[ignore = "timing"]
fn perf_chain_at_standby() {
    let mut renderer = probe::renderer();
    let report: String = [
        (5_000, 1),
        (5_000, 20),
        (5_000, 100),
        (5_000, 500),
        (1_000, 500),
        (5_000, 5_000),
    ]
    .into_iter()
    .map(|(count, length)| {
        let app = app_of(chained(count, length));
        let list = app.current();
        let standby = app.workspace.cue(CueId(1)).expect("standby");
        let text = best(3, || {
            let began = Instant::now();
            black_box(crate::front::format::chain(
                &app.workspace,
                list,
                standby,
                &[],
            ));
            began.elapsed()
        });
        let next = best(3, || {
            let began = Instant::now();
            black_box(app.workspace.next_go(list).count());
            began.elapsed()
        });
        let _ = frame(&app, &mut renderer);
        let whole = best(3, || frame(&app, &mut renderer));
        format!(
            "PERF standby chain {length} of {count}: chain text {text:?}, next GO {next:?}, \
                 whole frame {whole:?}\n"
        )
    })
    .collect();
    eprintln!("\n{report}");
}
