(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.grafts
  :in :mcclim.ledger)

(test ledger.with-graft-locked
  "The macro takes (GRAFT), locks the graft of a sheet and runs without one."
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((sheet (frame-top-level-sheet frame)))
      (is (eql 3 (with-graft-locked (sheet) (declare (optimize speed)) 3)))
      (let ((inside (bt:make-semaphore))
            (order '()))
        (let ((other nil))
          (with-graft-locked (sheet)
            (setf other (start-own-process
                         (lambda ()
                           (bt:signal-semaphore inside)
                           (with-graft-locked (sheet) (push :other order)))))
            (bt:wait-on-semaphore inside)
            (sleep 0.05)
            (with-graft-locked (sheet) (push :nested order))
            (push :first order))
          (join-own-process other))
        (is (equal '(:other :first :nested) order)))))
  (let ((loose (make-instance 'climi::basic-sheet)))
    (is (eql 4 (with-graft-locked (loose) 4)))))
