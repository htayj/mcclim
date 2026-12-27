(in-package "GUI-DRIVER")

(defun shown-count ()
  (loop with log = (app-log)
        for start = 0 then (1+ found)
        for found = (search "SHOWN " log :start2 start)
        while found
        count t))

(defun exercise ()
  (loop with start = 0
        for rows in '(2 2 3 1 2)
        for step from 1
        do (unless (wait-until (lambda () (= (shown-count) step)))
             (error "Step ~D shows no fields" step))
           (settle)
           (snap (format nil "step-~D" step))
           (let* ((wanted (format nil "SHOWN ~S~%" (loop repeat rows collect "one" collect "")))
                  (found (search wanted (app-log) :start2 start)))
             (assert found () "Step ~D does not show ~D rows" step rows)
             (setf start (+ found (length wanted))))
           (key "space")))
