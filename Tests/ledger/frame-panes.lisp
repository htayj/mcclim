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

(define-application-frame viewport-frame ()
  ()
  (:menu-bar nil)
  (:panes (scrolled :application :scroll-bars :both)
          (fixed :application :scroll-bars nil))
  (:layouts (default (vertically () (1/2 scrolled) (1/2 fixed)))))

(test ledger.window-viewport-position
  "The viewport is where the pane was scrolled to."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (flet ((viewport-position ()
               (mapcar #'round (multiple-value-list (window-viewport-position pane)))))
        (is (equal '(0 0) (viewport-position)))
        (draw-rectangle* pane 0 0 1500 2010)
        (finish-output pane)
        (is (equal '(0 0) (viewport-position)))
        (setf (window-viewport-position pane) (values 40 300))
        (is (equal '(40 300) (viewport-position)))
        (scroll-extent pane 0 0)
        (is (equal '(0 0) (viewport-position)))))
    (let ((pane (find-pane-named frame 'fixed)))
      (draw-rectangle* pane 0 0 1500 2010)
      (finish-output pane)
      (setf (window-viewport-position pane) (values 40 300))
      (is (equal '(0 0) (multiple-value-list (window-viewport-position pane)))))))
