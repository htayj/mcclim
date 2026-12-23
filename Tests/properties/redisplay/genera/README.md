# Redisplay probes for Genera

The forms behind `Documentation/Fork/reports/fix-render.md`, and what CLIM 72.0
on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    for f in start advance stop; do
      ./oracle.sh eval ../../Tests/properties/redisplay/genera/$f.lisp
    done
    ./oracle.sh down

- `advance`: `text-size`, `stream-string-width` and the cursor after writing a
  string at 50,60.
