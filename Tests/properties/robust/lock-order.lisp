;;; The lock of a mirror is taken before the lock of an output history

(cl:in-package #:clim-properties)

(define-condition lock-order-broken (error)
  ((sheet :initarg :sheet :reader lock-order-broken-sheet))
  (:report (lambda (condition stream)
             (format stream "the holder of the lock of an output history locks the mirror of ~A"
                     (lock-order-broken-sheet condition)))))

(defmethod law-failure-p ((condition lock-order-broken))
  t)

;;; This holds in every suite, also where no second process runs that could wait.
(defmethod climi::mirrored-sheet-lock :around ((sheet mirrored-sheet-mixin))
  (let ((lock (call-next-method)))
    (when (and climi::*deferred-repaints* (not (sb-thread:holding-mutex-p lock)))
      (error 'lock-order-broken :sheet sheet))
    lock))

(define-generator gen-lock-distance () #'realp
  (gen-member -100 -30 -7 7 30 100))

(defun lock-call-with-scrolled-pane (function)
  "Call FUNCTION with a session and its pane, which is scrolled to the middle of its text."
  (growth-call-with-pane
   :plain
   (lambda (session)
     (growth-perform session '(:lines 60))
     (let ((pane (find-pane-named (growth-session-frame session) 'scrolled)))
       (growth-scroll pane -300)
       (setf (stream-end-of-page-action pane) :allow)
       (funcall function session pane)))))

(defun lock-window (session)
  (sheets-window-sheet (growth-session-window session)))

(defproperty threads.repaint.scrolling-in-updating-output
    ((first (gen-member :display :paint)) (distance (gen-lock-distance)))
    (:suite :mcclim.properties.threads :cost :heavy)
  "One process scrolls inside UPDATING-OUTPUT, another one repaints the window. FIRST has its
lock before the other one asks for it."
  (classify first)
  (lock-call-with-scrolled-pane
   (lambda (session pane)
     (let ((frame (growth-session-frame session))
           (window (lock-window session))
           (painter nil)
           (display-inside (sb-thread:make-semaphore))
           (paint-inside (sb-thread:make-semaphore)))
       (sb-int:encapsulate
        'climi::sheet-repaint-region 'lock-order
        (lambda (function &rest arguments)
          (when (eq sb-thread:*current-thread* painter)
            (setf painter nil)
            (sb-thread:signal-semaphore paint-inside)
            (when (eq first :paint)
              (sb-thread:wait-on-semaphore display-inside :timeout 5)
              (sleep 1/10)))
          (apply function arguments)))
       (unwind-protect
            (threads-run
             (lambda ()
               (let ((*application-frame* frame))
                 (when (eq first :paint)
                   (sb-thread:wait-on-semaphore paint-inside :timeout 5))
                 (updating-output (pane :unique-id 'lock-order)
                   (format pane "a line~%")
                   (sb-thread:signal-semaphore display-inside)
                   (when (eq first :display)
                     (sb-thread:wait-on-semaphore paint-inside :timeout 5)
                     (sleep 1/10))
                   (growth-scroll pane distance))
                 (force-output pane)))
             (lambda ()
               (let ((*application-frame* frame))
                 (when (eq first :display)
                   (sb-thread:wait-on-semaphore display-inside :timeout 5))
                 (setf painter sb-thread:*current-thread*)
                 (repaint-sheet window +everywhere+))))
         (sb-int:unencapsulate 'climi::sheet-repaint-region 'lock-order))
       (growth-check session)))))

(defun lock-call-nested (pane depth function)
  (if (zerop depth)
      (funcall function)
      (updating-output (pane :unique-id depth)
        (lock-call-nested pane (1- depth) function))))

(defproperty repaint.scrolling-in-updating-output-is-shown-at-its-end
    ((exit (gen-member :normal :throw :restart))
     (depth (gen-integer-in 1 3))
     (distances (list (gen-lock-distance) :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "The pane has its new place at once. The window is painted when no history is locked."
  (classify exit)
  (lock-call-with-scrolled-pane
   (lambda (session pane)
     (let ((window (lock-window session)))
       (flet ((display ()
                (let ((repaints (climi::sheet-mirror-repaints window)))
                  (dolist (distance distances)
                    (let ((top (bounding-rectangle-min-y (pane-viewport-region pane))))
                      (growth-scroll pane distance)
                      (holds (= (+ top distance)
                                (bounding-rectangle-min-y (pane-viewport-region pane)))
                             "the position is an old one")))
                  (holds (eql repaints (climi::sheet-mirror-repaints window))
                         "painted while the history was locked"))))
         (ecase exit
           (:normal (lock-call-nested pane depth #'display))
           (:throw (catch 'lock-order
                     (lock-call-nested pane depth (lambda ()
                                                    (display)
                                                    (throw 'lock-order nil)))))
           (:restart (with-simple-restart (abort "Leave the display.")
                       (lock-call-nested pane depth (lambda ()
                                                      (display)
                                                      (invoke-restart 'abort))))))))
     (growth-check session))))

(defproperty repaint.scrolling-moves-pixels-after-a-deferred-repaint
    ((distance (gen-lock-distance)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (lock-call-with-scrolled-pane
   (lambda (session pane)
     (lock-call-nested pane 1 (lambda () (growth-scroll pane distance)))
     (let ((moves (growth-move-count session)))
       (growth-scroll pane 10)
       (holds (= (1+ moves) (growth-move-count session)) "all was repainted")
       (growth-check session)))))

(defproperty repaint.sheet-may-go-before-its-deferred-repaint
    ((change (gen-member :disown-pane :disable-window :disown-frame :destroy-port))
     (distance (gen-lock-distance)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A display function scrolls, and then what it scrolled is no longer shown."
  (classify change)
  (lock-call-with-scrolled-pane
   (lambda (session pane)
     (let* ((frame (growth-session-frame session))
            (manager (frame-manager frame))
            (top (frame-top-level-sheet frame))
            (parent (sheet-parent pane)))
       (lock-call-nested
        pane 1
        (lambda ()
          (growth-scroll pane distance)
          (ecase change
            (:disown-pane (sheet-disown-child parent pane))
            (:disable-window (setf (sheet-enabled-p top) nil))
            (:disown-frame (disown-frame manager frame))
            (:destroy-port (destroy-port (port frame))))))
       (case change
         (:disown-pane
          (growth-check session)
          (sheet-adopt-child parent pane)
          (growth-scroll pane 10)
          (growth-check session))
         (:disown-frame
          (adopt-frame manager frame)))))))

(define-regression repaint.sheet-may-go-before-its-deferred-repaint.pin-1
  repaint.sheet-may-go-before-its-deferred-repaint :disown-pane -100)

(define-regression repaint.sheet-may-go-before-its-deferred-repaint.after-its-port
  repaint.sheet-may-go-before-its-deferred-repaint :destroy-port -100)

(define-regression repaint.scrolling-moves-pixels-after-a-deferred-repaint.pin-1
  repaint.scrolling-moves-pixels-after-a-deferred-repaint 30)

(define-regression threads.repaint.scrolling-in-updating-output.display-first
  threads.repaint.scrolling-in-updating-output :display 30)

(define-regression threads.repaint.scrolling-in-updating-output.paint-first
  threads.repaint.scrolling-in-updating-output :paint 30)

(define-regression repaint.scrolling-in-updating-output-is-shown-at-its-end.nested
  repaint.scrolling-in-updating-output-is-shown-at-its-end :normal 3 (30))

(define-regression repaint.scrolling-in-updating-output-is-shown-at-its-end.throw
  repaint.scrolling-in-updating-output-is-shown-at-its-end :throw 1 (30))

(define-planted-defect threads.repaint.holder-of-a-history-paints
    (:suite :mcclim.properties.threads :function climi::repaint-from-mirror)
  (lambda (sheet region)
    (climi::repaint-from-mirror-now sheet region)))

(define-planted-defect repaint.deferred-repaint-is-lost-by-a-throw
    (:suite :mcclim.properties.repaint :function climi::invoke-with-deferred-repaints)
  (lambda (continuation)
    (if climi::*deferred-repaints*
        (funcall continuation)
        (let ((repaints (list '() '())))
          (multiple-value-prog1 (let ((climi::*deferred-repaints* repaints))
                                  (funcall continuation))
            (loop for (sheet . region) in (reverse (first repaints))
                  do (dispatch-repaint sheet region)))))))

(define-planted-defect repaint.deferred-repaint-is-never-noted-as-shown
    (:suite :mcclim.properties.repaint :function climi::note-sheet-repainted-whole)
  (lambda (sheet)
    (setf (climi::sheet-shown-whole-p sheet) (not climi::*deferred-repaints*))))
