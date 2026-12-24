(in-package "GUI-DRIVER")

(defun mouse-captured-p ()
  (string= "MOUSE captured"
           (first (last (remove-if-not (lambda (line) (uiop:string-prefix-p "MOUSE " line))
                                       (uiop:split-string (app-log)
                                                          :separator '(#\Newline)))))))

(defun exercise ()
  (click 25 15 .3)
  (click 25 49 .3)
  (wait-for-log "MENU-BOUNDARY-PROBE :FIRST-ACTION")
  (click 600 300 .3)
  (unless (wait-until (lambda () (not (mouse-captured-p))) :timeout 3)
    (error "The mouse is still captured after the menu closed"))
  (click 25 15 .3)
  (click 25 69 .3)
  (wait-for-log "MENU-BOUNDARY-PROBE :STOPPED"))
