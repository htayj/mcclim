(require :sb-posix)

(defpackage "FUZZ-EXAMPLES"
  (:use "CLIM-LISP" "CLIM"))
(in-package "FUZZ-EXAMPLES")

(defvar cl-user::*fuzz-known-failure* nil
  "What the condition or the backtrace contains when a case with a known failure
ends as expected.")

(defvar cl-user::*fuzz-examples* nil
  "The example of a case with a known failure.")

(defun report (control &rest arguments)
  (gui-log:note "~?" control arguments))

;;; Printing the frame that SIGINT interrupted can fail.
(defun print-stack (stream)
  (handler-bind ((condition
                   (lambda (condition)
                     (let ((restart (find "SKIP-PRINTING-FRAME" (compute-restarts condition)
                                          :key #'restart-name :test #'string=)))
                       (when (and restart
                                  (typep condition '(or serious-condition sb-di:debug-error)))
                         (invoke-restart restart))))))
    (sb-debug:print-backtrace :stream stream :count 60)))

(defun quit-on-condition (condition hook)
  (declare (ignore hook))
  (let* ((text (substitute #\Space #\Newline
                           (format nil "~S: ~A" (type-of condition) condition)))
         (stack (with-output-to-string (stream)
                  (let ((*print-length* 5) (*print-level* 3) (*print-pretty* nil))
                    (print-stack stream))))
         (known (and cl-user::*fuzz-known-failure*
                     (search cl-user::*fuzz-known-failure*
                             (concatenate 'string text stack)))))
    (report "~%UNHANDLED ~A~%~A" text stack)
    (when known
      (report "KNOWN FAILURE"))
    (gui-log:leave :code (if known 0 1))))

(setf sb-ext:*invoke-debugger-hook* #'quit-on-condition)

;;; Each kind of action is logged when the application meets it for the first time.
;;; scripts/fuzz-examples --judge compares them with the file actions.
(defvar *actions* '())

(defun note-action (action)
  (unless (member action *actions* :test #'equal)
    (push action *actions*)
    (report "ACTION ~(~{~A~^-~}~)" (if (listp action) action (list action)))))

;;; Without a window manager nobody can ask a window to close. The driver gives it
;;; this size instead, and the window gets the event a window manager would send.
(defmethod note-sheet-region-changed :after ((sheet climi::top-level-sheet-pane)
                                             &key &allow-other-keys)
  (with-bounding-rectangle* (:width width :height height) sheet
    (when (and (= (round width) 333) (= (round height) 222))
      (queue-event sheet (make-instance 'window-manager-delete-event :sheet sheet)))
    (let ((size (list (round width) (round height)))
          (first-size (and (pane-frame sheet)
                           (frame-properties (pane-frame sheet) 'first-size))))
      (when (and first-size (not (member size (list first-size '(300 200) '(333 222))
                                         :test #'equal)))
        (note-action :resize)))))

;;; The driver decides what to run; its arguments follow the options of SBCL.
(defun driver-arguments ()
  (let ((words (uiop:split-string
                (uiop:read-file-string (format nil "/proc/~D/cmdline" (sb-posix:getppid)))
                :separator '(#\Nul))))
    (remove "" (rest (member "--end-toplevel-options" words :test #'string=))
            :test #'string=)))

(defun frame-class (name)
  "The frame class NAME, given as CLASS or PACKAGE:CLASS, in a package of the examples."
  (destructuring-bind (class &optional package-name)
      (reverse (uiop:split-string (string-upcase name) :separator ":"))
    (dolist (package (list-all-packages) (error "No example named ~A" name))
      (when (if package-name
                (string= package-name (package-name package))
                (uiop:string-prefix-p "CLIM-DEMO" (package-name package)))
        (let ((symbol (find-symbol class package)))
          (when (and symbol (find-class symbol nil)
                     (subtypep symbol 'application-frame))
            (return symbol)))))))

(defun map-over-presentations (function record)
  (map-over-output-records (lambda (child)
                             (when (presentationp child)
                               (funcall function child))
                             (map-over-presentations function child))
                           record))

(defvar *first-frame* nil)

(defun report-panes (frame)
  "The rectangles of the panes and of the first presentations in the window, where
input is most interesting."
  (let ((top (frame-top-level-sheet frame)) (rectangles '()))
    (unless (frame-properties frame 'first-size)
      (with-bounding-rectangle* (:width width :height height) top
        (setf (frame-properties frame 'first-size)
              (list (round width) (round height)))))
    (flet ((add (sheet region)
             (with-bounding-rectangle* (x1 y1 x2 y2)
                 (region-intersection
                  (sheet-region top)
                  (transform-region (climi::sheet-delta-transformation sheet top) region))
               (when (and (< x1 x2) (< y1 y2))
                 (pushnew (mapcar #'round (list x1 y1 x2 y2)) rectangles :test #'equal)))))
      (climi::map-over-sheets
       (lambda (sheet)
         (when (sheet-viewable-p sheet)
           (add sheet (sheet-region sheet))
           (when (output-recording-stream-p sheet)
             (let ((visible (or (pane-viewport-region sheet) (sheet-region sheet)))
                   (count 0))
               (map-over-presentations
                (lambda (presentation)
                  (when (<= (incf count) 60)
                    (add sheet (region-intersection visible
                                                    (bounding-rectangle presentation)))))
                (stream-output-history sheet))))))
       top))
    (let ((*print-right-margin* most-positive-fixnum))
      (report "~:[SECOND-PANES~;PANES~] ~S" (eq frame *first-frame*) rectangles))))

(defmethod note-frame-enabled :after (manager (frame standard-application-frame))
  (declare (ignore manager))
  (unless (frame-calling-frame frame)
    (unless *first-frame*
      (setf *first-frame* frame))
    (report-panes frame)))

(defvar *displayed-frames* '())

(defmethod redisplay-frame-panes :after ((frame standard-application-frame) &key force-p)
  (declare (ignore force-p))
  (unless (or (frame-calling-frame frame) (member frame *displayed-frames*))
    (push frame *displayed-frames*)
    (report-panes frame)))

(defvar *wanted-layout* nil)

(defmethod redisplay-frame-panes :before ((frame standard-application-frame) &key force-p)
  (declare (ignore force-p))
  (when (and *wanted-layout* (eq (frame-current-layout frame) *wanted-layout*))
    (setf *wanted-layout* nil)
    (note-action :layout-change)
    (report-panes frame)))

;;; The driver asks for these two with keys that no example uses.
(defun show-next-layout (frame)
  (let ((layouts (frame-all-layouts frame)))
    (when (rest layouts)
      (let ((next (or (second (member (frame-current-layout frame) layouts))
                      (first layouts))))
        (report "LAYOUT ~A" next)
        (setf *wanted-layout* next)
        ;; This can leave by a throw.
        (setf (frame-current-layout frame) next)))))

;;; The driver knows the second window by the beginning of its name. Some examples change the name.
(defvar *second-frame* nil)

(defmethod (setf frame-pretty-name) :around (name (frame standard-application-frame))
  (if (and (eq frame *second-frame*) (not (uiop:string-prefix-p "Second window" name)))
      (call-next-method (format nil "Second window ~A" name) frame)
      (call-next-method)))

(defun open-second-window (class)
  (clim-sys:make-process
   (lambda ()
     (report "SECOND OPEN")
     (setf *second-frame* (make-application-frame class :left 640 :top 0
                                                        :pretty-name "Second window"))
     (run-frame-top-level *second-frame*)
     (report "SECOND CLOSED"))
   :name "second window"))

(defun menu-sheet-p (sheet)
  (typep sheet 'climi::menu-unmanaged-top-level-sheet-pane))

(defun note-input (sheet name)
  "Note the action NAME, and also whether it met a menu or the second window."
  (note-action name)
  (let ((top (climi::get-top-level-sheet sheet))
        (graft (graft sheet)))
    (when (and graft (some (lambda (other)
                             (and (menu-sheet-p other) (sheet-enabled-p other)))
                           (sheet-children graft)))
      ;; The window that a key is reported for differs between backends.
      (note-action (list name (cond ((eq name :key) :with-menu)
                                    ((and top (menu-sheet-p top)) :in-menu)
                                    (t :beside-menu)))))
    (when (and *first-frame* top (not (menu-sheet-p top))
               (typep (pane-frame top) (type-of *first-frame*))
               (not (eq (pane-frame top) *first-frame*)))
      (note-action (list name :in-second-window)))))

;;; Menus read their input without HANDLE-EVENT, so the events are met in the port.
(defmethod distribute-event :before ((port climi::basic-port) event)
  (let ((name (typecase event
                (climi::pointer-scroll-event :wheel)
                (pointer-button-press-event
                 (case (pointer-event-button event)
                   (#.+pointer-left-button+ :press-left)
                   (#.+pointer-middle-button+ :press-middle)
                   (t :press-right)))
                (pointer-boundary-event nil)
                (pointer-motion-event
                 (if (zerop (climi::pointer-button-state event)) :motion :drag))
                (key-press-event
                 (unless (member (keyboard-event-key-name event) '(:f11 :f12))
                   :key)))))
    (when (and name (event-sheet event))
      (note-input (event-sheet event) name))))

(defmethod handle-event :around ((sheet climi::basic-sheet) (event key-press-event))
  (let ((frame *application-frame*))
    (case (keyboard-event-key-name event)
      (:f11 (unless (or (null frame) (frame-calling-frame frame))
              (show-next-layout frame)))
      (:f12 (when *first-frame*
              (open-second-window (type-of *first-frame*))))
      (t (call-next-method)))))

;;; The X server gives the number of a closed window to the next one. So the driver has to
;;; list the windows that are still open before another example starts.
(defun wait-for-driver ()
  (let ((file (merge-pathnames "next-example.txt" (uiop:ensure-directory-pathname
                                                   (uiop:getenv "GUI_OUTPUT")))))
    (loop repeat 600
          until (probe-file file)
          do (sleep .1))
    (uiop:delete-file-if-exists file)))

(defun run-examples (names rounds &aux (first-p t))
  (dolist (name names)
    (dotimes (round rounds)
      (unless (shiftf first-p nil)
        (wait-for-driver))
      (report "OPEN ~A ~D" name round)
      (setf *first-frame* nil)
      (run-frame-top-level (make-application-frame (frame-class (string-left-trim "!" name))))
      (report "CLOSED ~A ~D" name round)))
  (report "ALL CLOSED"))

(if cl-user::*fuzz-examples*
    (run-examples cl-user::*fuzz-examples* 1)
    (destructuring-bind (seed rounds inputs &rest names) (driver-arguments)
      (declare (ignore seed inputs))
      (run-examples names (parse-integer rounds))))
(gui-log:leave)
