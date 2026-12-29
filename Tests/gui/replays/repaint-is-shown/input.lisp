(in-package "GUI-DRIVER")

(defun order (name what)
  (with-open-file (stream (path (format nil "~A-~A" name what) "txt") :direction :output)
    (write-line "go" stream)))

(defun window-named (name)
  (let ((id (wait-until (lambda ()
                          (first (ignore-errors
                                  (run-xdotool (list "search" "--name"
                                                     (format nil "^~A$" name)))))))))
    (or id (error "No window ~A" name))))

(defun changes-shown (name)
  (wait-for-log (format nil "~A READY" name))
  (let ((*win* (window-named name)))
    (away)
    (pause 1)
    (prog1 (loop for index below 5
                 for before = (format nil "~A-before-~D" name index)
                 for after = (format nil "~A-after-~D" name index)
                 do (snap before)
                    (order name index)
                    (wait-for-log (format nil "~A ASKED ~D" name index))
                    (pause .5)
                    (snap after)
                 collect (diff before after))
      (order name "end"))))

(defun exercise ()
  (let ((shown (loop for name in '("WITH-INTERACTOR" "WITHOUT-INTERACTOR")
                     collect (cons name (changes-shown name)))))
    (wait-for-log "DONE")
    (assert (every (lambda (count) (= count 900)) (mapcan #'rest (copy-tree shown))) ()
            "Not every repaint that another process asked for is shown: ~S" shown)))
