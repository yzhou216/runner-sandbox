// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! The geoai command, run as a user would run it.

use std::{
    fs,
    path::{Path, PathBuf},
    process::{Command, Output},
};

use anyhow::{Result, ensure};
use geoai::{format, geo::Grid, raster::Raster, storage::Location};

const FLOOD: &str = "
    (define-hazard (flood depth (threshold number))
      (type u8)
      (nodata 255)
      (pixelwise (depth threshold)
        (cond ((> depth ,(* 2 threshold)) 2)
              ((> depth threshold) 1)
              (else 0))))";

/// Empty directory for the test named `name`, apart from the flood hazard in
/// `flood.scm` and a row of depths in `depth.tif`.  It also serves as
/// `$XDG_CONFIG_HOME`, so that the hazards of the user stay out of the test.
fn directory(name: &str) -> Result<PathBuf> {
    let directory = PathBuf::from(env!("CARGO_TARGET_TMPDIR"))
        .join("cli")
        .join(name);
    if directory.exists() {
        fs::remove_dir_all(&directory)?;
    }
    fs::create_dir_all(&directory)?;
    fs::write(directory.join("flood.scm"), FLOOD)?;
    let depth = Raster::new(Grid::new(3, 1), vec![0.2_f32, 0.8, 1.2])?;
    format::write(&depth, "depth", &file(&directory, "depth.tif"))?;
    Ok(directory)
}

fn file(directory: &Path, name: &str) -> Location {
    Location::File(directory.join(name))
}

/// Output of geoai, run in `directory` with `arguments`.
fn run(directory: &Path, arguments: &[&str]) -> Result<Output> {
    run_within(directory, None, arguments)
}

/// Output of geoai, run in `directory` with `arguments`, and with `budget`
/// as its memory budget if given.
fn run_within(directory: &Path, budget: Option<&str>, arguments: &[&str]) -> Result<Output> {
    let mut command = Command::new(env!("CARGO_BIN_EXE_geoai"));
    command
        .current_dir(directory)
        .env("XDG_CONFIG_HOME", directory)
        .args(arguments);
    match budget {
        Some(budget) => command.env("GEOAI_MAX_MEMORY", budget),
        None => command.env_remove("GEOAI_MAX_MEMORY"),
    };
    Ok(command.output()?)
}

/// Standard output of geoai, run in `directory` with `arguments`, which must
/// succeed.
fn geoai(directory: &Path, arguments: &[&str]) -> Result<String> {
    geoai_within(directory, None, arguments)
}

/// Standard output of geoai, run as [`run_within`] runs it, which must
/// succeed.
fn geoai_within(directory: &Path, budget: Option<&str>, arguments: &[&str]) -> Result<String> {
    let output = run_within(directory, budget, arguments)?;
    ensure!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    Ok(String::from_utf8(output.stdout)?)
}

/// Standard error of geoai, run in `directory` with `arguments`, which must
/// fail.
fn failure(directory: &Path, arguments: &[&str]) -> Result<String> {
    let output = run(directory, arguments)?;
    ensure!(!output.status.success(), "geoai succeeded");
    Ok(String::from_utf8(output.stderr)?)
}

