// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::{any, mem};

use anyhow::{Context, Result};
use num_traits::FromPrimitive;
use rayon::prelude::*;

use super::Raster;
use crate::{
    geo::{Crs, Grid, Layer},
    memory::Budget,
};

impl<T: Copy + PartialEq + Into<f64> + Send + Sync> Layer for Raster<T> {
    fn sample(&self, x: f64, y: f64) -> Option<f64> {
        self.get(x, y).map(Into::into)
    }

    fn crs(&self) -> Option<Crs> {
        self.grid.crs()
    }
}

impl<T: Copy + PartialEq + Into<f64> + Send + Sync + FromPrimitive> Raster<T> {
    /// Sample `layer` at the center of every pixel of `grid` in parallel.
    ///
    /// Values are converted to `T`, losing their fractional part if `T` is an
    /// integer type, and `nodata` is written where `layer` has no data or a
    /// value that is not a finite number.  A value outside the range of `T` is
    /// an error, as is a missing value without `nodata`, and whatever error
    /// [`Layer::check`] reports after sampling.  So is a result larger than
    /// the memory [`Budget`], a [`MemoryLimit`](crate::memory::MemoryLimit)
    /// returned before anything is allocated or sampled.
    pub fn from_layer(grid: Grid, layer: &dyn Layer, nodata: Option<T>) -> Result<Self> {
        let bytes = (grid.len() as u64).saturating_mul(mem::size_of::<T>() as u64);
        Budget::current()?.ensure_fits(bytes, "the result")?;
        let zero = T::from_u8(0).context("the sample type cannot hold 0")?;
        let mut data = vec![zero; grid.len()];
        sample_rows(&grid, layer, nodata, 0, &mut data)?;
        Ok(Self { grid, data, nodata })
    }
}

/// Sample `layer` at the center of every pixel of the whole rows of `grid`
/// that `samples` holds, starting at row `first`, in parallel, as
/// [`Raster::from_layer`] does, failing with whatever error
/// [`Layer::check`] then reports, or else with the error of the first pixel
/// in row order that fails.
pub(crate) fn sample_rows<T>(
    grid: &Grid,
    layer: &dyn Layer,
    nodata: Option<T>,
    first: usize,
    samples: &mut [T],
) -> Result<()>
where
    T: Copy + Into<f64> + Send + Sync + FromPrimitive,
{
    let width = (grid.width() as usize).max(1);
    let first_error = samples
        .par_chunks_mut(width)
        .enumerate()
        .find_map_first(|(row, samples)| {
            let start = (first + row) * width;
            samples
                .iter_mut()
                .zip(start..)
                .try_for_each(|(sample, index)| {
                    let (x, y) = grid.pixel_center(index);
                    *sample = to_sample(layer.sample(x, y), nodata)
                        .with_context(|| format!("at ({x}, {y})"))?;
                    anyhow::Ok(())
                })
                .err()
        });
    // A value the layer failed to give is the first error
    layer.check()?;
    first_error.map_or(Ok(()), Err)
}

/// Bytes of a band at most, whatever the budget.  Larger bands compute no
/// faster: a national layer is written as fast in bands of 64 MB as of
/// 5.7 GB.  Its statistics, of 8-byte values, take a tenth longer in bands
/// of 1 GB than of 5.7 GB, as more of a band's threads sample the same
/// tiles, and half as long again in bands of 64 MB.
const BAND_BYTES: u64 = 1 << 30;

/// Rows of `grid` whose samples of `sample_size` bytes fit in the quarter of
/// `budget` for them, and in [`BAND_BYTES`], but at least one, which must fit
/// in the budget.
pub(crate) fn band_rows(grid: &Grid, sample_size: usize, budget: &Budget) -> Result<usize> {
    let row_bytes = u64::from(grid.width()) * sample_size as u64;
    budget.ensure_fits(row_bytes, "a row of the result")?;
    Ok(
        usize::try_from((budget.bytes / 4).min(BAND_BYTES) / row_bytes.max(1))
            .unwrap_or(usize::MAX)
            .max(1),
    )
}

/// `value` as a sample, or `nodata` if it is missing or not a finite number.
fn to_sample<T: Copy + Into<f64> + FromPrimitive>(
    value: Option<f64>,
    nodata: Option<T>,
) -> Result<T> {
    match value.filter(|value| value.is_finite()) {
        Some(value) => T::from_f64(value)
            // Conversion to f32 overflows to infinity instead of failing
            .filter(|&sample| Into::<f64>::into(sample).is_finite())
            .with_context(|| format!("{value} does not fit in {}", any::type_name::<T>())),
        None => nodata.context(
            "missing value, and no nodata to write instead: give a nodata value, such as NaN for f32 or 255 for u8",
        ),
    }
}

#[cfg(test)]
mod tests {
    use anyhow::Result;

    use super::*;

    /// Layer of a function of the coordinates.
    struct Function(fn(f64, f64) -> Option<f64>);

    impl Layer for Function {
        fn sample(&self, x: f64, y: f64) -> Option<f64> {
            (self.0)(x, y)
        }
    }

    #[test]
    fn bands_fill_a_quarter_of_the_budget_up_to_a_limit() -> Result<()> {
        let grid = Grid::new(100, 300);
        assert_eq!(band_rows(&grid, 4, &Budget::of(8000))?, 5);
        let wide = Grid::new(1 << 20, 3000);
        assert_eq!(band_rows(&wide, 4, &Budget::of(u64::MAX))?, 256);
        assert_eq!(band_rows(&grid, 4, &Budget::of(400))?, 1);
        assert_eq!(band_rows(&Grid::new(0, 3), 4, &Budget::of(20))?, 5);
        let error = band_rows(&grid, 4, &Budget::of(399)).unwrap_err();
        assert!(
            error
                .to_string()
                .starts_with("a row of the result needs 400 bytes")
        );
        Ok(())
    }

    /// Rows sampled in bands give the rows of the whole raster.
    #[test]
    fn rows_sample_as_the_raster() -> Result<()> {
        let grid = Grid::new(7, 5).with_origin(-3.0, 2.0);
        let layer = Function(|x, y| (x != -y).then_some(x * 100.0 + y));
        let whole = Raster::<f32>::from_layer(grid, &layer, Some(-1.0))?;
        assert!(whole.data().contains(&-1.0));
        let mut band = vec![0.0; 2 * 7];
        sample_rows(&grid, &layer, Some(-1.0), 3, &mut band)?;
        assert_eq!(band, whole.data()[3 * 7..]);
        Ok(())
    }

    #[test]
    fn empty_grids_give_empty_rasters() -> Result<()> {
        for grid in [Grid::new(0, 3), Grid::new(3, 0)] {
            let raster = Raster::<u8>::from_layer(grid, &Function(|_, _| None), None)?;
            assert!(raster.data().is_empty());
        }
        Ok(())
    }

    /// Errors name the pixel at which they occur.
    #[test]
    fn errors_name_their_pixel() {
        let error = Raster::<u8>::from_layer(
            Grid::new(2, 3).with_origin(0.0, 0.0),
            &Function(|x, y| Some(if y < -2.0 && x > 1.0 { 300.0 } else { 1.0 })),
            None,
        )
        .unwrap_err();
        assert_eq!(
            format!("{error:#}"),
            "at (1.5, -2.5): 300 does not fit in u8"
        );
    }
}
