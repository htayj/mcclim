(require :sb-posix)
(load (merge-pathnames "resources.lisp" *load-truename*))

(defpackage "ENDURANCE"
  (:use "CLIM-LISP" "CLIM")
  (:export "FAIL" "FAIL-DEEP" "INSPECT-SAMPLE" "FILL-LINES" "SAMPLE-GRAPH" "SAMPLE-TABLE"))
(in-package "ENDURANCE")

;;; The driver sends requests through a pipe, and each gets one line in the file of replies. A
;;; question about a window is answered by the process that handles the events of that window, so
;;; an answer also shows that the window is alive.

(defvar *output* (uiop:ensure-directory-pathname (uiop:getenv "GUI_OUTPUT")))
(defvar *reply-lock* (sb-thread:make-mutex :name "replies"))
(defvar *replies* (open (merge-pathnames "replies" *output*)
                        :direction :output :if-exists :supersede :external-format :utf-8))

(defun reply (id value)
  (let ((line (with-standard-io-syntax
                (let ((*print-readably* nil))
                  (format nil "~S~%" (list id value))))))
    (sb-thread:with-mutex (*reply-lock*)
      (write-string line *replies*)
      (finish-output *replies*))))

;;; Errors

(define-condition planned-error (error) ()
  (:report "This error is planned."))

