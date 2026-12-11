// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Layer of the zone, such as a province, that contains each point.

use std::{
    cell::RefCell,
    collections::{BTreeSet, HashMap},
    sync::atomic::{AtomicUsize, Ordering},
};

use anyhow::{Result, ensure};

use super::{Crs, Layer};

/// Layer whose value at a point is the number of the zone containing it,
/// from 1, and which is missing outside every zone.
///
/// Each zone is a set of rings, its outer boundaries and holes alike: a
/// point is in the zone if a ray from it crosses its rings an odd number of
/// times.  Where zones overlap, the lowest number wins.
///
/// Sampling a row of a grid finds where the row crosses the rings once,
/// then each pixel of the row with a binary search, so a zone layer is
/// sampled about as fast as a file however detailed its rings are.
pub struct Zones {
    /// Identifies the rows that each thread keeps of this layer
    id: usize,
    crs: Option<Crs>,
    edges: Vec<Edge>,
    /// Edges that reach into each horizontal strip, from the south
    strips: Vec<Vec<u32>>,
    south: f64,
    strip_height: f64,
}

/// Side of a ring, from its southern end at `y0` to its northern end at `y1`.
struct Edge {
    y0: f64,
    y1: f64,
    x0: f64,
    /// Change of x per unit of y
    slope: f64,
    zone: u32,
}

/// Where a row crosses into each zone: the x at which each stretch of the
/// row starts, and the zone of the stretch, 0 for none.
type Row = Vec<(f64, u32)>;

static NEXT_ID: AtomicUsize = AtomicUsize::new(0);

thread_local! {
    /// Last row each thread sampled of each zone layer, by its y
    static ROWS: RefCell<HashMap<usize, (f64, Row)>> = RefCell::new(HashMap::new());
}

impl Zones {
    /// Zones whose rings are `zones[k]` for zone `k + 1`, each ring a list
    /// of vertices in `crs`, closed or not.
    pub fn new(zones: &[Vec<Vec<(f64, f64)>>], crs: Option<Crs>) -> Result<Self> {
        ensure!(zones.len() < u32::MAX as usize, "too many zones");
        let mut edges = Vec::new();
        for (zone, rings) in (1..).zip(zones) {
            for ring in rings {
                ensure!(
                    ring.iter().all(|(x, y)| x.is_finite() && y.is_finite()),
                    "zone {zone} has a vertex that is not a finite number"
                );
                let closing = ring.last().copied().zip(ring.first().copied());
                let sides = ring.windows(2).map(|pair| (pair[0], pair[1]));
                for (a, b) in sides.chain(closing) {
                    if a.1 != b.1 {
                        let ((x0, y0), (x1, y1)) = if a.1 < b.1 { (a, b) } else { (b, a) };
                        let slope = (x1 - x0) / (y1 - y0);
                        edges.push(Edge {
                            y0,
                            y1,
                            x0,
                            slope,
                            zone,
                        });
                    }
                }
            }
        }
        let south = edges.iter().map(|e| e.y0).fold(f64::INFINITY, f64::min);
        let north = edges.iter().map(|e| e.y1).fold(f64::NEG_INFINITY, f64::max);
        let count = (edges.len() / 4).clamp(1, 1 << 16);
        let strip_height = if edges.is_empty() {
            1.0
        } else {
            (north - south) / count as f64
        };
        let mut strips = vec![Vec::new(); count];
        for (index, edge) in edges.iter().enumerate() {
            let first = strip_of(edge.y0, south, strip_height, count);
            let last = strip_of(edge.y1, south, strip_height, count);
            for strip in &mut strips[first..=last] {
                strip.push(index as u32);
            }
        }
        Ok(Self {
            id: NEXT_ID.fetch_add(1, Ordering::Relaxed),
            crs,
            edges,
            strips,
            south,
            strip_height,
        })
    }

    /// Fill `row` with the stretches of the row at `y`.
    fn find_row(&self, y: f64, row: &mut Row) {
        row.clear();
        row.push((f64::NEG_INFINITY, 0));
        let strip = (y - self.south) / self.strip_height;
        if !(0.0..self.strips.len() as f64).contains(&strip) {
            return;
        }
        let mut crossings: Vec<(f64, u32)> = self.strips[strip as usize]
            .iter()
            .map(|&index| &self.edges[index as usize])
            .filter(|edge| edge.y0 <= y && y < edge.y1)
            .map(|edge| (edge.x0 + (y - edge.y0) * edge.slope, edge.zone))
            .collect();
        crossings.sort_by(|a, b| a.0.total_cmp(&b.0));
        let mut inside = BTreeSet::new();
        for (x, zone) in crossings {
            if !inside.remove(&zone) {
                inside.insert(zone);
            }
            let current = inside.first().copied().unwrap_or(0);
            match row.last_mut() {
                Some(last) if last.0 == x => last.1 = current,
                Some(last) if last.1 == current => {}
                _ => row.push((x, current)),
            }
        }
    }
}

