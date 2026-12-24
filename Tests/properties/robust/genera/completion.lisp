(clim:define-presentation-type completion-probe-choice ())

(clim:define-presentation-method clim:accept
    ((type completion-probe-choice) stream (view clim:textual-view) &key)
  (values (clim:completing-from-suggestions (stream)
            (clim:suggest "one" 1)
            (clim:suggest "two" 2)
            (clim:suggest "twin" 3))))

(clim:define-presentation-type completion-probe-any ())

(clim:define-presentation-method clim:accept
    ((type completion-probe-any) stream (view clim:textual-view) &key)
  (values (clim:completing-from-suggestions (stream :allow-any-input t)
            (clim:suggest "one" 1))))

(defun completion-probe (type string)
  (let* ((answer :no-answer)
         (process
           (process:process-run-function
            "Completion probe"
            #'(lambda ()
                (setq answer
                      (handler-case (multiple-value-list
                                        (clim:accept-from-string type string))
                        (error (condition)
                          (list :error (type-of condition)
                                (princ-to-string condition)))))))))
    (dotimes (i 20)
      (when (eq answer :no-answer)
        (sleep 1/10)))
    (process:process-kill process)
    (list type string answer)))

(list (completion-probe 'completion-probe-choice "one")
      (completion-probe 'completion-probe-choice "o")
      (completion-probe 'completion-probe-choice "zz")
      (completion-probe 'completion-probe-choice "")
      (completion-probe '(member :red :green) "zz"))
