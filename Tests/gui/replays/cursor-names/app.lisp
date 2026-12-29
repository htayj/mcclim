(in-package "CLIM-USER")

(defvar *failures* '())

(define-application-frame cursor-names () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil)
  (:geometry :left 40 :top 50 :width 200 :height 100))

(defun check (name success &rest values)
  (gui-log:note "~A: ~:[failed~;passed~] ~{~S~^ ~}" name success values)
  (unless success (push name *failures*)))

(defun warnings-of (function)
  (let ((count 0))
    (handler-bind ((warning (lambda (warning) (incf count) (muffle-warning warning))))
      (funcall function))
    count))

(defun shown-cursor (port name)
  "What the window system gets for NAME."
  (if (find-package "MCCLIM-SDL2")
      (funcall (find-symbol "MAP-SYSTEM-CURSOR" "MCCLIM-SDL2") name)
      (gethash (climb:known-pointer-cursor name)
               (funcall (find-symbol "CLX-PORT-CURSOR-TABLE" "CLIM-CLX") port))))

(defun check-names (frame)
  (let* ((pane (frame-standard-output frame))
         (port (port pane))
         (window (sheet-mirrored-ancestor pane))
         (pointer (port-pointer port)))
    (flet ((show (cursor) (climb:set-sheet-pointer-cursor port window cursor)))
      (check "31 names" (= 31 (length climb:*pointer-cursor-names*)))
      (dolist (name climb:*pointer-cursor-names*)
        (let ((count (warnings-of (lambda ()
                                    (show name)
                                    (setf (pointer-cursor pointer) name)
                                    (finish-output pane)))))
          (unless (and (zerop count) (shown-cursor port name))
            (check name nil count))))
      (check "NIL is the arrow" (and (zerop (warnings-of (lambda () (show nil))))
                                     (eql (shown-cursor port nil) (shown-cursor port :arrow))))
      (check "One warning for an unknown name"
             (= 1 (warnings-of (lambda () (show :busy) (show :no-such-cursor) (show :no-such-cursor)))))
      (check "It is the arrow"
             (and (eql (shown-cursor port :no-such-cursor) (shown-cursor port :arrow))
                  (not (eql (shown-cursor port :busy) (shown-cursor port :arrow)))))
      (check "One more for another name" (= 1 (warnings-of (lambda () (show :another-cursor)))))
      (let ((pattern (make-pattern #2A((0 1) (1 0)) (list +black+ +white+))))
        (check "One warning for a pattern that no backend shows"
               (= 1 (warnings-of (lambda () (show pattern) (show pattern)))))))))

(define-cursor-names-command (com-check) ()
  (sleep 3)
  (check-names *application-frame*)
  (frame-exit *application-frame*))

(defmethod read-frame-command ((frame cursor-names) &key stream)
  (declare (ignore stream))
  '(com-check))

(run-frame-top-level (make-application-frame 'cursor-names))
(gui-log:note "FAILED ~S" *failures*)
(gui-log:leave :code (if *failures* 1 0))