/// Arguments that compute the flood hazard into `flood.tif`, with `depth` as
/// the argument for its depth input, followed by `extra`.
fn flood<'a>(depth: &'a str, extra: &[&'a str]) -> Vec<&'a str> {
    let run = ["run", "flood", "flood.tif", "--hazards", "flood.scm"];
    let inputs = ["--input", depth, "--input", "threshold=0.5"];
    run.into_iter()
        .chain(inputs)
        .chain(extra.iter().copied())
        .collect()
}

#[test]
fn run_writes_a_hazard_that_info_describes() -> Result<()> {
    let directory = directory("run")?;
    geoai(&directory, &flood("depth=depth.tif", &[]))?;
    let flood: Raster<u8> = format::read(&file(&directory, "flood.tif"))?;
    assert_eq!(flood.data(), [0, 1, 2]);
    let info = geoai(&directory, &["info", "flood.tif"])?;
    assert!(info.contains("count=3"), "{info}");
    Ok(())
}

/// Depths of 2,000 by 1,000 pixels, 8 MB in strips of 1 MB, written to
/// `large.tif` in `directory`, from 0 to 2 across each row.
fn large_depths(directory: &Path) -> Result<Vec<f32>> {
    let grid = Grid::new(2000, 1000).with_origin(100.0, 20.0);
    let depths: Vec<f32> = (0..grid.len())
        .map(|index| (index % 2000) as f32 / 1000.0)
        .collect();
    let raster = Raster::new(grid, depths.clone())?;
    format::write(&raster, "depth", &file(directory, "large.tif"))?;
    Ok(depths)
}

/// Within a budget of 4 MB, the depths are read a strip at a time and the
/// output written in two bands, which gives the file computed whole.
#[test]
fn run_computes_its_output_a_band_at_a_time() -> Result<()> {
    let directory = directory("bands")?;
    let depths = large_depths(&directory)?;
    let arguments = flood("depth=large.tif", &[]);
    geoai(&directory, &arguments)?;
    let whole = fs::read(directory.join("flood.tif"))?;
    geoai_within(&directory, Some("4MB"), &arguments)?;
    assert!(fs::read(directory.join("flood.tif"))? == whole);
    let flood: Raster<u8> = format::read(&file(&directory, "flood.tif"))?;
    let classes = |depth: f32| u8::from(depth > 0.5) + u8::from(depth > 1.0);
    assert!(
        flood
            .data()
            .iter()
            .copied()
            .eq(depths.into_iter().map(classes))
    );
    assert_eq!(
        fs::read_dir(&directory)?.count(),
        4,
        "left a temporary file"
    );
    Ok(())
}

/// A run that fails as it computes its output leaves no output.
#[test]
fn failed_runs_leave_no_output() -> Result<()> {
    let directory = directory("failed-run")?;
    large_depths(&directory)?;
    let deep = "(define-hazard (deep depth) (type u8) (pixelwise (depth) (* depth 1000)))";
    fs::write(directory.join("deep.scm"), deep)?;
    let arguments = ["run", "deep", "deep.tif", "--hazards", "deep.scm"];
    let error = failure(
        &directory,
        &[&arguments[..], &["--input", "depth=large.tif"]].concat(),
    )?;
    // The error of the computation, not of the file
    assert!(
        error.starts_with("error: cannot compute hazard `deep`: at (")
            && error.ends_with(" does not fit in u8\n"),
        "{error}"
    );
    assert_eq!(fs::read_dir(&directory)?.count(), 4, "left a file");
    Ok(())
}

/// A tile or strip of an input read lazily that cannot be decoded fails the
/// run as the input, with each cause of the error once, and not as the
/// output.
#[test]
fn inputs_that_cannot_be_decoded_fail_as_inputs() -> Result<()> {
    let directory = directory("corrupt")?;
    large_depths(&directory)?;
    let path = directory.join("large.tif");
    let offsets = tiff::decoder::Decoder::new(fs::File::open(&path)?)?
        .get_tag_u64_vec(tiff::tags::Tag::StripOffsets)?;
    let mut bytes = fs::read(&path)?;
    let start = usize::try_from(offsets[4])?;
    bytes[start..start + 8].fill(0xff);
    fs::write(&path, bytes)?;
    let output = run_within(&directory, Some("4MB"), &flood("depth=large.tif", &[]))?;
    assert!(!output.status.success());
    let error = String::from_utf8(output.stderr)?;
    let prefix =
        "error: cannot compute hazard `flood`: cannot read large.tif: cannot decode strip 4: ";
    assert!(error.starts_with(prefix), "{error}");
    let causes: Vec<&str> = error.trim_end().split(": ").collect();
    assert!(causes.windows(2).all(|pair| pair[0] != pair[1]), "{error}");
    assert_eq!(fs::read_dir(&directory)?.count(), 3, "left a file");
    Ok(())
}

/// Info reads a file over an eighth of the budget a strip at a time, and
/// computes its statistics a band at a time, printing what it prints when
/// the file is decoded whole.
#[test]
fn info_describes_files_of_any_size() -> Result<()> {
    let directory = directory("info")?;
    large_depths(&directory)?;
    let arguments = ["info", "large.tif", "--at", "1101.5", "19.5"];
    let info = geoai(&directory, &arguments)?;
    assert!(
        info.contains("count=2000000 min=0.000000 max=1.999000 mean=0.999500"),
        "{info}"
    );
    let value = info.lines().last().unwrap_or_default();
    assert!(
        value.starts_with("value at (1101.5, 19.5):") && value.ends_with(" 1.001"),
        "{info}"
    );
    assert_eq!(geoai_within(&directory, Some("4MB"), &arguments)?, info);
    Ok(())
}

#[test]
fn like_sets_the_output_grid() -> Result<()> {
    let directory = directory("like")?;
    let like = Grid::new(6, 2).with_pixel_size(0.5, 0.5);
    format::write(
        &Raster::new(like, vec![0_u8; 12])?,
        "like",
        &file(&directory, "like.tif"),
    )?;
    geoai(
        &directory,
        &flood("depth=depth.tif", &["--like", "like.tif"]),
    )?;
    assert_eq!(format::read_grid(&file(&directory, "flood.tif"))?, like);
    Ok(())
}

#[test]
fn failures_report_their_cause() -> Result<()> {
    let directory = directory("failure")?;
    let error = failure(&directory, &flood("depth=missing.tif", &[]))?;
    assert!(
        error.starts_with("error: ") && error.contains("cannot read missing.tif: "),
        "{error}"
    );
    Ok(())
}

#[test]
fn list_shows_the_inputs_of_each_hazard() -> Result<()> {
    let directory = directory("list")?;
    let list = geoai(&directory, &["list", "--hazards", "flood.scm"])?;
    assert!(list.contains("depth threshold:number"), "{list}");
    Ok(())
}

/// The user directory replaces the built-in earthquake hazard, and a path
/// given with `--hazards` replaces the flood hazard of the user directory.
#[test]
fn later_hazards_replace_earlier_ones() -> Result<()> {
    let directory = directory("order")?;
    let user = directory.join("geoai").join("hazards");
    fs::create_dir_all(&user)?;
    fs::write(
        user.join("earthquake.scm"),
        "(define-hazard (earthquake pga) (pixelwise (pga) pga))",
    )?;
    fs::write(
        user.join("flood.scm"),
        "(define-hazard (flood depth) (pixelwise (depth) depth))",
    )?;
    let list = geoai(&directory, &["list", "--hazards", "flood.scm"])?;
    let line = |name: &str| {
        list.lines()
            .find(|line| line.starts_with(name))
            .unwrap_or_default()
    };
    assert!(
        line("earthquake ").ends_with("geoai/hazards/earthquake.scm"),
        "{list}"
    );
    assert!(line("flood ").ends_with(" flood.scm"), "{list}");
    Ok(())
}
