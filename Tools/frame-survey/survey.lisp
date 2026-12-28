;;; Makes every application frame of the examples, the applications and the replays on the
;;; raster test port and writes, for each sheet, what it asks for and where it lies at the
;;; natural size of the frame, at half of it and at one and a half. Run it with Tools/frame-survey/run
;;; in two trees and compare the two files with compare.py to see what a change of the layout
;;; rules does to real frames.
(in-package :clim-properties)

(defvar *survey-output* (or (uiop:getenv "SURVEY_OUTPUT") (error "SURVEY_OUTPUT is not set")))
(defvar *survey-root* (uiop:getcwd))

(unless (find-package "GUI-LOG")
  (load (merge-pathnames "Tests/gui/log.lisp" *survey-root*)))

(dolist (system '(:clim-examples :clim-listener :scigraph :clouseau :clim-debugger
                  :functional-geometry :esa-mcclim :drei-mcclim :mcclim-tooltips :mcclim/test-util))
  (handler-case (asdf:load-system system)
    (serious-condition (e) (format t "~&SURVEY cannot load ~A: ~A~%" system e))))

(defun mentions-p (names tree)
  (cond ((symbolp tree) (member (symbol-name tree) names :test #'string=))
        ((consp tree) (or (mentions-p names (car tree)) (mentions-p names (cdr tree))))))

(defun definition-form-p (form)
  "A form that defines something and runs nothing at load time."
  (and (consp form) (symbolp (first form))
       (let ((name (symbol-name (first form))))
         (cond ((member name '("DEFVAR" "DEFPARAMETER" "DEFCONSTANT" "PROGN" "EVAL-WHEN" "MACROLET"
                               "DEFINE-SYMBOL-MACRO")
                        :test #'string=)
                (not (mentions-p '("MAKE-PROCESS" "MAKE-THREAD" "RUN-FRAME-TOP-LEVEL" "EXIT" "QUIT"
                                   "FIND-APPLICATION-FRAME" "OPEN-WINDOW-STREAM" "FIND-PORT"
                                   "MAKE-APPLICATION-FRAME" "SLEEP")
                                 form)))
               ((string= name "IN-PACKAGE") t)
               (t (and (>= (length name) 3) (string= "DEF" name :end2 3)))))))

(defun load-definitions (file)
  "Evaluate the definitions of FILE and leave out the forms that run something."
  (let ((*package* *package*) (*load-truename* (truename file)) (*load-pathname* file))
    (with-open-file (stream file)
      (loop for form = (handler-case (read stream nil stream)
                         (serious-condition (e)
                           (format t "~&SURVEY cannot read on in ~A: ~A~%" file e) stream))
            until (eq form stream)
            do (cond ((and (consp form) (eq (first form) 'load))
                      (handler-case (load-definitions (eval (second form)))
                        (serious-condition (e) (format t "~&SURVEY ~A: ~A~%" file e))))
                     ((definition-form-p form)
                      (handler-case (handler-bind ((warning #'muffle-warning)) (eval form))
                        (serious-condition (e)
                          (format t "~&SURVEY ~A: ~S: ~A~%" file (first form) e)))))))))

(dolist (file (sort (directory (merge-pathnames "Tests/gui/replays/*/app.lisp" *survey-root*))
                    #'string< :key #'namestring))
  (load-definitions file))

(defun frame-classes ()
  (let ((seen '()))
    (labels ((visit (class)
               (dolist (sub (sb-mop:class-direct-subclasses class))
                 (unless (member sub seen)
                   (push sub seen)
                   (visit sub)))))
      (visit (find-class 'application-frame)))
    (sort (remove-if (lambda (class)
                       (member (package-name (symbol-package (class-name class)))
                               '("CLIM-INTERNALS" "CLIM" "CLIM-PROPERTIES" "CLIM-EXTENSIONS")
                               :test #'string=))
                     seen)
          #'string< :key (lambda (class) (format nil "~S" (class-name class))))))

(defun r (x) (if (>= x 100000) :fill (round x)))

(defun asks (sheet)
  (handler-case
      (let ((sr (compose-space sheet)))
        (list (r (space-requirement-min-width sr)) (r (space-requirement-width sr))
              (r (space-requirement-max-width sr))
              (r (space-requirement-min-height sr)) (r (space-requirement-height sr))
              (r (space-requirement-max-height sr))))
    (serious-condition () :error)))

(defun place (sheet top)
  (handler-case
      (multiple-value-bind (x1 y1 x2 y2) (bounding-rectangle* (sheet-region sheet))
        (multiple-value-bind (x y) (transform-position (sheet-delta-transformation sheet top) x1 y1)
          (list (r x) (r y) (r (- x2 x1)) (r (- y2 y1)))))
    (serious-condition () :error)))

(defun sheets (sheet top depth)
  (when (and (< depth 12) (typep sheet 'pane))
    (cons (list depth (class-name (class-of sheet)) (pane-name sheet)
                (and (sheet-enabled-p sheet) t) (asks sheet) (place sheet top)
                (when (typep sheet 'climi::space-requirement-options-mixin)
                  (list (climi::pane-user-width sheet) (climi::pane-user-min-width sheet)
                        (climi::pane-user-max-width sheet) (climi::pane-user-height sheet)
                        (climi::pane-user-min-height sheet) (climi::pane-user-max-height sheet)
                        (and (fboundp 'climi::pane-size-rule)
                             (funcall 'climi::pane-size-rule sheet)))))
          (unless (typep sheet 'clim-stream-pane)
            (loop for child in (reverse (sheet-children sheet))
                  append (sheets child top (1+ depth)))))))

(defun survey-frame (class port)
  (let ((frame nil))
    (handler-case
        (sb-ext:with-timeout 40
          (setf frame (make-application-frame (class-name class)
                                              :frame-manager (find-frame-manager :port port)))
          (let ((*application-frame* frame))
            (enable-frame frame)
            (let* ((top (frame-top-level-sheet frame))
                   (size (multiple-value-list (bounding-rectangle-size (sheet-region top))))
                   (width (round (first size))) (height (round (second size))))
              (list :natural (list width height) (sheets top top 0)
                    :half (progn (layout-frame frame (floor width 2) (floor height 2))
                                 (sheets top top 0))
                    :more (progn (layout-frame frame (floor (* 3 width) 2) (floor (* 3 height) 2))
                                 (sheets top top 0))))))
      (serious-condition (e)
        (list :error (type-of e) (let ((text (princ-to-string e)))
                                   (subseq text 0 (min 160 (length text)))))))))

(with-open-file (out *survey-output* :direction :output :if-exists :supersede)
  (with-standard-io-syntax
    (let ((*print-readably* nil) (*print-pretty* nil))
      (dolist (class (frame-classes))
        (let ((result (handler-case
                          (robust-call-with-port '(:robust-raster)
                            (lambda (port)
                              (let ((result (survey-frame class port)))
                                (dolist (frame (ignore-errors (frame-manager-frames (find-frame-manager :port port))))
                                  (ignore-errors (layout-disown frame)))
                                result)))
                        (serious-condition (e) (list :error :outside (type-of e))))))
          (format out "~S~%" (list* (format nil "~S" (class-name class)) result))
          (finish-output out)
          (format t "~&SURVEYED ~S ~A~%" (class-name class)
                  (if (eq (first result) :error) result (second result))))))))
(format t "~&SURVEY done~%")
