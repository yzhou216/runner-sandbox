//! Core game logic (server-only, supports multiple clients)

use std::collections::HashSet;

use crate::score::LinesCleared;
use crate::*;
use bevy::prelude::*;
use common::board::*;
use common::data::*;
use common::protocol::Input;
use lightyear::prelude::server::*;

/// Number of lines that can hold obstacles, including the invisible ones
const LINES: usize = (BOARD_HEIGHT + INVISIBLE_ROWS) as usize;

/// Offset that moves a tetromino from the origin to the middle of a side window
pub const SIDE_WINDOW_OFFSET: i32 = 2;

/// Number of times a piece that is swapped in may move up to get out of a collision
const MAX_SWAP_KICKS: i32 = 4;

/// Return a copy of the tetromino shifted by the given amount.
fn shifted(tetromino: Tetromino, dx: i32, dy: i32) -> Tetromino {
    let mut moved = tetromino;
    moved.shift(dx, dy);
    moved
}

/// Move a tetromino from the origin to the top center of the visible board.
pub fn at_spawn_position(tetromino: Tetromino) -> Tetromino {
    shifted(
        tetromino,
        BOARD_WIDTH as i32 / 2 - 1,
        BOARD_HEIGHT as i32 - 1 - tetromino.bounds().top,
    )
}

/// Move a tetromino from the origin to the middle of a side window.
pub fn in_side_window(tetromino: Tetromino) -> Tetromino {
    shifted(tetromino, SIDE_WINDOW_OFFSET, SIDE_WINDOW_OFFSET)
}

/// Cell of the board that contains the center of the tetromino.
fn center_cell(tetromino: &Tetromino) -> Cell {
    let (x, y) = tetromino.center();
    Cell(x.floor() as i32, y.floor() as i32)
}

/// Move the tetromino so that its center cell is the given cell.
fn centered_on(tetromino: Tetromino, Cell(x, y): Cell) -> Tetromino {
    let Cell(center_x, center_y) = center_cell(&tetromino);
    shifted(tetromino, x - center_x, y - center_y)
}

/// Apply the update to the tetromino unless that leaves it out of bounds or
/// overlapping an obstacle, in which case return the tetromino unchanged.
fn moved_if_legal(
    tetromino: Tetromino,
    obstacles: &[&Block],
    update: impl FnOnce(&mut Tetromino),
) -> Tetromino {
    let mut moved = tetromino;
    update(&mut moved);
    if there_is_collision(&moved, obstacles.iter().copied()) {
        tetromino
    } else {
        moved
    }
}

/// Handle the input received from the client
///
/// The actions happen in this order when several keys are pressed together:
/// down, left, right, rotate.  Down moves the tetromino one row at a time,
/// `manual_drop_gravity` times, so that it stops at the first collision.  Any
/// other action that would leave the tetromino in an illegal position is
/// skipped.
pub fn handle_user_input(
    trigger: On<ReceivedInput>,
    states: Query<(&SharedGameState, &ControlledBy)>,
    tetrominoes: Query<(&mut Tetromino, &ControlledBy), With<Active>>,
    obstacles: Query<(&Block, &ControlledBy), With<Obstacle>>,
) {
    let client = trigger.target;
    let inputs = &trigger.inputs.0;
    let (Some(state), Some(mut tetromino)) = (
        take_controlled_by(states, client),
        take_controlled_by(tetrominoes, client),
    ) else {
        return;
    };
    let obstacles: Vec<&Block> = filter_controlled_by(obstacles, client).collect();

    // Drop one row at a time so that the piece stops at the first collision
    let drops = if inputs.contains(&Input::Down) {
        state.manual_drop_gravity as usize
    } else {
        0
    };
    let moved = std::iter::repeat_n((0, -1), drops)
        .chain(inputs.contains(&Input::Left).then_some((-1, 0)))
        .chain(inputs.contains(&Input::Right).then_some((1, 0)))
        .fold(*tetromino, |current, (dx, dy)| {
            moved_if_legal(current, &obstacles, |t| t.shift(dx, dy))
        });
    let updated = if inputs.contains(&Input::Rotate) {
        moved_if_legal(moved, &obstacles, Tetromino::rotate)
    } else {
        moved
    };

    tetromino.set_if_neq(updated);
}