(defun fail () (error 'planned-error))

(defun fail-deep (depth)
  (if (plusp depth)
      (1+ (fail-deep (1- depth)))
      (with-simple-restart (continue "Go on without a value.")
        (fail))))

(defun stack-names ()
  (let ((names '()))
    (sb-debug:map-backtrace
     (lambda (frame)
       (push (princ-to-string (sb-di:debug-fun-name (sb-di:frame-debug-fun frame))) names)))
    (nreverse names)))

(defun own-fault-p (condition names)
  "True if the user asked for the error, by a planned one or by a form that was evaluated."
  (or (typep condition 'planned-error)
      (find-if (lambda (name)
                 (member name '("EVAL" "EVAL-STRING-IN-FRAME" "SIMPLE-EVAL-IN-LEXENV")
                         :test #'string=))
               names)))

(defun one-line (object)
  (substitute #\Space #\Newline
              (handler-case (princ-to-string object)
                (error () "an object that cannot be printed"))))

(defun print-stack (stream)
  (let ((*print-length* 5) (*print-level* 3) (*print-pretty* nil))
    (handler-case (sb-debug:print-backtrace :stream stream :count 70)
      (error (condition) (format stream "(the backtrace fails: ~A)" (type-of condition))))))

(defun note-find (kind text)
  (gui-log:note "FIND ~A: ~A~%~A" kind text (with-output-to-string (stream) (print-stack stream))))

(defvar *debuggers* 0)

;;; The debugger runs in the process that failed, and until it ends no window of that process but the
;;; debugger's own handles events.
(defvar *failed-processes* '())
(defvar *failed-lock* (sb-thread:make-mutex :name "failed processes"))

(defun call-as-failed-process (function)
  (let ((process (list (clim-sys:current-process))))
    (sb-thread:with-mutex (*failed-lock*)
      (push process *failed-processes*))
    (unwind-protect (funcall function)
      (sb-thread:with-mutex (*failed-lock*)
        (setf *failed-processes* (remove process *failed-processes*))))))

(defun port-process-p ()
  (some (lambda (port) (eq (climi::port-event-process port) (clim-sys:current-process)))
        climi::*all-ports*))

(defun enter-debugger (condition hook)
  (declare (ignore hook))
  (let ((names (stack-names)) (text (format nil "~S ~A" (type-of condition) (one-line condition))))
    (if (own-fault-p condition names)
        (gui-log:note "PLANNED ~A" text)
        (note-find "condition" text))
    (when (port-process-p)
      (gui-log:note "FIND dead: a condition in the event process")
      (gui-log:leave :code 1))
    (when (>= *debuggers* 3)
      (unless (own-fault-p condition names)
        (note-find "debugger" "three debuggers in one process"))
      (abort))
    (let ((*debuggers* (1+ *debuggers*))
          (sb-ext:*invoke-debugger-hook* #'enter-debugger))
      (call-as-failed-process
       (lambda () (clim-debugger:debugger condition #'enter-debugger))))))

(setf sb-ext:*invoke-debugger-hook* #'enter-debugger)

;;; What the user works with

(defvar *directory*
  (ensure-directories-exist
   (uiop:ensure-directory-pathname
    (format nil "~Aendurance-~D/" (uiop:temporary-directory) (sb-posix:getpid)))))

(defun make-file (name text)
  (with-open-file (stream (merge-pathnames name *directory*)
                          :direction :output :if-exists :supersede)
    (write-string text stream)))

(make-file "one.lisp" "(defun cl-user::loaded-one () 1)")
(make-file "two.txt" (format nil "~{Line ~D of a text that is shown.~%~}"
                             (loop for number from 1 to 80 collect number)))
(ensure-directories-exist (merge-pathnames "sub/deeper/" *directory*))
(uiop:copy-file (merge-pathnames "Auxiliary/data/icons/listener-logo.png" fork-scripts:*root*)
                (merge-pathnames "good.png" *directory*))

(defun make-sample (number)
  "Plain data, which an inspector may change without harm."
  (ecase (mod number 4)
    (0 (list 1 2 (list "three" 4.5 (list 5 6)) :seven nil t))
    (1 (vector 1 "two" (vector 3 4) (list 5 6 7) #\8))
    (2 (let ((table (make-hash-table :test #'equal)))
         (dotimes (index 12 table)
           (setf (gethash (format nil "key ~D" index) table) (list index (* index index))))))
    (3 (loop for index below 60 collect (list index (format nil "~R" index))))))

(defvar *sample-frames* (make-hash-table :test #'eq :weakness :key :synchronized t))

(defun inspect-sample (number)
  (let ((frame (nth-value 1 (clouseau:inspect (make-sample number) :new-process t))))
    (setf (gethash frame *sample-frames*) t)
    (values)))

(defun fill-lines (count)
  (dotimes (index count (values))
    (format t "Line ~D of ~D~%" (1+ index) count)))

(defun sample-graph (depth)
  (format-graph-from-roots
   (list (list 1 depth))
   (lambda (node stream)
     (present (first node) 'integer :stream stream))
   (lambda (node)
     (destructuring-bind (number depth) node
       (when (plusp depth)
         (list (list (* 2 number) (1- depth)) (list (1+ (* 2 number)) (1- depth))))))
   :orientation :horizontal :stream *standard-output*)
  (terpri)
  (values))

(defun sample-table (rows)
  (formatting-table (t :x-spacing 12)
    (dotimes (row rows)
      (formatting-row (t)
        (dotimes (column 5)
          (formatting-cell (t :align-x :right)
            (present (* (1+ row) (1+ column)) 'integer))))))
  (terpri)
  (values))

;;; A frame that opens every kind of dialog and fails wherever it is asked to

(defvar *armed* nil)

(defun fault-point (site)
  (when (eq site *armed*)
    (setf *armed* nil)
    (fail)))

(define-application-frame troubles ()
  ((count :initform 0 :accessor troubles-count))
  (:pointer-documentation t)
  (:panes
   (display :application :display-function 'display-troubles :display-time :command-loop
                         :incremental-redisplay t)
   (callback :push-button :label "Callback"
                          :activate-callback (lambda (gadget)
                                               (declare (ignore gadget))
                                               (fail)))
   (interactor :interactor))
  (:layouts (default (vertically () (1/2 display) callback (+fill+ interactor)))
            (sideways (horizontally () (1/2 display) (+fill+ interactor))))
  (:geometry :width 560 :height 420))

(defun display-troubles (frame stream)
  (dotimes (index (1+ (mod (troubles-count frame) 25)))
    (updating-output (stream :unique-id index :cache-value (+ index (troubles-count frame)))
      (present (+ index (troubles-count frame)) 'integer :stream stream)
      (terpri stream)))
  (fault-point :display))

(define-troubles-command (com-count :name t :menu t) ()
  (incf (troubles-count *application-frame*)))

(define-troubles-command (com-pick :name t) ((number 'integer :gesture :select))
  (format *query-io* "Picked ~D~%" number)
  (incf (troubles-count *application-frame*)))

(define-troubles-command (com-command :name "Fail" :menu "Fail") () (fail))

(define-troubles-command (com-display :name "Fail Display" :menu "Display") ()
  (setf *armed* :display)
  (incf (troubles-count *application-frame*)))

(define-troubles-command (com-layout :name t :menu "Layout") ()
  (let ((frame *application-frame*))
    (setf (frame-current-layout frame)
          (if (eq (frame-current-layout frame) 'default) 'sideways 'default))))

(defun ask (stream)
  (let ((name "a name") (number 3) (choice :one) (flag nil))
    (setf name (accept 'string :stream stream :prompt "Name" :default name))
    (terpri stream)
    (setf number (accept 'integer :stream stream :prompt "Number" :default number))
    (terpri stream)
    (setf choice (accept '(member :one :two :three) :stream stream :prompt "Choice"
                                                    :default choice))
    (terpri stream)
    (setf flag (accept 'boolean :stream stream :prompt "Flag" :default flag))
    (list name number choice flag)))

(define-troubles-command (com-window-dialog :name t :menu "Window") ()
  (accepting-values (*query-io* :own-window t :label "A dialog") (ask *query-io*)))

(define-troubles-command (com-inline-dialog :name t :menu "Inline") ()
  (accepting-values (*query-io*) (ask *query-io*)))

(define-troubles-command (com-notify :name t :menu "Notify") ()
  (notify-user *application-frame* "A message to the user."))

(define-troubles-command (com-choose :name t :menu "Choose") ()
  (format *query-io* "~S~%"
          (menu-choose '(("One" . 1) ("Two" . 2) ("More" :items (("Three" . 3) ("Four" . 4))))
                       :label "Numbers")))

(define-troubles-command (com-select-file :name t :menu "File") ()
  (frame-manager-select-file (frame-manager *application-frame*)
                             :frame *application-frame* :default (merge-pathnames "two.txt"
                                                                                  *directory*)))

;;; Opening

(defun example (name package)
  (find-symbol name package))

(defparameter *examples*
  '((:address-book "ADDRESS-BOOK" "CLIM-DEMO.ADDRESS-BOOK")
    (:fig "CLIM-FIG" "CLIM-DEMO.CLIM-FIG")
    (:gadgets "GADGET-TEST" "CLIM-DEMO")
    (:methods "METHOD-BROWSER" "CLIM-DEMO")
    (:checkers "CLIM-CHECKERS" "CLIM-DEMO.CHECKERS")
    (:drawing "DRAWING-TESTS" "CLIM-DEMO.DRAWING-TESTS")
    (:tables "TABLES-WITH-BORDERS" "CLIM-DEMO.TABLES-WITH-BORDERS")
    (:troubles "TROUBLES" "ENDURANCE")))

(defun in-process (name function)
  (clim-sys:make-process (lambda ()
                           (let ((*package* (find-package "CLIM-USER"))
                                 (*default-pathname-defaults* *directory*))
                             (with-simple-restart (abort "End ~A" name)
                               (funcall function))))
                         :name name))

(defun open-kind (kind argument)
  (case kind
    (:listener (in-process "Listener"
                           (lambda ()
                             (clim-listener:run-listener :debugger nil :width 700 :height 480))))
    (:inspector (inspect-sample argument))
    (:scigraph (funcall (example "MAKE-DEMO-FRAME" "GRAPH")))
    (t (destructuring-bind (name package) (rest (assoc kind *examples*))
         (let ((class (example name package)))
           (in-process name (lambda ()
                              (run-frame-top-level (make-application-frame class)))))))))

;;; Windows

(defvar *serial* 0)
(defvar *serials* (make-hash-table :test #'eq :weakness :key :synchronized t))

(defun serial (sheet)
  (or (gethash sheet *serials*)
      (setf (gethash sheet *serials*) (incf *serial*))))

(defun top-sheets ()
  (let ((sheets '()))
    (dolist (port climi::*all-ports*)
      (dolist (graft (climi::port-grafts port))
        (dolist (sheet (sheet-children graft))
          (when (and (sheet-enabled-p sheet) (climi::sheet-direct-mirror sheet))
            (push sheet sheets)))))
    (sort sheets #'< :key #'serial)))

(defun sheet-of (serial)
  (find serial (top-sheets) :key #'serial))

(defun plain-inspector-p (frame)
  (gethash frame *sample-frames*))

(defun owner-of-menu (sheet)
  "The serial of the window that the menu SHEET belongs to, or NIL."
  (let ((process (and (pane-frame sheet) (climi::frame-process (pane-frame sheet)))))
    (flet ((owner-p (other)
             (and (pane-frame other)
                  (not (typep other 'climi::unmanaged-top-level-sheet-pane))
                  (or (eq (pane-frame other) (pane-frame sheet))
                      (eq (pane-frame other) (frame-calling-frame (pane-frame sheet)))
                      (and process (eq process (climi::frame-process (pane-frame other))))))))
      (let ((owner (and (pane-frame sheet) (find-if #'owner-p (reverse (top-sheets))))))
        (and owner (serial owner))))))

(defun describe-window (sheet)
  (let ((frame (pane-frame sheet))
        (region (transform-region (climi::sheet-delta-transformation sheet (graft sheet))
                                  (sheet-region sheet))))
    (with-bounding-rectangle* (x1 y1 x2 y2) region
      (list :serial (serial sheet)
            :kind (cond ((typep sheet 'climi::unmanaged-top-level-sheet-pane) "MENU")
                        (frame (symbol-name (type-of frame)))
                        (t "OTHER"))
            :called (and frame (frame-calling-frame frame) t)
            :owner (and (typep sheet 'climi::unmanaged-top-level-sheet-pane)
                        (owner-of-menu sheet))
            :place (mapcar #'round (list x1 y1 (- x2 x1) (- y2 y1)))))))

(defun debugger-sheet-p (sheet)
  (typep (pane-frame sheet) 'clim-debugger::clim-debugger))

(defun waiting-for-debugger-p (sheet)
  "True if the process of SHEET is in a debugger that has another window."
  (flet ((process (sheet)
           (and (pane-frame sheet) (climi::frame-process (pane-frame sheet)))))
    (let ((process (process sheet)))
      (and process
           (find process *failed-processes* :key #'first)
           (or (not (debugger-sheet-p sheet))
               (some (lambda (other)
                       (and (debugger-sheet-p other) (eq process (process other))
                            (> (serial other) (serial sheet))))
                     (top-sheets)))))))

(defun in-window (serial function)
  "Call FUNCTION with the window SERIAL in the process that handles its events."
  (let ((sheet (sheet-of serial)))
    (when (and sheet (not (waiting-for-debugger-p sheet)))
      (queue-event sheet (make-instance 'climi::lambda-event
                                        :sheet sheet :thunk (lambda () (funcall function sheet))))
      t)))

;;; Targets

(defun subclass-count (class)
  (let ((seen (make-hash-table :test #'eq)))
    (labels ((visit (class)
               (unless (or (gethash class seen) (> (hash-table-count seen) 60))
                 (setf (gethash class seen) t)
                 (mapc #'visit (closer-mop:class-direct-subclasses class)))))
      (visit class))
    (hash-table-count seen)))

(defun plain-place-p (object)
  "True if a change of the inspected OBJECT changes only data of this file."
  (loop for place = (if (typep object 'clouseau:inspected-object)
                        (clouseau:place object)
                        object)
          then (clouseau:parent place)
        while place
        always (or (not (clouseau:valuep place))
                   (typep (clouseau:value place) '(or number string symbol character list
                                                   array hash-table)))))

(defun harmless-p (object frame)
  "False if a click on OBJECT could leave the directory of this run, load a system, or show
thousands of classes."
  (typecase object
    (pathname (uiop:subpathp (merge-pathnames object *directory*) *directory*))
    (asdf:component nil)
    (class (and (not (typep frame 'clouseau::inspector)) (< (subclass-count object) 40)))
    (t t)))

(defun gadget-text (gadget)
  (let ((label (and (typep gadget 'climi::labelled-gadget) (gadget-label gadget))))
    (if (stringp label) label "")))

(defun presentation-flags (presentation frame)
  (when (or (not (typep frame '(or clouseau::inspector clim-debugger::clim-debugger)))
            (and (plain-inspector-p frame)
                 (typep (presentation-object presentation)
                        '(or clouseau:inspected-object clouseau:basic-place))
                 (plain-place-p (presentation-object presentation))))
    '(:menu)))

(defun visible-presentations (stream region)
  (let ((found '()))
    (labels ((visit (record)
               (when (presentationp record)
                 (push record found))
               (when (output-record-p record)
                 (map-over-output-records-overlapping-region #'visit record region))))
      (visit (stream-output-history stream)))
    (nreverse found)))

(defun sample (list count)
  "At most COUNT elements of LIST, spread evenly."
  (let ((length (length list)))
    (if (<= length count)
        list
        (loop with vector = (coerce list 'vector)
              for index below count
              collect (aref vector (floor (* index length) count))))))

(defun window-targets (top)
  "Lists of the kind, the text, the rectangle in the window and the flags of what a user can
aim at."
  (let ((frame (pane-frame top)) (targets '()))
    (labels ((add (kind text sheet region flags)
               (with-bounding-rectangle* (x1 y1 x2 y2)
                   (region-intersection
                    (sheet-region top)
                    (transform-region (climi::sheet-delta-transformation sheet top) region))
                 (when (and (< (1+ x1) x2) (< (1+ y1) y2))
                   (push (list kind text (mapcar #'round (list x1 y1 x2 y2)) flags) targets))))
             (visit (sheet)
               (when (sheet-viewable-p sheet)
                 (typecase sheet
                   (gadget (add :gadget (gadget-text sheet) sheet (sheet-region sheet) '()))
                   (output-recording-stream
                    (let ((visible (or (pane-viewport-region sheet) (sheet-region sheet))))
                      (add :pane (princ-to-string (pane-name sheet)) sheet visible '())
                      (dolist (presentation (sample (visible-presentations sheet visible) 60))
                        (when (harmless-p (presentation-object presentation) frame)
                          (add :presentation
                               (one-line (climi::presentation-type-name
                                          (presentation-type presentation)))
                               sheet
                               (region-intersection visible (bounding-rectangle presentation))
                               (presentation-flags presentation frame))))))))))
      (map-over-sheets #'visit top))
    (nreverse targets)))

;;; Resources. A walk through the heap misses some objects, so frames, sheets and pixmaps are noted
;;; when they are made, in tables that do not keep them. SDL2 has its pixmaps in the program.

(defvar *frames* (make-hash-table :test #'eq :weakness :key :synchronized t))
(defvar *sheets* (make-hash-table :test #'eq :weakness :key :synchronized t))

(defmethod initialize-instance :around ((frame application-frame) &key)
  (setf (gethash frame *frames*) t)
  (call-next-method))

(defmethod initialize-instance :around ((sheet climi::basic-sheet) &key)
  (setf (gethash sheet *sheets*) t)
  (call-next-method))

(defvar *pixmaps* (make-hash-table :test #'eq :weakness :key :synchronized t))

(defmethod allocate-pixmap :around ((medium t) width height)
  (declare (ignore width height))
  (let ((pixmap (call-next-method)))
    (when pixmap
      (setf (gethash pixmap *pixmaps*) t))
    pixmap))

(defun kinds-in (table)
  "The names of the classes of the objects in TABLE, each with the number of its instances."
  (let ((counts '()))
    (sb-ext:with-locked-hash-table (table)
      (loop for object being each hash-key of table
            do (incf (getf counts (type-of object) 0))))
    counts))

(defun collect-garbage ()
  (loop repeat 3
        do (sb-ext:gc :full t)
           (sleep .05)))

(defun open-files ()
  (length (directory "/proc/self/fd/*" :resolve-symlinks nil)))

(defun resident-megabytes ()
  (with-open-file (stream "/proc/self/status")
    (loop for line = (read-line stream nil)
          while line
          when (uiop:string-prefix-p "VmRSS:" line)
            return (round (parse-integer line :start 6 :junk-allowed t) 1024))))

(defun instance-counts ()
  "A table from the name of each class to the number of its instances in the heap."
  (let ((counts (make-hash-table :test #'eq)) (names (make-hash-table :test #'eq)))
    (sb-vm:map-allocated-objects
     (lambda (object type size)
       (declare (ignore size))
       (when (= type sb-vm:instance-widetag)
         (incf (gethash (class-of object) counts 0))))
     :dynamic)
    (maphash (lambda (class count)
               (incf (gethash (class-name class) names 0) count))
             counts)
    names))

(defvar *first-counts* nil)

(defun note-grown-classes (counts)
  "Write to the log what there is more of than at the first call."
  (if (null *first-counts*)
      (setf *first-counts* counts)
      (let ((grown (loop for name being each hash-key of counts using (hash-value count)
                         for more = (- count (gethash name *first-counts* 0))
                         when (> more 20) collect (list more name))))
        (gui-log:note "GROWN ~{~%  ~{~8D ~S~}~}"
                      (subseq (sort grown #'> :key #'first) 0 (min 30 (length grown)))))))

(defun census (thoroughly)
  (collect-garbage)
  (when thoroughly
    (gui-log:note "FRAMES ~S" (kinds-in *frames*))
    (note-grown-classes (instance-counts)))
  (append (list :heap (round (sb-kernel:dynamic-usage) 1024)
                :resident (resident-megabytes)
                :threads (length (sb-thread:list-all-threads))
                :files (open-files)
                :frames (hash-table-count *frames*)
                :sheets (hash-table-count *sheets*)
                :pixmaps (hash-table-count *pixmaps*))
          (endurance-resources:server-resources)))

(defun note-stacks ()
  (dolist (thread (sb-thread:list-all-threads))
    (unless (eq thread sb-thread:*current-thread*)
      (let ((done (sb-thread:make-semaphore)))
        (handler-case
            (progn (sb-thread:interrupt-thread
                    thread
                    (lambda ()
                      (gui-log:note "STACK OF ~A~%~A" (sb-thread:thread-name thread)
                                    (with-output-to-string (stream) (print-stack stream)))
                      (sb-thread:signal-semaphore done)))
                   (unless (sb-thread:wait-on-semaphore done :timeout 3)
                     (gui-log:note "STACK OF ~A: no answer" (sb-thread:thread-name thread))))
          (error (condition)
            (gui-log:note "STACK OF ~A: ~A" (sb-thread:thread-name thread) condition)))))))

;;; Requests

(defun repaint (top)
  (repaint-sheet top (sheet-region top))
  (medium-finish-output (sheet-medium top)))

(defun answer-request (id operation &rest arguments)
  (flet ((ask (serial function)
           (unless (in-window serial (lambda (sheet) (reply id (funcall function sheet))))
             (reply id :gone))))
    (ecase operation
      (:windows (reply id (mapcar #'describe-window (top-sheets))))
      (:targets (ask (first arguments) #'window-targets))
      (:ping (ask (first arguments) (constantly :alive)))
      (:repaint (ask (first arguments) (lambda (sheet) (repaint sheet) :painted)))
      (:close (let ((sheet (sheet-of (first arguments))))
                (when sheet
                  (queue-event sheet (make-instance 'window-manager-delete-event :sheet sheet)))
                (reply id (and sheet t))))
      (:open (open-kind (first arguments) (second arguments))
       (reply id t))
      (:census (reply id (census (first arguments))))
      (:stacks (note-stacks)
       (reply id t)))))

(defun serve-requests ()
  (let ((pipe (sb-ext:native-namestring (merge-pathnames "requests" *output*))))
    (sb-posix:mkfifo pipe #o600)
    (gui-log:note "READY")
    (open-kind :listener 0)
    (with-open-file (stream pipe :external-format :utf-8)
      (loop for request = (with-standard-io-syntax (read stream nil '(0 :stop)))
            until (eq (second request) :stop)
            do (handler-case (apply #'answer-request request)
                 (error (condition)
                   (note-find "request" (format nil "~S ~A" request (one-line condition)))
                   (reply (first request) :failed)))))))

(when (boundp 'cl-user::*before-requests*)
  (load (symbol-value 'cl-user::*before-requests*)))
(uiop:chdir *directory*)
(setf *default-pathname-defaults* *directory*)
(serve-requests)
(uiop:chdir (uiop:temporary-directory))
(gui-log:note "STOPPED")
