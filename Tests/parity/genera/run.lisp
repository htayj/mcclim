(load (merge-pathnames "../../../scripts/setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(let* ((*standard-output* (make-broadcast-stream))
       (*error-output* *standard-output*))
  (handler-bind ((warning #'muffle-warning))
    (asdf:load-system "mcclim-parity-genera")))
(assert-loaded-from-checkout)

(let ((entry (uiop:getenv "PARITY_ENTRY")))
  (uiop:quit (if (or (uiop:symbol-call "MCCLIM-PARITY-GENERA" entry)
                     (string= entry "PRINT-DISAGREEMENTS"))
                 0 1)))
