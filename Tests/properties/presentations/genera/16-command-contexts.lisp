(defun refusal (condition)
  "The reason of CONDITION as keywords, without the text of the message."
  (let ((text (substitute #\Space #\Newline (princ-to-string condition))))
    (labels ((after (mark)
               (let ((place (search mark text)))
                 (and place (+ place (length mark)))))
             (key (thing)
               (if (and thing (symbolp thing)) (intern (symbol-name thing) :keyword) thing))
             (word (mark)
               (key (read-from-string text t nil :start (after mark))))
             (all (mark)
               (mapcar #'key (read-from-string text t nil :start (after mark)))))
      (cond ((after "No applicable method for ")
             (list* :no-method (word "No applicable method for ") (all "with arguments ")))
            (t (list (type-of condition)))))))

(defun probe-report (function)
  (handler-case (multiple-value-list (funcall function))
    (error (condition) (cons :signals (refusal condition)))))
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
