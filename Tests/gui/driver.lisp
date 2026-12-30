(require :sb-posix)
(require :asdf)

(sb-sys:enable-interrupt sb-unix:sigterm
  (lambda (signal info context)
    (declare (ignore signal info context))
    (sb-ext:exit :code 143 :abort t)))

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

(defun run-xdotool (args)
  (uiop:run-program (cons "xdotool" (mapcar #'princ-to-string args))
                    :output :lines :error-output *standard-output*))

(defun app-alive-p ()
  (uiop:process-alive-p *proc*))

(defun process-threads (pid)
  (mapcar (lambda (directory) (uiop:native-namestring directory))
          (directory (format nil "/proc/~D/task/*/" pid) :resolve-symlinks nil)))

(defun read-proc-line (directory name)
  "The first line of a file in /proc, or NIL if it is empty or the thread is gone."
  (handler-case (with-open-file (in (concatenate 'string directory name))
                  (read-line in nil))
    ((or file-error stream-error) () nil)))

(defun stat-fields (directory)
  "The fields of a stat file from the state on, or NIL if the thread is gone."
  (let ((line (read-proc-line directory "stat")))
    (when line
      (uiop:split-string (subseq line (+ 2 (position #\) line :from-end t)))))))

(defun thread-children (directory)
  (mapcar #'parse-integer
          (remove "" (uiop:split-string (or (read-proc-line directory "children") ""))
                  :test #'string=)))

(defun observed-processes (&optional (pid (sb-posix:getppid)))
  "The X server, the application and the programs started by the driver. All of
them descend from xvfb-run, the parent of the driver."
  (let ((others (loop for thread in (process-threads pid)
                      append (mapcan #'observed-processes (thread-children thread)))))
    (if (= pid (sb-posix:getpid)) others (cons pid others))))

(defun busy-p ()
  "True if an observed thread runs, waits for a processor or waits for the disk."
  (loop for pid in (observed-processes)
        thereis (loop for thread in (process-threads pid)
                      thereis (member (first (stat-fields thread)) '("R" "D")
                                      :test #'equal))))

(defun cpu-seconds ()
  "The user CPU time of the observed processes. System time is left out because
it grows when the machine is short of memory."
  (loop for pid in (observed-processes)
        for ticks = (nth 11 (stat-fields (format nil "/proc/~D/" pid)))
        when ticks sum (/ (parse-integer ticks) 100)))

(defun seconds-since (start)
  (round (- (get-internal-real-time) start) internal-time-units-per-second))

(defun wait-until (predicate &key (timeout 10) (interval .05))
  "Poll PREDICATE. Give up when the observed processes have been idle for TIMEOUT
seconds in total or have used three times as much CPU time."
  (loop with cpu-limit = (+ (cpu-seconds) (* 3 timeout))
        with idle = 0
        thereis (funcall predicate)
        while (and (< idle timeout) (< (cpu-seconds) cpu-limit))
        do (sleep interval)
           (unless (busy-p)
             (incf idle interval))))

(defun settle (&key (timeout 10))
  "Wait until the observed processes have been idle for 0.14 s."
  (loop with start = (get-internal-real-time)
        with cpu-limit = (+ (cpu-seconds) (* 3 timeout))
        with quiet = 0
        until (= quiet 7)
        do (sleep .02)
           (setf quiet (if (busy-p) 0 (1+ quiet)))
           (when (>= (cpu-seconds) cpu-limit)
             (error "The application did not settle within ~D s of CPU time, ~D s elapsed"
                    (* 3 timeout) (seconds-since start)))))

(defun pause (seconds)
  (sleep seconds)
  (settle))

(defun xd (&rest args)
  "Run xdotool. At each sleep command, also wait for the application to settle."
  (let ((position (unless (member "type" args :test #'equal)
                    (position "sleep" args :test #'equal))))
    (if position
        (destructuring-bind (seconds &rest others) (nthcdr (1+ position) args)
          (append (when (plusp position)
                    (run-xdotool (subseq args 0 position)))
                  (progn (pause (if (stringp seconds)
                                    (let ((*read-eval* nil))
                                      (read-from-string seconds))
                                    seconds))
                         (when others
                           (apply #'xd others)))))
        (run-xdotool args))))

(defun away ()
  (xd "mousemove" 1180 850))

(defun move (x y &optional (wait .09))
  (xd "mousemove" "--window" *win* x y)
  (pause wait))

(defun click (x y &optional (wait .09))
  (run-xdotool (list "mousemove" "--window" *win* x y
                     "sleep" ".02" "mousedown" 1 "sleep" ".02" "mouseup" 1))
  (pause wait))

(defun key (&rest keysyms)
  (apply #'xd "key" keysyms))

(defun enter (string &optional (wait .5))
  (xd "type" "--delay" 14 string)
  (xd "key" "Return")
  (pause wait))

(defun resize (width height &optional (wait .055))
  (xd "windowsize" *win* width height)
  (pause wait))

(defparameter *picture-timeout* 60
  "The limit in seconds for a picture. IMPORT waits for ever for a window that has gone.")

(defun snap (name &optional root)
  (settle)
  (let* ((window (if root "root" *win*))
         (status (nth-value 2 (uiop:run-program
                               (list "timeout" "--kill-after=5" (princ-to-string *picture-timeout*)
                                     "import" "-window" window "-strip" (path name))
                               :error-output *standard-output* :ignore-error-status t))))
    (case status
      (0)
      ((124 137) (error "No picture ~A of window ~A within ~D s. Has the window gone?"
                        name window *picture-timeout*))
      (t (error "The picture ~A of window ~A failed with status ~D" name window status)))))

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
  (let ((start (get-internal-real-time)))
    (or (wait-until (lambda () (search text (app-log))) :timeout timeout)
        (error "The application did not log ~S within ~A s idle or ~A s of CPU time, ~D s elapsed"
               text timeout (* 3 timeout) (seconds-since start)))))

(defun display-ready-p ()
  (zerop (nth-value 2 (uiop:run-program '("xdotool" "getdisplaygeometry")
                                        :ignore-error-status t))))

(defvar *window-manager-commands*
  `(("openbox" "openbox" "--sm-disable")
    ("i3" "i3" "-c" ,(uiop:native-namestring (merge-pathnames "wm/i3.conf" *here*)))))

(defvar *window-manager-process* nil)

(defun window-manager ()
  "The name of the window manager, or NIL if there is none."
  (let ((name (uiop:getenv "GUI_WM")))
    (unless (or (null name) (string= name ""))
      name)))

(defun close-window ()
  "Ask the application to close its window. Without a window manager nobody can pass that on, and
the programs that need it take this size for it. A window manager may refuse the size."
  (if (window-manager)
      (xd "windowquit" *win*)
      (resize 333 222 0)))

(defun root-windows (property)
  "The X ids in PROPERTY of the root window, as strings like those of xdotool."
  (let* ((line (uiop:run-program (list "xprop" "-root" property)
                                 :output :string :ignore-error-status t))
         (start (search "0x" line)))
    (when start
      (mapcar (lambda (id)
                (princ-to-string (parse-integer (string-trim '(#\Space #\Newline) id)
                                                :start 2 :radix 16)))
              (uiop:split-string (subseq line start) :separator ",")))))

(defun same-client-p (id other)
  "True if the windows ID and OTHER were made by the same client of the X server."
  (flet ((client (id) (ash (parse-integer id) -21)))
    (= (client id) (client other))))

(defun windows-to-depth (depth)
  (rest (xd "search" "--onlyvisible" "--maxdepth" depth "--name" ".*")))

(defun visible-windows ()
  "The windows of the application. A window manager puts most of them into frames of its own."
  (let ((manager (when (window-manager)
                   (first (root-windows "_NET_SUPPORTING_WM_CHECK")))))
    (if manager
        (let ((visible (windows-to-depth 3)))
          (append (remove-if-not (lambda (id) (member id visible :test #'equal))
                                 (root-windows "_NET_CLIENT_LIST"))
                  (remove-if (lambda (id) (same-client-p id manager)) (windows-to-depth 1))))
        (windows-to-depth 1))))

(defun openbox-ready-p ()
  "Openbox names itself on the root window before it reads its settings. A window that is mapped
from then until it handles events can stay hidden until the next event comes. So ask for a single
desktop, which only its event loop provides."
  (uiop:run-program '("xdotool" "set_num_desktops" "1") :ignore-error-status t)
  (equal "1" (uiop:run-program '("xdotool" "get_num_desktops")
                               :output '(:string :stripped t) :ignore-error-status t)))

(defun window-manager-command ()
  (let ((command (rest (assoc (window-manager) *window-manager-commands* :test #'string=)))
        (settings (probe-file (merge-pathnames (format nil "~A.conf" (window-manager)) *case*))))
    (cond ((null settings) command)
          ((string= (window-manager) "i3")
           (list "i3" "-c" (uiop:native-namestring settings)))
          (t
           (append command (list "--config-file" (uiop:native-namestring settings)))))))

(defun start-window-manager ()
  (when (window-manager)
    (setf *window-manager-process*
          (uiop:launch-program (window-manager-command)
                               :output (path "wm" "log") :error-output :output))
    (unless (wait-until (lambda () (root-windows "_NET_SUPPORTING_WM_CHECK")))
      (error "The window manager ~A did not start" (window-manager)))
    (when (string= (window-manager) "openbox")
      (unless (wait-until #'openbox-ready-p)
        (error "Openbox does not carry out requests")))))

(defun backend-options ()
  (let ((backend (uiop:getenv "GUI_BACKEND")))
    (unless (string= backend "clx")
      (list "--eval" (format nil "(asdf:load-system \"mcclim-~A\")" backend)
            "--eval" (format nil "(setf clim-internals::*default-server-path* '(:~A))"
                             backend)))))

(defun launch ()
  (unless (wait-until #'display-ready-p)
    (error "The X server did not start"))
  (start-window-manager)
  (setf *proc*
        (uiop:launch-program
         (append
          (list "sbcl" "--noinform" "--no-sysinit" "--no-userinit" "--non-interactive"
                "--load" (uiop:native-namestring (merge-pathnames "load-case.lisp" *here*)))
          (backend-options)
          (list "--load" (uiop:native-namestring (merge-pathnames "app.lisp" *case*))
                "--eval" "(gui-log:note-end)"))
         :output (path "app" "log") :if-output-exists :supersede
         :error-output :output))
  (wait-until (lambda ()
                (or (not (app-alive-p))
                    (setf *win* (first (visible-windows)))))
              :timeout 30 :interval .1)
  (unless *win*
    (error "The application opened no window"))
  (loop do (settle)
        until (equal *win* (setf *win* (first (visible-windows)))))
  (unless *win*
    (error "The window of the application disappeared"))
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
           (cond ((plusp status) status)
                 ((not (probe-file (path "app" "end")))
                  (format t "~&The application ended before its last form~%")
                  +driver-error+)
                 (failed +driver-error+)
                 (t status))))))

(defun run ()
  (let ((failed nil))
    (handler-case
        (sb-ext:with-timeout (parse-integer (uiop:getenv "GUI_TIMEOUT"))
          (replay))
      ((or error sb-ext:timeout) (condition)
        (setf failed t)
        (format t "~&Driver: ~A~%" condition)))
    (exit-status failed)))

(let ((status (with-open-file (log (path "run" "log")
                                   :direction :output :if-exists :supersede)
                (let ((*standard-output* (make-broadcast-stream *standard-output* log)))
                  (run)))))
  (with-open-file (mark (uiop:getenv "MCCLIM_RUN_END")
                        :direction :output :if-exists :supersede)
    (write-line "end" mark))
  (uiop:quit status))
