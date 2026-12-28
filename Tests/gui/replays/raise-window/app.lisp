;;; Two frames of the program at the same place, and a window of another client over both.

(in-package "CLIM-USER")

(defvar *other-client*
  (let ((name (uiop:getenv "DISPLAY")))
    (xlib:open-display "" :display (parse-integer name :start (1+ (position #\: name))
                                                       :junk-allowed t))))

(let* ((screen (xlib:display-default-screen *other-client*))
       (window (xlib:create-window :parent (xlib:screen-root screen) :x 0 :y 0
                                   :width 300 :height 200
                                   :background (xlib:screen-white-pixel screen))))
  (setf (xlib:wm-name window) "Foreign"
        (xlib:wm-hints window) (xlib:make-wm-hints :input :on)
        (xlib:wm-normal-hints window)
        (xlib:make-wm-size-hints :user-specified-position-p t :x 0 :y 0))
  (xlib:map-window window)
  (xlib:display-finish-output *other-client*))

(define-application-frame raised () ()
  (:menu-bar nil)
  (:panes (line :interactor :scroll-bars nil))
  (:layouts (default line))
  (:geometry :left 0 :top 0 :width 300 :height 200))

(defvar *frames*
  (loop for name in '("First" "Second")
        collect (make-application-frame 'raised :pretty-name name)))

(defun follow-orders ()
  (loop for number from 1
        for file = (merge-pathnames (format nil "order-~D.txt" number)
                                    (uiop:ensure-directory-pathname (uiop:getenv "GUI_OUTPUT")))
        do (loop until (probe-file file) do (sleep .02))
           (sleep .05)
           (destructuring-bind (order &optional name)
               (uiop:split-string (string-trim '(#\Newline) (uiop:read-file-string file)))
             (let ((frame (find name *frames* :key #'frame-pretty-name :test #'equal)))
               (cond ((string= order "exit") (mapc #'frame-exit *frames*) (return))
                     ((string= order "raise") (raise-frame frame))
                     ((string= order "bury") (bury-frame frame))
                     ((string= order "disable") (disable-frame frame))
                     ((string= order "enable") (enable-frame frame)))
               (gui-log:note "ORDER ~D STATE ~A" number (frame-state frame))))))

(defvar *second*
  (clim-sys:make-process (lambda () (run-frame-top-level (second *frames*))) :name "second"))

(clim-sys:make-process
 (lambda ()
   (clim-sys:process-wait "both frames"
                          (lambda ()
                            (every (lambda (frame) (eq (frame-state frame) :enabled)) *frames*)))
   (gui-log:note "BOTH OPEN")
   (follow-orders)))

(run-frame-top-level (first *frames*))
(sb-thread:join-thread *second*)
