# 57. Vectors and matrices as formulas of their numbers

**Status:** accepted

## Context

The plotter (ADR 56) works with numbers: each formula is compiled into a
program over arrays of numbers, worked out at thousands of points at
once. Linear algebra was asked for next — the user starts physics, where
vectors, matrices and their eigenvalues are everyday — and a plotter
that could not draw a vector, or show what a matrix does to the plane,
would send them elsewhere for it.

Values of another kind — vectors and matrices flowing through the
evaluator beside numbers — would mean a second evaluator, or making the
fast one slower for every formula.

## Decision

**A vector or a matrix is compiled into a formula for each of its
numbers**, before anything is worked out. `A v`, with `A = mat(a, 2; 3,
4)` and `v = vec(1, 2)`, becomes two formulas, `a·1 + 2·2` and
`3·1 + 4·2`, which fold to numbers where they are numbers and keep the
slider where there is one. The evaluator never sees a vector, so it is
as fast as it was, and sliders, `t` and derivatives work in vectors and
matrices without anything new. `linear.dart` in `aantekening_plot` holds
the `LinearCompiler`, with its `ScalarValue`, `VectorValue` and
`MatrixValue`.

* **Products and sums** as they are written: a number times anything, a
  matrix times a vector or a matrix, `\cdot` between vectors as the dot
  product, `\times` as the cross product, sums of things alike.
* **Determinants and inverses as formulas**: cofactors and the adjugate
  over the determinant, up to 4×4, so `det(A)` with a slider in A is a
  formula of the slider. `A^T`, `A^{-1}`, whole powers, `\operatorname{tr}`,
  a vector's length between bars, a `vmatrix` as its determinant.
* **Eigenvalues by number**, since they are no formula of the entries in
  general: the characteristic polynomial by Faddeev and LeVerrier, its
  roots by Durand and Kerner, eigenvectors by row reduction. `eig(A)` is
  a formula of its own, shown, not used in others.
* **Anywhere a number is wanted.** The scalar compiler asks a hook first,
  for each part of a formula, whether it has vectors or matrices in it;
  if it does, and comes to a number, that number is the part. So
  `y = \det(A)\,x` is a curve, and `\vec{n}\cdot(x, y, z) = 1` is an
  equation — a plane — read as any equation is. A fenced list after a
  function, `\gcd(4, 6)`, is its arguments, not a vector; `cases` is not
  a matrix.

**What it draws follows from what it comes to**: a vector is an arrow
from the origin; a vector of `t` to the first power alone is a line,
drawn as far as the plot goes (its derivative by `t` is its direction);
of a higher power, a curve. A matrix as large as the plot has dimensions
is drawn as the map it is — in the plane the grid as it takes it, the
unit square's image shaded, its columns as arrows; in space its three
columns and the cube it takes the unit cube to. `eig(A)` draws the
lines of its real eigenvectors, dashed. A row whose vector or matrix is
worked out, not written out, shows its value typeset beneath it.

`eig` joins the Simple syntax's operator names.

## Consequences

* Formulas grow with the matrix: a 4×4 inverse is sixteen formulas of
  cofactors. Folded where they are numbers, they cost nothing to draw;
  with sliders in every entry they are still worked out once per frame,
  not per pixel.
* Vectors are drawn from the origin and carry no labels; points, `(1, 2)`
  alone, are as they were.
* In 3D the names `u` and `v`, over which surfaces are drawn, may name
  vectors; a surface then cannot use them as its parameters.
