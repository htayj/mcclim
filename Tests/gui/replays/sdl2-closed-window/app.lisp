(in-package "CLIM-INTERNALS")

(defvar *loop-errors* '())
(defvar *caller-errors* '())
(defvar *disown-at-mirror* nil)
(defvar *names* '("CHANGE-WINDOW-SIZE" "CHANGE-WINDOW-TITLE" "CHANGE-WINDOW-ICON"
                  "PREPARE-SURFACE" "HIDE-WINDOW" "SHOW-WINDOW" "MINIMIZE-WINDOW"
                  "MAXIMIZE-WINDOW" "RESTORE-WINDOW" "RAISE-WINDOW"))

(defun sdl2-symbol (name)
  (find-symbol name "MCCLIM-SDL2"))

(defclass probe (sheet-mute-repainting-mixin standard-sheet-input-mixin
                 sheet-mute-output-mixin sheet-translation-mixin
                 sheet-parent-mixin sheet-leaf-mixin
                 unmanaged-sheet-mixin top-level-sheet-mixin mirrored-sheet-mixin
                 basic-sheet)
  ())

(define-application-frame sdl2-closed-window () ()
  (:menu-bar nil)
  (:pane :application)
  (:geometry :left 0 :top 0 :width 300 :height 200))

(defun note-errors (name function)
  (setf *loop-errors* '() *caller-errors* '())
  (handler-case (funcall function)
    (error (condition) (push condition *caller-errors*)))
  (funcall (sdl2-symbol "SDL2-PING") :synchronize t)
  (gui-log:note "CLOSED-WINDOW ~A: ~D errors" name
                (+ (length *loop-errors*) (length *caller-errors*)))
  (dolist (condition (append *loop-errors* *caller-errors*))
    (gui-log:note "~A" condition)))

(defun wait-for-pointer (sheet)
  (loop repeat 1000
        for mirror = (funcall (sdl2-symbol "SDL2-GET-MOUSE-FOCUS") :synchronize t)
        until (and mirror (eq mirror (sheet-direct-mirror sheet)))
        do (sleep 1/100)
        finally (gui-log:note "CLOSED-WINDOW pointer ~:[missing~;inside~]" mirror)))

(defun check-requests ()
  (setf (symbol-value (sdl2-symbol "*IGNORE-LOOP-ERRORS*")) t)
  (sb-int:encapsulate 'process-next-event 'closed-window
    (lambda (function &rest arguments)
      (handler-bind ((error (lambda (condition) (push condition *loop-errors*))))
        (apply function arguments))))
  (sb-int:encapsulate 'sheet-direct-mirror 'closed-window
    (lambda (function sheet)
      (prog1 (funcall function sheet)
        (when (eq sheet *disown-at-mirror*)
          (setf *disown-at-mirror* nil)
          (sheet-disown-child (sheet-parent sheet) sheet)))))
  (let* ((graft (find-graft))
         (port (port graft))
         (sheet (make-instance 'probe :region (make-rectangle* 0 0 400 400)))
         (icon (funcall (sdl2-symbol "SDL2-ENSURE-IMAGE") port
                        (make-instance 'image-pattern
                                       :array (make-array '(16 16)
                                                          :element-type '(unsigned-byte 32)
                                                          :initial-element #xff336699))
                        :synchronize t)))
    (sheet-adopt-child graft sheet)
    (gui-log:note "CLOSED-WINDOW open")
    (wait-for-pointer sheet)
    (let ((mirror (sheet-direct-mirror sheet)))
      (note-errors "cursor" (lambda ()
                              (let ((*disown-at-mirror* sheet))
                                (set-sheet-pointer-cursor port sheet :busy))))
      (note-errors "geometry" (lambda ()
                                (set-mirror-geometry port sheet (make-rectangle* 0 0 9 9))))
      (dolist (name *names*)
        (note-errors name
                     (lambda ()
                       (apply (sdl2-symbol name) mirror
                              (cond ((equal name "CHANGE-WINDOW-SIZE") (list 0 0 10 10))
                                    ((equal name "CHANGE-WINDOW-TITLE") (list "closed"))
                                    ((equal name "CHANGE-WINDOW-ICON") (list icon))))))))))

(sb-thread:make-thread
 (lambda () (run-frame-top-level (make-application-frame 'sdl2-closed-window))))
(sleep 1)
(if (find-package "MCCLIM-SDL2")
    (check-requests)
    (gui-log:note "CLOSED-WINDOW open"))
(gui-log:note "CLOSED-WINDOW done")
(sleep 1/2)
(sb-ext:exit :code 0 :abort t)
