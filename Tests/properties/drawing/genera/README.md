# Drawing probes for Genera

The forms behind `Documentation/Fork/reports/drawing-options.md`, and what CLIM 72.0
on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    ./oracle.sh eval ../../Tests/properties/render/genera/start.lisp
    for f in options unions; do
      ./oracle.sh eval ../../Tests/properties/drawing/genera/$f.lisp
    done
    ./oracle.sh eval ../../Tests/properties/render/genera/stop.lisp
    ./oracle.sh down

- `options`: whether an assignment in the body of `with-drawing-options` is undone, with
  the option equal to the current value, another one, or not given; and the components of
  the text style in the body.
- `unions`: the type of a union, and the pixels that it paints, with the pixel values in
  the window. An error is the answer where a union cannot be made.
