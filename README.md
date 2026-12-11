<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: multi-client server tests, mutations that they catch, and two regression tests

`milestone-2/` is a `git archive` of the block-dropping game's milestone 2 at
local branch `cleanup/server-tests` 57b15e6 (on `server` 87f4def), with
`client/src/board.rs` from the `client` branch (37701cb) so that client clippy
checks the real client.  `milestone-2-cleanup/` is `cleanup/server` at 2ab15e2
with 57b15e6 applied and the same client overlay.  Both keep the license of
their project.  The new tests are in
`milestone-2/server/src/tests/multi_client.rs`: one server app and several
client apps, each client on its own pair of crossbeam channels, with a
distinct `PeerAddr` per server-side link so that each client has its own
`RemoteId`.  All jobs run on `ubuntu-24.04`.

## Checks

The `checks` job runs `cargo fmt --check`, `cargo clippy -- -D warnings` in
`server/` and `client/`, clippy with `--tests --features test` (no warnings
may point at `multi_client.rs`), all server tests except the two regression
tests, each regression test on its own (both must fail on this server), and
the eight other new tests three more times.

The `cleanup` job replaces the snapshot with `milestone-2-cleanup/`, keeping
the build cache, and runs the same fmt and clippy checks, every server test
(all 21 must pass), the ten new tests three more times, and the hold and end
game test with `--no-capture` to print the observer order of each case.

## Experiments

Runs 48678222315 and 48681604805 had an `experiments` job that applied each
patch in `multi-client-tests/` to the snapshot, ran the server tests with
`experiment.sh`, and reset the snapshot.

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

## Hold and end game

`hold_with_end_game_ends_only_the_senders_game` sends `[Hold, EndGame]` in one
message from one of two clients, once without and once with a held piece, and
checks that the server does not panic, that no entity keeps a `ControlledBy`
whose owner is gone, that none of the sender's entities survive, and that the
other client keeps playing.  The input observers run in the hash order of
their entity IDs, so the test builds the server 16 times, each time after
spawning 0 to 15 empty entities, reads the actual order of `game_over_on_esc`
and `swap_hold` from the observer map, and asserts that both orders occur.
Shifts 0 and 4 to 8 and 12 to 15 run `game_over_on_esc` first; shifts 1 to 3
and 9 to 11 run `swap_hold` first.

On `server`, the first case (shift 0, esc first, no held piece) panics in
`swap_hold`'s queued `insert::<Tetromino>`: `Entity despawned: The entity with
ID 108v0 is invalid`.  On `cleanup/server` 2ab15e2 all 32 cases pass, and the
test takes 0.22 to 0.29 s.

## Runs

- 48678222315 (snapshot c61d77e): both jobs pass, all expectations met.
- 48681604805 (snapshot 16fcd3a): both jobs pass, all expectations met;
  every new test takes under 0.1 s except the tick wrap test (0.31 to 0.35 s).
- 48759883874 (snapshot 57b15e6, and cleanup/server 2ab15e2 with it): both
  jobs pass, all expectations met; on `server` 19 tests pass and both
  regression tests fail, and on `cleanup/server` all 21 tests pass, then the
  ten new tests pass three more times.