/// Drop the piece whenever the gravity timer goes off
///
/// The implementation of this system is given to you as an example.
pub fn gravity(
    states: Query<(&mut SharedGameState, &ControlledBy)>,
    active: Query<(&mut Tetromino, &ControlledBy), With<Active>>,
    obstacles: Query<(&Block, &ControlledBy), With<Obstacle>>,
    time: Res<Time<Fixed>>,
) {
    let mut active = build_per_client_table(active);
    let obstacles = build_per_client_lists(obstacles);
    let states = build_per_client_table(states);

    for (client, mut state) in states {
        let Some(tetromino) = active.get_mut(&client) else {
            warn!("No tetromino for client {client:?}");
            continue;
        };
        let empty_vec = vec![];
        let obstacles = obstacles.get(&client).unwrap_or(&empty_vec);

        state.gravity_timer.tick(time.delta());
        let mut new_tetromino = *(*tetromino);

        if state.gravity_timer.just_finished() {
            new_tetromino.shift(0, -1);
        }
        if new_tetromino != **tetromino
            && !there_is_collision(&new_tetromino, obstacles.iter().copied())
        {
            **tetromino = new_tetromino;
        }
    }
}

/// Check if the active tetromino cannot move down. If so, deactivate it.
///
/// A tetromino that stays unable to move down for the lockdown duration is
/// turned into obstacles, one for each of its cells.
pub fn deactivate_if_stuck(
    mut commands: Commands,
    peer_ids: Query<&RemoteId, With<ClientOf>>,
    timers: Query<(&mut LockdownTimer, &ControlledBy)>,
    active: Query<((Entity, &Tetromino), &ControlledBy), With<Active>>,
    obstacles: Query<(&Block, &ControlledBy), With<Obstacle>>,
    time: Res<Time<Fixed>>,
) {
    let active = build_per_client_table(active);
    let obstacles = build_per_client_lists(obstacles);

    for (client, mut lockdown) in build_per_client_table(timers) {
        let Some(&(entity, tetromino)) = active.get(&client) else {
            continue;
        };
        let obstacles = list_of(&obstacles, client);

        let below = shifted(*tetromino, 0, -1);
        if !there_is_collision(&below, obstacles.iter().copied()) {
            // Restart the countdown while the piece can still move down
            lockdown.reset();
            continue;
        }

        lockdown.start_or_advance(&time);
        if lockdown.just_finished() {
            lockdown.reset();
            commands.entity(entity).despawn();
            let owner = owned_by(client, &peer_ids);
            tetromino.cells().iter().for_each(|&cell| {
                commands.spawn((
                    Block {
                        cell,
                        color: tetromino.color,
                    },
                    Obstacle,
                    owner.clone(),
                ));
            });
        }
    }
}

