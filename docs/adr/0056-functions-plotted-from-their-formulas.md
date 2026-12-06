# 56. Functions plotted from their formulas

**Status:** accepted

## Context

Maths and physics notes are full of functions whose graphs say more than
the formula does: where a curve crosses the axis, how a slider changes
it, what a surface looks like from the side. The app could already draw
a graph, but only as a TikZ picture or a pgfplots `axis` typed in LaTeX
(ADR 39): fixed once typed, slow to write, and not something to try
things out in. Students reach for a separate plotter for that, and the
graph reaches their notes as a screenshot, which can't be changed again.

HTML in the notes, which would have let a plotting library in, was
considered and rejected: a page is the app's own elements, not a web
page. What was asked for instead was a plotter of the app's own that
is very fast, takes formulas typed as formulas on a page are, works in
three dimensions too, and puts what it plots on the page.

## Decision

**A plotter of its own, a pane over the page** (Space i g, or *Plotter*
in the commands). Its formulas are down the left, one to a row, each
typed in the Simple syntax or LaTeX, as the formula switch chooses, and
kept as LaTeX, as every formula is (ADR 10). A row shows its formula
typeset until it is clicked. The plot is beside them and is drawn again
as each key is typed. The plotter's own plot, in the plane and in space,
is kept between sessions in the preferences.

**What a formula draws is read from its shape**, not chosen from a
list. `y = …` is a curve of x, `x = …` a curve of y, `r = …` polar,
`(…, …)` with a `t` a parametric curve and without one a point. An
equation in x and y is drawn where it holds, and an inequality is a
shaded region whose edge is dashed where the edge is not part of it.
`f(x) = …` defines a function the other rows can use, and `a = 2` is a
slider. A name nothing sets is offered as a slider rather than reported
as an error. A row that is only a number, such as `int_0^3 x^2 dx`,
shows its value.

**Formulas are compiled, then worked out many values at once.** The
LaTeX is parsed by the maths package's own reader (`aantekening_math`)
into an expression tree, folded and turned into a program of steps over
`Float64List`s. One pass works out a formula at every sample of the
view, rather than walking a tree once a point. Derivatives (`d/dx`,
`f'(x)`) are worked out symbolically. Sums, products and integrals run
their body over every term or quadrature point (Gauss–Legendre, with
infinite bounds mapped onto finite ones). Pieces (`{x<0: -x, x}`) and
restrictions are selected per sample.

* **Curves are sampled twice to a pixel.** Neighbours more than a pixel
  apart on the screen are halved together, all at once, up to twenty
  times. A jump such as tan's or floor's is drawn exactly to where it
  is, and a curve ends exactly where its domain does, so a semicircle
  meets the axis. Equations are traced by marching squares over cells
  of three pixels; parametric and polar curves are drawn at 4096
  points.
* **Points of interest are found, not guessed.** Zeros, turning
  points, the y-intercept and crossings of curves of x are found on 801
  samples and refined by halving or golden section. They show on the
  curve that was pressed, and a press near one takes it. A press on a
  curve takes hold of a point and drags it along the curve, its
  coordinates beside it.
* **It moves as the page does.** The wheel and two fingers scroll it,
  and Ctrl with the wheel or a pinch zooms about the pointer. The
  canvas's reading of a touchpad's stream became a class of its own
  (`TrackpadGesture`), which the plot uses too. Flutter's scale
  recognizer accepts a touchpad's pan and zoom whatever devices it is
  given, so the plot has a recognizer of its own and doesn't follow a
  touchpad twice.

**In space, the same formulas in three dimensions** (2D/3D above the
rows). `z = f(x, y)` and its like over the other two axes, surfaces in
u and v, curves in t and points are drawn in a box, −5 to 5 each way to
start with. The box turns with the hand when dragged, and the wheel or
a pinch zooms it.

* **Surfaces are sampled on a 100 × 100 grid**, normals from the grid,
  and the triangles are cut off at the box's walls (Sutherland–Hodgman).
* **Equations and inequalities in x, y and z** are drawn by marching
  tetrahedra on a 56³ grid: an equation draws its surface, and an
  inequality draws the solid where it holds, closed by caps where the
  box cuts it. `5cos(x) + 3cos(y) + cos(z) > 7` takes about 50 ms and is
  worked out again only when a formula, a slider or the zoom changes.
* **Drawn in one call, from the back forward.** The triangles are
  projected in perspective, sorted by depth with a counting sort and
  drawn with one `drawVertices`, with no depth buffer. Turning the plot
  only projects them again, since the shapes are cached. Shading is a
  key light from above and to one side, a fill from the viewer, a
  highlight, a darker back side and a fade towards the paper with depth,
  so the shape can be judged. Surfaces carry grid lines.

**A plot goes on the page as a plot**, from the plotter's *Put on page*:
a new element, `plot`, holding the plot itself — its formulas, their
colours, the sliders and the view or box and camera
(`PlotElement`, `PlotData` in `aantekening_core`). It is drawn again from
its formulas whenever it is shown, so it is sharp at any zoom, and it
is resized and turned like a picture. A double click on it, or *Edit
plot* in its menu, opens it in the plotter. Changes made there change
the element as they are typed, and closing the plotter leaves one undo
step for all of them. *Add as new plot* there puts what is plotted on
the page as another plot, beneath it, and takes back what was changed
of the one opened, so a plot is never lost to making the next. *As picture* puts a PNG of the plot on the page
instead, as large as it was shown, for a plot that should never change.

* **Printed at the printout's own sharpness.** A PDF of the page draws
  the plot from its formulas at the resolution the PDF is drawn at, and
  its formulas go into the PDF's text as LaTeX, as other formulas do.
* **Found and read.** The formulas are the plot's search text. In a
  page taken apart for machines (`PageDigest`), a plot is a picture
  that says whether it is in the plane or in space and lists its
  formulas, so `aantekening-mcp` reads it.
* **Made by an agent too.** `aantekening-mcp`'s `create_page` takes
  `plots`: each its formulas as LaTeX, whether it is in space, and the
  ranges along x, y and z. They are put to the right of the page's text,
  one beneath another, since the text box grows downward once the app
  lays it out and nothing knows how tall it will be before then.

All of it is a package of its own, `aantekening_plot`: the compiler, the
sampler, the view in the plane and in space, and painting a plot onto
any canvas for the page, the printout or a picture. It depends on the
core, the maths and the canvas, and nothing depends on it but the app.

## Consequences

* A page holding a plot, opened by a build from before this one, shows
  it as nothing, since unknown element types are skipped. If that build
  changes the page and saves it, the plot is lost.
* Plots in a PDF are pictures drawn at its resolution, not vector
  paths; their formulas are in its text.
* Sliders go from −10 to 10 and can't be given another range in the
  plotter yet. Parametric curves and surfaces always run over 0 to 2π.
* In space nothing is traced, and curves and points are drawn over
  surfaces rather than hidden behind them where they pass behind.
* Crossings are found between curves of x only, not between equations
  or curves of y.
