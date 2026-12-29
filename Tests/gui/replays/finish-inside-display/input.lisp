(in-package "GUI-DRIVER")

(defun exercise ()
  (loop for (name . before) in '(("before") ("finished" . "before") ("inside")
                                 ("inside-finished" . "inside")
                                 ("displayed" . "inside-finished"))
        for number from 1
        do (wait-for-log (format nil "STOPPED ~A~%" name))
           (snap name)
           (when before
             (assert (plusp (diff before name)) () "~A shows nothing new" name))
           (with-open-file (stream (path (format nil "go-~D" number) "txt") :direction :output)
             (write-line "go" stream)))
  (wait-for-log "ENDED"))
