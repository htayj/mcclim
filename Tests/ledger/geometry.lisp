(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.geometry
  :in :mcclim.ledger)

(test ledger.bounding-rectangle-edges
  "The names of single edges agree with the four edges."
  (let ((box (make-bounding-rectangle 10 20 40 60)))
    (is (equal '(10 20 40 60)
               (list (clim:bounding-rectangle-left box) (clim:bounding-rectangle-top box)
                     (clim:bounding-rectangle-right box) (clim:bounding-rectangle-bottom box))))))

(test ledger.bounding-rectangle-center
  (let ((box (make-bounding-rectangle 10 20 41 60)))
    (is (equal '(51/2 40) (multiple-value-list (clim:bounding-rectangle-center* box))))
    (multiple-value-bind (x y) (point-position (clim:bounding-rectangle-center box))
      (is (equal '(51/2 40) (list x y))))
    (is (equalp '(10.0 10.0) (multiple-value-list
                         (clim:bounding-rectangle-center* (make-ellipse* 10 10 5 0 0 5)))))))

(test ledger.bounding-rectangle-set-position
  "A bounding rectangle is moved in place; a line is refused."
  (let ((box (make-bounding-rectangle 10 20 41 60)))
    (is (eq box (clim:bounding-rectangle-set-position box 100 200)))
    (is (equal '(100 200 131 240) (multiple-value-list (bounding-rectangle* box)))))
  (signals error (clim:bounding-rectangle-set-position (make-line* 1 2 3 4) 100 200)))

(test ledger.fix-coordinate
  "Half a unit rounds up, on both sides of zero."
  (loop for (from to) in '((0 0) (-1 -1) (0.4 0) (0.5 1) (1.5 2) (2.5 3) (-0.5 0) (-0.6 -1)
                           (-1.5 -1) (1/2 1) (-3/2 -1) (2.5d0 3))
        do (is (eql to (clim:fix-coordinate from))))
  (signals error (clim:fix-coordinate nil))
  (let ((a 1.5) (b 2) (c -0.7))
    (is (eql -1 (clim:fix-coordinates a b c)))
    (is (equal '(2 2 -1) (list a b c))))
  (is (null (clim:fix-coordinates))))

(test ledger.translate-coordinates
  "Each pair is moved in place and each offset is evaluated once."
  (macrolet ((check (operator)
               `(let ((a 1) (b 2) (pair (list 3 4)) (n 0))
                  (is (eql 24 (,operator (incf n 10) 20 a b (first pair) (second pair))))
                  (is (equal '(11 22 (13 24) 10) (list a b pair n))))))
    (check clim:translate-coordinates)
    (check clim:translate-positions))
  (signals error (macroexpand-1 '(clim:translate-coordinates 1 2 a)))
  (signals error (macroexpand-1 '(clim:translate-positions 1 2 a b c))))
