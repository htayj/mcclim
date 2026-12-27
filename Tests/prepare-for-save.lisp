(in-package #:clim-user)

(defun image-state ()
  (list (copy-list climi::*all-ports*)
        (sb-thread:list-all-threads)
        (directory #p"/proc/self/fd/*" :resolve-symlinks nil)
        (copy-list sb-alien::*shared-objects*)
        (copy-tree *default-server-path*) *default-frame-manager*
        *default-text-style* *undefined-text-style*
        (alexandria:hash-table-alist climi::*command-tables*)))

(let ((samples 0))
  (sb-int:encapsulate 'climi::display-sample-frame 'count
                      (lambda (function frame)
                        (funcall function frame)
                        (incf samples)))
  (unwind-protect
       (let ((before (image-state)))
         (dotimes (i 2)
           (clime:prepare-for-save)
           (assert (= samples (* 2 (1+ i))))
           (assert (equal before (image-state)))))
    (sb-int:unencapsulate 'climi::display-sample-frame 'count))
  (assert (sb-mop:class-finalized-p (find-class 'application-pane)))
  (assert (sb-mop:class-finalized-p (find-class 'text-field-pane))))

(defun display-ready-window (frame pane)
  (declare (ignore frame))
  (write-line "Ready" pane))

(defun check-visible (frame)
  (redisplay-frame-panes frame)
  (finish-output (frame-standard-output frame))
  (uiop:run-program '("xdotool" "search" "--sync" "--onlyvisible" "--name" "Ready window")))

(define-application-frame ready-window () ()
  (:menu-bar nil)
  (:pane :application :display-function 'display-ready-window)
  (:geometry :width 300 :height 200)
  (:top-level (check-visible)))

(defun check-window (backend)
  (assert (null climi::*all-ports*))
  (let ((port (find-port :server-path (list backend))))
    (unwind-protect
         (dotimes (i 2)
           (run-frame-top-level (make-application-frame 'ready-window :pretty-name "Ready window")
                                :port port))
      (destroy-port port)))
  (assert (null climi::*all-ports*)))
