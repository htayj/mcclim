(in-package #:scigraph.test)

(in-suite :scigraph)

(test dwim.with-input-context.variables
  "The variable for the gesture is optional and belongs to the list of variables."
  (flet ((variables (variables)
           (third (macroexpand-1 `(dwim:with-input-context (integer) ,variables
                                      (read)
                                    (t 1))))))
    (is (equal '(object type) (variables '(object type))))
    (is (equal '(object type gesture) (variables '(object type gesture))))))

(test dwim.clock.sleeps-after-an-error
  "The clock waits between two updates of the status lines, also when they fail."
  (let ((dwim::*time-type* :no-such-type) (naps '()))
    (signals error (dwim::time-string))
    (catch 'awake
      (dwim::clock-top-level 20 (lambda (seconds)
                                  (push seconds naps)
                                  (when (= 3 (length naps))
                                    (throw 'awake nil)))))
    (is (equal '(20 20 20) naps))))
