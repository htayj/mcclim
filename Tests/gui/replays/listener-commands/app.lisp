(in-package "CLIM-LISTENER")

(defvar *directory* (ensure-directories-exist
                     (uiop:ensure-directory-pathname
                      (format nil "~Alistener-commands-~D/" (uiop:temporary-directory)
                              (sb-posix:getpid)))))

(defun make-file (name text)
  (with-open-file (stream (merge-pathnames (sb-ext:parse-native-namestring name) *directory*)
                          :direction :output :if-exists :supersede)
    (write-string text stream)))

(make-file "one.lisp" "(defun cl-user::loaded-one () 1)")
(make-file "two.txt" "Two")
(make-file "odd[1].txt" "Odd")
(make-file "broken.png" "This is no picture.")
(ensure-directories-exist (merge-pathnames "sub/" *directory*))
(uiop:copy-file (merge-pathnames "Auxiliary/data/icons/listener-logo.png" fork-scripts:*root*)
                (merge-pathnames "good.png" *directory*))

(defclass waiting (class-not-defined) ())
(defclass known () ((one :initarg :one :reader known-one)
                    (shared :initform 6 :allocation :class)))
(defmethod known-two ((thing known)) 2)
(defmethod known-two ((thing waiting)) 3)
(defmethod known-two ((thing (eql 4))) 4)

(defun printed-text (stream)
  "The text of STREAM in the order of its output. A table is inside of a text record."
  (let ((line nil))
    (with-output-to-string (text)
      (labels ((visit (record)
                 (when (climi::text-displayed-output-record-p record)
                   (let ((y (nth-value 1 (climi::output-record-start-cursor-position record))))
                     (unless (eql y (shiftf line y))
                       (terpri text)))
                   (write-string (text-displayed-output-record-string record) text))
                 (map-over-output-records #'visit record)))
        (visit (stream-output-history stream))))))

(defvar *count* 0)
(defvar *failed* nil)

(defun note-debugger (condition hook)
  (declare (ignore hook))
  (setf *failed* t)
  (gui-log:note "DEBUGGER ~A" (type-of condition))
  (if (find-restart 'abort condition)
      (invoke-restart (find-restart 'abort condition))
      (gui-log:leave :code 1)))

(setf sb-ext:*invoke-debugger-hook* 'note-debugger)

(defmethod clim:read-frame-command :around ((frame listener) &key &allow-other-keys)
  (gui-log:note "READY ~D~%~A" *count*
                (printed-text (frame-standard-output frame)))
  (incf *count*)
  (call-next-method))

(defmethod execute-frame-command :before ((frame listener) command)
  (declare (ignore command))
  (window-clear (frame-standard-output frame)))

(uiop:chdir *directory*)
(setf *default-pathname-defaults* *directory*)
(run-listener :debugger nil :width 1000 :height 700 :package "CLIM-LISTENER")
(uiop:chdir (uiop:temporary-directory))
(uiop:delete-directory-tree *directory* :validate (lambda (directory)
                                                    (equal directory *directory*)))
(gui-log:leave :code (if *failed* 1 0))
