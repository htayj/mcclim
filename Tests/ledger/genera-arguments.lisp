(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.genera-arguments
  :in :mcclim.ledger)

(define-command-table genera-arguments-table)
(define-command (com-genera-arguments :command-table genera-arguments-table) ())

(define-application-frame genera-arguments-frame ()
  ()
  (:panes (plain :application :scroll-bars nil))
  (:layouts (default plain)))

(test ledger.genera-arguments.frame-properties
  "Without a property the accessor reads and replaces the whole property list."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (setf (frame-properties frame) (list :a 1 :b 2))
    (is (equal '(:a 1 :b 2) (frame-properties frame)))
    (is (= 2 (frame-properties frame :b)))
    (setf (frame-properties frame :b) 3)
    (is (equal '(:a 1 :b 3) (frame-properties frame)))))

(test ledger.genera-arguments.port-properties
  "Without an indicator the accessor reads and replaces the whole property list."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (let* ((port (port frame))
           (old (port-properties port)))
      (is (eq (getf old :frame-managers) (port-properties port :frame-managers)))
      (setf (port-properties port) (list* :x 1 old))
      (is (= 1 (port-properties port :x)))
      (setf (port-properties port :x) 2)
      (is (= 2 (getf (port-properties port) :x)))
      (setf (port-properties port) old)
      (is (null (port-properties port :x))))))

(test ledger.genera-arguments.find-pane-named
  "A missing pane is an error unless ERRORP is false."
  (with-ledger-frame (frame 'genera-arguments-frame)
    (is (eq 'plain (pane-name (find-pane-named frame 'plain))))
    (is (eq (find-pane-named frame 'plain) (find-pane-named frame 'plain nil)))
    (is (null (find-pane-named frame 'missing nil)))
    (signals error (find-pane-named frame 'missing t))
    (signals error (find-pane-named frame 'missing))))
