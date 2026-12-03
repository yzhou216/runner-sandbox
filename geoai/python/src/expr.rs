// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Pixelwise expressions built with Python operators.
//!
//! Operators on layers and expressions build a tree without computing
//! anything.  `pixelwise` then lowers the whole tree to the S-expression that
//! the Scheme `pixelwise` macro would produce, so that a single
//! [`Pixelwise`] layer evaluates it, sampling each input layer once per pixel
//! and stopping `and`, `or`, and `cond` at the first operand that decides
//! them.

use std::{
    collections::HashMap,
    iter, mem,
    sync::{Arc, LazyLock},
};

use anyhow::{Context, anyhow, ensure};
use geoai::{
    geo::{Constant, Grid, Layer},
    pixelwise::Pixelwise,
    sexp::Sexp,
};
use pyo3::{
    exceptions::PyTypeError,
    prelude::*,
    sync::PyOnceLock,
    types::{PyBool, PyDict, PyTuple, PyType},
};

use crate::{error::Result, layer::PyLayer};

/// Numeric expression whose leaves are numbers and layers.
pub enum Node {
    Number(f64),
    Leaf(Leaf),
    /// Operator of `pixelwise`, such as `+` or `min`, and its operands.
    Arithmetic(&'static str, Vec<Arc<Node>>),
    /// Clauses of a `cond` and its else value.
    Conditional(Vec<(Arc<Condition>, Arc<Node>)>, Arc<Node>),
}

/// Boolean expression, true, false, or missing at each pixel.
pub enum Condition {
    Comparison(&'static str, Arc<Node>, Arc<Node>),
    Missing(Arc<Node>),
    Not(Arc<Condition>),
    /// `and` or `or`, and its operands.
    Logical(&'static str, Vec<Arc<Condition>>),
}

/// Most levels of nesting in a lowered expression, which keeps the recursion
/// of parsing and evaluating it well within the stack of a thread.  A chain
/// of the same operator, such as a sum built in a loop, counts as one level.
const MAX_DEPTH: usize = 1000;

/// Child of a node or condition being dropped.
enum Child {
    Node(Arc<Node>),
    Condition(Arc<Condition>),
}

/// Drop each node of a tree in turn rather than recursively, since a deep
/// tree, such as a chain of `+` built in a loop, would overflow the stack.
impl Drop for Node {
    fn drop(&mut self) {
        let mut children = Vec::new();
        self.take_children(&mut children);
        drop_children(children);
    }
}

impl Drop for Condition {
    fn drop(&mut self) {
        let mut children = Vec::new();
        self.take_children(&mut children);
        drop_children(children);
    }
}

/// Drop `children`, moving the children of each child that is no longer
/// shared onto the same stack, so that it drops without children of its own.
fn drop_children(mut children: Vec<Child>) {
    while let Some(child) = children.pop() {
        match child {
            Child::Node(node) => {
                if let Some(mut node) = Arc::into_inner(node) {
                    node.take_children(&mut children);
                }
            }
            Child::Condition(condition) => {
                if let Some(mut condition) = Arc::into_inner(condition) {
                    condition.take_children(&mut children);
                }
            }
        }
    }
}

impl Node {
    /// Move the children of this node onto `children`, leaving placeholders
    /// that are never dropped.
    fn take_children(&mut self, children: &mut Vec<Child>) {
        match self {
            Self::Number(_) | Self::Leaf(_) => {}
            Self::Arithmetic(_, operands) => {
                children.extend(mem::take(operands).into_iter().map(Child::Node));
            }
            Self::Conditional(clauses, alternative) => {
                for (condition, value) in mem::take(clauses) {
                    children.extend([Child::Condition(condition), Child::Node(value)]);
                }
                children.push(Child::Node(mem::replace(alternative, Self::placeholder())));
            }
        }
    }

    fn placeholder() -> Arc<Self> {
        static PLACEHOLDER: LazyLock<Arc<Node>> = LazyLock::new(|| Arc::new(Node::Number(0.0)));
        Arc::clone(&PLACEHOLDER)
    }
}

impl Condition {
    /// Move the children of this condition onto `children`, leaving
    /// placeholders that are never dropped.
    fn take_children(&mut self, children: &mut Vec<Child>) {
        match self {
            Self::Comparison(_, left, right) => {
                children.push(Child::Node(mem::replace(left, Node::placeholder())));
                children.push(Child::Node(mem::replace(right, Node::placeholder())));
            }
            Self::Missing(operand) => {
                children.push(Child::Node(mem::replace(operand, Node::placeholder())));
            }
            Self::Not(condition) => {
                children.push(Child::Condition(mem::replace(
                    condition,
                    Self::placeholder(),
                )));
            }
            Self::Logical(_, operands) => {
                children.extend(mem::take(operands).into_iter().map(Child::Condition));
            }
        }
    }

    fn placeholder() -> Arc<Self> {
        static PLACEHOLDER: LazyLock<Arc<Condition>> =
            LazyLock::new(|| Arc::new(Condition::Logical("and", Vec::new())));
        Arc::clone(&PLACEHOLDER)
    }
}

/// Layer in an expression, or `None` for a value missing everywhere, with
/// its grid if known.
#[derive(Clone)]
pub struct Leaf {
    pub layer: Option<Arc<dyn Layer>>,
    pub grid: Option<Grid>,
}

/// Expression computed at every pixel, built from layers, numbers, and
/// operators.  Pass it to `pixelwise` to turn it into a layer.
#[pyclass(name = "Expr", module = "geoai", frozen, subclass)]
pub struct Expr {
    pub node: Arc<Node>,
}

/// Condition that holds, fails, or is missing at each pixel, built by
/// comparing expressions.  Combine conditions with `&`, `|`, and `~`.
#[pyclass(name = "Cond", module = "geoai", frozen)]
pub struct Cond {
    condition: Arc<Condition>,
}

/// Names that `pixelwise` binds, each to a layer or to None.
type Bindings = Vec<(String, Option<Arc<dyn Layer>>)>;

/// Value that an operator accepts: a layer or other expression, a number, or
/// `None` for a value missing everywhere.
pub struct Operand(Arc<Node>);

impl<'a, 'py> FromPyObject<'a, 'py> for Operand {
    type Error = PyErr;

    fn extract(object: Borrowed<'a, 'py, PyAny>) -> PyResult<Self> {
        if let Ok(expr) = object.cast::<Expr>() {
            return Ok(Self(Arc::clone(&expr.get().node)));
        }
        if object.is_none() {
            let missing = Leaf {
                layer: None,
                grid: None,
            };
            return Ok(Self(Arc::new(Node::Leaf(missing))));
        }
        // A real number, which includes those of numpy but not its arrays
        static REAL: PyOnceLock<Py<PyType>> = PyOnceLock::new();
        let real = REAL.import(object.py(), "numbers", "Real")?;
        if !object.is_instance_of::<PyBool>() && object.is_instance(real)? {
            return Ok(Self(Arc::new(Node::Number(object.extract()?))));
        }
        let hint = if object.is_instance_of::<Cond>() {
            "; choose a value by a condition with if_ or cond"
        } else {
            ""
        };
        Err(PyTypeError::new_err(format!(
            "expected a layer, an expression, a number, or None, found {}{hint}",
            object.get_type().name()?
        )))
    }
}

impl Expr {
    fn arithmetic(operator: &'static str, operands: Vec<Arc<Node>>) -> Self {
        Self {
            node: Arc::new(Node::Arithmetic(operator, operands)),
        }
    }

    fn compare(&self, operator: &'static str, other: Operand) -> Cond {
        Cond::new(Condition::Comparison(
            operator,
            Arc::clone(&self.node),
            other.0,
        ))
    }
}

#[pymethods]
impl Expr {
    /// Defer to these operators when combined with numpy values, rather than
    /// letting numpy apply them element by element.
    #[classattr]
    fn __array_ufunc__(py: Python<'_>) -> Py<PyAny> {
        py.None()
    }

    fn __add__(&self, other: Operand) -> Self {
        Self::arithmetic("+", vec![Arc::clone(&self.node), other.0])
    }

    fn __radd__(&self, other: Operand) -> Self {
        Self::arithmetic("+", vec![other.0, Arc::clone(&self.node)])
    }

    fn __sub__(&self, other: Operand) -> Self {
        Self::arithmetic("-", vec![Arc::clone(&self.node), other.0])
    }

    fn __rsub__(&self, other: Operand) -> Self {
        Self::arithmetic("-", vec![other.0, Arc::clone(&self.node)])
    }

    fn __mul__(&self, other: Operand) -> Self {
        Self::arithmetic("*", vec![Arc::clone(&self.node), other.0])
    }

    fn __rmul__(&self, other: Operand) -> Self {
        Self::arithmetic("*", vec![other.0, Arc::clone(&self.node)])
    }

    fn __truediv__(&self, other: Operand) -> Self {
        Self::arithmetic("/", vec![Arc::clone(&self.node), other.0])
    }

    fn __rtruediv__(&self, other: Operand) -> Self {
        Self::arithmetic("/", vec![other.0, Arc::clone(&self.node)])
    }

    fn __neg__(&self) -> Self {
        Self::arithmetic(
            "-",
            vec![Arc::new(Node::Number(0.0)), Arc::clone(&self.node)],
        )
    }

    fn __pos__(slf: Bound<'_, Self>) -> Bound<'_, Self> {
        slf
    }

    fn __lt__(&self, other: Operand) -> Cond {
        self.compare("<", other)
    }

    fn __le__(&self, other: Operand) -> Cond {
        self.compare("<=", other)
    }

    fn __gt__(&self, other: Operand) -> Cond {
        self.compare(">", other)
    }

    fn __ge__(&self, other: Operand) -> Cond {
        self.compare(">=", other)
    }

    fn __eq__(&self, other: Operand) -> Cond {
        self.compare("=", other)
    }

    fn __ne__(&self, other: Operand) -> Cond {
        Cond::new(Condition::Not(Arc::new(Condition::Comparison(
            "=",
            Arc::clone(&self.node),
            other.0,
        ))))
    }

    fn __repr__(&self) -> String {
        match Lowering::default().expression(&self.node) {
            Ok(sexp) => format!("<Expr {sexp}>"),
            Err(error) => format!("<Expr: {error}>"),
        }
    }
}

impl Cond {
    fn new(condition: Condition) -> Self {
        Self {
            condition: Arc::new(condition),
        }
    }

    fn logical(&self, operator: &'static str, other: &Bound<'_, Self>) -> Self {
        Self::new(Condition::Logical(
            operator,
            vec![
                Arc::clone(&self.condition),
                Arc::clone(&other.get().condition),
            ],
        ))
    }
}

#[pymethods]
impl Cond {
    #[classattr]
    fn __array_ufunc__(py: Python<'_>) -> Py<PyAny> {
        py.None()
    }

    fn __and__(&self, other: &Bound<'_, Self>) -> Self {
        self.logical("and", other)
    }

    fn __or__(&self, other: &Bound<'_, Self>) -> Self {
        self.logical("or", other)
    }

    fn __invert__(&self) -> Self {
        Self::new(Condition::Not(Arc::clone(&self.condition)))
    }

    /// Error, since a condition has a truth value at each pixel rather than
    /// one for all of them.  This catches `and`, `or`, `not`, and chained
    /// comparisons such as `0 < a < 1`, which Python cannot overload.
    fn __bool__(&self) -> PyResult<bool> {
        Err(PyTypeError::new_err(
            "a condition has a truth value at each pixel, not a single one; \
             combine conditions with &, |, and ~ rather than and, or, and not, \
             and write 0 < a < 1 as (0 < a) & (a < 1)",
        ))
    }

    fn __repr__(&self) -> String {
        match Lowering::default().condition(&self.condition) {
            Ok(sexp) => format!("<Cond {sexp}>"),
            Err(error) => format!("<Cond: {error}>"),
        }
    }
}

/// Layer computed at every pixel by `expression`, as `pixelwise` computes it
/// in Scheme.
///
/// Given `source`, `expression` is instead a dict of the names that `source`,
/// a `pixelwise` expression written in Scheme, uses, bound to layers,
/// numbers, or None.  Either way the layer takes the grid of its first input
/// layer that has one.
#[pyfunction]
#[pyo3(signature = (expression, source = None))]
pub fn pixelwise<'py>(
    expression: &Bound<'py, PyAny>,
    source: Option<&str>,
) -> Result<Bound<'py, PyLayer>> {
    let (sexp, bindings, grid) = match source {
        Some(source) => {
            let bindings = expression.cast::<PyDict>().map_err(|_| {
                PyTypeError::new_err("expected a dict of bindings before the source")
            })?;
            let sexp = source
                .parse()
                .context("cannot read the pixelwise expression")?;
            let (bindings, grid) = named_bindings(bindings)?;
            (sexp, bindings, grid)
        }
        None => {
            let Operand(node) = expression.extract()?;
            let mut lowering = Lowering::default();
            let sexp = lowering.expression(&node)?;
            (sexp, lowering.bindings, lowering.grid)
        }
    };
    let layer = Pixelwise::new(&sexp, bindings)?;
    Ok(PyLayer::create(expression.py(), Arc::new(layer), grid)?)
}

/// Bindings of the names in `bindings`, with the grid of the first layer
/// that has one.
fn named_bindings(bindings: &Bound<'_, PyDict>) -> Result<(Bindings, Option<Grid>)> {
    let mut grid = None;
    let bindings = bindings
        .iter()
        .map(|(name, value)| {
            let name: String = name.extract()?;
            let Operand(node) = value.extract()?;
            let layer = match node.as_ref() {
                Node::Leaf(leaf) => {
                    grid = grid.or(leaf.grid);
                    leaf.layer.clone()
                }
                Node::Number(number) => {
                    if !number.is_finite() {
                        Err(anyhow!(
                            "cannot bind `{name}`: expected a finite number, found {number}"
                        ))?;
                    }
                    Some(Arc::new(Constant(*number)) as Arc<dyn Layer>)
                }
                _ => Err(PyTypeError::new_err(format!(
                    "cannot bind `{name}` to an expression; pass it to pixelwise first"
                )))?,
            };
            Ok((name, layer))
        })
        .collect::<Result<_>>()?;
    Ok((bindings, grid))
}

/// Smaller of the operands at each pixel.
#[pyfunction]
#[pyo3(signature = (*operands))]
pub fn minimum(operands: Vec<Operand>) -> Expr {
    Expr::arithmetic(
        "min",
        operands.into_iter().map(|operand| operand.0).collect(),
    )
}

/// Larger of the operands at each pixel.
#[pyfunction]
#[pyo3(signature = (*operands))]
pub fn maximum(operands: Vec<Operand>) -> Expr {
    Expr::arithmetic(
        "max",
        operands.into_iter().map(|operand| operand.0).collect(),
    )
}

/// Condition that holds where `operand` is missing, the only one that holds
/// or fails rather than being missing itself where its operand is.
#[pyfunction]
pub fn missing(operand: Operand) -> Cond {
    Cond::new(Condition::Missing(operand.0))
}

/// `then` where `condition` holds, and `else_` where it fails.
#[pyfunction]
#[pyo3(name = "if_")]
pub fn if_(condition: &Bound<'_, Cond>, then: Operand, else_: Operand) -> Expr {
    let clause = (Arc::clone(&condition.get().condition), then.0);
    Expr {
        node: Arc::new(Node::Conditional(vec![clause], else_.0)),
    }
}

/// Value of the first of `clauses`, each a tuple `(condition, value)`, whose
/// condition holds, or else `else_`.
#[pyfunction]
#[pyo3(signature = (*clauses, else_))]
pub fn cond(clauses: &Bound<'_, PyTuple>, else_: Operand) -> PyResult<Expr> {
    let clauses = clauses
        .iter()
        .map(|clause| {
            let (condition, Operand(value)) = clause
                .extract::<(Bound<'_, Cond>, Operand)>()
                .map_err(|error| {
                    PyTypeError::new_err(format!(
                        "expected a clause (condition, value), found {clause:?}: {error}"
                    ))
                })?;
            Ok((Arc::clone(&condition.get().condition), value))
        })
        .collect::<PyResult<_>>()?;
    Ok(Expr {
        node: Arc::new(Node::Conditional(clauses, else_.0)),
    })
}

/// S-expression of a tree, with each distinct leaf bound to a generated
/// name.
#[derive(Default)]
struct Lowering {
    /// Generated name and layer of each distinct leaf, in order of first use.
    bindings: Bindings,
    /// Position in `bindings` of each layer by its address, or of missing
    /// values under `None`.  The layers stay alive in `bindings`, so no
    /// address is reused while lowering.
    positions: HashMap<Option<*const ()>, usize>,
    /// Grid of the first leaf that has one.
    grid: Option<Grid>,
    /// Levels of nesting around the expression being lowered.
    depth: usize,
}

impl Lowering {
    fn expression(&mut self, node: &Node) -> anyhow::Result<Sexp> {
        self.nested(|lowering| {
            Ok(match node {
                Node::Number(number) => Sexp::Number(*number),
                Node::Leaf(leaf) => lowering.leaf(leaf),
                Node::Arithmetic(operator, operands) => {
                    let operands = flatten(operands, |node| match node {
                        Node::Arithmetic(inner, operands) if inner == operator => Some(operands),
                        _ => None,
                    });
                    let operands = operands
                        .into_iter()
                        .map(|operand| lowering.expression(operand))
                        .collect::<anyhow::Result<_>>()?;
                    list(operator, operands)
                }
                Node::Conditional(clauses, alternative) => {
                    let clauses = clauses
                        .iter()
                        .map(|(condition, value)| {
                            let clause =
                                vec![lowering.condition(condition)?, lowering.expression(value)?];
                            Ok(Sexp::List(clause))
                        })
                        .collect::<anyhow::Result<Vec<_>>>()?;
                    let alternative = list("else", vec![lowering.expression(alternative)?]);
                    list(
                        "cond",
                        clauses.into_iter().chain(iter::once(alternative)).collect(),
                    )
                }
            })
        })
    }

    fn condition(&mut self, condition: &Condition) -> anyhow::Result<Sexp> {
        self.nested(|lowering| {
            Ok(match condition {
                Condition::Comparison(operator, left, right) => list(
                    operator,
                    vec![lowering.expression(left)?, lowering.expression(right)?],
                ),
                Condition::Missing(operand) => {
                    list("missing?", vec![lowering.expression(operand)?])
                }
                Condition::Not(condition) => list("not", vec![lowering.condition(condition)?]),
                Condition::Logical(operator, operands) => {
                    let operands = flatten(operands, |condition| match condition {
                        Condition::Logical(inner, operands) if inner == operator => Some(operands),
                        _ => None,
                    });
                    let operands = operands
                        .into_iter()
                        .map(|operand| lowering.condition(operand))
                        .collect::<anyhow::Result<_>>()?;
                    list(operator, operands)
                }
            })
        })
    }

    /// Result of `lower` one level of nesting deeper.
    fn nested(
        &mut self,
        lower: impl FnOnce(&mut Self) -> anyhow::Result<Sexp>,
    ) -> anyhow::Result<Sexp> {
        ensure!(
            self.depth < MAX_DEPTH,
            "expression nests more than {MAX_DEPTH} levels deep"
        );
        self.depth += 1;
        let sexp = lower(self);
        self.depth -= 1;
        sexp
    }

    /// Name bound to `leaf`, `_0` for the first distinct leaf and so on.
    fn leaf(&mut self, leaf: &Leaf) -> Sexp {
        self.grid = self.grid.or(leaf.grid);
        let address = leaf
            .layer
            .as_ref()
            .map(|layer| Arc::as_ptr(layer).cast::<()>());
        let bindings = &mut self.bindings;
        let position = *self.positions.entry(address).or_insert_with(|| {
            bindings.push((format!("_{}", bindings.len()), leaf.layer.clone()));
            bindings.len() - 1
        });
        Sexp::Symbol(self.bindings[position].0.clone())
    }
}

/// Operands of an operator, with the operands of a first operand that
/// applies the same operator, according to `same`, in its place.  So
/// `(a + b) + c` becomes (+ a b c), which also applies from left to right,
/// and a long chain of operators nests no deeper than one.
fn flatten<'a, T>(
    operands: &'a [Arc<T>],
    same: impl Fn(&'a T) -> Option<&'a Vec<Arc<T>>>,
) -> Vec<&'a T> {
    let mut rests = Vec::new();
    let mut operands = operands;
    while let [first, rest @ ..] = operands
        && let Some(inner) = same(first)
    {
        rests.push(rest);
        operands = inner;
    }
    let rests = rests.into_iter().rev().flatten();
    operands.iter().chain(rests).map(AsRef::as_ref).collect()
}

/// `(operator operand ...)`.
fn list(operator: &str, operands: Vec<Sexp>) -> Sexp {
    Sexp::List(
        iter::once(Sexp::Symbol(operator.to_owned()))
            .chain(operands)
            .collect(),
    )
}
