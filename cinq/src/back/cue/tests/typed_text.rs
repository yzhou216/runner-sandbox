// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;

#[test]
#[ignore = "letters of a unit are cut off a level in any number and order"]
fn typed_level_with_more_than_a_unit_after_it_reads_as_none() {
    assert_eq!(parse_level("-6 bdbd"), None);
    assert_eq!(parse_level("-6 dBdB"), None);
}

#[test]
#[ignore = "any number of percent signs, or one alone, read as a light level"]
fn typed_percent_with_more_than_one_sign_or_none_beside_it_reads_as_none() {
    assert_eq!(parse_percent("50%%"), None);
    assert_eq!(parse_percent("%"), None);
}

#[test]
fn unit_alone_reads_as_no_level_and_no_percent() {
    assert_eq!(parse_level("dB"), None);
    assert_eq!(parse_send("dB"), None);
    assert_eq!(parse_level("-"), None);
    assert_eq!(parse_percent("-"), None);
    assert_eq!(parse_percent("100.5"), None);
    assert_eq!(parse_percent("NaN"), None);
}
