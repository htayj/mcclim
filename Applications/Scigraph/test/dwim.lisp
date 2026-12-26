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