/// Spawn the next tetromino if there is no active tetromino.  This should also
/// update the next tetromino window.
///
/// The game is over when there is no room left for the new tetromino.
pub fn spawn_next_tetromino(
    mut commands: Commands,
    peer_ids: Query<&RemoteId, With<ClientOf>>,
    states: Query<(&mut PrivateGameState, &ControlledBy)>,
    active: Query<&ControlledBy, With<Active>>,
    next: Query<(&mut Tetromino, &ControlledBy), With<Next>>,
    obstacles: Query<(&Block, &ControlledBy), With<Obstacle>>,
) {
    // On most ticks every client has an active piece, so find the clients that
    // need one before building the other tables.
    let has_active: HashSet<Entity> = active
        .iter()
        .map(|controlled_by| controlled_by.owner)
        .collect();
    let waiting: Vec<_> = build_per_client_table(states)
        .into_iter()
        .filter(|(client, _)| !has_active.contains(client))
        .collect();
    if waiting.is_empty() {
        return;
    }
    let mut next = build_per_client_table(next);
    let obstacles = build_per_client_lists(obstacles);

    for (client, mut private) in waiting {
        let tetromino = at_spawn_position(private.bag.next_tetromino());
        let obstacles = list_of(&obstacles, client);
        if there_is_collision(&tetromino, obstacles.iter().copied()) {
            commands.trigger(GameOver { entity: client });
            continue;
        }
        commands.spawn((tetromino, Active, owned_by(client, &peer_ids)));

        // Replace the preview with the piece that comes after this one
        let preview = in_side_window(private.bag.peek());
        match next.get_mut(&client) {
            Some(shown) => **shown = preview,
            None => {
                commands.spawn((preview, Next, owned_by(client, &peer_ids)));
            }
        }
    }
}

/// Return the line that the block is on, or `None` if it is outside the board.
fn line_of(block: &Block) -> Option<usize> {
    usize::try_from(block.cell.1)
        .ok()
        .filter(|&line| line < LINES)
}

/// Delete the full lines among the obstacles of one client, move the obstacles
/// above them down, and return the number of deleted lines.  Obstacles outside
/// the board, which the game never creates, are left alone.
fn clear_full_lines(blocks: Vec<(Entity, Mut<Block>)>, commands: &mut Commands) -> u32 {
    // Number of obstacles on each line
    let line_sizes = blocks.iter().filter_map(|(_, block)| line_of(block)).fold(
        [0u32; LINES],
        |mut sizes, line| {
            sizes[line] += 1;
            sizes
        },
    );
    let full = line_sizes.map(|size| size == BOARD_WIDTH);
    let lines_cleared = full.iter().filter(|&&is_full| is_full).count() as u32;
    if lines_cleared == 0 {
        return 0;
    }

    // Naive gravity: obstacles drop by the number of deleted lines below them
    let drops: [i32; LINES] =
        std::array::from_fn(|line| full[..line].iter().filter(|&&is_full| is_full).count() as i32);

    // Leave the obstacles below the deleted lines alone, since writing to them
    // would mark them changed and replicate them again.
    blocks
        .into_iter()
        .filter_map(|(entity, block)| Some((entity, line_of(&block)?, block)))
        .for_each(|(entity, line, mut block)| {
            if full[line] {
                commands.entity(entity).despawn();
            } else if drops[line] > 0 {
                block.cell.1 -= drops[line];
            }
        });
    lines_cleared
}

/// A system to detect the full lines (lines containing only obstacles and no
/// empty space) and to delete them.
///
/// After the lines are deleted, any obstacles above the deleted lines should be
/// moved down using naive gravity (the obstacles move down only by the number
/// of lines below them that are deleted).
pub fn delete_full_lines(
    locked: Query<&ControlledBy, Added<Obstacle>>,
    obstacles: Query<((Entity, &mut Block), &ControlledBy), With<Obstacle>>,
    mut commands: Commands,
) {
    // A line can fill up only when a piece locks, so check only the clients
    // whose pieces turned into obstacles since the last run.  The obstacles
    // that `deactivate_if_stuck` spawns are already in the world, since the
    // chain applies its commands before this system runs.
    let locked: HashSet<Entity> = locked
        .iter()
        .map(|controlled_by| controlled_by.owner)
        .collect();
    if locked.is_empty() {
        return;
    }

    build_per_client_lists(obstacles)
        .into_iter()
        .filter(|(client, _)| locked.contains(client))
        .for_each(|(client, blocks)| {
            let lines_cleared = clear_full_lines(blocks, &mut commands);
            if lines_cleared > 0 {
                commands.trigger(LinesCleared {
                    lines_cleared,
                    target: client,
                });
            }
        });
}

