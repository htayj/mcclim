(probe
 (probe-round-trip '(1 1) '((sequence integer) :separator #\Space))
 (probe-round-trip '(1 1) '((sequence integer) :separator #\|))
 (probe-round-trip '(1 1) '((sequence integer) :separator #\:))
 (probe-round-trip '(1 1) '((sequence integer) :separator #\;))
 (probe-round-trip '(1/2 3) '((sequence rational) :separator #\Space)))
