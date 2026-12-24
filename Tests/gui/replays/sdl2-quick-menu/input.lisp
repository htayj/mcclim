(in-package "GUI-DRIVER")

(defun quick-click-heading (number)
  (click 25 15 .3)
  (when (or (search ":FIRST-ACTION" (app-log)) (search ":QUIT" (app-log)))
    (error "Click ~D on the heading ran an item of the menu" number))
  (unless (= (length (visible-windows)) 2)
    (error "Click ~D on the heading left ~D windows visible, not 2"
           number (length (visible-windows))))
  (click 600 300 .3)
  (unless (equal (visible-windows) (list *win*))
    (error "The menu is still visible after click ~D" number)))

(defun exercise ()
  (loop for number from 1 to 10
        do (quick-click-heading number))
  (click 25 15 .3)
  (click 25 69 .3)
  (wait-for-log "MENU-BOUNDARY-PROBE :STOPPED"))
