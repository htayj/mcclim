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

(defun call-with-scrolled-pane (continuation)
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (draw-rectangle* pane 0 0 1500 2010)
      (finish-output pane)
      (setf (window-viewport-position pane) (values 40 300))
      (funcall continuation pane))))

(defmacro with-scrolled-pane ((pane) &body body)
  "Run BODY with a pane that shows its contents from 40 300."
  `(call-with-scrolled-pane (lambda (,pane) ,@body)))

(defun rounded-edges (region)
  (mapcar #'round (multiple-value-list (bounding-rectangle* region))))

(defun visible-edges (pane)
  (multiple-value-bind (width height)
      (bounding-rectangle-size (sheet-region (pane-viewport pane)))
    (mapcar #'round (list 40 300 (+ 40 width) (+ 300 height)))))

(test ledger.window-viewport
  "The viewport of a pane is the part of the pane that it shows."
  (with-scrolled-pane (pane)
    (is (equal (visible-edges pane) (rounded-edges (window-viewport pane)))))
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'fixed)))
      (is (region-equal (sheet-region pane) (window-viewport pane))))))

(test ledger.scrolled-text-margins
  "The margins of the text stay where they are when the pane is scrolled."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (draw-rectangle* pane 0 0 1500 2010)
      (finish-output pane)
      (let ((page (rounded-edges (stream-page-region pane)))
            (margin (stream-text-margin pane)))
        (setf (window-viewport-position pane) (values 40 300))
        (is (equal page (rounded-edges (stream-page-region pane))))
        (is (= margin (stream-text-margin pane)))
        (setf (stream-cursor-position pane) (values 80 320))
        (terpri pane)
        (is (= (first page) (round (stream-cursor-position pane))))))))
