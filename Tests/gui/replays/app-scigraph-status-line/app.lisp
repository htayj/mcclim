(defpackage #:status-line-probe
  (:use #:clim #:clim-lisp))

(in-package #:status-line-probe)

(defun log-probe (control &rest arguments)
  (format *trace-output* "~&PROBE ~?~%" control arguments)
  (finish-output *trace-output*))

(define-application-frame status-line-probe ()
  ((status-line :initform (dwim::make-status-line nil) :accessor dwim::status-line))
  (:menu-bar nil)
  (:panes (status (make-pane 'application-pane))
          (origin (make-pane 'push-button
                             :label "Origin"
                             :activate-callback (lambda (gadget)
                                                  (declare (ignore gadget))
                                                  (show-status 0 0))))
          (scroll (make-pane 'push-button
                             :label "Scroll"
                             :activate-callback (lambda (gadget)
                                                  (declare (ignore gadget))
                                                  (show-status 300 200))))
          (quit (make-pane 'push-button
                           :label "Quit"
                           :activate-callback (lambda (gadget)
                                                (declare (ignore gadget))
                                                (frame-exit *application-frame*)))))
  (:layouts (default (vertically ()
                       (100 (horizontally ()
                              (600 (scrolling (:scroll-bars nil) status))))
                       (40 (horizontally () origin scroll quit))))))

(defun show-status (x y)
  (let* ((frame *application-frame*)
         (pane (find-pane-named frame 'status)))
    (window-clear pane)
    (draw-point* pane 1500 900)
    (finish-output pane)
    (setf (window-viewport-position pane) (values x y)
          (dwim::status-line frame) (dwim::make-status-line pane))
    (dwim::set-status-line frame 'dwim::status-line-process "Reading")
    (dwim::set-status-line frame 'dwim::status-line-progress "Lines")
    (dwim::note-progress 3 4 frame)
    (dwim::note-progress 1 2 frame)
    (finish-output pane)
    (log-probe "status at ~D ~D" x y)))

(setf dwim::*status-line-sheet-lock* (clim-sys:make-lock "status line"))

(run-frame-top-level (make-application-frame 'status-line-probe))
