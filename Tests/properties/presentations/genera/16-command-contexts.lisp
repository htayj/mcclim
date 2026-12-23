(defun probe-report (function)
  (handler-case (multiple-value-list (funcall function))
    (error (condition) (list :signals (type-of condition) (princ-to-string condition)))))
(define-application-frame probe-frame () ()
  (:command-table (probe-table))
  (:panes (main :application))
  (:layouts (default main)))
(defun probe-command-test (context)
  (probe-report
   #'(lambda ()
       (let ((translator (find 'probe-command
                               (find-presentation-translators 'integer context 'probe-table)
                               :key #'(lambda (translator)
                                        (slot-value translator 'clim-internals::name)))))
         (if translator
             (and (test-presentation-translator
                   translator
                   (make-instance 'standard-presentation :object 1 :type 'integer)
                   context nil nil 0 0 :for-menu t)
                  t)
             :not-found)))))
(list
 (probe-command-test 'command)
 (probe-command-test (list 'command :command-table 'probe-table))
 (probe-command-test (list 'command :command-table 'probe-other-table))
 (probe-command-test (list 'command :command-table (find-command-table 'probe-table)))
 (probe-command-test (list 'command :command-table (find-command-table 'probe-other-table)))
 (probe-report #'(lambda ()
                   (presentation-subtypep
                    (list 'command :command-table (find-command-table 'probe-table))
                    (list 'command :command-table (find-command-table 'probe-other-table))))))
