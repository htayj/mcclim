(in-package "CLIM-SPEED")

;;; What a user feels, one step in each repetition, with the time that it may take.
;;; HOURLY is how often a user does it in an hour of work. The report multiplies the time
;;; beyond the limit with it, and MEASURE-MEMORY works for two such hours.

(defconstant +follows-hand+ 16
  "A screen shows 60 pictures in a second. What follows the mouse or a key later than in the
next picture lags behind the hand.")

(defconstant +answers-command+ 100
  "Up to a tenth of a second an answer seems to come from the user's own action.")

(defconstant +adds-to-start+ 400
  "Loading McCLIM takes 2 s or more. A wait that becomes longer by less than a fifth seems the
same.")

(defvar *when-dialog-waits* nil)

;;; Windows

(defun open-windows ()
  "Measure from making the frame until its window shows everything."
  (dotimes (index (wanted-repetitions))
    (settle)
    (begin-repetition index)
    (let* ((frame (make-application-frame 'speed-command
                                          :frame-manager (find-frame-manager :port *port*)))
           (*application-frame* frame))
      (enable-frame frame)
      (redisplay-frame-panes frame :force-p t)
      (end-repetition index)
      (destroy-frame frame))))

;;; This is the first action, as it must find a fresh Lisp.
(define-action "Open the first window of a program in a fresh Lisp"
    (:limit +adds-to-start+ :hourly 1 :repetitions 1 :warm-up 0)
  (open-windows))

(define-action "Open the first window of a program in a saved image"
    (:limit +answers-command+ :hourly 1 :repetitions 1 :warm-up 0 :saved t)
  (open-windows))

(defun save-image (file)
  "Save an image that has opened the window before, as Documentation/Fork/reports/first-time.md
recommends to programs."
  (uiop:symbol-call "CLIM-EXTENSIONS" "PREPARE-FOR-SAVE"
                    :server-path (list (chosen-backend)) :frame-class 'speed-command)
  (sb-ext:save-lisp-and-die file))

(define-action "Open another window"
    (:limit +answers-command+ :hourly 10 :repetitions 12)
  (open-windows))

;;; Keys

(define-action "Type a key in the input editor"
    (:limit +follows-hand+ :hourly 1000 :repetitions 40)
  (with-frame (frame 'speed-command)
    (type-into (find-pane-named frame 'interactor) (wanted-repetitions) "Say " 4)))

(define-action "Type a key in a text editor of 100 lines"
    (:limit +follows-hand+ :hourly 1500 :repetitions 30)
  (type-into-text-editor 100))

(define-action "Type a key in a text editor of 1000 lines"
    (:limit +follows-hand+ :hourly 500 :repetitions 15)
  (type-into-text-editor 1000))

(defun type-into-text-editor (lines)
  (with-frame (frame 'speed-editor)
    (let ((editor (find-pane-named frame 'editor)))
      (setf (gadget-value editor) (text-of-lines lines))
      (repeat ()
        (handle-event editor (make-key-press editor :a #\a))))))

(define-action "Type a key in a field of a dialog"
    (:limit +follows-hand+ :hourly 200 :repetitions 30)
  (with-frame (frame 'speed-pane)
    (catch 'dialog-left
      (let ((*when-dialog-waits* #'type-into-dialog))
        (ask-questions (find-pane-named frame 'output))))))

;;; Dialogs and menus

(defmethod read-frame-command :before ((frame climi::accept-values) &key &allow-other-keys)
  "The dialog has been drawn."
  (when *when-dialog-waits*
    (funcall *when-dialog-waits* frame)))

(defun ask-questions (pane)
  (accepting-values (pane :own-window t)
    (dotimes (index 8)
      (accept 'string :stream pane :prompt (format nil "Question ~D" index)
                      :default "an answer" :query-identifier index)
      (terpri pane))))

(defun first-text-field (frame)
  (map-over-sheets (lambda (sheet)
                     (when (typep sheet 'text-field)
                       (return-from first-text-field sheet)))
                   (frame-top-level-sheet frame)))

(defun type-into-dialog (frame)
  "The loop of the dialog reads each key, and after it the event that ends the repetition."
  (setf *when-dialog-waits* nil)
  (let ((field (first-text-field frame))
        (index -1))
    (labels ((next ()
               (when (>= index 0)
                 (end-repetition index))
               (incf index)
               (when (= index (wanted-repetitions))
                 (assert (search (make-string index :initial-element #\a)
                                 (gadget-value field)))
                 (throw 'dialog-left nil))
               (settle)
               (begin-repetition index)
               (queue-event field (make-key-press field :a #\a))
               (queue-next))
             (queue-next ()
               (queue-event field (make-instance 'climi::lambda-event
                                                 :sheet field :thunk #'next))))
      (queue-next))))

(define-action "Open a dialog of 8 questions"
    (:limit +answers-command+ :hourly 10 :repetitions 12)
  (with-frame (frame 'speed-pane)
    (dotimes (index (wanted-repetitions))
      (settle)
      (begin-repetition index)
      (catch 'dialog-left
        (let ((*when-dialog-waits* (lambda (dialog)
                                     (declare (ignore dialog))
                                     (end-repetition index)
                                     (throw 'dialog-left nil))))
          (ask-questions (find-pane-named frame 'output)))))))

(define-action "Open a menu of 40 items"
    (:limit +answers-command+ :hourly 30 :repetitions 12)
  (with-frame (frame 'speed-command)
    (let ((items (loop for index below 40 collect (format nil "item ~D" index))))
      (dotimes (index (wanted-repetitions))
        (settle)
        (begin-repetition index)
        (catch 'menu-left
          (let ((*when-menu-shown* (lambda ()
                                     (end-repetition index)
                                     (throw 'menu-left nil))))
            (menu-choose items :associated-window (find-pane-named frame 'output))))))))

;;; The pointer

(defun display-some-items (frame pane)
  "100 presentations with text."
  (declare (ignore frame))
  (dotimes (index 100)
    (multiple-value-bind (row column) (floor index 5)
      (with-output-as-presentation (pane index 'speed-item :single-box t)
        (draw-text* pane (format nil "item ~D" index) (* 100 column) (+ 20 (* 20 row)))))))

(defun highlight-presentations (display place)
  "PLACE returns the position of the pointer for the index of a repetition."
  (with-frame (frame 'speed-pane :display display)
    (let ((pane (find-pane-named frame 'output)))
      (with-input-context ('speed-item) ()
          (repeat (index)
            (multiple-value-call #'move-pointer pane (funcall place index)))
        (t nil))
      (assert (climi::frame-highlited-presentation frame)))))

(define-action "Highlight one of 100 presentations"
    (:limit +follows-hand+ :hourly 5000 :repetitions 60)
  (highlight-presentations 'display-some-items
                           (lambda (index)
                             (values (+ 10 (* 100 (mod index 5)))
                                     (+ 15 (* 20 (mod index 20)))))))

(define-action "Highlight one of 10,000 presentations"
    (:limit +follows-hand+ :hourly 1000 :repetitions 60)
  (highlight-presentations 'display-items
                           (lambda (index)
                             (values (+ 3 (* 7 (mod index 90)))
                                     (+ 2 (* 5 (mod (* 3 index) 80)))))))

;;; Scrolling

(defvar *long-text* 10000 "Lines")

(defun display-long-text (frame pane)
  (declare (ignore frame))
  (write-lines pane *long-text*))

(defun scroll-in-steps (display step)
  (with-frame (frame 'speed-pane :display display)
    (let ((pane (find-pane-named frame 'output)))
      (repeat (index)
        (scroll-to pane (mod (* step (1+ index)) 12000))))))

(define-action "Scroll 10,000 lines by a line"
    (:limit +follows-hand+ :hourly 1000 :repetitions 60)
  (scroll-in-steps 'display-long-text 20))

(define-action "Scroll 10,000 lines by a page"
    (:limit +follows-hand+ :hourly 200 :repetitions 40)
  (scroll-in-steps 'display-long-text 580))

(define-action "Scroll a table of 1000 rows by a line"
    (:limit +follows-hand+ :hourly 500 :repetitions 60)
  (scroll-in-steps 'display-many-rows 20))

;;; Output and redisplay

(define-action "Redisplay 300 rows, one changed"
    (:limit +answers-command+ :hourly 60 :repetitions 12)
  (with-rows (frame 'incremental 300)
    (repeat (index)
      (change-row frame index)
      (show-frame frame))))

(defun change-row (frame index)
  (setf (speed-rows frame)
        (substitute (cons 10 (if (evenp index) "other" "a name")) 10 (speed-rows frame)
                    :key #'car)))

(defun show-again (function)
  (with-frame (frame 'speed-pane)
    (let ((pane (find-pane-named frame 'output)))
      (repeat () (rewrite pane function)))))

(define-action "Show a table of 100 rows"
    (:limit +answers-command+ :hourly 20 :repetitions 12)
  (show-again (lambda (pane) (display-table pane 100))))

(define-action "Show a table of 1000 rows"
    (:limit +answers-command+ :hourly 5 :repetitions 4)
  (show-again (lambda (pane) (display-table pane 1000))))

(define-action "Show a graph of 127 nodes"
    (:limit +answers-command+ :hourly 5 :repetitions 8)
  (show-again #'display-graph))

(defun draw-picture (function)
  (climb:with-output-to-drawing-stream (stream :raster :pattern)
    (funcall function stream)))

(define-action "Draw a table of 100 rows into a picture"
    (:limit +answers-command+ :hourly 1 :repetitions 8)
  (repeat () (draw-picture (lambda (stream) (display-table stream 100)))))

(define-action "Draw a graph of 127 nodes into a picture"
    (:limit +answers-command+ :hourly 1 :repetitions 8)
  (repeat () (draw-picture #'display-graph)))

;;; Memory

(defconstant +memory-growth+ 1024
  "Kilobytes in an hour. A program that stays open for a week of 40 hours then needs 40 MB
more, less than the libraries and the image that it began with.")

(defun work-for-an-hour ()
  "Do each action as often as a user does, 500 times in a window at most. The large variants
only take longer."
  (let ((*long-text* 1000))
    (dolist (action (remove-if-not #'action-limit *actions*))
      (unless (or (action-saved action)
                  (zerop (action-warm-up action))
                  (search " 1000 " (action-name action)))
        (let* ((action (make-action :name (action-name action)
                                    :function (action-function action)
                                    :hourly (action-hourly action)))
               (*action* action)
               (*mode* :time))
          (loop for left = (action-hourly action) then (- left 500)
                while (plusp left)
                do (setf (action-repetitions action) (min left 500)
                         *times* '() *processor-times* '())
                   (funcall (action-function action))))))))

(defun lisp-memory ()
  (sb-ext:gc :full t)
  (round (sb-kernel:dynamic-usage) 1024))

(defun other-memory ()
  "What the process has in kilobytes outside the heap of the Lisp, such as that of SDL."
  (let ((heap-start sb-vm:dynamic-space-start)
        (heap-end (+ sb-vm:dynamic-space-start (sb-ext:dynamic-space-size)))
        (in-heap nil)
        (total 0))
    (dolist (line (uiop:read-file-lines "/proc/self/smaps") total)
      (let ((words (uiop:split-string line)))
        (cond ((alexandria:starts-with-subseq "Rss:" line)
               (unless in-heap
                 (incf total (parse-integer line :start 4 :junk-allowed t))))
              ((alphanumericp (char line 0))
               (let ((dash (position #\- (first words))))
                 (when (and dash (every (lambda (char) (digit-char-p char 16))
                                        (subseq (first words) 0 dash)))
                   (setf in-heap (<= heap-start
                                     (parse-integer line :end dash :radix 16)
                                     (1- heap-end)))))))))))

(defun measure-memory (stream)
  "The first hour fills caches, so the growth is that of the second one."
  (flet ((write-growth (name before after)
           (let ((action (make-action :name name)))
             (write-measure stream action "memory" (- after before))
             (write-measure stream action "limit" +memory-growth+)
             (write-measure stream action "total" after))))
    (with-frame (frame 'speed-command)
      (work-for-an-hour)
      (format t "~&The first hour of work is over~%")
      (let ((lisp (lisp-memory)) (other (other-memory)))
        (work-for-an-hour)
        (write-growth "Lisp heap" lisp (lisp-memory))
        (write-growth "Other memory of the process" other (other-memory))))))
