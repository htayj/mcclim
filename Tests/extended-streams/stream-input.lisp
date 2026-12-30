;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2020 Daniel Kochmański (daniel@turtleware.eu)
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Tests for stream input.

(in-package #:clim-tests)

(def-suite* :mcclim.extended-streams.stream-input
  :in :mcclim)

(test stream-read-gesture.smoke
  "Smoke test for `stream-read-gesture'."
  (let ((lame-event (make-instance 'pointer-event :sheet nil :x 0 :y 0
                                                  :modifier-state climi::+no-key+))
        (sis        (make-instance 'standard-input-stream))
        (seis       (make-instance 'standard-extended-input-stream)))
    ;; Initially nothing available.
    (is (null (climi::stream-gesture-available-p sis)))
    (is (null (climi::stream-gesture-available-p seis)))
    ;; Append characters and events.
    (finishes (climi::stream-append-gesture sis #\d))
    (signals error (climi::stream-append-gesture sis lame-event))
    (finishes (climi::stream-append-gesture seis #\d))
    (finishes (climi::stream-append-gesture seis lame-event))
    ;; Gestures available on both streams.
    (is (climi::stream-gesture-available-p sis))
    (is (climi::stream-gesture-available-p seis))
    ;; Can read characters and events.
    (is (char= #\d (stream-read-char sis)))
    (is (eql #\d (stream-read-gesture seis)))
    (is (eql lame-event (stream-read-gesture seis :peek-p t)))
    (is (eql lame-event (stream-read-gesture seis)))
    ;; Empty now, so read must time out.
    (is (null (stream-read-gesture sis :timeout 0)))
    (is (null (stream-read-gesture seis :timeout 0)))
    ;; Nothing available.
    (is (null (climi::stream-gesture-available-p sis)))
    (is (null (climi::stream-gesture-available-p seis)))))

(test seis.character-stream
  "Tests whether we can use character stream operations on SEIS."
  (let ((event (make-instance 'pointer-event :sheet nil :x 0 :y 0
                                             :modifier-state climi::+no-key+))
        (stream (make-instance 'standard-extended-input-stream)))
    ;; Append gestures [event #\d]. Char operations will skip
    ;; non-character items, so the event will be immediately removed.
    (climi::stream-append-gesture stream event)
    (climi::stream-append-gesture stream #\d)
    (is (eql (peek-char t stream) #\d))
    (is (eql (read-char stream) #\d))
    ;; The stream is empty now.
    (is (null (climi::stream-gesture-available-p stream)))
    (is (null (read-char-no-hang stream)))
    ;; READ-CHAR and PEEK-CHAR should block (stream is interactive). We test that
    ;; only on multiprocessing builds, so that we can interrupt the process.
    (when (member :clim-mp *features*)
      (let ((process (clim-sys:make-process
                      (lambda () (peek-char t stream)))))
        (sleep .1)
        (is (not (null (clim-sys:process-state process))))
        (when (clim-sys:process-state process)
          (clim-sys:destroy-process process)))
      (let ((process (clim-sys:make-process
                      (lambda () (read-char stream)))))
        (sleep .1)
        (is (not (null (clim-sys:process-state process))))
        (when (clim-sys:process-state process)
          (clim-sys:destroy-process process))))))

(defun type-into (stream characters)
  (map nil (lambda (character) (climi::stream-append-gesture stream character)) characters))

(defun typed-line-streams ()
  "Streams that a line can be typed into, and the streams that a program reads it from."
  (let ((basic (make-instance 'standard-input-stream))
        (extended (make-instance 'standard-extended-input-stream))
        (inner (make-instance 'standard-extended-input-stream)))
    (list (list basic basic)
          (list extended extended)
          (list inner (make-instance 'standard-encapsulating-stream :stream inner)))))

(test read-line.typed-lines
  "The second value says whether the end of the input came before a newline."
  (loop for (typed read) in (typed-line-streams)
        do (type-into typed (format nil "first line~%~%~Cthird" #\Return))
           (is (equal '("first line" nil) (multiple-value-list (read-line read))))
           (is (equal '("" nil) (multiple-value-list (read-line read nil :eof))))
           (is (equal '("" nil) (multiple-value-list (stream-read-line read))))
           (is (eql #\t (read-char read)))
           (type-into typed (string #\Newline))
           (is (equal '("hird" nil) (multiple-value-list (read-line read))))))

(test read-line.backspace
  "Backspace takes the last character away. Other keys without a text leave the line alone."
  (loop for (typed read) in (typed-line-streams)
        do (flet ((line (&rest parts)
                    (type-into typed (format nil "~{~A~}~%" parts))
                    (read-line read)))
             (is (equal "two" (line "twp" #\Backspace "o")))
             (is (equal "x" (line #\Backspace "ab" #\Backspace #\Backspace #\Backspace "x")))
             (is (equal "" (line "a" #\Backspace)))
             (is (equal (format nil "a~Cbé" #\Tab) (line "a" #\Tab "b" #\Escape #\Rubout "é"))))))

(test read-line.skips-other-gestures
  (let ((stream (make-instance 'standard-extended-input-stream)))
    (type-into stream "a")
    (climi::stream-append-gesture
     stream (make-instance 'pointer-button-press-event
                           :sheet nil :x 0 :y 0 :button +pointer-left-button+
                           :modifier-state climi::+no-key+))
    (type-into stream (format nil "b~%"))
    (is (equal "ab" (read-line stream)))))

(test read-line.echo-stream
  (let* ((typed (make-instance 'standard-extended-input-stream))
         (echo (make-string-output-stream))
         (stream (make-echo-stream typed echo)))
    (type-into typed (format nil "echo~%"))
    (is (equal "echo" (read-line stream)))
    (is (equal (format nil "echo~%") (get-output-stream-string echo)))))

(test read-line.end-of-file
  "A stream that ends gives what came before the end, and then the end."
  (let ((stream (make-instance 'standard-extended-input-stream))
        (left '(#\a #\b)))
    (sb-int:encapsulate 'stream-read-gesture 'ended
                        (lambda (function read &rest arguments)
                          (if (eq read stream)
                              (if left (pop left) (values nil :eof))
                              (apply function read arguments))))
    (unwind-protect
         (progn
           (is (equal '("ab" t) (multiple-value-list (read-line stream nil :eof))))
           (is (eq :eof (read-line stream nil :eof)))
           (signals end-of-file (read-line stream)))
      (sb-int:unencapsulate 'stream-read-gesture 'ended))))

(defun send-keys (stream characters)
  "Press the keys, as a port does it for a user, which wakes a process that reads."
  (map nil (lambda (character)
             (queue-event stream (make-instance 'key-press-event
                                                :sheet stream :key-name nil :x 0 :y 0
                                                :key-character character
                                                :modifier-state climi::+no-key+)))
       characters))

(defun check-wait-for-line (typed read)
  (let* ((answer nil)
         (answered (sb-thread:make-semaphore))
         (process (clim-sys:make-process
                   (lambda ()
                     (setf answer (multiple-value-list (read-line read)))
                     (sb-thread:signal-semaphore answered)))))
    (unwind-protect
         (progn
           (is (null (sb-thread:wait-on-semaphore answered :timeout 0.2)))
           (send-keys typed "some ")
           (is (null (sb-thread:wait-on-semaphore answered :timeout 0.2)))
           (send-keys typed (format nil "words~C" #\Return))
           (is (sb-thread:wait-on-semaphore answered :timeout 10))
           (is (equal '("some words" nil) answer)))
      (when (clim-sys:process-state process)
        (clim-sys:destroy-process process)))))

(test read-line.waits-for-the-whole-line
  (when (member :clim-mp *features*)
    (call-with-spacing-pane
     (lambda (pane)
       (check-wait-for-line pane pane)
       (check-wait-for-line pane (make-instance 'standard-encapsulating-stream
                                                :stream pane))))))

(test read-line.string-input-stream
  (flet ((lines (string &rest arguments)
           (let ((stream (apply #'make-instance 'climi::string-input-stream
                                :string string arguments)))
             (loop for (line missing) = (multiple-value-list (read-line stream nil :eof))
                   until (eq line :eof)
                   collect (list line missing)))))
    (is (equal '() (lines "")))
    (is (equal '(("ab" t)) (lines "ab")))
    (is (equal '(("ab" nil)) (lines (format nil "ab~%"))))
    (is (equal '(("" nil) ("b" t)) (lines (format nil "~%b"))))
    (is (equal '(("b" t)) (lines "ab" :start 1)))))

(define-presentation-type line-of-text ())

(define-presentation-method accept ((type line-of-text) stream (view textual-view) &key)
  (read-line stream))

(test read-line.in-accept-from-string
  (is (equal "some words" (accept-from-string 'line-of-text "some words"))))

;;; Peeking

(defun dead-acute ()
  (make-instance 'key-press-event :sheet nil :key-name :dead-acute :key-character nil
                                  :modifier-state 0))

(defun peeked-streams ()
  (list (make-instance 'standard-input-stream) (make-instance 'standard-extended-input-stream)))

(test stream-read-gesture.peek-keeps-the-gesture
  "Peeking returns what the next reading returns, any number of times."
  (dolist (stream (peeked-streams))
    (type-into stream "ab")
    (loop for character across "ab"
          do (is (eql character (stream-read-gesture stream :peek-p t)))
             (is (eql character (stream-read-gesture stream :peek-p t :timeout 0)))
             (is (eql character (stream-read-gesture stream :timeout 0))))
    (is (equal '(nil :timeout)
               (multiple-value-list (stream-read-gesture stream :peek-p t :timeout 0))))))

(test stream-read-gesture.peek-composes-once
  "Peeking at a composed character neither uses up its keys nor composes it again."
  (let ((stream (make-instance 'standard-extended-input-stream))
        (composed (code-char 233)))
    (climi::stream-append-gesture stream (dead-acute))
    (type-into stream "ex")
    (is (eql composed (stream-read-gesture stream :peek-p t :timeout 0)))
    (is (eql composed (stream-read-gesture stream :peek-p t :timeout 0)))
    (is (eql composed (stream-read-gesture stream :timeout 0)))
    (is (eql #\x (stream-read-gesture stream :timeout 0)))))

(test stream-read-gesture.dead-key-alone
  "A dead key alone is no gesture yet. It waits for the key that completes it."
  (let ((stream (make-instance 'standard-extended-input-stream)))
    (climi::stream-append-gesture stream (dead-acute))
    (dolist (peek-p '(t nil))
      (is (equal '(nil :timeout)
                 (multiple-value-list (stream-read-gesture stream :peek-p peek-p :timeout 0)))))
    (type-into stream "e")
    (is (eql (code-char 233) (stream-read-gesture stream :timeout 0)))))

(test peek-char.waits
  "PEEK-CHAR on a stream of characters waits for one."
  (when (member :clim-mp *features*)
    (let* ((stream (make-instance 'standard-input-stream))
           (process (clim-sys:make-process (lambda () (peek-char nil stream)))))
      (sleep .1)
      (is (not (null (clim-sys:process-state process))))
      (when (clim-sys:process-state process)
        (clim-sys:destroy-process process)))))
