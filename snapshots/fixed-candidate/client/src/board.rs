//! The tetris board setup

use crate::ui::{BG_COLOR, PADDING};

use std::collections::{HashMap, HashSet};

use bevy::prelude::*;
use common::board::*;
use common::data::*;
use common::protocol::{Input, InputChannel, Inputs};
use lightyear::prelude::{Client, Connected, MessageSender};

// Create a logical tile to insert into a board.
//
// Board width and board height are the information of the board this tile is
// placed in.
fn mk_tile(
    x: u32,
    y: u32,
    board_width: u32,
    board_height: u32,
    tile_mesh: Handle<Mesh>,
    tile_material: Handle<ColorMaterial>,
) -> impl Bundle {
    (
        Mesh2d(tile_mesh),
        MeshMaterial2d(tile_material),
        (
            Text2d(format!("{x},{y}")),
            TextFont {
                font_size: 12.0,
                ..Default::default()
            },
        ),
        Transform::from_xyz(
            (x as f32 - board_width as f32 / 2.0) * TILE_SIDE_LEN + PADDING / 2.0,
            (y as f32 - board_height as f32 / 2.0) * TILE_SIDE_LEN + PADDING / 2.0,
            0.0,
        )
        .with_scale(Vec3::splat(0.8)),
    )
}

/// The calculated window height based on the board size.
pub const fn window_height() -> f32 {
    TILE_SIDE_LEN * BOARD_HEIGHT as f32 + PADDING * 2.0 + crate::ui::TEXT_SIZE * 2.0
}

/// The calculated window width based on the board size.
pub const fn window_width() -> f32 {
    window_height()
}

/// Set up a side window to show the next piece or the hold area.
pub fn spawn_side_window(
    transform: Transform,
    mesh: Handle<Mesh>,
    material: Handle<ColorMaterial>,
    commands: &mut Commands,
    title: &str,
    marker: impl Component + Copy,
) {
    commands
        .spawn((transform, Visibility::default()))
        .with_children(|parent| {
            (0..5).for_each(|y| {
                (0..5).for_each(|x| {
                    parent.spawn((
                        mk_tile(x, y, 5, 5, mesh.clone(), material.clone()),
                        Block {
                            cell: Cell(x as i32, y as i32),
                            color: BG_COLOR,
                        },
                        marker,
                    ));
                })
            });

            parent.spawn((
                Transform::from_xyz(-4. * TILE_SIDE_LEN * 0.5, 5. * TILE_SIDE_LEN * 0.5, -1.0),
                Text2d::new(title),
            ));
        });
}

/// Set up the window. Only used when not testing.
pub fn setup_window(mut window: Single<&mut Window>) {
    window.resolution.set(window_height(), window_height());
}

/// Create the board and initialize game data
pub fn setup_board(
    mut commands: Commands,
    mut meshes: ResMut<Assets<Mesh>>,
    mut materials: ResMut<Assets<ColorMaterial>>,
) {
    // Background color
    commands.insert_resource(ClearColor(Color::BLACK));

    // Set up the camera
    commands.spawn(Camera2d);

    let mesh = meshes.add(Rectangle::new(TILE_SIDE_LEN, TILE_SIDE_LEN));
    let material = materials.add(BG_COLOR);

    // Set up the board
    let _cells = (0..BOARD_HEIGHT)
        .map(|y| {
            (0..BOARD_WIDTH)
                .map(|x| {
                    commands
                        .spawn((
                            mk_tile(
                                x,
                                y,
                                BOARD_WIDTH,
                                BOARD_HEIGHT,
                                mesh.clone(),
                                material.clone(),
                            ),
                            Block {
                                cell: Cell(x as i32, y as i32),
                                color: BG_COLOR,
                            },
                            MainBoard,
                        ))
                        .id()
                })
                .collect::<Vec<_>>()
        })
        .collect::<Vec<_>>();

    spawn_side_window(
        Transform::from_xyz(
            (BOARD_WIDTH + 5) as f32 * TILE_SIDE_LEN * 0.5 + PADDING,
            window_height() * 0.5 - 5.0 * TILE_SIDE_LEN * 0.5 - PADDING,
            0.0,
        ),
        mesh.clone(),
        material.clone(),
        &mut commands,
        "Next",
        Next,
    );
}

/// Create the hold window
pub fn setup_hold_window(
    mut commands: Commands,
    mut meshes: ResMut<Assets<Mesh>>,
    mut materials: ResMut<Assets<ColorMaterial>>,
) {
    let mesh = meshes.add(Rectangle::new(TILE_SIDE_LEN, TILE_SIDE_LEN));
    let material = materials.add(BG_COLOR);
    // held window
    crate::board::spawn_side_window(
        Transform::from_xyz(
            (BOARD_WIDTH + 5) as f32 * TILE_SIDE_LEN * 0.5 + PADDING,
            -window_height() * 0.5 + 5.0 * TILE_SIDE_LEN * 0.5 + PADDING,
            0.0,
        ),
        mesh.clone(),
        material.clone(),
        &mut commands,
        "Hold",
        Hold,
    );
}

