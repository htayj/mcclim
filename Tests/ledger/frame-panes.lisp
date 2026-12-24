(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.frame-panes
  :in :mcclim.ledger)

(test ledger.frame-panes-initarg
  "A frame has the panes it was made with until its own layout replaces them."
  (let* ((pane (make-instance 'climi::basic-pane))
         (frame (make-application-frame 'stream-options-frame :panes pane)))
    (is (eq pane (frame-panes frame)))
    (is (null (frame-panes (make-application-frame 'stream-options-frame)))))
  (with-ledger-frame (frame 'stream-options-frame
                            :panes (make-instance 'climi::basic-pane))
    (is (not (null (find-pane-named frame 'plain))))
    (is (sheet-ancestor-p (find-pane-named frame 'plain) (frame-panes frame)))))
