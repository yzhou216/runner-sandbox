// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Guides to geoai, compiled into it so that every front end can print them
//! offline, matching the installed version.
//!
//! A guide explains what the documentation of a single item cannot, such as
//! how the parts of a pipeline fit together.  Each is a Markdown file of
//! `doc/guides/`, or `doc/` for the glossary, in the source tree; its
//! licensing comment is left out when read.

/// Names and Markdown sources of the guides, in reading order.
const GUIDES: [(&str, &str); 11] = [
    ("overview", include_str!("../doc/guides/overview.md")),
    ("inputs", include_str!("../doc/guides/inputs.md")),
    ("grids", include_str!("../doc/guides/grids.md")),
    ("expressions", include_str!("../doc/guides/expressions.md")),
    ("hazards", include_str!("../doc/guides/hazards.md")),
    (
        "defining-hazards",
        include_str!("../doc/guides/defining-hazards.md"),
    ),
    ("results", include_str!("../doc/guides/results.md")),
    ("interop", include_str!("../doc/guides/interop.md")),
    ("recipes", include_str!("../doc/guides/recipes.md")),
    (
        "troubleshooting",
        include_str!("../doc/guides/troubleshooting.md"),
    ),
    ("glossary", include_str!("../doc/glossary.md")),
];

/// Names of the guides, in reading order.
pub fn names() -> impl Iterator<Item = &'static str> {
    GUIDES.iter().map(|(name, _)| *name)
}

/// Text of the guide called `name`, without its licensing comment.
pub fn get(name: &str) -> Option<&'static str> {
    GUIDES
        .iter()
        .find(|(each, _)| *each == name)
        .map(|(_, source)| without_header(source))
}

/// Title of a guide and the first sentence after it, which says what the
/// guide covers.
pub fn summary(text: &str) -> (&str, String) {
    let mut lines = text.lines().map(str::trim);
    let title = lines
        .by_ref()
        .find_map(|line| line.strip_prefix("# "))
        .unwrap_or_default();
    let paragraph = lines
        .skip_while(|line| line.is_empty())
        .take_while(|line| !line.is_empty())
        .collect::<Vec<_>>()
        .join(" ");
    let sentence = match paragraph.find(". ") {
        Some(end) => &paragraph[..=end],
        None => &paragraph,
    };
    (title, sentence.to_owned())
}

/// `source` without the licensing comment that opens it, if any.
fn without_header(source: &str) -> &str {
    source
        .strip_prefix("<!--")
        .and_then(|rest| rest.split_once("-->"))
        .map_or(source, |(_, rest)| rest.trim_start())
}

#[cfg(test)]
mod tests {
    use super::{get, names, summary};

    #[test]
    fn every_guide_has_a_title_and_no_licensing_comment() {
        for name in names() {
            let text = get(name).unwrap();
            assert!(
                text.starts_with("# "),
                "{name} does not start with its title"
            );
            assert!(!text.contains("SPDX"), "{name} keeps its licensing comment");
            assert!(!summary(text).1.is_empty(), "{name} has no summary");
        }
    }

    #[test]
    fn unknown_guides_are_none() {
        assert_eq!(get("no such guide"), None);
    }

    #[test]
    fn the_summary_is_the_first_sentence_after_the_title() {
        let text = "# Inputs\n\nChecking files.  Not this one.\n\nNor this.\n";
        assert_eq!(summary(text), ("Inputs", "Checking files.".to_owned()));
    }
}
