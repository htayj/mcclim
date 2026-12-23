(in-package "GUI-DRIVER")

(defun checks ()
  (remove-if-not (lambda (line)
                   (or (uiop:string-prefix-p "GOOD " line) (uiop:string-prefix-p "BAD " line)))
                 (uiop:split-string (app-log) :separator '(#\Newline))))

(defun exercise ()
  (loop for number from 1 to 5
        do (unless (wait-until (lambda () (= (length (checks)) number)))
             (error "Application ~D was not checked" number))
           (setf *win* (first (visible-windows)))
           (snap (format nil "application-~D" number))
           (resize 333 222 0))
  (format t "~&~{~A~%~}" (checks))
  (wait-for-log "ALL CLOSED")
  (assert (notany (lambda (line) (uiop:string-prefix-p "BAD " line)) (checks))))
