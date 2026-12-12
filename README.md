<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: regression suite of every game feature, baseline against candidate

`snapshots/` holds `git archive` copies of the block-dropping game's
milestone 2, which keep the license of their project:

- `baseline/`: the server and the WebAssembly client before the cleanup (the
  snapshot of `milestone-2/2026-12-10-server`).
- `candidate/`: `cleanup/server` at 0dec6a9 with `client/src/` from
  `cleanup/client` at 166bae3.  Both end in `protocol: receive inputs in
  order and once`, which makes the input channel `OrderedReliable` (see
  [One key applied twice](#one-key-applied-twice-baseline-and-candidate-until-0dec6a9)).
  Before it, `cleanup/server` is 879b444 without 48991f6 (`net: start the
  heartbeat clock when a client connects`; see
  [Clients disconnected during their first frame](#clients-disconnected-during-their-first-frame-candidate-until-e9daff1)).

`regression/` holds the scripts, and `.github/workflows/milestone-2-regression.yml`
(`milestone-2 regression`) runs them on every push, on `ubuntu-24.04`:

- `snapshots` lists the directories under `snapshots/`.  Every later job has
  one matrix entry per snapshot, so a new directory joins the next run.
- `build` compiles the server (dev profile) and the `wasm32-unknown-unknown`
  client with `CARGO_TARGET_DIR=$GITHUB_WORKSPACE/milestone-2/target`, runs
  `wasm-bindgen` 0.2.115, and uploads `build-<snapshot>`: the server binary,
  the snapshot's `server/config.json`, and `site/`.
- `checks` runs `cargo fmt --check`, `cargo clippy -- -D warnings` in
  `server/` and in `client/` (for wasm32), and
  `cargo nextest run --features test` in `server/`, which must run at least
  11 tests and pass all of them.
- `feature` runs one script per feature and snapshot (`fail-fast: false`) and
  uploads `<feature>-<snapshot>`: `checks.log`, `driver.log`, `result.json`,
  a screenshot of every checked step in `shots/`, the video
  `<feature>.mp4`, the server log, each browser's console, and `inputs.txt`.
- `summary` writes the pass/fail table, the known failures, the failed checks,
  and the keys received more than once to the run's summary page.

## How a feature script checks the game

`regression/m2.py` starts Xvfb without autorepeat (`-r`; Xvfb ignores
`xset r off`), the server with the `Deterministic` bag, `python3 -m
http.server` for `site/`, an `ffmpeg` recording at 15 frames per second, and
one Firefox window per client with a profile of its own.  Keys go to a window
through XTEST after a click and `xdotool windowfocus --sync`, since
`windowactivate` needs a window manager.

A model of the game (spawn, rotation, the bag, hard drop, hold with its kick,
line clears, score, levels) computes the expected state after every step.  The
script reads every board cell, and the Next and Hold windows, from a
screenshot by color, and waits until they match the model: locked cells
exactly, the active piece any number of rows below the model's, because the
model applies no gravity.  The Score and Level text and the Hard Drop text are
cropped and compared pixel by pixel with the crops in `regression/reference/`
(at most 6 pixels may differ by more than 96 levels; the closest pair of
different texts, 300 and 380, differs in 22).  The server log gives the
connections, the link lists the server logs every second, and its stale
disconnects; every browser console must be free of `panicked at` and
`RuntimeError`.  Timed checks have tolerances, and states that last less than
a second are read from a capture started before the keys.

The server also runs with `RUST_LOG=info,lightyear_transport::plugin=trace`.
Only the per-packet receive traces are kept (`server-recv.log`), and
`inputs.txt` matches the input messages the server received on channel 5, the
input channel, to the keys sent.  Lightyear numbers channels in the order they
are added: its own take 0 to 4, then `common/src/protocol.rs` adds the input
channel and the heartbeat channel, in both snapshots (`M2_INPUT_CHANNEL`
overrides 5).

A script sends a key 0.15 s after the server received the input message of
the key before it, so a second copy of a message, which comes within 55 ms,
is counted for the right key.  The traces count every copy, including resent
copies that the receiver drops, so when a key's message arrived more than
once, the script waits until the screen has not changed for 1 s and compares
it with the model after one and after two applications of the key.  A key
applied twice is undone where the model shows that keys exist to undo it
(Right for Left, Left for Right, three more Up or Space, z, x), and
`multi-client` applies it again on its model instead.  Otherwise a failed
check of a step whose keys, or those of the step before it, reached the
server more than once is listed as known, as a lightyear duplicate delivery,
and the script stops there; the job passes.

| Feature | Clients | What it asserts |
|---|---|---|
| `basic` | 1 | S rotates with Up and with Space, moves right into the wall, soft drops two rows and locks; Z moves left into the wall and soft drops six rows; four rotations bring L back to its spawn orientation; gravity takes 0.76 to 0.84 s per row (48 frames at 60 Hz); J spawns with T in the Next window. |
| `lines-score` | 1 | 28 pieces of `lines-score.plan` with hard drop on: board, Next, Score and Level after every piece, through a single, a double, a triple and a tetris (40, 140, 440, 1640 at level 1). |
| `level-up` | 1 | 28 planned pieces: the tenth line takes the level from 0 to 1 (score 380 to 420), a line at level 1 scores 80 (500); gravity is 0.76 to 0.84 s per row at level 0 and 0.677 to 0.757 s at level 1, and faster at level 1. |
| `hard-drop` | 1 | With hard drop off, Down right after a gravity step moves the piece one more row within 0.65 s of that step; z turns hard drop on and Down lands and locks S and Z within 2.5 s; z turns it off again; the Hard Drop text follows. |
| `hold` | 1 | The first hold stores S and takes Z from the Next window; swapping back; a swap onto a stack kicks the incoming piece up one row (read from a capture); holding J brings L back. |
| `game-over` | 1 | Pieces dropped at the spawn point end the game after drop 14 (score 40); the server drops the client's link, logs only empty link lists until the client reconnects, and the first list then holds only the new client; a fresh game starts; Escape ends a game the same way; no stale disconnect. |
| `multi-client-kill`, `multi-client-stop` | 3 | Three windows play their own games (soft drops, hard drops, holds), each checked against its own model; after three pieces each the middle browser gets SIGKILL or SIGSTOP; the server drops exactly the middle link within 30 s and logs one stale disconnect for it, and the other two play three more pieces each. |

Gravity runs in every game while `multi-client` serves the others, and a
piece nobody moves locks in the spawn columns; enough of them top the game
out, and the server then drops the link and the browser reconnects into a
fresh game.  Every round, the script therefore looks at every client and
serves the one with the least time to spare: its next plan entry if the
active piece can still fall far enough for every key with one row to spare,
the check that its last piece locked, or else a filler (three moves to the
side with more room) under the same condition.  Per client, the start of a
turn and a key until the server received it are estimated as a fifth more
than the slowest of the last five, starting from 1.5 s and 0.8 s.  A key must
also act on the piece at every height it may have reached as it does on the
model's piece.  A plan entry passed over for more than four pieces in a row
fails `<client>-piece-<n>-fits`.  A piece that gravity locks while the client
waits is added to the model.  With three browsers rendering in software, a
client draws 2 to 9 frames per second and sends the keys pressed in one frame
as one set, so the script sends a key only after the server received the one
before; a key the server did not receive within 5 s fails
`<client>-<step>-key-<k>-<key>`.

## Adding or refreshing the candidate

From a clone of this branch:

```
project=~/Documents/sd/milestone-2-yzhou216
git rm -rq snapshots/candidate   # when refreshing it
mkdir snapshots/candidate
git -C $project archive cleanup/server | tar -x -C snapshots/candidate
rm -r snapshots/candidate/client/src
git -C $project archive cleanup/client client/src | tar -x -C snapshots/candidate
git add -A snapshots/candidate
git commit -m "milestone-2: update the candidate snapshot"
git push
RUNNER_SANDBOX_REPO=yzhou216/runner-sandbox scripts/follow.sh
```

To run the same commit again, `gh run rerun <run> -R yzhou216/runner-sandbox`.
A rerun of the whole run replaces the artifacts of the earlier attempt, so
download them first.

## Runs

Feature results name the features that failed or stopped at a known failure;
a failing script stops at its first failed step.  "dup" marks a key whose
input message the server received twice (see Known failures), "stale" a
client the candidate disconnected during its first frame, and "suite" a fault
of the scripts, fixed in the next commit.  The candidate column names the
candidate's commit where it changed.

| Run | Commit | Baseline | Candidate |
|---|---|---|---|
| 48679622409 | 6e6cf34 | checks pass, 11 tests; 5 features pass; lines-score fails (dup Up, piece 19); multi-client-kill and -stop fail (suite: gravity locked pieces while other clients were served) | |
| 48718421563 | f96e78c | cancelled, superseded | |
| 48718441458 | 5bce1db | every feature fails at start (suite: Xvfb ignores `xset r off`) | |
| 48721326257 | 272b527 | all pass except game-over (suite: read the link lists before the reconnected client's first one) | |
| 48759142121 | 4c89701 | cancelled, superseded | |
| 48760693679 | 36a3a57 | all pass | 305f125: checks pass, 20 tests; lines-score, level-up, game-over fail (dup Left, Up, z); multi-client-kill fails (stale) |
| 48769563143 attempt 1 | 1c65d18 | all pass | 879b444: checks pass, 21 tests; lines-score and level-up fail (dup Up) |
| 48769563143 attempt 2 | 1c65d18 | multi-client-kill fails (dup); multi-client-stop fails (suite: two presses of Right in one client frame counted once) | multi-client-stop fails (suite: a client waited too long for turns and its stack reached the top) |
| 48807982483 attempt 1 | 3667c09 | all pass | game-over, level-up fail (dup Right, Left); multi-client-kill fails (stale); multi-client-stop fails (stale, then dup Right) |
| 48807982483 attempt 2 | 3667c09 | multi-client-stop fails (suite: an idle board topped out) | hard-drop fails (dup Down); multi-client-stop fails as on the baseline |
| 48980194357 | 3f0b770 | all pass | multi-client-kill fails (suite: an O rotation did not match at every depth, so a plan entry never fit, and a waiting board topped out); multi-client-stop fails (suite: the first key estimate was too low); cancelled before the summary |
| 48982269892 | 35cf28a | cancelled, superseded | |
| 48982476481 | fb4cb34 | all pass; lines-score known (dup Up) | e9daff1: checks pass, 21 tests; all pass; multi-client-kill and -stop known before the signal (dup Left) |
| 48991144388 | c0346a3 | basic fails (suite: an Up received twice and applied once was applied twice on the model); multi-client-kill known (dup Left) | lines-score fails (suite: keys received twice were applied again on the model, which then left the plan) |
| 48993259584 | 01776a8 | cancelled, superseded | |
| 48993277747 | c1445e5 | every feature fails (suite: `IndexError` in the known window) | every feature fails, as on the baseline |
| 48995574040 | 39f5d83 | lines-score known (dup Left); multi-client-kill fails (suite: a filler chosen with no row to spare); multi-client-stop fails (suite: turns slower than estimated, a plan entry never fit, and a board topped out) | all pass; lines-score known (dup Right) |
| 49010866153 | 9ba7194 | all pass; lines-score known (dup Up) | game-over fails (suite: 3 connections expected after the script stopped early at a dup Right); lines-score known (dup Up) |
| 49013382489 | 917d498 | all pass; lines-score and game-over known (dup Right) | all pass; lines-score and level-up known (dup Up, Right) |
| 49016024654 | eb3baed | all pass; multi-client-stop known (an Up received twice and applied once) | all pass; level-up known (a Right received twice and applied once); 3 keys applied twice and undone |
| 49018777152 attempt 1 | b85ffb3 | all pass, every check | all pass, every check; 2 keys applied twice and undone, 1 received twice and applied once |
| 49018777152 attempt 2 | b85ffb3 | all pass, every check | all pass, every check; 4 keys applied twice and undone, 1 received twice and applied once |
| 49023378763 | fa7cde0 | all pass, every check | 0dec6a9: checks pass, 21 tests; all pass, every check; 10 keys received more than once, each applied once |

From b85ffb3 on, both snapshots pass every check of every feature, with no
known failure.

Timed checks agree between the snapshots, over the runs from 48982476481 to
49023378763: gravity 0.790 to 0.806 s per row at level 0 and 0.712
to 0.723 s at level 1; a hard drop locks 1.02 to 1.24 s after Down (threshold
2.5 s); the middle link goes 3.6 to 4.9 s after the signal.

## Known failures

### One key applied twice (baseline and candidate, until 0dec6a9)

Now and then the server receives the input message of one key press twice,
33 to 55 ms apart, and applies it twice: a piece rotates twice, moves two
columns, or the Hard Drop toggle flips back.  The check of the next step then
fails, unless the scripts undo the key as described above.  Duplicates of a
hard drop's Down, of a move into a wall, or of a second hold are harmless and
pass unnoticed, except in `inputs.txt`.

- 48679622409, lines-score (baseline), piece 19: after one Up, the recording
  shows the T in its spawn orientation at 65.93 s and upside down at 66.00 s,
  the next frame; it landed upside down.
- 48760693679, lines-score (candidate), piece 23: one Left moved Z two columns
  between two frames; game-over (candidate): z arrived twice, and the Hard
  Drop text read Off where the model has On.
- Autorepeat is off in Xvfb (`-r`, checked with `xset q`), and a repeat would
  come 660 ms after the press at the earliest.

The input channel of both snapshots before 0dec6a9 is `SequencedReliable`
(`common/src/protocol.rs`).  In lightyear_transport 0.26.4, the sender resends
a message that is not acked within 1.5 times the round trip time, and
`SequencedReliableReceiver` ignores only messages older than the latest one
(`message_id < most_recent_message_id` in `buffer_recv`), so a resent copy of
the latest message that arrives after the first copy was read is delivered
again.  A resent copy of an older message is dropped, but the receive traces
count it: of the 8 keys the candidate's server received twice in 49018777152,
6 were applied twice and 2 once.

Over the runs 48982476481, 48991144388, 48995574040, 49010866153,
49013382489, 49016024654, and both attempts of 49018777152, the server
received 18 extra input messages for 3469 keys on the baseline (0.52 %) and
39 for 3478 keys on the candidate (1.12 %).  The candidate's server sleeps
1 ms between updates (d0fe9d0), where the baseline's spins; the runs do not
test whether that explains the difference.

`OrderedReliableReceiver` delivers a message only when its id is the next one
it expects (`pending_recv_message_id`), so it delivers every message once and
in order; every reliable mode uses the same `ReliableSender`, so only the
server's receiver changes.  `protocol: receive inputs in order and once`
(0dec6a9 on `cleanup/server`, 166bae3 on `cleanup/client`) makes the input
channel `OrderedReliable`.  In 49023378763, the candidate's server received
10 of 474 keys more than once (one of them three times), the screen showed
each applied once, and every feature passed every check.  The baseline's
server received each of its 492 keys once.

### Clients disconnected during their first frame (candidate, until e9daff1)

Before e9daff1, the candidate started a client's heartbeat clock when it
connected (48991f6: `handle_connected` inserts `LastReceived`), so a
client whose first heartbeat came more than 3 s after connecting was dropped
as stale.  The baseline starts the clock at the first heartbeat.  With three
browsers starting at once, a client's first frame can take 6 s: in
48760693679, multi-client-kill (candidate), the left console is silent from
11:00:06.13 to 11:00:12.19, the server logged the client connected at
11:00:08.40 and stale at 11:00:12.19, and the client reconnected as a new
entity.  The script then counts 4 or 5 connections instead of 3, and the
mapping of browsers to entities fails.  This happened in 3 of the 8
multi-client jobs of the candidate from 48760693679 to 48807982483 attempt 1,
and in none of the 8 of the baseline.

e9daff1 drops 48991f6.  In the 18 multi-client jobs of the candidate from
48982476481 to 49023378763, the server logged 3 connections each
and no stale disconnect but the middle client's after the signal.

Screenshots of these failures are in the artifacts of the runs above.
