(defun str-wide (frame stream &rest options)
  (declare (ignore frame options))
  (draw-rectangle* stream 0 0 1079 20))

(defmacro str-define (name options &key (layout '(horizontally () (1/2 a) (1/2 b))))
  `(define-application-frame ,name () ()
     (:panes (a :application ,@options) (b :application ,@options))
     (:menu-bar nil)
     (:layouts (only ,layout))))

(str-define str-bare (:scroll-bars nil))
(str-define str-bare-plain (:scroll-bars nil) :layout (horizontally () a b))
(str-define str-bars (:scroll-bars :both))
(str-define str-vertical-bar (:scroll-bars :vertical))
(str-define str-max (:scroll-bars nil :max-width 400))
(str-define str-min (:scroll-bars nil :min-width 700))
(str-define str-width (:scroll-bars nil :width 300))
(str-define str-width-max (:scroll-bars nil :width 300 :max-width 400))
(str-define str-compute (:scroll-bars nil :width :compute :display-function 'str-wide))
(str-define str-compute-min (:scroll-bars nil :min-width :compute :display-function 'str-wide))
(str-define str-compute-max (:scroll-bars nil :width :compute :max-width 400
                             :display-function 'str-wide))
(str-define str-compute-bars (:scroll-bars :both :width :compute :display-function 'str-wide))
(str-define str-high (:scroll-bars nil) :layout (vertically () (1/2 a) (1/2 b)))
(str-define str-high-max (:scroll-bars nil :max-height 150)
  :layout (vertically () (1/2 a) (1/2 b)))

(defmacro str-define-plain (&rest definitions)
  `(progn ,@(loop for (name . options) in definitions
                  collect `(str-define ,name ,options :layout (horizontally () a b)))))

(str-define-plain
 (str-plain-max :scroll-bars nil :max-width 400)
 (str-plain-min :scroll-bars nil :min-width 700)
 (str-plain-width :scroll-bars nil :width 300)
 (str-plain-width-max :scroll-bars nil :width 300 :max-width 400)
 (str-plain-width-min :scroll-bars nil :width 300 :min-width 200)
 (str-plain-compute :scroll-bars nil :width :compute :display-function 'str-wide)
 (str-plain-compute-max :scroll-bars nil :width :compute :max-width 400
                        :display-function 'str-wide)
 (str-plain-bars :scroll-bars :both))

(define-application-frame str-made () ()
  (:panes (a (make-clim-stream-pane :scroll-bars nil))
          (b (make-clim-stream-pane :scroll-bars nil)))
  (:menu-bar nil)
  (:layouts (only (horizontally () (1/2 a) (1/2 b)))))

(defmacro str-try (form)
  `(handler-case ,form
     (error (condition) (list :error (princ-to-string condition)))))

(defun str-in-window (sheet top)
  "The edges of SHEET in the coordinates of TOP."
  (multiple-value-bind (left upper right lower) (bounding-rectangle* sheet)
    (loop for each = sheet then (sheet-parent each)
          until (or (null each) (eq each top))
          do (multiple-value-setq (left upper)
               (transform-position (sheet-transformation each) left upper))
             (multiple-value-setq (right lower)
               (transform-position (sheet-transformation each) right lower)))
    (list left upper right lower)))

(defun str-state (frame)
  (let ((top (frame-top-level-sheet frame)))
    (cons (list :window (multiple-value-list (bounding-rectangle-size top)))
          (loop for name in '(a b)
                for pane = (get-frame-pane frame name)
                collect (list name
                              :asks (str-try (multiple-value-list
                                              (space-requirement-components (compose-space pane))))
                              :parent (class-name (class-of (sheet-parent pane)))
                              :pane (str-in-window pane top)
                              :parent-at (str-in-window (sheet-parent pane) top)
                              :margin (stream-text-margin pane))))))

(defun str-draw (frame name)
  (let ((pane (get-frame-pane frame name)))
    (if (member (class-name (class-of frame)) '(str-high str-high-max))
        (draw-rectangle* pane 0 0 20 579)
        (draw-rectangle* pane 0 0 1079 20))
    (force-output pane)))

(defun str-changes (states)
  "STATES with :SAME in place of one that is like the one before."
  (loop for previous = nil then state
        for state in states
        collect (if (equal state previous) :same state)))

(defun str-run (name)
  (let ((frame (make-application-frame name :left 20 :top 20 :width 1000 :height 400)))
    (unwind-protect
        (cons name
              (str-changes
               (list (str-try (progn (enable-frame frame) (str-state frame)))
                     (str-try (progn (str-draw frame 'a) (str-state frame)))
                     (str-try (progn (str-draw frame 'b) (str-state frame)))
                     (str-try (progn (layout-frame frame 1000 400) (str-state frame)))
                     (str-try (progn (layout-frame frame) (str-state frame))))))
      (ignore-errors (disown-frame (frame-manager frame) frame)))))

(mapcar #'(lambda (name) (str-try (str-run name)))
        '(str-bare str-bare-plain str-made str-bars str-vertical-bar
          str-max str-min str-width str-width-max
          str-compute str-compute-min str-compute-max str-compute-bars
          str-plain-max str-plain-min str-plain-width str-plain-width-max str-plain-width-min
          str-plain-compute str-plain-compute-max str-plain-bars
          str-high str-high-max))
