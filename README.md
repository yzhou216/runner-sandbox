<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-1: level-up line carry-over

`milestone-1/` is a `git archive` of the block-dropping game's `hold-v2`
branch, commit `3da7c07cb46c0f2c461b101f4c8ce20cd0c1d596`, with `update_score` changed to subtract the
lines needed for a level up instead of resetting the count to zero, as
requested in review.  It keeps the license of its project.

The `checks` job runs the course CI's commands on `ubuntu-24.04`:
`cargo fmt --check`,
`cargo clippy --no-default-features --features ci -- -D warnings`, and
`cargo nextest run --no-default-features --features ci --retries 2`.
