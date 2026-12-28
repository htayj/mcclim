# Drawing probes for Genera

The forms behind `Documentation/Fork/reports/drawing-options.md`, and what CLIM 72.0
on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    ./oracle.sh eval ../../Tests/properties/render/genera/start.lisp
    for f in options unions oval; do
      ./oracle.sh eval ../../Tests/properties/drawing/genera/$f.lisp
    done
    ./oracle.sh eval ../../Tests/properties/render/genera/stop.lisp
    ./oracle.sh down

- `options`: whether an assignment in the body of `with-drawing-options` is undone, with
  the option equal to the current value, another one, or not given; and the components of
  the text style in the body.
- `unions`: the type of a union, and the pixels that it paints, with the pixel values in
  the window. An error is the answer where a union cannot be made.
- `oval`: the edges of the records of ovals around 100, 100, the first and last inked pixel
  counted from the center, and the edges of `:oval` borders around a rectangle at 60, 60.
  The report is `Documentation/Fork/reports/ovals-and-item-lists.md`.

The answers name an error by keywords: `(:error :no-method OPERATION CLASS...)`, otherwise the
type of the condition. The function `refusal` in the probe makes them from the message, so a later
run compares alike. The answers of `unions` were first recorded with the text of the messages and
rewritten by hand. A later run on Genera gave the same.
