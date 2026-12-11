// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::io::{self, Write};

use anyhow::Result;
use tabwriter::TabWriter;

use crate::{format, geo::Grid, memory::Budget, raster::Stats, storage::Location};

#[derive(clap::Args)]
pub struct Args {
    /// GeoTIFF to describe, a path or a URL such as s3://bucket/flood.tif
    #[arg(value_parser = super::location)]
    file: Location,
    /// Also print the value at these coordinates, in the CRS of the raster
    #[arg(long, num_args = 2, value_names = ["X", "Y"], allow_negative_numbers = true)]
    at: Option<Vec<f64>>,
}

/// Print the metadata and statistics of the file, which may be of any size:
/// a large file is read a tile at a time, and its statistics computed a band
/// of rows at a time.
pub fn run(args: &Args) -> Result<()> {
    let (grid, nodata, layer) = format::read_layer_with_grid_and_nodata(&args.file)?;
    let stats = Stats::of_layer(&grid, layer.as_ref(), &Budget::current()?)?;
    let point = args
        .at
        .as_deref()
        .map(|at| (at[0], at[1], layer.sample(at[0], at[1])));
    layer.check()?;
    let mut out = TabWriter::new(io::stdout().lock());
    summary(&grid, nodata, stats, point)
        .try_for_each(|(label, value)| writeln!(out, "{label}:\t{value}"))?;
    out.flush()?;
    Ok(())
}

/// Lines describing a raster on `grid` with `nodata` and `stats`, and its
/// value at a `point` if any.
fn summary(
    grid: &Grid,
    nodata: Option<f64>,
    stats: Option<Stats>,
    point: Option<(f64, f64, Option<f64>)>,
) -> impl Iterator<Item = (String, String)> {
    let bounds = grid.bounds();
    let (pixel_width, pixel_height) = grid.pixel_size();
    [
        ("size", format!("{} x {}", grid.width(), grid.height())),
        (
            "crs",
            grid.crs().map_or("unknown".into(), |crs| crs.to_string()),
        ),
        ("pixel size", format!("{pixel_width} x {pixel_height}")),
        (
            "bounds",
            format!(
                "[{}, {}] - [{}, {}]",
                bounds.west, bounds.south, bounds.east, bounds.north
            ),
        ),
        ("nodata", text(nodata)),
        (
            "stats",
            stats.map_or("no valid samples".into(), |stats| {
                format!(
                    "count={} min={:.6} max={:.6} mean={:.6}",
                    stats.count, stats.min, stats.max, stats.mean
                )
            }),
        ),
    ]
    .into_iter()
    .map(|(label, value)| (label.to_string(), value))
    .chain(point.map(|(x, y, value)| (format!("value at ({x}, {y})"), text(value))))
}

/// `value` as text, or `none` if it is missing.  A value that an f32 holds
/// exactly, as every sample of most files is, is written as the f32, in its
/// shortest form.
fn text(value: Option<f64>) -> String {
    value.map_or("none".into(), |value| {
        let single = value as f32;
        if f64::from(single) == value {
            single.to_string()
        } else {
            value.to_string()
        }
    })
}
