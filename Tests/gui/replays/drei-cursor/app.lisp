(defpackage #:drei-cursor
  (:use #:clim #:clim-lisp))

(in-package #:drei-cursor)

(defvar *log* *trace-output*)

(define-application-frame drei-cursor () ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'drei:drei-gadget-pane))
          (quit :push-button :label "Quit"
                             :activate-callback (lambda (gadget)
                                                  (frame-exit (gadget-client gadget)))))
  (:layouts (default (vertically ()
                       (200 (scrolling (:width 300 :height 200) editor))
                       (40 quit)))))

(defvar *gestures* 0)
(defvar *recorded* nil)

(defmethod drei:display-drei-view-cursor :after
    ((pane drei:drei-gadget-pane) view (cursor drei::point-cursor))
  (when (stream-recording-p pane)
    (setf *recorded* (and (plusp (output-record-count cursor))
                          (round (bounding-rectangle-min-x cursor))))))

(defmethod drei:handle-gesture :around ((pane drei:drei-gadget-pane) gesture)
  (declare (ignore gesture))
  (setf *recorded* nil)
  (multiple-value-prog1 (call-next-method)
    (format *log* "~&GESTURE ~D LENGTH ~D CURSOR ~D.~%"
            (incf *gestures*) (length (gadget-value pane)) (or *recorded* -1))
    (finish-output *log*)))

(run-frame-top-level (make-application-frame 'drei-cursor))
