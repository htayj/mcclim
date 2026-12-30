;;; Two processes draw on media of one stream

(cl:in-package #:clim-properties)

(defun kept-colors (stream left top)
  "The colors in the 10 by 10 pixels of STREAM at LEFT, TOP."
  (let ((pixels (copy-sheet-pixels stream)))
    (remove-duplicates (loop for y from top below (+ top 10)
                             append (loop for x from left below (+ left 10)
                                          collect (aref pixels y x))))))

(defproperty threads.kept-media.each-process-has-its-options
    ((times (gen-integer-in 1 20)) (repaint (gen-boolean)))
    (:suite :mcclim.properties.threads :cost :heavy)
  "Each process asks for the medium itself. No drawing gets the ink or the place of the other
one, also while a third one repaints."
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let ((stream (find-pane-named frame 'stream))
           (media (list nil nil)))
       (finish-output stream)
       (flet ((drawer (index ink dx)
                (lambda ()
                  (let ((medium (sheet-medium stream)))
                    (setf (nth index media) medium)
                    (dotimes (time times)
                      (with-drawing-options (medium :ink ink :transformation
                                                    (make-translation-transformation dx 0))
                        (draw-rectangle* medium 0 0 10 10)))))))
         (threads-run (drawer 0 +red+ 0) (drawer 1 +blue+ 40)
                      (lambda ()
                        (when repaint
                          (dotimes (time times)
                            (repaint-sheet stream (make-rectangle* 20 20 30 30)))))))
       (medium-finish-output stream)
       (holds (= 2 (length (remove-duplicates media))) "One medium for both")
       (let ((red (kept-colors stream 0 0))
             (blue (kept-colors stream 40 0))
             (white (kept-colors stream 60 60)))
         (holds (= 1 (length red) (length blue) (length white)) "Mixed colors")
         (holds (= 3 (length (union red (union blue white)))) "One color twice"))
       (holds (kept-window-plain-p stream) "The window keeps the options")))))

(defproperty threads.kept-media.no-drawing-waits-with-a-history
    ((shape (gen-kept-shape)) (nested (gen-member :display :lock)))
    (:suite :mcclim.properties.threads :cost :heavy)
  "One process has the history of a stream and waits until the other one, which has another
history, has drawn on the medium of the first. A display function also draws on its own."
  (classify nested)
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let ((stream (find-pane-named frame 'stream))
           (other (find-pane-named frame 'other-stream))
           (held (sb-thread:make-semaphore))
           (drawn (sb-thread:make-semaphore))
           (ended nil))
       (finish-output stream)
       (finish-output other)
       (flet ((hold (pane)
                (climi::with-stream-history-locked (pane :test)
                  (kept-draw (sheet-medium pane) shape '(5 5))
                  (sb-thread:signal-semaphore held)
                  (setf ended (sb-thread:wait-on-semaphore drawn :timeout 5)))))
         (setf (climi::pane-display-function stream)
               (lambda (frame pane)
                 (declare (ignore frame))
                 (hold pane)))
         (threads-run
          (lambda ()
            (ecase nested
              (:display (redisplay-frame-pane frame stream :force-p t))
              (:lock (hold stream))))
          (lambda ()
            (sb-thread:wait-on-semaphore held :timeout 5)
            (climi::with-stream-history-locked (other :test)
              (kept-draw (sheet-medium stream) shape '(20 20)))
            (sb-thread:signal-semaphore drawn))))
       (holds ended "The drawing waits for the second history")
       (finish-output stream)
       (holds (kept-window-plain-p stream) "The window keeps the options")))))

(define-regression threads.kept-media.each-process-has-its-options.pin-1
    threads.kept-media.each-process-has-its-options 20 t)

(define-regression threads.kept-media.no-drawing-waits-with-a-history.display
    threads.kept-media.no-drawing-waits-with-a-history :polygon :display)

(define-regression threads.kept-media.no-drawing-waits-with-a-history.lock
    threads.kept-media.no-drawing-waits-with-a-history :polygon :lock)

(define-planted-defect threads.kept-media.one-medium-for-all-processes
    (:suite :mcclim.properties.threads :function climi::recording-medium)
  (let ((media (make-hash-table :test #'eq :synchronized t :weakness :key)))
    (lambda (stream)
      (or (gethash stream media)
          (setf (gethash stream media) (call-original stream))))))

(define-planted-defect threads.kept-media.pending-output-is-painted-with-a-history
    (:suite :mcclim.properties.threads :function climi::paint-pending-output)
  (lambda (stream)
    (unless (region-equal (climi::stream-dirty-region stream) +nowhere+)
      (force-output stream))))
