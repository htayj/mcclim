(require :asdf)

(defpackage "GUI-DRIVER"
  (:use "COMMON-LISP"))

(in-package "GUI-DRIVER")

(defconstant +still-running+ 124)
(defconstant +driver-error+ 125)

(defvar *arguments* (rest sb-ext:*posix-argv*))
(defvar *case* (uiop:ensure-directory-pathname (uiop:getenv "GUI_CASE")))
(defvar *output* (uiop:ensure-directory-pathname (uiop:getenv "GUI_OUTPUT")))
(defvar *here* *load-truename*)
(defvar *win* nil)
(defvar *proc* nil)

(defun path (name &optional (extension "png"))
  (concatenate 'string (uiop:native-namestring *output*) name "." extension))

(defun xd (&rest args)
  (uiop:run-program (cons "xdotool" (mapcar #'princ-to-string args))
                    :output :lines :error-output *standard-output*))

(defun app-alive-p ()
  (uiop:process-alive-p *proc*))

(defun wait-until (predicate &key (timeout 10) (interval .05))
  (loop with deadline = (+ (get-internal-real-time)
                           (* timeout internal-time-units-per-second))
        thereis (funcall predicate)
        while (< (get-internal-real-time) deadline)
        do (sleep interval)))

(defun away ()
  (xd "mousemove" 1180 850))

(defun move (x y &optional (wait .09))
  (xd "mousemove" "--window" *win* x y)
  (sleep wait))

(defun click (x y &optional (wait .09))
  (xd "mousemove" "--window" *win* x y
      "sleep" ".02" "mousedown" 1 "sleep" ".02" "mouseup" 1)
  (sleep wait))

(defun key (&rest keysyms)
  (apply #'xd "key" keysyms))

(defun enter (string &optional (wait .5))
  (xd "type" "--delay" 14 string)
  (xd "key" "Return")
  (sleep wait))

(defun resize (width height &optional (wait .055))
  (xd "windowsize" *win* width height)
  (sleep wait))

(defun snap (name &optional root)
  (sleep .14)
  (uiop:run-program (list "import" "-window" (if root "root" *win*) "-strip" (path name))
                    :error-output *standard-output*))

(defun diff (reference image)
  (let ((pixels (parse-integer
                 (uiop:run-program
                  (list "magick" (path reference) (path image)
                        "-colorspace" "sRGB" "-type" "TrueColor"
                        "-compose" "difference" "-composite" "-channel" "RGB"
                        "-separate" "+channel" "-evaluate-sequence" "max"
                        "-threshold" "0" "-precision" "12"
                        "-format" "%[fx:round(mean*w*h)]" "info:")
                  :output :string))))
    (format t "~&DIFF ~A vs ~A: ~D pixels~%" reference image pixels)
    pixels))

(defun app-log ()
  (uiop:read-file-string (path "app" "log")))

(defun wait-for-log (text &key (timeout 10))
  (or (wait-until (lambda () (search text (app-log))) :timeout timeout)
      (error "The application did not log ~S within ~A s" text timeout)))

(defun visible-windows ()
  (rest (xd "search" "--onlyvisible" "--maxdepth" 1 "--name" ".*")))

(defun launch ()
  (setf *proc*
        (uiop:launch-program
         (list "sbcl" "--noinform" "--no-sysinit" "--no-userinit" "--non-interactive"
               "--load" (uiop:native-namestring (merge-pathnames "load-case.lisp" *here*))
               "--load" (uiop:native-namestring (merge-pathnames "app.lisp" *case*)))
         :output (path "app" "log") :if-output-exists :supersede
         :error-output :output))
  (wait-until (lambda ()
                (or (not (app-alive-p))
                    (setf *win* (first (visible-windows)))))
              :timeout 90 :interval .1)
  (unless *win*
    (error "The application opened no window"))
  (sleep .6)
  (xd "windowfocus" *win*)
  (away)
  (format t "~&~{~A~%~}" (xd "getwindowname" *win* "getwindowgeometry" *win*))
  (snap "start"))

(defun replay ()
  (launch)
  (load (merge-pathnames "input.lisp" *case*))
  (funcall (intern "EXERCISE" "GUI-DRIVER"))
  (wait-until (lambda () (not (app-alive-p)))))

(defun exit-status (failed)
  (cond ((null *proc*)
         +driver-error+)
        ((app-alive-p)
         (uiop:terminate-process *proc* :urgent t)
         (uiop:wait-process *proc*)
         (format t "~&The application was still running and was stopped by the driver~%")
         (if failed +driver-error+ +still-running+))
        (t
         (let ((status (uiop:wait-process *proc*)))
           (format t "~&The application exited with status ~D~%" status)
           (if (and failed (zerop status)) +driver-error+ status)))))

(defun run ()
  (let ((failed nil))
    (handler-case
        (sb-ext:with-timeout (parse-integer (uiop:getenv "GUI_TIMEOUT"))
          (replay))
      ((or error sb-ext:timeout) (condition)
        (setf failed t)
        (format t "~&Driver: ~A~%" condition)))
    (exit-status failed)))

(uiop:quit
 (with-open-file (log (path "run" "log") :direction :output :if-exists :supersede)
   (let ((*standard-output* (make-broadcast-stream *standard-output* log)))
     (run))))
