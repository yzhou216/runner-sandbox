// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::mem;

use anyhow::Result;

use super::{Raster, band_rows, sample_rows};
use crate::{
    geo::{Grid, Layer},
    memory::Budget,
};

#[derive(Clone, Copy, Debug)]
pub struct Stats {
    pub count: usize,
    pub min: f64,
    pub max: f64,
    pub mean: f64,
}

impl Stats {
    /// Statistics over the valid samples of `layer` at the center of every
    /// pixel of `grid`, or `None` if there are none, as those of the raster
    /// computed from them, but computed a band of rows at a time within
    /// `budget`, so that `grid` may be of any size.
    pub fn of_layer(grid: &Grid, layer: &dyn Layer, budget: &Budget) -> Result<Option<Self>> {
        let (width, height) = (grid.width() as usize, grid.height() as usize);
        let rows = band_rows(grid, mem::size_of::<f64>(), budget)?;
        let (mut band, mut sums) = (Vec::new(), Sums::new());
        for first in (0..height).step_by(rows) {
            band.clear();
            band.resize(rows.min(height - first) * width, f64::NAN);
            // Missing values, which no valid sample is, become NaN
            sample_rows(grid, layer, Some(f64::NAN), first, &mut band)?;
            // In order, so the sum is that of the raster, whatever the bands
            band.iter().for_each(|&value| sums.add(value));
        }
        Ok(sums.stats())
    }
}

impl<T: Copy + PartialEq + Into<f64>> Raster<T> {
    /// Statistics over the valid samples, or `None` if there are none.
    pub fn stats(&self) -> Option<Stats> {
        let mut sums = Sums::new();
        self.valid_values().for_each(|value| sums.add(value.into()));
        sums.stats()
    }
}

/// Count, least and greatest, and sum of the finite values added so far, in
/// the order they were added.
struct Sums {
    count: usize,
    min: f64,
    max: f64,
    sum: f64,
}

impl Sums {
    fn new() -> Self {
        Self {
            count: 0,
            min: f64::INFINITY,
            max: f64::NEG_INFINITY,
            sum: 0.0,
        }
    }

    /// Add `value`, unless it is not a finite number.
    fn add(&mut self, value: f64) {
        if value.is_finite() {
            self.count += 1;
            self.min = self.min.min(value);
            self.max = self.max.max(value);
            self.sum += value;
        }
    }

    fn stats(&self) -> Option<Stats> {
        (self.count > 0).then(|| Stats {
            count: self.count,
            min: self.min,
            max: self.max,
            mean: self.sum / self.count as f64,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Layer of values whose sum depends on the order they are added in.
    struct Function;

    impl Layer for Function {
        fn sample(&self, x: f64, y: f64) -> Option<f64> {
            (x != -y).then_some(x * 0.1 + y * 1e-7)
        }
    }

    /// Statistics in bands, here of 3 rows, are those of the raster.
    #[test]
    fn bands_give_the_statistics_of_the_raster() -> Result<()> {
        let grid = Grid::new(37, 23).with_origin(-3.0, 2.0);
        let expected = Raster::<f64>::from_layer(grid, &Function, Some(f64::NAN))?
            .stats()
            .unwrap();
        let stats = Stats::of_layer(&grid, &Function, &Budget::of(2 * 3 * 37 * 8))?.unwrap();
        assert_eq!(
            (stats.count, stats.min, stats.max, stats.mean),
            (expected.count, expected.min, expected.max, expected.mean)
        );
        Ok(())
    }
}
