// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! The memory that geoai may use, and a check that what it is about to
//! allocate fits in it.
//!
//! Before an allocation proportional to the size of a raster, geoai checks
//! that it fits in the [`Budget`], and otherwise fails with a [`MemoryLimit`]
//! instead of exhausting the computer's memory.  Of the budget, up to half is
//! for the tiles that large files decode as they are read, as many as
//! computations sweeping their rows use again, an eighth for the tiles that
//! threads keep beside them, a quarter, but at most 1 GiB, for the rows that
//! a computation holds at once, and the rest for everything else.  The tiles
//! and rows take no more than they need, so a computation that the budget
//! would allow more memory uses no more of it.

use std::{env, error, fmt};

use anyhow::{Context, Result, bail, ensure};
use sysinfo::{MemoryRefreshKind, System};

/// Environment variable that sets the budget, as a size such as `16GB`.
const VARIABLE: &str = "GEOAI_MAX_MEMORY";

/// Least budget, so that small rasters compute when little memory is free.
const MINIMUM: u64 = 64 << 20;

/// Bytes of memory that geoai may use, and where that number comes from.
#[derive(Clone, Debug)]
pub struct Budget {
    pub bytes: u64,
    origin: String,
}

impl Budget {
    /// `GEOAI_MAX_MEMORY` if it is set, as a number of bytes optionally
    /// followed by a unit (kB, MB, GB, TB, KiB, MiB, GiB, TiB), and otherwise
    /// half the memory available now, but at least 64 MiB.
    pub fn current() -> Result<Self> {
        match env::var(VARIABLE) {
            Ok(value) => {
                let bytes = parse_size(&value).with_context(|| {
                    format!("{VARIABLE} is {value:?}, not a size such as 500MB or 16GB")
                })?;
                Ok(Self {
                    bytes,
                    origin: format!("{VARIABLE}={}", value.trim()),
                })
            }
            Err(env::VarError::NotPresent) => Ok(Self {
                bytes: (available()? / 2).max(MINIMUM),
                origin: format!("half the available memory; set {VARIABLE} to change it"),
            }),
            Err(error) => bail!("{VARIABLE}: {error}"),
        }
    }

    /// Budget of `bytes`, for tests.
    #[cfg(test)]
    pub fn of(bytes: u64) -> Self {
        Self {
            bytes,
            origin: format!("{VARIABLE}={bytes}"),
        }
    }

    /// Ensure that `bytes` for `what`, such as "the result", fit in the
    /// budget, or fail before they are allocated.
    pub fn ensure_fits(&self, bytes: u64, what: &str) -> Result<(), MemoryLimit> {
        if bytes <= self.bytes {
            return Ok(());
        }
        Err(MemoryLimit(format!(
            "{what} needs {}, but geoai may use about {} ({})",
            Size(bytes),
            Size(self.bytes),
            self.origin
        )))
    }
}

/// Ensure that `bytes` for `what` fit in the current [`Budget`].
pub fn ensure_fits(bytes: u64, what: &str) -> Result<()> {
    Ok(Budget::current()?.ensure_fits(bytes, what)?)
}

/// Error of an allocation that would exceed the [`Budget`], returned before
/// it is made.  It can be found among the causes of an [`anyhow::Error`].
#[derive(Debug)]
pub struct MemoryLimit(String);

impl fmt::Display for MemoryLimit {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str(&self.0)
    }
}

impl error::Error for MemoryLimit {}

/// Bytes of memory available now, within the limit of the process's cgroup
/// on Linux.
fn available() -> Result<u64> {
    let mut system = System::new()
        .with_context(|| format!("cannot measure the available memory; set {VARIABLE} instead"))?;
    system.refresh_memory_specifics(MemoryRefreshKind::nothing().with_ram());
    let available = system.available_memory();
    Ok(system
        .cgroup_limits()
        .map_or(available, |limits| available.min(limits.free_memory)))
}

/// Bytes that `text` gives as a number, optionally followed by a unit.
fn parse_size(text: &str) -> Result<u64> {
    let text = text.trim();
    let split = text
        .find(|character: char| !(character.is_ascii_digit() || character == '.'))
        .unwrap_or(text.len());
    let (number, unit) = text.split_at(split);
    let scale: u64 = match unit.trim_start().to_ascii_lowercase().as_str() {
        "" | "b" => 1,
        "kb" => 1_000,
        "mb" => 1_000_000,
        "gb" => 1_000_000_000,
        "tb" => 1_000_000_000_000,
        "kib" => 1 << 10,
        "mib" => 1 << 20,
        "gib" => 1 << 30,
        "tib" => 1 << 40,
        _ => bail!("unknown unit {unit:?}"),
    };
    let number: f64 = number
        .parse()
        .with_context(|| format!("invalid number {number:?}"))?;
    let bytes = (number * scale as f64).round();
    ensure!(bytes < 2f64.powi(64), "size is too large");
    Ok(bytes as u64)
}

/// Bytes in decimal units, such as `37.4 GB`.
struct Size(u64);

impl fmt::Display for Size {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let mut value = self.0 as f64;
        if value < 1000.0 {
            return write!(formatter, "{} bytes", self.0);
        }
        for unit in ["kB", "MB", "GB", "TB"] {
            value /= 1000.0;
            if value < 999.95 {
                return write!(formatter, "{value:.1} {unit}");
            }
        }
        write!(formatter, "{:.1} PB", value / 1000.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sizes_parse_in_decimal_and_binary_units() {
        for (text, bytes) in [
            ("123", 123),
            (" 500 mb ", 500_000_000),
            ("16GB", 16_000_000_000),
            ("2GiB", 2 << 30),
            ("1.5GB", 1_500_000_000),
        ] {
            assert_eq!(parse_size(text).unwrap(), bytes, "{text}");
        }
        for text in ["", "GB", "16G", "-1GB", "1.2.3MB", "20000000TB"] {
            assert!(parse_size(text).is_err(), "{text}");
        }
    }

    #[test]
    fn what_does_not_fit_fails_with_both_sizes() {
        let budget = Budget::of(12_100_000_000);
        assert!(budget.ensure_fits(12_100_000_000, "the result").is_ok());
        assert_eq!(
            budget
                .ensure_fits(37_354_702_560, "the result")
                .unwrap_err()
                .to_string(),
            "the result needs 37.4 GB, but geoai may use about 12.1 GB \
             (GEOAI_MAX_MEMORY=12100000000)"
        );
    }

    #[test]
    fn sizes_print_in_decimal_units() {
        for (bytes, text) in [
            (999, "999 bytes"),
            (1000, "1.0 kB"),
            (999_960_000, "1.0 GB"),
        ] {
            assert_eq!(Size(bytes).to_string(), text);
        }
    }
}
