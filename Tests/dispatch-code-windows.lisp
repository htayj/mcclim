(in-package "CLIM-SPEED")

(defparameter *windows*
  '("Open and close a window" "Open and close a window of gadgets" "Open another window"
    "Type a key in a field of a dialog" "Open a dialog of 8 questions" "Open a menu of 40 items"
    "Type a key in a text editor of 100 lines" "Type a command with two arguments"))

(defun open-each-window (backend)
  (setf clim-sys:*multiprocessing-p* nil
        climi::*default-server-path* (list backend))
  (when (eq backend :sdl2)
    (set (uiop:find-symbol* "*MULTIPROCESSING-P*" "MCCLIM-SDL2") nil))
  (sb-int:with-float-traps-masked (:invalid :divide-by-zero :overflow :underflow :inexact)
    (setf *port* (find-port :server-path (list backend)))
    (dolist (name *windows*)
      (run-action (or (find name *actions* :key #'action-name :test #'string=)
                      (error "There is no action ~S" name))
                  :count))))
