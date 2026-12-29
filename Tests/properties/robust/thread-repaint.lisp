;;; One process writes to a pane while another one scrolls it

(cl:in-package #:clim-properties)

(defparameter *writer-stop* 3/10
  "Seconds for which a stopped process waits for the other one, which may wait for its lock.")

(defstruct (writer-meeting (:copier nil))
  "The first process that comes to a place stops there until the other one has done its work."
  (thread nil)
  (reached (sb-thread:make-semaphore))
  (done (sb-thread:make-semaphore)))

(defun writer-stop (meeting)
  (when (eq sb-thread:*current-thread* (writer-meeting-thread meeting))
    (setf (writer-meeting-thread meeting) nil)
    (sb-thread:signal-semaphore (writer-meeting-reached meeting))
    (sb-thread:wait-on-semaphore (writer-meeting-done meeting) :timeout *writer-stop*)))

(defun writer-call-with-stop (meeting place function)
  "Call FUNCTION. The process of MEETING stops at PLACE:
:PAINT  when it knows which region of the window to paint
:MOVE   when the pane has its new place and its pixels are still at the old one"
  (multiple-value-bind (name wrapper)
      (ecase place
        (:paint (values 'climi::ancestry-transformation
                        (lambda (function &rest arguments)
                          (prog1 (apply function arguments)
                            (writer-stop meeting)))))
        (:move (values 'climi::dispatch-repaint-region
                       (lambda (function &rest arguments)
                         (writer-stop meeting)
                         (apply function arguments)))))
    (sb-int:encapsulate name 'writer-stop wrapper)
    (unwind-protect (funcall function)
      (sb-int:unencapsulate name 'writer-stop))))

(defun writer-perform (pane operation)
  (destructuring-bind (kind amount) operation
    (with-bounding-rectangle* (x1 y1 x2 y2) (pane-viewport-region pane)
      (declare (ignore x2 y2))
      (ecase kind
        (:draw
         (draw-rectangle* pane (+ x1 20) (+ y1 amount) (+ x1 60) (+ y1 amount 12) :ink +red+)
         (force-output pane))
        (:line
         (dotimes (index amount)
           (format pane "a line of the writer~%"))
         (force-output pane))
        (:scroll (scroll-extent pane x1 (+ y1 amount)))))))

(defun writer-run (place stopped other)
  "Perform the operation STOPPED, which stops at PLACE, and OTHER meanwhile. Afterwards the
window equals a full repaint."
  (classify place)
  (classify (first other))
  (growth-call-with-pane
   :plain
   (lambda (session)
     (growth-perform session '(:lines 60))
     (growth-perform session '(:scroll -300))
     (let ((pane (find-pane-named (growth-session-frame session) 'scrolled))
           (meeting (make-writer-meeting))
           (frame (growth-session-frame session)))
       (setf (stream-end-of-page-action pane) :allow)
       (writer-call-with-stop
        meeting place
        (lambda ()
          (threads-run
           (lambda ()
             (let ((*application-frame* frame))
               (setf (writer-meeting-thread meeting) sb-thread:*current-thread*)
               (writer-perform pane stopped)
               (sb-thread:signal-semaphore (writer-meeting-reached meeting))))
           (lambda ()
             (let ((*application-frame* frame))
               (sb-thread:wait-on-semaphore (writer-meeting-reached meeting) :timeout 5)
               (writer-perform pane other)
               (sb-thread:signal-semaphore (writer-meeting-done meeting)))))))
       (growth-check session)))))

(define-generator gen-writer-distance () #'realp
  (gen-member -100 -30 -7 7 30 100))

(define-generator gen-writer-output () (constantly t)
  (frequency (1 (tuple :draw (gen-integer-in 0 180))) (1 (tuple :line (gen-integer-in 1 3)))))

(defproperty threads.repaint.writer-is-stopped-before-painting
    ((output (gen-writer-output)) (distance (gen-writer-distance)))
    (:suite :mcclim.properties.threads :cost :heavy)
  (writer-run :paint output (list :scroll distance)))

(defproperty threads.repaint.scrolling-is-stopped-before-copying
    ((distance (gen-writer-distance))
     (other (frequency (1 (gen-writer-output)) (1 (tuple :scroll (gen-writer-distance))))))
    (:suite :mcclim.properties.threads :cost :heavy)
  (writer-run :move (list :scroll distance) other))

(defproperty threads.repaint.writer-and-scrollers-at-once
    ((writers (gen-integer-in 1 2)) (scrollers (gen-integer-in 1 2)) (rounds (gen-integer-in 5 20)))
    (:suite :mcclim.properties.threads :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (growth-perform session '(:lines 60))
     (growth-perform session '(:scroll -300))
     (let ((pane (find-pane-named (growth-session-frame session) 'scrolled))
           (frame (growth-session-frame session)))
       (setf (stream-end-of-page-action pane) :allow)
       (flet ((repeat (operations)
                (lambda ()
                  (let ((*application-frame* frame))
                    (dotimes (round rounds)
                      (writer-perform pane (elt operations (mod round (length operations)))))))))
         (apply #'threads-run
                (append (loop repeat writers collect (repeat '((:draw 40) (:line 1) (:draw 120))))
                        (loop repeat scrollers collect (repeat '((:scroll 30) (:scroll -7)
                                                                 (:scroll -30) (:scroll 7)))))))
       (growth-check session)))))

(defproperty threads.repaint.scrolling-copies-after-another-writer
    ((distance (gen-writer-distance)))
    (:suite :mcclim.properties.threads :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (growth-perform session '(:lines 60))
     (growth-perform session '(:scroll -300))
     (let ((pane (find-pane-named (growth-session-frame session) 'scrolled))
           (frame (growth-session-frame session))
           (written (sb-thread:make-semaphore))
           (scrolled (sb-thread:make-semaphore))
           (before (growth-move-count session)))
       (threads-run
        (lambda ()
          (let ((*application-frame* frame))
            (writer-perform pane '(:draw 50))
            (sb-thread:signal-semaphore written)
            (sb-thread:wait-on-semaphore scrolled :timeout 5)))
        (lambda ()
          (let ((*application-frame* frame))
            (sb-thread:wait-on-semaphore written :timeout 5)
            (writer-perform pane (list :scroll distance))
            (sb-thread:signal-semaphore scrolled))))
       (holds (= (1+ before) (growth-move-count session)) "all was repainted")
       (growth-check session)))))

(defproperty threads.repaint.scrolling-while-the-command-loop-redisplays
    ((name (gen-member 'incremental 'plain))
     (row (gen-integer-in 0 12))
     (scrolls (list (gen-integer-in 0 200) :min-length 1 :max-length 4)))
    (:suite :mcclim.properties.threads :cost :heavy)
  "One process stops inside the display function of a pane, which is painted when it ends.
Another one scrolls the pane meanwhile."
  (classify name)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'loop-frame :frame-manager manager))
            (*application-frame* frame)
            (meeting (make-writer-meeting)))
       (enable-frame frame)
       (unwind-protect
            (let ((pane (find-pane-named frame name))
                  (window (sheet-mirror (frame-top-level-sheet frame))))
              (setf (loop-rows frame) (loop for index below 16 collect (mod index 7)))
              (redisplay-frame-panes frame :force-p t)
              (setf (loop-rows frame) (copy-list (loop-rows frame))
                    (nth row (loop-rows frame)) 9)
              (sb-int:encapsulate 'draw-ellipse* 'writer-stop
                                  (lambda (function stream &rest arguments)
                                    (when (eq stream pane)
                                      (writer-stop meeting))
                                    (apply function stream arguments)))
              (unwind-protect
                   (threads-run
                    (lambda ()
                      (let ((*application-frame* frame))
                        (setf (writer-meeting-thread meeting) sb-thread:*current-thread*)
                        (redisplay-frame-pane frame pane)))
                    (lambda ()
                      (let ((*application-frame* frame))
                        (sb-thread:wait-on-semaphore (writer-meeting-reached meeting) :timeout 5)
                        (dolist (y scrolls)
                          (scroll-extent pane 0 y))
                        (sb-thread:signal-semaphore (writer-meeting-done meeting)))))
                (sb-int:unencapsulate 'draw-ellipse* 'writer-stop))
              (redisplay-frame-panes frame)
              (finish-output pane)
              (robust-check-differences window (robust-repaint-differences window)))
         (disown-frame manager frame))))))

(defproperty threads.repaint.place-is-computed-while-scrolling
    ((distance (gen-writer-distance)))
    (:suite :mcclim.properties.threads :cost :heavy)
  "One process stops between reading the place of a sheet and storing the one in the window."
  (lock-call-with-scrolled-pane
   (lambda (session pane)
     (let ((frame (growth-session-frame session))
           (meeting (make-writer-meeting)))
       (climi::invalidate-cached-transformations (sheet-parent pane))
       (sb-int:encapsulate 'compose-transformations 'writer-stop
                           (lambda (function &rest arguments)
                             (writer-stop meeting)
                             (apply function arguments)))
       (unwind-protect
            (threads-run
             (lambda ()
               (let ((*application-frame* frame))
                 (setf (writer-meeting-thread meeting) sb-thread:*current-thread*)
                 (sheet-native-transformation pane)))
             (lambda ()
               (let ((*application-frame* frame))
                 (sb-thread:wait-on-semaphore (writer-meeting-reached meeting) :timeout 5)
                 (growth-scroll pane distance)
                 (sb-thread:signal-semaphore (writer-meeting-done meeting)))))
         (sb-int:unencapsulate 'compose-transformations 'writer-stop))
       (growth-check session)))))

(define-regression threads.repaint.place-is-computed-while-scrolling.pin-1
  threads.repaint.place-is-computed-while-scrolling -100)

(define-regression threads.repaint.writer-is-stopped-before-painting.drawing
  threads.repaint.writer-is-stopped-before-painting (:draw 100) 30)

(define-regression threads.repaint.writer-is-stopped-before-painting.upwards
  threads.repaint.writer-is-stopped-before-painting (:draw 100) -30)

(define-regression threads.repaint.scrolling-is-stopped-before-copying.drawing
  threads.repaint.scrolling-is-stopped-before-copying 30 (:draw 100))

(define-regression threads.repaint.scrolling-is-stopped-before-copying.scrolling
  threads.repaint.scrolling-is-stopped-before-copying 30 (:scroll -7))

(define-planted-defect threads.repaint.region-is-computed-before-the-lock
    (:suite :mcclim.properties.threads :function climi::repaint-from-mirror-now)
  (lambda (sheet region)
    (let* ((sheets (climi::sheet-ancestry sheet))
           (mirrored (sheet-mirrored-ancestor sheet)))
      (when mirrored
        (let ((region (climi::sheet-repaint-region sheet region)))
          (if (eq mirrored sheet)
              (climi::repaint-window sheet (climi::region-of-rectangles region))
              (let ((transformation (climi::ancestry-transformation sheets mirrored)))
                (dispatch-repaint mirrored (transform-region transformation region)))))))))

(define-planted-defect threads.repaint.repaints-are-not-noticed
    (:suite :mcclim.properties.threads :function climi::sheet-mirror-repaints)
  (constantly 0))

(define-planted-defect threads.repaint.old-place-is-stored
    (:suite :mcclim.properties.threads :function climi::geometry-changes)
  (constantly 0))

;;; The display gets what a window shows before an event is read. Another process than the
;;; reader has to send its repaint itself, because the reader may be asleep already.

(defun repaint-steps (function)
  "Call FUNCTION. Return :PAINT for each repaint of a pane and :SEND for each output that is
sent to the display, in order."
  (let ((steps '()) (lock (clim-sys:make-lock "steps")))
    (flet ((note (step)
             (lambda (function &rest arguments)
               (multiple-value-prog1 (apply function arguments)
                 (clim-sys:with-lock-held (lock) (push step steps))))))
      (sb-int:encapsulate 'handle-repaint 'repaint-steps (note :paint))
      (sb-int:encapsulate 'climi::port-force-output 'repaint-steps (note :send))
      (unwind-protect (funcall function)
        (sb-int:unencapsulate 'climi::port-force-output 'repaint-steps)
        (sb-int:unencapsulate 'handle-repaint 'repaint-steps)))
    (reverse steps)))

(defproperty threads.repaint.repaint-is-sent-unless-the-reader-does
    ((where (gen-member :another-process :reader :wait-function))
     (sheet (gen-member :pane :window)) (times (gen-integer-in 1 3)))
    (:suite :mcclim.properties.threads)
  (classify where)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let* ((frame (growth-session-frame session))
            (window (frame-top-level-sheet frame))
            (sheet (ecase sheet
                     (:pane (find-pane-named frame 'scrolled))
                     (:window window))))
       (loop while (event-read-no-hang window))
       (dotimes (index times)
         (let ((steps (repaint-steps
                       (lambda ()
                         (flet ((repaint ()
                                  (dispatch-repaint sheet (make-rectangle* 5 5 30 30))
                                  t))
                           (ecase where
                             (:another-process (threads-run #'repaint))
                             (:reader (repaint))
                             (:wait-function
                              (event-listen-or-wait window :timeout 1
                                                           :wait-function #'repaint))))))))
           (holds (member :paint steps))
           (if (eq where :reader)
               (holds (not (member :send steps)) "~S" steps)
               (holds (eq :send (first (last steps))) "~S" steps))))))))

(define-regression threads.repaint.repaint-is-sent-unless-the-reader-does.other
    threads.repaint.repaint-is-sent-unless-the-reader-does
  :another-process :pane 1)

(define-regression threads.repaint.repaint-is-sent-unless-the-reader-does.reader
    threads.repaint.repaint-is-sent-unless-the-reader-does
  :reader :pane 1)

(define-regression threads.repaint.repaint-is-sent-unless-the-reader-does.wait-function
    threads.repaint.repaint-is-sent-unless-the-reader-does
  :wait-function :pane 1)

(define-planted-defect threads.repaints-wait-for-the-reader
    (:suite :mcclim.properties.threads :function climi::show-repaint)
  (lambda (sheet)
    (declare (ignore sheet))))

(define-planted-defect threads.every-repaint-is-sent-by-itself
    (:suite :mcclim.properties.threads :function climi::read-by-current-process-p)
  (lambda (sheet)
    (declare (ignore sheet))))

(define-planted-defect threads.waiting-readers-count-as-awake
    (:suite :mcclim.properties.threads :function climi::do-port-force-output)
  (lambda (queue)
    (call-original queue)
    (setf (climi::queue-last-reader queue) (clim-sys:current-process))))
