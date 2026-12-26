(defpackage "GUI-LOG"
  (:use "COMMON-LISP")
  (:export "NOTE" "NOTE-END" "LEAVE"))

(in-package "GUI-LOG")

(defvar *stream* (sb-sys:make-fd-stream 1 :output t :buffering :full
                                          :external-format :utf-8))
(defvar *lock* (sb-thread:make-mutex :name "GUI log"))

(defun note (control &rest arguments)
  "Write a line to the log of the replay. Other threads and streams do not break it."
  (let ((line (format nil "~?~%" control arguments)))
    (sb-thread:with-recursive-lock (*lock*)
      (write-string line *stream*)
      (finish-output *stream*))))

(defun note-end ()
  "Tell the driver that the application got to its end. Without this it has failed."
  (with-open-file (stream (merge-pathnames "app.end" (uiop:ensure-directory-pathname
                                                      (uiop:getenv "GUI_OUTPUT")))
                          :direction :output :if-exists :supersede)
    (write-line "end" stream)))

(defun leave (&key (code 0))
  "End the application here, whatever its other threads do."
  (note-end)
  (sb-ext:exit :code code :abort t))
