// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use anyhow::{Context, Result};
use tiff::encoder::TiffValue;

use super::hazards;
use crate::{
    format::{self, geotiff::Sample},
    geo::Grid,
    hazard::{Hazard, Kind, SampleType, Value},
    storage::Location,
};

#[derive(clap::Args)]
pub struct Args {
    /// Hazard to compute, as listed by `geoai list`
    hazard: String,
    /// GeoTIFF to write, a path or a URL such as s3://bucket/flood.tif
    #[arg(value_parser = super::location)]
    output: Location,
    /// Value of an input of the hazard, a raster file or a number; repeat for
    /// each input
    #[arg(long = "input", value_name = "NAME=VALUE", value_parser = binding)]
    inputs: Vec<(String, String)>,
    /// Raster whose grid the output takes, instead of the first raster input's
    #[arg(long, value_name = "FILE", value_parser = super::location)]
    like: Option<Location>,
    #[command(flatten)]
    hazards: hazards::Args,
}

pub fn run(args: &Args) -> Result<()> {
    let catalog = args.hazards.load()?;
    let hazard = catalog
        .get(&args.hazard)
        .with_context(|| format!("unknown hazard `{}`; see `geoai list`", args.hazard))?;
    format::check_writable(&args.output)?;
    let texts = hazard.bind(&args.inputs)?;
    let inputs = read_inputs(hazard, &texts)?;
    let grid = match &args.like {
        Some(like) => format::read_grid(like)?,
        None => inputs
            .iter()
            .flatten()
            .find_map(|(_, grid)| *grid)
            .context("no raster input to take the output grid from; pass --like")?,
    };
    let values: Vec<Option<Value>> = inputs
        .into_iter()
        .map(|input| input.map(|(value, _)| value))
        .collect();
    let output = &args.output;
    match hazard.sample_type() {
        SampleType::U8 => write::<u8>(hazard, grid, &values, output),
        SampleType::F32 => write::<f32>(hazard, grid, &values, output),
    }
}

/// Compute `hazard` on `grid` from `values` as samples of type `T`, a band of
/// rows at a time as it is written to `output`, so the output may be of any
/// size.
fn write<T>(hazard: &Hazard, grid: Grid, values: &[Option<Value>], output: &Location) -> Result<()>
where
    T: Sample + Send + Sync,
    [T]: TiffValue,
{
    hazard.evaluate_with(grid, values, |grid, layer, nodata: Option<T>| {
        format::write_layer(grid, layer, nodata, hazard.description(), output)
    })
}

/// Value of an input, with the grid of a raster
type InputValue = (Value, Option<Grid>);

/// Value of each input of `hazard`, read from its text on the command line
/// according to the kind of the input.
fn read_inputs(hazard: &Hazard, texts: &[Option<&String>]) -> Result<Vec<Option<InputValue>>> {
    hazard
        .inputs()
        .iter()
        .zip(texts)
        .map(|(input, text)| {
            text.map(|text| {
                read_value(input.kind, text)
                    .with_context(|| format!("invalid value for input `{}`", input.name))
            })
            .transpose()
        })
        .collect()
}

/// Value of kind `kind` written as `text`: the path or URL of a raster file,
/// or a number.
fn read_value(kind: Kind, text: &str) -> Result<InputValue> {
    match kind {
        Kind::Raster => format::read_layer_with_grid(&Location::parse(text)?)
            .map(|(grid, layer)| (Value::Raster(layer), Some(grid))),
        Kind::Number => text
            .parse()
            .ok()
            .filter(|number: &f64| number.is_finite())
            .map(|number| (Value::Number(number), None))
            .with_context(|| format!("expected a finite number, found `{text}`")),
    }
}

fn binding(text: &str) -> Result<(String, String), String> {
    text.split_once('=')
        .map(|(name, value)| (name.to_owned(), value.to_owned()))
        .ok_or_else(|| format!("expected NAME=VALUE, found `{text}`"))
}
