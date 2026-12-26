(cl:in-package #:clim-properties)

(defun threads-append-unlocked (queue item)
  "The method for simple queues, without the lock of a concurrent one."
  (funcall (sb-mop:method-function
            (find-method #'climi::queue-append '()
                         (list (find-class 'climi::simple-queue) (find-class t))))
           (list queue item) '()))

(defun threads-schedule-unlocked (queue item delay)
  (funcall (sb-mop:method-function
            (find-method #'climi::queue-schedule '()
                         (list (find-class 'climi::schedule-mixin) (find-class t)
                               (find-class t))))
           (list queue item delay) '()))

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
    (threads-schedule-unlocked queue item delay)
    (climi::with-lock-held ((climi::queue-lock queue))
      (climi::condition-notify (climi::queue-processes queue)))))

(define-planted-defect threads.schedule-wakes-nobody
    (:suite :mcclim.properties.threads
     :method (climi::queue-schedule :around (climi::concurrent-queue t t)))
  (lambda (queue item delay)
    (climi::with-lock-held ((climi::schedule-queue-lock queue))
      (threads-schedule-unlocked queue item delay))))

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

(define-planted-defect threads.cursor-table-is-not-synchronized
    (:suite :mcclim.properties.threads :method (climi::port-cursors (basic-port)))
  (lambda (port)
    (let ((table (slot-value port 'climi::cursors)))
      (if (sb-ext:hash-table-synchronized-p table)
          (setf (slot-value port 'climi::cursors)
                (alexandria:copy-hash-table table))
          table))))

(define-planted-defect threads.fonts-are-found-without-the-lock
    (:suite :mcclim.properties.threads
     :method (climb:text-style-mapping (mcclim-truetype::ttf-port-mixin
                                        climi::standard-text-style)))
  (lambda (port style &rest arguments)
    (or (gethash (climi::parse-text-style* style)
                 (slot-value port 'mcclim-truetype::text-style-cache))
        (apply #'call-original port style arguments))))

(define-planted-defect threads.gestures-are-cached-without-a-lock
    (:suite :mcclim.properties.threads :function climi::gestures-for-pointer-documentation)
  (lambda (name)
    (alexandria:ensure-gethash name climi::*gesture-for-pointer-documetation-cache*
                               (climi::find-gesture name))))

(define-planted-defect threads.translators-are-cached-without-a-lock
    (:suite :mcclim.properties.threads :function climi::cache-translators)
  (lambda (table key translators generation)
    (declare (ignore generation))
    (setf (gethash key (climi::presentation-translators-cache table)) translators)))
