(in-package "GUI-DRIVER")

(defun click-other-application ()
  "Click over the window of xmessage until its button ends it."
  (let ((other (uiop:launch-program
                '("xmessage" "-geometry" "+950+600" "-buttons" "okay:0" "other"))))
    (unwind-protect
         (progn
           (unless (wait-until (lambda () (= (length (visible-windows)) 2)))
             (error "The window of the other application did not appear"))
           (loop for y from 605 to 680 by 8
                 while (uiop:process-alive-p other)
                 do (xd "mousemove" 970 y "click" 1 "sleep" ".1"))
           (when (uiop:process-alive-p other)
             (error "The other application gets no clicks")))
      (when (uiop:process-alive-p other)
        (uiop:terminate-process other)))))

(defun exercise ()
  (click 25 15 .3)
  (click 25 49 .3)
  (wait-for-log "MENU-BOUNDARY-PROBE :FIRST-ACTION")
  (click-other-application)
  (xd "windowfocus" *win*)
  (click 25 15 .3)
  (click 25 69 .3)
  (wait-for-log "MENU-BOUNDARY-PROBE :STOPPED"))