/// Keys the game reacts to and the inputs they stand for
const KEY_BINDINGS: [(KeyCode, Input); 8] = [
    (KeyCode::ArrowDown, Input::Down),
    (KeyCode::ArrowLeft, Input::Left),
    (KeyCode::ArrowRight, Input::Right),
    (KeyCode::ArrowUp, Input::Rotate),
    (KeyCode::Space, Input::Rotate),
    (KeyCode::KeyZ, Input::HardDrop),
    (KeyCode::KeyX, Input::Hold),
    (KeyCode::Escape, Input::EndGame),
];

/// Read the keyboard input and send it to the server as a message.
///
/// The keys pressed in the same frame go out together in one message, and
/// nothing is sent in a frame without a key press or before the client is
/// connected.
pub fn handle_user_input(
    keyboard: Res<ButtonInput<KeyCode>>,
    sender: Option<Single<&mut MessageSender<Inputs>, (With<Client>, With<Connected>)>>,
) {
    let Some(mut sender) = sender else {
        return;
    };
    let inputs: HashSet<Input> = KEY_BINDINGS
        .iter()
        .filter(|(key, _)| keyboard.just_pressed(*key))
        .map(|&(_, input)| input)
        .collect();
    if !inputs.is_empty() {
        sender.send::<InputChannel>(Inputs(inputs));
    }
}

/// Materials of the tile colors drawn so far, keyed by their sRGBA bytes
///
/// Tiles of the same color share one material, so a tile that changes color
/// gets an existing handle instead of a new material asset that has to be
/// prepared for the GPU.  Each redraw system keeps its own palette.
#[derive(Default)]
pub struct Palette(HashMap<[u8; 4], Handle<ColorMaterial>>);

impl Palette {
    /// Return the material of the given color, and add it the first time the
    /// color is drawn.
    fn material(
        &mut self,
        materials: &mut Assets<ColorMaterial>,
        color: Color,
    ) -> Handle<ColorMaterial> {
        self.0
            .entry(color.to_srgba().to_u8_array())
            .or_insert_with(|| materials.add(color))
            .clone()
    }
}

/// Give the tile the given color, unless it already has it.
///
/// Comparing first avoids replacing the material of every tile in every frame.
fn paint_tile(
    commands: &mut Commands,
    materials: &mut Assets<ColorMaterial>,
    palette: &mut Palette,
    tile: Entity,
    block: &mut Block,
    color: Color,
) {
    if block.color != color {
        block.color = color;
        commands
            .entity(tile)
            .insert(MeshMaterial2d(palette.material(materials, color)));
    }
}

/// Redraw the board.
///
/// Each visible tile takes the color of the active tetromino or the obstacle
/// covering it, or the background color if nothing covers it.
pub fn redraw_board(
    mut commands: Commands,
    mut materials: ResMut<Assets<ColorMaterial>>,
    mut palette: Local<Palette>,
    tetrominoes: Query<&Tetromino, With<Active>>,
    obstacles: Query<&Block, With<Obstacle>>,
    // note: these are distinct from the obstacles
    mut board: Query<(&mut Block, Entity), (With<MainBoard>, Without<Obstacle>)>,
) {
    let colors: HashMap<Cell, Color> = tetrominoes
        .iter()
        .flat_map(|tetromino| {
            tetromino
                .cells()
                .iter()
                .map(|&cell| (cell, tetromino.color))
        })
        .chain(obstacles.iter().map(|block| (block.cell, block.color)))
        .collect();

    board.iter_mut().for_each(|(mut block, tile)| {
        let color = colors.get(&block.cell).copied().unwrap_or(BG_COLOR);
        paint_tile(
            &mut commands,
            &mut materials,
            &mut palette,
            tile,
            &mut block,
            color,
        );
    });
}

/// Redraw the side board with the given marker component.
///
/// The tiles covered by the tetromino with the same marker take its color, and
/// the rest are cleared.
pub fn redraw_side_board<Marker: Component>(
    mut commands: Commands,
    mut materials: ResMut<Assets<ColorMaterial>>,
    mut palette: Local<Palette>,
    mut side_board: Query<(&mut Block, Entity), With<Marker>>,
    tetromino: Option<Single<&Tetromino, With<Marker>>>,
) {
    side_board.iter_mut().for_each(|(mut block, tile)| {
        let color = match &tetromino {
            Some(tetromino) if tetromino.cells().contains(&block.cell) => tetromino.color,
            _ => BG_COLOR,
        };
        paint_tile(
            &mut commands,
            &mut materials,
            &mut palette,
            tile,
            &mut block,
            color,
        );
    });
}
