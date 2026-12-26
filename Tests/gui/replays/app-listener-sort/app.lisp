(in-package "CLIM-USER")

(defvar *directory*
  (uiop:ensure-directory-pathname
   (format nil "~Asort-~D" (uiop:native-namestring (uiop:temporary-directory))
           (sb-posix:getpid))))

(defun make-file (name size date)
  (let ((pathname (merge-pathnames name *directory*)))
    (ensure-directories-exist pathname)
    (with-open-file (out pathname :direction :output :if-exists :supersede)
      (dotimes (i size) (write-char #\x out)))
    (sb-posix:utime (uiop:native-namestring pathname) date date)))

(make-file "a.text" 20 3000)
(make-file "b.text" 30 1000)
(make-file "c.text" 10 2000)

(defun shown ()
  "The names in the last listing, from left to right and top to bottom."
  (let ((found '())
        (stream *standard-output*))
    (labels ((walk (record)
               (when (presentationp record)
                 (let ((object (presentation-object record)))
                   (when (and (pathnamep object) (equal "text" (pathname-type object)))
                     (push (pathname-name object) found))))
               (when (typep record 'output-record)
                 (map-over-output-records #'walk record))))
      (walk (stream-output-history stream)))
    (reverse (subseq found 0 (min 3 (length found))))))

(defun show (sort-by)
  (clim-listener::com-show-directory *directory* :sort-by sort-by :style :list)
  (gui-log:note "SORTED ~A ~{~A~}" sort-by (shown)))

(defun show-all ()
  (dolist (sort-by '(clim-listener::name clim-listener::size clim-listener::modify))
    (show sort-by))
  (uiop:delete-directory-tree *directory* :validate t)
  (gui-log:note "DONE"))

(clim-listener:run-listener :debugger nil)
