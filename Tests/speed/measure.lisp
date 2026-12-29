;;; Measures the actions in actions.lisp with the McCLIM of one checkout and writes a line
;;; for each number: action, measure, value. The port runs without a process of its own, so
;;; that each exposure is handled at the same place in every run.

(defpackage "CLIM-SPEED"
  (:use "CLIM-LISP" "CLIM" "CLIM-EXTENSIONS")
  (:export "MAIN" "BUILD"))

(in-package "CLIM-SPEED")

(defvar *port* nil)
(defvar *actions* '())

(defconstant +warm-up+ 2)

(defstruct (action (:copier nil))
  name function repetitions only-by-name-p
  (warm-up +warm-up+)
  ;; Those of limits.lisp only
  limit hourly saved)

(defun add-action (action)
  "Replace the action with this name. Those with a limit are a set of their own."
  (flet ((same-p (other)
           (and (string= (action-name other) (action-name action))
                (eq (null (action-limit other)) (null (action-limit action))))))
    (setf *actions* (append (remove-if #'same-p *actions*) (list action)))))

(defmacro define-action (name (&rest options &key (repetitions 10) &allow-other-keys)
                         &body body)
  "BODY prepares what is needed and calls REPEAT, which measures its own body. With ONLY-BY-NAME-P
the action is left out of a complete run and has no counts, for example because processes compete."
  `(add-action (make-action ,@options :name ,name :repetitions ,repetitions
                                      :function (lambda () ,@body))))

;;; Input and output

(defun clx-display ()
  (when (find-package "XLIB")
    (let ((reader (uiop:find-symbol* "CLX-PORT-DISPLAY" "CLIM-CLX" nil)))
      (when (and reader (compute-applicable-methods (fdefinition reader) (list *port*)))
        (funcall reader *port*)))))

(defun finish-requests ()
  (climi::port-force-output *port*)
  (let ((display (clx-display)))
    (when display
      (uiop:symbol-call "XLIB" "DISPLAY-FINISH-OUTPUT" display))))

(defun handle-queued-events ()
  "Handle the events of all frames. Return true if there was one."
  (let ((handled nil))
    (map-over-frames
     (lambda (frame)
       (let ((sheet (frame-top-level-sheet frame)))
         (when sheet
           (loop for event = (event-read-no-hang sheet)
                 while event
                 do (setf handled t)
                    (handle-event (event-sheet event) event)))))
     :port *port*)
    handled))

(defun settle ()
  "Return when the server has done everything and nothing is left to handle."
  (loop do (finish-requests)
        while (or (loop with some = nil
                        while (climi::process-next-event *port* :timeout 0)
                        do (setf some t)
                        finally (return some))
                  (handle-queued-events))))

;;; Counters

(sb-ext:defglobal **counting** nil)
(sb-ext:defglobal **counts** (make-hash-table :test #'equal))

(defun note-count (name &optional (amount 1))
  (when **counting**
    (incf (gethash name **counts** 0) amount)))

(defun encapsulate-if-there (name package wrapper)
  (let ((symbol (uiop:find-symbol* name package nil)))
    (when (and symbol (fboundp symbol))
      (sb-int:encapsulate symbol 'speed wrapper))))

(defun count-requests ()
  "A request number has 16 bits, and a full buffer holds fewer requests than that."
  (let ((last nil))
    (encapsulate-if-there
     "BUFFER-FLUSH" "XLIB"
     (lambda (function buffer &rest arguments)
       (let ((number (uiop:symbol-call "XLIB" "BUFFER-REQUEST-NUMBER" buffer)))
         (when last
           (note-count "requests" (mod (- number last) 65536)))
         (setf last number))
       (apply function buffer arguments)))
    (encapsulate-if-there
     "BUFFER-WRITE" "XLIB"
     (lambda (function vector buffer start end)
       (note-count "sent" (- end start))
       (funcall function vector buffer start end)))))

(defun count-records ()
  (dolist (name '("MAP-OVER-OUTPUT-RECORDS-1" "MAP-OVER-OUTPUT-RECORDS-CONTAINING-POSITION"
                  "MAP-OVER-OUTPUT-RECORDS-OVERLAPPING-REGION"))
    (encapsulate-if-there
     name "CLIM-INTERNALS"
     (lambda (function continuation &rest arguments)
       (apply function
              (lambda (&rest continuation-arguments)
                (note-count "records")
                (apply continuation continuation-arguments))
              arguments)))))

(defun count-calls (measure name)
  (encapsulate-if-there name "CLIM-INTERNALS"
                        (lambda (function &rest arguments)
                          (note-count measure)
                          (apply function arguments))))

(defun install-counters ()
  (when (clx-display)
    (count-requests))
  (count-records)
  (count-calls "repaints" "HANDLE-REPAINT")
  (count-calls "layouts" "COMPOSE-SPACE"))

;;; Repetitions

(defvar *action* nil)
(defvar *mode* nil)
(defvar *times* '())
(defvar *bytes* 0)
(defvar *bytes-before* 0)
(defvar *time-before* 0)
(defvar *processor-times* '())
(defvar *processor-time-before* 0)

(defvar *first-time* nil)

(defconstant +counted+ 2)

(defun clock (name)
  "Nanoseconds. The clock of GET-INTERNAL-REAL-TIME moves in steps of 4 ms."
  (multiple-value-bind (seconds nanoseconds)
      (sb-unix:clock-gettime name)
    (+ (* seconds 1000000000) nanoseconds)))

(defun elapsed-time ()
  (clock sb-unix:clock-monotonic))

(defun processor-time ()
  "That of this process alone, without the X server."
  (clock sb-unix:clock-process-cputime-id))

(defun wanted-repetitions ()
  (+ (action-warm-up *action*)
     (ecase *mode*
       (:time (action-repetitions *action*))
       (:count +counted+))))

(defun begin-repetition (index)
  (when (>= index (action-warm-up *action*))
    (setf **counting** (eq *mode* :count)))
  (setf *bytes-before* (sb-ext:get-bytes-consed)
        *processor-time-before* (processor-time)
        *time-before* (elapsed-time)))

(defun end-repetition (index)
  (settle)
  (let ((time (- (elapsed-time) *time-before*))
        (processor-time (- (processor-time) *processor-time-before*))
        (bytes (- (sb-ext:get-bytes-consed) *bytes-before*)))
    (setf **counting** nil)
    (when (zerop index)
      (setf *first-time* time))
    (when (>= index (action-warm-up *action*))
      (push time *times*)
      (push processor-time *processor-times*)
      (incf *bytes* bytes))))

(defun call-repeatedly (function)
  (settle)
  (dotimes (index (wanted-repetitions))
    (begin-repetition index)
    (funcall function index)
    (end-repetition index)))

(defmacro repeat ((&optional (index (gensym "INDEX"))) &body body)
  `(call-repeatedly (lambda (,index)
                      (declare (ignorable ,index))
                      ,@body)))

;;; Results

(defun milliseconds (time)
  (/ time 1000000.0))

(defun median (numbers)
  (let ((sorted (sort (copy-list numbers) #'<)))
    (elt sorted (floor (length sorted) 2))))

(defun write-measure (stream action measure value)
  (format stream "~{~A~^~C~}~%" (list (action-name action) #\Tab measure #\Tab value)))

(defun run-action (action mode)
  (let ((*action* action) (*mode* mode) (*times* '()) (*processor-times* '())
        (*bytes* 0)
        (*random-state* (sb-ext:seed-random-state 1)))
    (clrhash **counts**)
    (sb-ext:gc)
    (funcall (action-function action))
    (assert (= (length *times*) (- (wanted-repetitions) (action-warm-up action))) ()
            "~A was measured ~D times" (action-name action) (length *times*))
    (values *times* *processor-times* *bytes*)))

(defun measure-action (action stream)
  "Counting makes the program slower, so times and bytes come from a run of their own."
  (multiple-value-bind (times processor-times bytes) (run-action action :time)
    (loop for (name values) in `(("elapsed" ,times) ("processor" ,processor-times))
          do (write-measure stream action name (milliseconds (reduce #'min values)))
             (write-measure stream action (format nil "median ~A" name)
                            (milliseconds (median values))))
    (write-measure stream action "bytes" (round bytes (length times)))))

(defun measure-against-limit (action stream)
  "Write each time by itself: the report wants the slow ones too."
  (write-measure stream action "limit" (action-limit action))
  (write-measure stream action "hourly" (action-hourly action))
  (let ((times (run-action action :time)))
    (write-measure stream action "first" (milliseconds *first-time*))
    (dolist (time (reverse times))
      (write-measure stream action "value" (milliseconds time)))))

(defun count-action (action stream)
  (run-action action :count)
  (loop for measure in '("requests" "sent" "records" "repaints" "layouts")
        do (write-measure stream action measure
                          (/ (gethash measure **counts** 0) +counted+ 1.0))))

(defun call-reporting-failure (action stream function)
  (handler-case (sb-ext:with-timeout 300 (funcall function action stream))
    ((or error sb-ext:timeout) (condition)
      (format t "~&~A failed: ~A~%" (action-name action) condition)
      (write-measure stream action "failed"
                     (substitute #\Space #\Tab
                                 (substitute #\Space #\Newline (princ-to-string condition)))))))

(defun chosen-actions ()
  "Those of actions.lisp to compare two checkouts, or those of limits.lisp. In a saved image
only those that are for it."
  (let ((actions (remove-if-not (cond ((uiop:getenvp "MCCLIM_SPEED_SAVED")
                                       #'action-saved)
                                      ((uiop:getenvp "MCCLIM_SPEED_LIMITS")
                                       (lambda (action)
                                         (and (action-limit action)
                                              (not (action-saved action)))))
                                      (t
                                       (complement #'action-limit)))
                                *actions*))
        (names (remove "" (uiop:split-string (or (uiop:getenv "MCCLIM_SPEED_ACTIONS") "")
                                             :separator ";")
                       :test #'string=)))
    (if names
        (remove-if-not (lambda (action)
                         (member (action-name action) names :test #'string=))
                       actions)
        (remove-if #'action-only-by-name-p actions))))

(defun chosen-backend ()
  (alexandria:make-keyword (string-upcase (uiop:getenv "MCCLIM_SPEED_BACKEND"))))

(defun main ()
  ;; What a user feels includes the garbage collector as SBCL sets it up.
  (unless (uiop:getenvp "MCCLIM_SPEED_LIMITS")
    (setf (sb-ext:bytes-consed-between-gcs) (* 200 1024 1024)))
  (setf clim-sys:*multiprocessing-p* nil)
  (setf mcclim-truetype::*dpi* 96)
  (let ((backend (chosen-backend)))
    (cond ((eq backend :sdl2)
           (set (uiop:find-symbol* "*MULTIPROCESSING-P*" "MCCLIM-SDL2") nil)
           ;; As in the thread that the backend starts otherwise.
           (sb-int:with-float-traps-masked (:invalid :divide-by-zero :overflow :underflow :inexact)
             (measure-backend backend)))
          (t
           (measure-backend backend)))))

(defun measure-backend (backend)
  (setf climi::*default-server-path* (list backend)
        *port* (find-port :server-path (list backend)))
  (when (uiop:getenvp "MCCLIM_SPEED_INSTRUCTIONS")
    (start-counting-instructions))
  (with-open-file (stream (uiop:getenv "MCCLIM_SPEED_RESULT")
                          :direction :output :if-exists :supersede)
    (dolist (action (chosen-actions))
      (let ((start (elapsed-time)))
        (call-reporting-failure action stream
                                (cond ((uiop:getenvp "MCCLIM_SPEED_INSTRUCTIONS")
                                       #'count-instructions)
                                      ((action-limit action) #'measure-against-limit)
                                      (t #'measure-action)))
        (format t "~&~A: ~,1F s~%" (action-name action)
                (/ (milliseconds (- (elapsed-time) start)) 1000))))
    (when (uiop:getenvp "MCCLIM_SPEED_COUNT")
      (cond ((uiop:getenvp "MCCLIM_SPEED_LIMITS")
             (measure-memory stream))
            (t
             (install-counters)
             (dolist (action (remove-if #'action-only-by-name-p (chosen-actions)))
               (call-reporting-failure action stream #'count-action)))))))
