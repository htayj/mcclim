(in-package #:gui-driver)

(defun window-named (name)
  (or (wait-until (lambda ()
                    (first (ignore-errors
                            (xd "search" "--onlyvisible" "--name" (format nil "^~A$" name))))))
      (error "There is no window ~A" name)))

(defun geometry (window)
  "The place and size of WINDOW."
  (loop for line in (rest (xd "getwindowgeometry" window))
        for numbers = (uiop:split-string (subseq line (+ 2 (position #\: line)))
                                         :separator ", x")
        collect (parse-integer (first numbers))
        collect (parse-integer (second numbers))))

(defun check-owner (notice window)
  "The window manager puts NOTICE over the window that it is told as its owner."
  (let ((line (uiop:run-program (list "xprop" "-id" notice "WM_TRANSIENT_FOR")
                                :output '(:string :stripped t))))
    (assert (search (format nil "0x~(~X~)" (parse-integer window)) line)
            () "~A is the wrong owner" line)))

(defun check-over-middle (notice window)
  (destructuring-bind (x y width height) (geometry notice)
    (destructuring-bind (left top outer-width outer-height) (geometry window)
      (format t "~&Notice ~D ~D ~D ~D, window ~D ~D ~D ~D~%"
              x y width height left top outer-width outer-height)
      (assert (and (< (abs (- (+ x (/ width 2)) (+ left (/ outer-width 2)))) 25)
                   (< (abs (- (+ y (/ height 2)) (+ top (/ outer-height 2)))) 25))
              () "The notice is not over the middle of its window"))))

(defun answer (name window answer &rest keys)
  "Press KEYS in the notice NAME. All but the last leave it open."
  (let ((*win* (window-named name)))
    (settle)
    (pause .3)
    (check-owner *win* window)
    (unless (equal (window-manager) "i3")
      (check-over-middle *win* window))
    (snap name)
    (loop for (key . more) on keys
          do (key key)
             (when more
               (settle)
               (pause .3)
               (assert (not (search (format nil "ANSWER ~A" name) (app-log)))
                       () "~A closed the notice ~A" key name)))
    (wait-for-log (format nil "ANSWER ~A ~S" name answer))))

;;; The driver gives the keyboard only to the frames. The notices must get it without help.
(defun exercise ()
  (let ((frame (window-named "Notices")))
    (key "ctrl+q")
    (answer "return" frame :exit "Tab" "Return")
    (answer "escape" frame :abort "Escape")
    (answer "names" frame :exit "End")
    (answer "no-abort" frame :exit "Escape" "Return")
    (wait-for-log "BUSY")
    (dolist (name '("Beside" "Notices"))
      (xd (if (window-manager) "windowactivate" "windowfocus") (window-named name))
      (pause .3))
    (with-open-file (stream (path "focused" "txt") :direction :output)
      (write-line "focused" stream))
    (answer "late" frame :exit "Return")
    (answer "associated" (window-named "Beside") :abort "Escape")
    (wait-for-log "DONE")))
