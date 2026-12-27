(in-package "GUI-DRIVER")

(defun take-keyboard ()
  "Without a window manager only a click gives the interactor the keyboard on CLX."
  (xd "windowfocus" *win*)
  (click 300 180))

(defun exercise ()
  (loop for (visibility expected) in '(("Default" "DEFAULT :OFF") ("Off" "OFF :OFF")
                                       ("On" "ON :ON") ("Nil" "NIL NIL"))
        do (take-keyboard)
           (enter (format nil "Open ~A" visibility))
           (wait-for-log (format nil "CURSOR ~A" expected))
           (unless (wait-until (lambda () (equal (visible-windows) (list *win*))))
             (error "The window stream stays open"))
           (settle))
  (take-keyboard)
  (enter "Quit")
  (wait-for-log "STOPPED"))
