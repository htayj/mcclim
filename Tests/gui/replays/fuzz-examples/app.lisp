(require :sb-posix)

(defpackage "FUZZ-EXAMPLES"
  (:use "CLIM-LISP" "CLIM"))
(in-package "FUZZ-EXAMPLES")

(defvar *log* *trace-output*)

(defvar cl-user::*fuzz-known-failure* nil
  "What the condition or the backtrace contains when a case with a known failure
ends as expected.")

(defvar cl-user::*fuzz-examples* nil
  "The example of a case with a known failure.")

(defun report (control &rest arguments)
  (format *log* "~&~?~%" control arguments)
  (finish-output *log*))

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
    (sb-ext:exit :code (if known 0 1) :abort t)))

(setf sb-ext:*invoke-debugger-hook* #'quit-on-condition
      climi::*catch-presentation-translator-errors-p* nil)

;;; A request for a selection that nobody owns never ends, see the case
;;; fuzz-paste-without-owner. The other cases give up so that they find more.
(unless cl-user::*fuzz-known-failure*
  (defmethod clime:request-selection :around (sheet box format &key timeout errorp)
    (call-next-method sheet box format :timeout (or timeout 1) :errorp errorp)))

;;; Without a window manager nobody can ask a window to close. The driver gives it
;;; this size instead, and the window gets the event a window manager would send.
(defmethod note-sheet-region-changed :after ((sheet climi::top-level-sheet-pane))
  (with-bounding-rectangle* (:width width :height height) sheet
    (when (and (= (round width) 333) (= (round height) 222))
      (queue-event sheet (make-instance 'window-manager-delete-event :sheet sheet)))))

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

(defun report-panes (frame)
  "The rectangles of the panes and of the first presentations in the window, where
input is most interesting."
  (let ((top (frame-top-level-sheet frame)) (rectangles '()))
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
      (report "PANES ~S" rectangles))))

(defmethod note-frame-enabled :after (manager (frame standard-application-frame))
  (declare (ignore manager))
  (unless (frame-calling-frame frame)
    (report-panes frame)))

(defvar *displayed-frame* nil)

(defmethod redisplay-frame-panes :after ((frame standard-application-frame) &key force-p)
  (declare (ignore force-p))
  (unless (or (frame-calling-frame frame) (eq frame *displayed-frame*))
    (setf *displayed-frame* frame)
    (report-panes frame)))

(defun run-examples (names rounds)
  (dolist (name names)
    (dotimes (round rounds)
      (report "OPEN ~A ~D" name round)
      (run-frame-top-level (make-application-frame (frame-class (string-left-trim "!" name))))
      (report "CLOSED ~A ~D" name round)))
  (report "ALL CLOSED"))

(if cl-user::*fuzz-examples*
    (run-examples cl-user::*fuzz-examples* 1)
    (destructuring-bind (seed rounds inputs &rest names) (driver-arguments)
      (declare (ignore seed inputs))
      (run-examples names (parse-integer rounds))))
(sb-ext:exit :code 0 :abort t)
