(in-package "CLIM-DEBUGGER")

(defmethod (setf returned-restart) :before (restart (frame clim-debugger))
  (gui-log:note "Selected restart #~D ~A"
                (position restart (restarts (the-condition frame)))
                (restart-name restart)))

(clim-listener:run-listener :width 840 :height 580)
(gui-log:note "Listener stopped")
