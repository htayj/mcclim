(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(defun note (text)
  (format *log* "~&NOTE ~A~%" text)
  (finish-output *log*))

(clim-listener:run-listener :debugger nil)
