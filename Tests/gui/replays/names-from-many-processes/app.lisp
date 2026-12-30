(in-package "CLIM-USER")

(defparameter *processes* 6)
(defparameter *names* 1500)

(define-application-frame names-from-many-processes () ()
  (:menu-bar nil)
  (:panes (main :application :scroll-bars nil))
  (:layouts (default main))
  (:geometry :left 20 :top 30 :width 300 :height 200))

(defun in-many-processes (function)
  "Call FUNCTION with a number in each process, all at the same time, and return the results."
  (let* ((start (sb-thread:make-semaphore))
         (processes
           (loop for i below *processes*
                 collect (let ((process i))
                           (sb-thread:make-thread
                            (lambda ()
                              (sb-thread:wait-on-semaphore start)
                              (handler-case (funcall function process)
                                (error (condition) (princ-to-string condition)))))))))
    (sb-thread:signal-semaphore start *processes*)
    (mapcar (lambda (process) (sb-thread:join-thread process :timeout 60 :default :hangs))
            processes)))

(defun wrong-atoms (display)
  "For each process, how many names do not come back from their number."
  (in-many-processes
   (lambda (process)
     (loop for i below *names*
           for name = (format nil "NAME-~D-~D" process i)
           count (not (string= name (xlib:atom-name display (xlib:intern-atom display name))))))))

(defun repeated-properties ()
  "How many requests for a selection get a name that another one has."
  (let ((names (apply #'append
                      (in-many-processes
                       (lambda (process)
                         (declare (ignore process))
                         (loop repeat 20000
                               collect (clim-clx::%selection-token-property
                                        (clim-clx::make-selection-token nil nil))))))))
    (- (length names)
       (hash-table-count (alexandria:alist-hash-table (mapcar #'list names) :test #'equal)))))

(define-names-from-many-processes-command (com-check) ()
  (let ((wrong (wrong-atoms (clim-clx::clx-port-display (port *application-frame*))))
        (repeated (repeated-properties)))
    (gui-log:note "WRONG ~S REPEATED ~D" wrong repeated)
    (gui-log:note "ENDED ~A" (if (and (every #'eql wrong (make-list *processes* :initial-element 0))
                                      (zerop repeated))
                                 "WELL"
                                 "BADLY"))))

(defmethod read-frame-command ((frame names-from-many-processes) &key stream)
  (if (eql #\q (stream-read-gesture stream))
      (frame-exit frame)
      '(com-check)))

(run-frame-top-level (make-application-frame 'names-from-many-processes))
