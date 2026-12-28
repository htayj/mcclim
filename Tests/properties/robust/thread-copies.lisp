;;; One process copies pixels of a pane while another one repaints or copies

(cl:in-package #:clim-properties)

(defclass stopping-source ()
  ((inside :initform (sb-thread:make-semaphore) :reader stopping-source-inside)
   (go-on :initform (sb-thread:make-semaphore) :reader stopping-source-go-on))
  (:documentation "A process that copies from it stops when the medium of the target is ready."))

(defmethod medium-copy-area ((source stopping-source) from-x from-y width height
                             (medium climi::basic-medium) to-x to-y)
  (declare (ignore from-x from-y width height to-x to-y))
  (sb-thread:signal-semaphore (stopping-source-inside source))
  (sb-thread:wait-on-semaphore (stopping-source-go-on source) :timeout 5))

(defproperty threads.copies.the-region-of-the-window-comes-back
    ((first (gen-member :paint :copy)))
    (:suite :mcclim.properties.threads :cost :heavy)
  "FIRST is inside when the other one begins, and leaves before the other one ends."
  (classify first)
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let* ((stream (find-pane-named frame 'stream))
            (medium (climi::%sheet-medium stream))
            (region (climi::medium-region medium))
            (source (make-instance 'stopping-source))
            (painter nil)
            (paint-inside (sb-thread:make-semaphore))
            (paint-go-on (sb-thread:make-semaphore))
            (paint-done (sb-thread:make-semaphore))
            (copy-done (sb-thread:make-semaphore)))
       (sb-int:encapsulate 'climi::stream-replay 'thread-copies
                           (lambda (function &rest arguments)
                             (when (eq sb-thread:*current-thread* painter)
                               (sb-thread:signal-semaphore paint-inside)
                               (sb-thread:wait-on-semaphore paint-go-on :timeout 5))
                             (apply function arguments)))
       (unwind-protect
            (flet ((paint ()
                     (setf painter sb-thread:*current-thread*)
                     (repaint-sheet stream (make-rectangle* 10 10 30 30))
                     (sb-thread:signal-semaphore paint-done))
                   (copy ()
                     (with-drawing-options (stream :clipping-region (make-rectangle* 40 40 60 60))
                       (medium-copy-area source 0 0 10 10 stream 0 0))
                     (sb-thread:signal-semaphore copy-done)))
              (destructuring-bind ((begin inside go-on done) (other-begin other-inside other-go-on))
                  (let ((paint (list #'paint paint-inside paint-go-on paint-done))
                        (copy (list #'copy (stopping-source-inside source)
                                    (stopping-source-go-on source) copy-done)))
                    (if (eq first :paint)
                        (list paint (butlast copy))
                        (list copy (butlast paint))))
                (let ((started (sb-thread:make-semaphore)))
                  (threads-run
                   begin
                   (lambda ()
                     (sb-thread:wait-on-semaphore started :timeout 5)
                     (funcall other-begin))
                   (lambda ()
                     (sb-thread:wait-on-semaphore inside :timeout 5)
                     (sb-thread:signal-semaphore started)
                     (sb-thread:wait-on-semaphore other-inside :timeout *writer-stop*)
                     (sb-thread:signal-semaphore go-on)
                     (sb-thread:wait-on-semaphore done :timeout 5)
                     (sb-thread:signal-semaphore other-go-on))))))
         (sb-int:unencapsulate 'climi::stream-replay 'thread-copies))
       (holds (region-equal region (climi::medium-region medium))
              "The window stays clipped")))))

(defproperty threads.copies.opposite-copies-take-the-histories-in-one-order
    ((places (tuple (gen-integer-in 0 20) (gen-integer-in 0 20))))
    (:suite :mcclim.properties.threads :cost :heavy)
  "While a process has the first history, neither copy has the second one."
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (flet ((history-number (stream)
              (climi::output-history-number (stream-output-history stream))))
       (destructuring-bind (first second)
           (sort (list (find-pane-named frame 'stream) (find-pane-named frame 'other-stream))
                 #'< :key #'history-number)
         (let ((held (sb-thread:make-semaphore))
               (owner nil))
           (flet ((copier (from to)
                    (lambda ()
                      (sb-thread:wait-on-semaphore held :timeout 5)
                      (medium-copy-area from 0 0 10 10 to (first places) (second places)))))
             (threads-run
              (lambda ()
                (climi::with-stream-history-locked (first :test)
                  (sb-thread:signal-semaphore held 2)
                  (sleep *writer-stop*)
                  (setf owner (climi::output-history-lock-owner
                               (stream-output-history second)))))
              (copier first second)
              (copier second first)))
           (holds (null owner) "A copy waits for the first history and has the second one")))))))

(define-regression threads.copies.the-region-of-the-window-comes-back.paint-first
  threads.copies.the-region-of-the-window-comes-back :paint)

(define-regression threads.copies.the-region-of-the-window-comes-back.copy-first
  threads.copies.the-region-of-the-window-comes-back :copy)

(define-regression threads.copies.opposite-copies-take-the-histories-in-one-order.pin-1
  threads.copies.opposite-copies-take-the-histories-in-one-order (3 14))

(define-planted-defect threads.copies.a-copy-does-not-lock-the-history
    (:suite :mcclim.properties.threads :function climi::invoke-with-copying-medium)
  (lambda (continuation stream)
    (let ((transformation (medium-transformation stream))
          (region (climi::medium-region stream)))
      (with-output-recording-options (stream :record nil :draw t)
        (climi::letf (((medium-transformation stream) transformation)
                      ((climi::medium-region stream) region))
          (funcall continuation))))))

(define-planted-defect threads.copies.histories-are-locked-in-any-order
    (:suite :mcclim.properties.threads :function climi::call-with-two-histories-locked)
  (lambda (stream-1 stream-2 continuation)
    (climi::with-stream-history-locked (stream-1 :copy)
      (climi::with-stream-history-locked (stream-2 :copy)
        (funcall continuation)))))
