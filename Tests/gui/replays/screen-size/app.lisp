(in-package "CLIM-USER")

(defvar *failures* '())

(define-application-frame small-window () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil)
  (:geometry :left 40 :top 50 :width 200 :height 100))

(defun draw-large (frame pane)
  (declare (ignore frame))
  (draw-rectangle* pane 0 0 1500 1200))

(define-application-frame large-window () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :width :compute :height :compute
                      :display-function 'draw-large))

(defun check (name success &rest values)
  (gui-log:note "~A: ~:[failed~;passed~] ~{~S~^ ~}" name success values)
  (unless success (push name *failures*)))

(defvar *noticed* '())

(defmethod note-sheet-region-changed :after ((graft climi::graft) &key &allow-other-keys)
  (gui-log:note "Noticed in ~A" (sb-thread:thread-name sb-thread:*current-thread*))
  (push (list (graft-width graft) (graft-height graft)) *noticed*))

(defun wait-for (function)
  (loop repeat 100 thereis (funcall function) do (sleep 1/20)))

(defun run (frame)
  (sb-thread:make-thread (lambda () (run-frame-top-level frame)))
  (assert (wait-for (lambda () (eq :enabled (frame-state frame)))))
  (sleep 1/2)
  frame)

(defun window-place (frame)
  (let ((sheet (frame-top-level-sheet frame)))
    (multiple-value-list (transform-position (sheet-transformation sheet) 0 0))))

(defun window-size (frame)
  (multiple-value-list (bounding-rectangle-size (frame-top-level-sheet frame))))

(defvar *shift* '(0 0)
  "How far from the place that a program sets the inside of a window comes to be. A window manager
puts a title and a border around it.")

(defun set-place (frame place)
  (move-sheet (frame-top-level-sheet frame)
              (- (first place) (first *shift*)) (- (second place) (second *shift*))))

(defun fits-p (size width height)
  "Whether a window of SIZE fills the screen, but for the frame of a window manager."
  (let ((frame (if (string= (uiop:getenv "GUI_WM") "") 0 50)))
    (and (<= 0 (- width (first size)) frame)
         (<= 0 (- height (second size)) frame))))

(defun measure-shift (frame)
  (let ((place (window-place frame)))
    (move-sheet (frame-top-level-sheet frame) 100 200)
    (sleep 1)
    (setf *shift* (mapcar #'- (window-place frame) '(100 200)))
    (gui-log:note "Shift ~S" *shift*)
    (set-place frame place)
    (sleep 1)
    (check "The place that was set" (equal place (window-place frame)) (window-place frame))))

(defun xrandr (&rest arguments)
  (uiop:run-program (cons "xrandr" arguments) :error-output t))

(defun check-screen (name frame width height density)
  (let* ((graft (graft (frame-top-level-sheet frame)))
         (place (window-place frame))
         (large (run (make-application-frame 'large-window))))
    (flet ((size () (list (graft-width graft) (graft-height graft))))
      (wait-for (lambda () (equal (size) (list width height))))
      (check (format nil "~A, size" name) (equal (size) (list width height)) (size))
      (check (format nil "~A, region" name)
             (equal (list 0 0 width height)
                    (multiple-value-list (bounding-rectangle* (sheet-region graft))))))
    (check (format nil "~A, pixels per inch" name)
           (< (abs (- density (graft-pixels-per-inch graft))) 1/100)
           (graft-pixels-per-inch graft))
    (check (format nil "~A, a large window fits" name)
           (fits-p (window-size large) width height)
           (window-size large))
    (execute-frame-command large '(com-close))
    (climi::position-sheet-carefully (frame-top-level-sheet frame) 5000 5000)
    (let ((corner (mapcar #'+ *shift* (list (- width 200) (- height 100)))))
      (wait-for (lambda () (equal corner (window-place frame))))
      (check (format nil "~A, the corner" name) (equal corner (window-place frame))
             (window-place frame)))
    (set-place frame place)
    (sleep 1)
    (assert (equal place (window-place frame)))))

(defun windows (frame)
  (copy-list (sheet-children (graft (frame-top-level-sheet frame)))))

(defun ask-near-corner (kind frame)
  (let ((*application-frame* frame)
        (pane (frame-standard-output frame)))
    (ecase kind
      (:menu (menu-choose '("One" "Two") :associated-window pane :x-position 1100 :y-position 700))
      (:dialog (accepting-values (pane :own-window t :x-position 1000 :y-position 700)
                 (accept 'integer :stream pane :default 1))))))

(defun call-with-question (kind frame function)
  "Call FUNCTION while a menu or a dialog is open near the corner of the large screen."
  (let* ((before (windows frame))
         (result :open)
         (process (sb-thread:make-thread
                   (lambda ()
                     (setf result (catch 'done
                                    (handler-case (progn (ask-near-corner kind frame) :answered)
                                      (error (condition) (princ-to-string condition)))))))))
    (assert (wait-for (lambda () (set-difference (windows frame) before))))
    (sleep 1/2)
    (let ((window (first (set-difference (windows frame) before))))
      (gui-log:note "~A at ~S" kind (multiple-value-list (bounding-rectangle* (sheet-native-region window))))
      (funcall function)
      (sleep 1/2)
      (gui-log:note "~A at ~S on the smaller screen" kind
                    (multiple-value-list (bounding-rectangle* (sheet-native-region window))))
      (gui-log:note "~A at ~S from its parent" kind
                    (multiple-value-list
                     (transform-position (sheet-transformation window) 0 0)))
      (when (eq kind :menu)
        (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-native-region window)
          (declare (ignore x1 y1))
          (multiple-value-bind (left top)
              (transform-position (sheet-transformation window) 0 0)
            (let* ((graft (graft window))
                   (width (graft-width graft))
                   (height (graft-height graft)))
              (check "MENU, on the smaller screen"
                     (and (= 800 width) (= (+ left x2) width) (= (+ top y2) height))
                     left top x2 y2))))))
    (check (format nil "~A, still open" kind) (eq result :open) result)
    (sb-thread:interrupt-thread process (lambda () (throw 'done :closed)))
    (sb-thread:join-thread process :timeout 10 :default nil)
    (check (format nil "~A, closed" kind)
           (and (eq result :closed)
                (wait-for (lambda () (null (set-difference (windows frame) before)))))
           result)))

(define-large-window-command (com-close) ()
  (frame-exit *application-frame*))

(let* ((frame (run (make-application-frame 'small-window)))
       (density (graft-pixels-per-inch (graft (frame-top-level-sheet frame)))))
  (measure-shift frame)
  (check-screen "Large" frame 1280 900 density)
  (xrandr "--newmode" "small" "40" "800" "840" "900" "1000" "600" "601" "604" "628")
  (xrandr "--addmode" "screen" "small")
  (dolist (screen '(("Small" "small" 800 600) ("Large again" "1280x900" 1280 900)))
    (destructuring-bind (name mode width height) screen
      (let ((place (window-place frame)))
        (xrandr "--output" "screen" "--mode" mode)
        (sleep 1)
        (check (format nil "~A, the open window stays" name) (equal place (window-place frame))
               (window-place frame)))
      (check-screen name frame width height density)))
  (check "Noticed" (equal '((1280 900) (800 600)) *noticed*) *noticed*)
  (dolist (kind '(:menu :dialog))
    (call-with-question kind frame (lambda ()
                                     (xrandr "--output" "screen" "--mode" "small")
                                     (sleep 1)))
    (xrandr "--output" "screen" "--mode" "1280x900")
    (sleep 1)))
(gui-log:note "FAILED ~S" *failures*)
(gui-log:leave :code (if *failures* 1 0))
