// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the memory of measured texts

use std::time::{Duration, Instant};

use iced::font::Weight;

use super::measure::{BROKEN, lines, pass as predicting};

fn pass(texts: &[String], width: f32) -> Duration {
    let began = Instant::now();
    let total: usize = predicting(|| {
        texts
            .iter()
            .map(|text| lines(text, width, Weight::Normal, BROKEN))
            .sum()
    });
    assert!(total >= texts.len());
    began.elapsed()
}

#[test]
#[ignore = "timing"]
fn perf_measured_texts() {
    let report: String = [1_000, 5_000, 8_000, 9_000]
        .into_iter()
        .map(|count| {
            let texts: Vec<String> = (1..=count)
                .map(|id| format!("Gl\u{f6}ckchen {id}"))
                .collect();
            let width = 400.0 + count as f32;
            let cold = pass(&texts, width);
            let warm = pass(&texts, width);
            let again = pass(&texts, width);
            format!(
                "PERF measured {count}: first pass {cold:?}, second {warm:?}, third {again:?}\n"
            )
        })
        .collect();
    eprintln!("\n{report}");
}
