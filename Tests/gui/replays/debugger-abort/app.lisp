(in-package "CLIM-DEBUGGER")

(defvar *log* *trace-output*)

(defmethod (setf returned-restart) :before (restart (frame clim-debugger))
  (format *log* "~&Selected restart #~D ~A~%"
          (position restart (restarts (the-condition frame)))
          (restart-name restart))
  (finish-output *log*))

(clim-listener:run-listener :width 840 :height 580)
(format *log* "~&Listener stopped~%")
(finish-output *log*)