/// Put the incoming piece where the outgoing one is, and kick it up until it
/// fits.  Return `None` if it still collides after `MAX_SWAP_KICKS` kicks.
fn kicked_into_place(
    incoming: Tetromino,
    outgoing: &Tetromino,
    obstacles: &[&Block],
) -> Option<Tetromino> {
    let placed = centered_on(incoming, center_cell(outgoing));
    (0..=MAX_SWAP_KICKS)
        .map(|kick| shifted(placed, 0, kick))
        .find(|kicked| !there_is_collision(kicked, obstacles.iter().copied()))
}

/// Swap the current piece and the piece in the hold window on user input.
///
/// If no piece is held, then take the next piece as the active piece and move
/// the current piece to the hold window.
///
/// This system also has to make sure that the swap is legal and kick the piece
/// up by up to 4 times until the swap is legal.  If that is not possible, then
/// abort the swap.
///
/// The swap is skipped when the same input also ends the game.  The game over
/// despawns the pieces of the client before the commands of the swap apply,
/// and an insert into a despawned piece would panic.
pub fn swap_hold(
    trigger: On<ReceivedInput>,
    mut commands: Commands,
    peer_ids: Query<&RemoteId, With<ClientOf>>,
    states: Query<(&mut PrivateGameState, &ControlledBy)>,
    active: Query<((Entity, &Tetromino), &ControlledBy), With<Active>>,
    held: Query<((Entity, &Tetromino), &ControlledBy), With<Hold>>,
    next: Query<(&mut Tetromino, &ControlledBy), (With<Next>, Without<Active>, Without<Hold>)>,
    obstacles: Query<(&Block, &ControlledBy), With<Obstacle>>,
) {
    let inputs = &trigger.inputs.0;
    if !inputs.contains(&Input::Hold) || inputs.contains(&Input::EndGame) {
        return;
    }
    let client = trigger.target;
    let (Some(mut private), Some((active_entity, outgoing))) = (
        take_controlled_by(states, client),
        take_controlled_by(active, client),
    ) else {
        return;
    };
    let held = take_controlled_by(held, client);
    let obstacles: Vec<&Block> = filter_controlled_by(obstacles, client).collect();

    // The incoming piece is the held one, or else the one waiting in the next
    // window.  Do not take it out of the bag until the swap is known to work.
    let incoming = held.map_or_else(
        || in_side_window(private.bag.peek()),
        |(_, tetromino)| *tetromino,
    );

    let Some(swapped_in) = kicked_into_place(incoming, outgoing, &obstacles) else {
        return;
    };

    // Move the outgoing piece to the hold window, keeping its orientation
    let stored = centered_on(*outgoing, Cell(SIDE_WINDOW_OFFSET, SIDE_WINDOW_OFFSET));

    commands.entity(active_entity).try_insert(swapped_in);
    match held {
        Some((entity, _)) => {
            commands.entity(entity).try_insert(stored);
        }
        None => {
            commands.spawn((stored, Hold, owned_by(client, &peer_ids)));
            // Show the piece after the one that was just taken
            private.bag.next_tetromino();
            if let Some(mut shown) = take_controlled_by(next, client) {
                *shown = in_side_window(private.bag.peek());
            }
        }
    }
}

/// Update hard drop state based on user input
pub fn update_hard_drop(
    trigger: On<ReceivedInput>,
    states: Query<(&mut SharedGameState, &ControlledBy)>,
) {
    if !trigger.inputs.0.contains(&Input::HardDrop) {
        return;
    }
    if let Some(mut state) = take_controlled_by(states, trigger.target) {
        state.hard_drop = !state.hard_drop;
        state.manual_drop_gravity = if state.hard_drop {
            HARD_DROP_GRAVITY
        } else {
            SOFT_DROP_GRAVITY
        };
    }
}
