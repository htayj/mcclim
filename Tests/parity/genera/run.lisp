(load (merge-pathnames "../../../scripts/setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(let* ((*standard-output* (make-broadcast-stream))
       (*error-output* *standard-output*))
  (handler-bind ((warning #'muffle-warning))
    (asdf:load-system "mcclim-parity-genera")))
(assert-loaded-from-checkout)

(end-run (uiop:symbol-call "MCCLIM-PARITY-GENERA" (uiop:getenv "PARITY_ENTRY")))
