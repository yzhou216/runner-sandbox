// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

//! Greeting of the name in the first argument, or of the world

use std::env;

#[cfg(test)]
mod tests;

fn greeting(name: Option<&str>) -> String {
    format!("Hello, {}!", name.unwrap_or("world"))
}

fn main() {
    println!("{}", greeting(env::args().nth(1).as_deref()));
}
