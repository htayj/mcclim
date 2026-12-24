(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.streams
  :in :mcclim.ledger)

(defclass proxy-stream ()
  ())

(defmethod streamp ((object proxy-stream))
  t)

(test ledger.streamp
  "STREAMP can be specialized, and agrees with Common Lisp on other objects."
  (is (typep #'streamp 'generic-function))
  (is-true (streamp (make-instance 'proxy-stream)))
  (is-true (streamp *standard-output*))
  (is-false (streamp 5))
  (is-false (streamp nil))
  (is (eq 'clim:streamp 'clim-lisp:streamp))
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((pane (find-pane-named frame 'plain)))
      (is-true (streamp pane))
      (is-true (streamp (make-instance 'standard-encapsulating-stream
                                       :stream pane))))))

(test ledger.stream-names
  "The names of the stream chapter are external in CLIM-LISP."
  (dolist (name '("STREAMP" "STREAM-PATHNAME" "STREAM-TRUENAME"))
    (multiple-value-bind (in-clim-lisp status) (find-symbol name :clim-lisp)
      (is (eq :external status))
      (is (eq in-clim-lisp (find-symbol name :clim))))))