/// Strip of `count`, each `height` tall from `south`, holding `y`.
fn strip_of(y: f64, south: f64, height: f64, count: usize) -> usize {
    (((y - south) / height) as usize).min(count - 1)
}

impl Layer for Zones {
    fn sample(&self, x: f64, y: f64) -> Option<f64> {
        if !(x.is_finite() && y.is_finite()) {
            return None;
        }
        ROWS.with(|rows| {
            let mut rows = rows.borrow_mut();
            if rows.len() > 64 && !rows.contains_key(&self.id) {
                // Rows of layers dropped since
                rows.clear();
            }
            let (row_y, row) = rows
                .entry(self.id)
                .or_insert_with(|| (f64::NAN, Vec::new()));
            if *row_y != y {
                self.find_row(y, row);
                *row_y = y;
            }
            let stretch = row.partition_point(|(start, _)| *start <= x) - 1;
            let zone = row[stretch].1;
            (zone > 0).then_some(f64::from(zone))
        })
    }

    fn crs(&self) -> Option<Crs> {
        self.crs
    }
}

#[cfg(test)]
mod tests {
    use super::{Layer, Zones};

    fn square(west: f64, south: f64, side: f64) -> Vec<(f64, f64)> {
        vec![
            (west, south),
            (west + side, south),
            (west + side, south + side),
            (west, south + side),
        ]
    }

    #[test]
    fn points_take_the_number_of_their_zone() {
        // Zone 1 is a square with a hole; zone 2 has two parts
        let zones = vec![
            vec![square(0.0, 0.0, 10.0), square(4.0, 4.0, 2.0)],
            vec![square(20.0, 0.0, 5.0), square(30.0, 0.0, 5.0)],
        ];
        let layer = Zones::new(&zones, None).unwrap();
        assert_eq!(layer.sample(1.0, 1.0), Some(1.0));
        assert_eq!(layer.sample(5.0, 5.0), None, "in the hole");
        assert_eq!(layer.sample(22.0, 2.5), Some(2.0));
        assert_eq!(layer.sample(31.0, 2.5), Some(2.0));
        assert_eq!(layer.sample(27.0, 2.5), None, "between the parts");
        assert_eq!(layer.sample(-1.0, 5.0), None);
        assert_eq!(layer.sample(5.0, 11.0), None);
    }

    #[test]
    fn rings_may_be_closed_or_not_and_in_either_direction() {
        let mut closed = square(0.0, 0.0, 2.0);
        closed.push(closed[0]);
        let mut reversed = square(5.0, 0.0, 2.0);
        reversed.reverse();
        let layer = Zones::new(&[vec![closed], vec![reversed]], None).unwrap();
        assert_eq!(layer.sample(1.0, 1.0), Some(1.0));
        assert_eq!(layer.sample(6.0, 1.0), Some(2.0));
    }

    #[test]
    fn slanted_sides_are_followed() {
        let triangle = vec![(0.0, 0.0), (10.0, 0.0), (0.0, 10.0)];
        let layer = Zones::new(&[vec![triangle]], None).unwrap();
        assert_eq!(layer.sample(4.9, 5.0), Some(1.0));
        assert_eq!(layer.sample(5.1, 5.0), None);
    }

    #[test]
    fn overlaps_go_to_the_lowest_number() {
        let zones = vec![vec![square(0.0, 0.0, 4.0)], vec![square(2.0, 0.0, 4.0)]];
        let layer = Zones::new(&zones, None).unwrap();
        assert_eq!(layer.sample(3.0, 1.0), Some(1.0));
        assert_eq!(layer.sample(5.0, 1.0), Some(2.0));
    }

    #[test]
    fn a_detailed_ring_matches_its_shape() {
        // A circle of radius 100 with 10,000 vertices, sampled on a grid
        let circle: Vec<_> = (0..10_000)
            .map(|i| f64::from(i) * std::f64::consts::TAU / 10_000.0)
            .map(|angle| (100.0 * angle.cos(), 100.0 * angle.sin()))
            .collect();
        let layer = Zones::new(&[vec![circle]], None).unwrap();
        for row in -110..110 {
            for column in -110..110 {
                let (x, y) = (f64::from(column) + 0.5, f64::from(row) + 0.5);
                let distance = x.hypot(y);
                if (distance - 100.0).abs() > 0.1 {
                    let expected = (distance < 100.0).then_some(1.0);
                    assert_eq!(layer.sample(x, y), expected, "at ({x}, {y})");
                }
            }
        }
    }

    #[test]
    fn no_zones_are_missing_everywhere() {
        let layer = Zones::new(&[], None).unwrap();
        assert_eq!(layer.sample(0.0, 0.0), None);
    }

    #[test]
    fn vertices_must_be_finite() {
        let ring = vec![(0.0, 0.0), (f64::NAN, 1.0), (1.0, 1.0)];
        assert!(Zones::new(&[vec![ring]], None).is_err());
    }
}
