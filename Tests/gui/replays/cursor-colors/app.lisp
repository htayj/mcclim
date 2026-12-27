;;; Two frames, each with a text field and an input line. A window of another client takes the
;;; keyboard.

(in-package "CLIM-USER")

(defvar *other-client*
  (let ((name (uiop:getenv "DISPLAY")))
    (xlib:open-display "" :display (parse-integer name :start (1+ (position #\: name))
                                                       :junk-allowed t))))

(let* ((screen (xlib:display-default-screen *other-client*))
       (window (xlib:create-window :parent (xlib:screen-root screen) :x 900 :y 600
                                   :width 200 :height 100
                                   :background (xlib:screen-white-pixel screen))))
  (setf (xlib:wm-name window) "Foreign"
        (xlib:wm-hints window) (xlib:make-wm-hints :input :on)
        (xlib:wm-normal-hints window)
        (xlib:make-wm-size-hints :user-specified-position-p t :x 900 :y 600))
  (xlib:map-window window)
  (xlib:display-finish-output *other-client*))

(define-application-frame two-cursors () ()
  (:menu-bar nil)
  (:panes (field text-field :value "text")
          (line :interactor :scroll-bars nil))
  (:layouts (default (vertically () field (+fill+ line)))))

(defvar *frames*
  (loop for name in '("First" "Second")
        for top in '(0 350)
        collect (make-application-frame 'two-cursors :pretty-name name :left 0 :top top
                                                     :width 400 :height 200)))

(defun map-over-cursors (function)
  "Call FUNCTION with the name of each window and pane, and with the pane."
  (dolist (frame *frames*)
    (dolist (name '(field line))
      (funcall function (frame-pretty-name frame) name (find-pane-named frame name)))))

(defun known-owner (port)
  "The pane that has the keyboard as far as PORT knows, or NIL."
  (unless (climi::port-keyboard-away-p port)
    (port-keyboard-input-focus port)))

(defun follow-orders ()
  (loop for number from 1
        for file = (merge-pathnames (format nil "order-~D.txt" number)
                                    (uiop:ensure-directory-pathname (uiop:getenv "GUI_OUTPUT")))
        do (loop until (probe-file file) do (sleep .02))
           (sleep .05)
           (when (search "exit" (uiop:read-file-string file))
             (mapc #'frame-exit *frames*)
             (return))
           (let ((owner "nobody"))
             (map-over-cursors
              (lambda (window name pane)
                (when (eq pane (known-owner (port pane)))
                  (setf owner (format nil "~A ~(~A~)" window name)))))
             (gui-log:note "ORDER ~D OWNER ~A" number owner))))

(defvar *second*
  (clim-sys:make-process (lambda () (run-frame-top-level (second *frames*))) :name "second"))

(clim-sys:make-process
 (lambda ()
   (clim-sys:process-wait "both frames"
                          (lambda ()
                            (every (lambda (frame) (eq (frame-state frame) :enabled)) *frames*)))
   (map-over-cursors
    (lambda (window name pane)
      (with-bounding-rectangle* (x1 y1 x2 y2)
          (transform-region (sheet-native-transformation pane) (sheet-region pane))
        (gui-log:note "PLACE ~A ~(~A~) ~D ~D ~D ~D" window name
                      (round x1) (round y1) (round x2) (round y2)))))
   (gui-log:note "PLACED")
   (follow-orders)))

(run-frame-top-level (first *frames*))
(sb-thread:join-thread *second*)
