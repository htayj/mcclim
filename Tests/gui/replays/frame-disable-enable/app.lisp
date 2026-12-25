(defpackage #:frame-disable-enable
  (:use #:clim #:clim-lisp))

(in-package #:frame-disable-enable)

(defvar *log* (sb-sys:make-fd-stream 1 :output t :buffering :full))
(defvar *report-lock* (clim-sys:make-lock "report"))

(defun report (control &rest arguments)
  (clim-sys:with-lock-held (*report-lock*)
    (format *log* "FRAME-VISIBILITY ~?~%" control arguments)
    (finish-output *log*)))

(defmethod dispatch-event :before
    ((sheet climi::top-level-sheet-pane) (event climb:window-map-event))
  (report "event map"))

(defmethod dispatch-event :before
    ((sheet climi::top-level-sheet-pane) (event climb:window-unmap-event))
  (report "event unmap"))

(define-application-frame frame-disable-enable ()
  ()
  (:pretty-name "McCLIM Frame Visibility")
  (:menu-bar t)
  (:pane :application))

(defun toggle (count)
  (loop repeat count
        do (disable-frame *application-frame*)
           (enable-frame *application-frame*))
  (report "toggled ~D" count))

(define-frame-disable-enable-command (com-once :menu "Once") ()
  (toggle 1))

(define-frame-disable-enable-command (com-twice :menu "Twice") ()
  (toggle 2))

(define-frame-disable-enable-command (com-state :menu "State") ()
  (report "state ~S ~S" (frame-state *application-frame*)
          (sheet-enabled-p (frame-top-level-sheet *application-frame*))))

(define-frame-disable-enable-command (com-quit :menu "Quit") ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'frame-disable-enable :width 300 :height 200))
(report "stopped")
