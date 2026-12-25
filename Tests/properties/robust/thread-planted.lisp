(cl:in-package #:clim-properties)

(defun threads-append-unlocked (queue item)
  "The method for simple queues, without the lock of a concurrent one."
  (funcall (sb-mop:method-function
            (find-method #'climi::queue-append '()
                         (list (find-class 'climi::simple-queue) (find-class t))))
           (list queue item) '()))

(define-planted-defect threads.append-takes-no-lock
    (:suite :mcclim.properties.threads
     :method (climi::queue-append (climi::concurrent-queue t)))
  (lambda (queue item)
    (threads-append-unlocked queue item)
    (climi::condition-notify (climi::queue-processes queue))))

(define-planted-defect threads.append-wakes-nobody
    (:suite :mcclim.properties.threads
     :method (climi::queue-append (climi::concurrent-queue t)))
  (lambda (queue item)
    (climi::with-lock-held ((climi::queue-lock queue))
      (threads-append-unlocked queue item))))

(define-planted-defect threads.schedule-takes-no-lock
    (:suite :mcclim.properties.threads
     :method (climi::queue-schedule :around (climi::concurrent-queue t t)))
  (lambda (queue item delay)
    (funcall (sb-mop:method-function
              (find-method #'climi::queue-schedule '()
                           (list (find-class 'climi::schedule-mixin) (find-class t)
                                 (find-class t))))
             (list queue item delay) '())))

(define-planted-defect threads.port-lock-excludes-nobody
    (:suite :mcclim.properties.threads :function climi::port-lock)
  (lambda (port)
    (declare (ignore port))
    (clim-sys:make-recursive-lock "nobody")))

(define-planted-defect threads.commands-hold-the-port
    (:suite :mcclim.properties.threads
     :method (execute-frame-command (climi::standard-application-frame t)))
  (lambda (frame command)
    (climi::with-port-locked ((port frame))
      (call-original frame command))))

(define-planted-defect threads.close-grays-are-one-color
    (:suite :mcclim.properties.threads :function climi::compute-color-key)
  (lambda (red green blue)
    (logandc2 (call-original red green blue) #x010101)))

(define-planted-defect threads.destroyed-windows-keep-cursors
    (:suite :mcclim.properties.threads :method (destroy-mirror :after (basic-port t)))
  (lambda (port sheet)
    (declare (ignore port sheet))))
