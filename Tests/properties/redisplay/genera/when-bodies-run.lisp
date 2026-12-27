(defvar *log* '())

(defun run-twice (function)
  (let ((stream (canvas)) (first nil))
    (clim:window-clear stream)
    (setq *log* '())
    (let ((record (funcall function stream)))
      (setq first (reverse *log*) *log* '())
      (clim:redisplay record stream)
      (list first (reverse *log*)))))

(defun box (stream name)
  (push name *log*)
  (clim:draw-rectangle* stream 0 0 5 5))

(list
 (list :only-cache-test-true
       (guarded (run-twice
                 #'(lambda (stream)
                     (clim:updating-output (stream)
                       (clim:updating-output (stream :unique-id 'row
                                                     :cache-test #'(lambda (a b) a b t))
                         (box stream :row)))))))
 (list :all-new-outside-equal-value-inside
       (guarded (run-twice
                 #'(lambda (stream)
                     (clim:updating-output (stream)
                       (clim:updating-output (stream :unique-id 'section :all-new t)
                         (push :section *log*)
                         (clim:updating-output (stream :unique-id 'row :cache-value 0)
                           (box stream :row))))))))
 (list :plain-record
       (guarded (run-twice
                 #'(lambda (stream)
                     (clim:with-new-output-record (stream)
                       (clim:updating-output (stream :unique-id 'row)
                         (box stream :row))))))))
