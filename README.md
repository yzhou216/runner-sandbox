<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: multi-client server tests, mutations that they catch, and a tick wrap regression test

`milestone-2/` is a `git archive` of the block-dropping game's milestone 2 at
local branch `cleanup/server-tests` (on `server` 87f4def), with
`client/src/board.rs` from the `client` branch (37701cb) so that client clippy
checks the real client.  It keeps the license of its project.  The new tests
are in `milestone-2/server/src/tests/multi_client.rs`: one server app and
several client apps, each client on its own pair of crossbeam channels, with a
distinct `PeerAddr` per server-side link so that each client has its own
`RemoteId`.  All jobs run on `ubuntu-24.04`.

## Checks

The `checks` job runs `cargo fmt --check`, `cargo clippy -- -D warnings` in
`server/` and `client/`, clippy with `--tests --features test` (no warnings
may point at `multi_client.rs`), all server tests except the tick wrap test,
the tick wrap test (which must fail on this server), and the eight other new
tests five more times.

## Experiments

The `experiments` job applies each patch in `multi-client-tests/` to the
snapshot, runs the server tests with `experiment.sh`, and resets the snapshot.

| Patch | Failing tests |
| --- | --- |
| `replicate-to-all.patch` (`NetworkTarget::All` in `replicate_to`) | `each_client_gets_its_own_game` (client 0 sees `[3, 3, 3, 0, 0]` states, active, next, hold, blocks), `inputs_move_only_their_clients_piece`, `line_clear_scores_only_for_its_client` |
| `keep-owned-entities.patch` (no `despawn_owned_entities` observer) | `leaving_client_takes_only_its_own_entities`, `only_the_stale_client_is_disconnected`, `game_over_ends_only_its_clients_game`, `end_game_input_ends_only_the_senders_game` |
| `input-to-first-piece.patch` (`handle_user_input` moves the first active piece) | `inputs_move_only_their_clients_piece`, `each_client_draws_from_its_own_bag` |
| `heartbeat-real-time.patch` (`Time<Real>` instead of `current_time` in `handle_heartbeat` and `disconnect_unresponsive_clients`) | none: all 20 tests pass, and the tick wrap test passes 3 more times |
| `first-commit.patch` (the first commit's file, without the tick wrap test) | none: no clippy warnings in `multi_client.rs`, all 19 tests pass |

The provided tests pass under every mutation.

## Tick wrap

On the unfixed server, `server_survives_tick_wrap` panics with `overflow when
subtracting durations` in `disconnect_unresponsive_clients` once lightyear's
16-bit tick wraps after 65536 fixed steps (1024 s at 64 Hz): the last heartbeat
time is from before the wrap and the current time from after it.  The test
runs 250 ms frames, 16 fixed steps each, and takes 0.3 to 0.5 s.

## Runs

- 48678222315 (snapshot c61d77e): both jobs pass, all expectations met.
- 48681604805 (snapshot 16fcd3a, final): both jobs pass, all expectations met;
  every new test takes under 0.1 s except the tick wrap test (0.31 to 0.35 s).
