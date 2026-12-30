(cl:in-package #:clim-properties)

(5am:def-suite :mcclim.properties.repaint :in :mcclim.properties)

;;; A pane that grows is repainted only where it is new

(defclass growth-pane (application-pane) ())

(defclass growth-bordered-pane (climi::3d-border-mixin growth-pane) ())

(defclass growth-cornered-pane (growth-pane) ())

(defmethod handle-repaint :after ((pane growth-cornered-pane) region)
  (declare (ignore region))
  (with-output-recording-options (pane :record nil)
    (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region pane)
      (draw-line* pane x1 y1 x2 y2 :ink +blue+)
      (draw-point* pane (/ (+ x1 x2) 2) (/ (+ y1 y2) 2) :ink +red+ :line-thickness 9))))

(defparameter *growth-kinds* '(:plain growth-pane :bordered growth-bordered-pane
                               :cornered growth-cornered-pane))

(define-application-frame growth-frame ()
  ((kind :initarg :kind :reader growth-kind))
  (:menu-bar nil)
  (:panes (board (make-pane 'climi::bboard-pane :background +light-blue+))
          (scrolled :application :display-function nil :scroll-bars nil))
  (:layouts (default (horizontally (:width 300 :height 200)
                       (200 board)
                       (100 (scrolling (:scroll-bars :vertical) scrolled))))))

(defstruct (growth-session (:copier nil))
  frame window pane board (lines 0))

(defun growth-draw (pane)
  (draw-rectangle* pane -30.5 -20 60 35.5 :ink +orange+)
  (draw-ellipse* pane 80 60 70 0 0 45 :filled nil :line-thickness 3 :ink +dark-green+)
  (draw-line* pane -40 150 190 -30)
  (draw-text* pane "growing panes" 20 80)
  (draw-rectangle* pane 100.25 70.75 170 160 :ink +purple+))

(defun growth-make-pane (session)
  (let ((frame (growth-session-frame session)))
    (with-look-and-feel-realization ((frame-manager frame) frame)
      (make-pane (getf *growth-kinds* (growth-kind frame))
                 :background +white+ :end-of-line-action :allow :end-of-page-action :allow))))

(defun growth-transformation (kind)
  (ecase kind
    (:move (make-translation-transformation 30 20))
    (:fraction (make-translation-transformation 10.5 7.25))
    (:left (make-translation-transformation -25 -10))
    (:scaling (compose-translation-with-transformation
               (make-scaling-transformation 3/2 5/4) 5 5))
    (:flip (compose-transformations (make-translation-transformation 120 20)
                                    (make-scaling-transformation -1 1)))
    (:quarter (make-transformation 0 -1 1 0 150 20))
    (:rotation (compose-transformations (make-translation-transformation 60 10)
                                        (make-rotation-transformation 0.4)))))

(defun growth-scroll (pane amount)
  (multiple-value-bind (x y) (bounding-rectangle-position (pane-viewport-region pane))
    (scroll-extent pane x (+ y amount))))

(defun growth-move-count (session)
  (climi::sheet-mirror-move-count (sheets-window-sheet (growth-session-window session))))

(defun growth-perform (session operation)
  (let* ((pane (growth-session-pane session))
         (board (growth-session-board session))
         (scrolled (find-pane-named (growth-session-frame session) 'scrolled)))
    (destructuring-bind (kind . arguments) operation
      (classify kind)
      (ecase kind
        (:grow
         (destructuring-bind (left top right bottom) arguments
           (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region pane)
             (setf (sheet-region pane)
                   (make-rectangle* (- x1 left) (- y1 top) (+ x2 right) (+ y2 bottom))))))
        (:resize (resize-sheet pane (first arguments) (second arguments)))
        (:transform (setf (sheet-transformation pane)
                          (growth-transformation (first arguments))))
        (:write
         (format pane "line ~D~%" (incf (growth-session-lines session)))
         (force-output pane))
        (:lines
         (dotimes (index (first arguments))
           (format scrolled "line ~D of the scrolled pane~%"
                   (incf (growth-session-lines session))))
         (force-output scrolled))
        (:expose
         (destructuring-bind (x y width height) arguments
           (let* ((window (growth-session-window session))
                  (sheet (sheets-window-sheet window)))
             (robust-fill-image (robust-window-image window) x y (+ x width) (+ y height))
             (handle-event sheet
                           (make-instance 'window-repaint-event
                                          :sheet sheet
                                          :region (make-rectangle* x y (+ x width)
                                                                   (+ y height)))))))
        (:scroll (growth-scroll scrolled (first arguments)))
        (:below
         (with-bounding-rectangle* (x1 y1 x2 y2) (sheet-region scrolled)
           (setf (sheet-region scrolled)
                 (make-rectangle* x1 y1 x2 (+ y2 (first arguments))))))
        (:view
         (let ((viewport (pane-viewport scrolled)))
           (resize-sheet viewport (bounding-rectangle-width viewport) (first arguments))))
        (:board
         (destructuring-bind (x y width height) arguments
           (move-and-resize-sheet board x y width height)))
        (:deferred
         (climi::with-deferred-repaints ()
           (dolist (operation arguments)
             (growth-perform session operation))))
        (:late-expose
         (destructuring-bind (y height amount) arguments
           (let* ((window (growth-session-window session))
                  (sheet (sheets-window-sheet window))
                  (event (make-instance 'window-repaint-event
                                        :sheet sheet
                                        :region (make-rectangle* 200 y 300 (+ y height)))))
             (robust-fill-image (robust-window-image window) 200 y 300 (+ y height))
             (growth-scroll scrolled amount)
             (handle-event sheet event))))
        (:toggle (setf (sheet-enabled-p pane) (not (sheet-enabled-p pane))))
        (:adopt
         (sheet-disown-child board pane)
         (setf (sheet-region pane) (make-rectangle* 0 0 50 40))
         (repaint-sheet board +everywhere+)
         (sheet-adopt-child board pane)
         (setf (sheet-region pane)
               (make-rectangle* 0 0 (+ 50 (first arguments)) (+ 40 (second arguments)))))
        (:child
         (unless (sheet-children pane)
           (let ((child (make-pane 'climi::label-pane :label "" :background +pink+)))
             (sheet-adopt-child pane child)
             (move-and-resize-sheet child 30 30 60 40))))))))

(define-generator gen-growth-amount () #'realp
  (gen-member 0 0 1 7 26 60 0.5 10.25))

(define-generator gen-growth-distance () #'realp
  (gen-member -400 -150 -30 -7 -1 0.5 1 7 30 150 400))

(define-generator gen-growth-length () #'realp
  (gen-member 40 60 100 100.7 119.3 150 200 260))

(define-generator gen-growth-place () #'realp
  (gen-member 0 0 -20 10.4 30.7))

(define-generator gen-growth-beside-the-view () (constantly t)
  (frequency
   (3 (tuple :grow 0 0 (gen-growth-amount) (gen-growth-amount)))
   (2 (tuple :below (gen-growth-amount)))
   (2 (tuple :scroll (gen-growth-distance)))
   (1 (tuple :view (gen-growth-length)))
   ;; The board may leave the window, but not cover the pane beside it.
   (2 (tuple :board (gen-growth-place) (gen-growth-place)
             (gen-member 40 60 100 100.7 119.3 150) (gen-growth-length)))))

(define-generator gen-growth-operation () (constantly t)
  (frequency
   (8 (tuple :grow (gen-growth-amount) (gen-growth-amount)
             (gen-growth-amount) (gen-growth-amount)))
   (2 (tuple :resize (gen-integer-in 1 220) (gen-integer-in 1 220)))
   (2 (tuple :transform (gen-member :move :fraction :left :scaling :flip :rotation)))
   (2 (tuple :write))
   (2 (tuple :lines (gen-integer-in 1 12)))
   (2 (tuple :scroll (gen-growth-distance)))
   (1 (tuple :late-expose (gen-integer-in 0 180) (gen-integer-in 1 150)
             (gen-growth-distance)))
   (1 (tuple :expose (gen-integer-in 0 250) (gen-integer-in 0 180)
             (gen-integer-in 1 150) (gen-integer-in 1 150)))
   (6 (gen-growth-beside-the-view))
   (2 (tuple :deferred (gen-growth-beside-the-view) (gen-growth-beside-the-view)))
   (1 (tuple :toggle))
   (1 (tuple :adopt (gen-integer-in 1 60) (gen-integer-in 0 60)))
   (1 (tuple :child))))

(defun growth-check (session)
  (let ((window (growth-session-window session)))
    (robust-check-differences window (robust-repaint-differences window))))

(defun growth-call-with-pane (kind function &optional (draw (constantly nil)))
  "Call FUNCTION with a session whose window shows a pane of KIND with the output of DRAW."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'growth-frame :kind kind :frame-manager manager))
            (*application-frame* frame)
            (session (make-growth-session :frame frame)))
       (enable-frame frame)
       (unwind-protect
            (let ((board (find-pane-named frame 'board))
                  (pane (growth-make-pane session)))
              (setf (growth-session-board session) board
                    (growth-session-pane session) pane
                    (growth-session-window session)
                    (sheet-mirror (frame-top-level-sheet frame)))
              (sheet-adopt-child board pane)
              (with-output-recording-options (pane :record t :draw nil)
                (funcall draw pane))
              (move-and-resize-sheet pane 10 10 60 50)
              (robust-repaint-differences (growth-session-window session))
              (funcall function session))
         (disown-frame manager frame))))))

(defun growth-run (kind operations)
  "Perform OPERATIONS on a pane of KIND. The window always equals a full repaint."
  (classify kind)
  (growth-call-with-pane kind
                         (lambda (session)
                           (dolist (operation operations)
                             (growth-perform session operation)
                             (growth-check session)))
                         #'growth-draw))

(defproperty repaint.grown-pane-equals-repaint
    ((kind (gen-member :plain :bordered :cornered))
     (operations (list (gen-growth-operation) :min-length 1 :max-length 12)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-run kind operations))

(defproperty repaint.growth-out-of-sight-is-not-painted
    ((place (tuple (gen-member 0 0 -7 -20.25 10.4) (gen-member 0 0 -7 -20.25 10.4)))
     (board (tuple (gen-member 0 5 -20 10.4) (gen-member 0 5 -20 10.4) (gen-growth-length)
                   (gen-growth-length)))
     (wider (gen-member 0 10 40 40 -30.5)) (higher (gen-member 0 10 40 40 -30.5))
     (right (gen-growth-amount)) (bottom (gen-growth-amount)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "What the board does not show of the grown pane needs no paint, to the last pixel. Before it
grows, the pane is WIDER and HIGHER than the board."
  (growth-call-with-pane
   :plain
   (lambda (session)
     (growth-perform session (cons :board board))
     (setf (sheet-transformation (growth-session-pane session))
           (make-translation-transformation (first place) (second place)))
     (growth-perform session (list :resize (+ (third board) wider) (+ (fourth board) higher)))
     (robust-repaint-differences (growth-session-window session))
     (let* ((pane (growth-session-pane session))
            (old (sheet-region pane))
            (new (with-bounding-rectangle* (x1 y1 x2 y2) old
                   (make-rectangle* x1 y1 (+ x2 right) (+ y2 bottom))))
            (native (sheet-native-transformation pane)))
       (flet ((pixels (transformation region outwards)
                (with-bounding-rectangle* (x1 y1 x2 y2) (transform-region transformation region)
                  (if outwards
                      (make-rectangle* (floor x1) (floor y1) (ceiling x2) (ceiling y2))
                      (make-rectangle* (ceiling x1) (ceiling y1) (floor x2) (floor y2))))))
         (let* ((parent (growth-session-board session))
                (shown (pixels (sheet-native-transformation parent) (sheet-region parent) t))
                (seen (region-difference
                       (region-intersection
                        shown (climi::rounded-bounding-rectangle (transform-region native new)))
                       (pixels native old nil)))
                (growth (climi::sheet-growth pane old new)))
           (classify (if (region-equal seen +nowhere+) :out-of-sight :in-sight))
           (holds growth "the whole pane is painted")
           (holds (eq (region-equal seen +nowhere+) (region-equal growth +nowhere+))
                  "~S is painted where ~S is seen" growth seen)))))))

(defproperty repaint.rotated-pane-equals-repaint
    ((kind (gen-member :plain :bordered :cornered)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-run kind '((:transform :rotation))))

(defproperty repaint.changed-rotated-pane-equals-repaint
    ((kind (gen-member :plain :bordered :cornered))
     (operation (gen-member '(:child) '(:toggle) '(:write) '(:expose 60 30 20 20))))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-run kind (list '(:transform :rotation) operation)))

(defproperty repaint.text-in-a-scaled-pane-equals-repaint
    ((kind (gen-member :plain :bordered :cornered)) (transformation (gen-member :scaling :flip))
     (lines (gen-integer-in 1 4)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-run kind `((:write) (:transform ,transformation)
                     ,@(make-list lines :initial-element '(:write)))))

(defun growth-ink-bounds (differences)
  "The edges of the pixels that are set in DIFFERENCES, or NIL."
  (when differences
    (destructuring-bind (height width) (array-dimensions differences)
      (loop with x1 = width and y1 = height and x2 = 0 and y2 = 0
            for y below height
            do (dotimes (x width)
                 (when (plusp (aref differences y x))
                   (setf x1 (min x1 x) y1 (min y1 y) x2 (max x2 (1+ x)) y2 (max y2 (1+ y)))))
            finally (return (list x1 y1 x2 y2))))))

(defproperty repaint.text-is-drawn-inside-its-record
    ((transformation (gen-member :move :fraction :scaling :flip :rotation))
     (toward (gen-member '(1 0) '(0 1) '(1 1) '(-1 0) '(2 -1)))
     (transform-glyphs (gen-boolean)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify transformation)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (growth-session-pane session))
           (window (growth-session-window session))
           (record nil))
       (setf (sheet-transformation pane) (growth-transformation transformation)
             (sheet-region pane) (make-rectangle* 0 0 110 110))
       (robust-repaint-differences window)
       (let ((ink (growth-ink-bounds
                   (robust-differences
                    window
                    (lambda ()
                      (setf record
                            (with-new-output-record (pane)
                              (draw-text* pane "text" 50 50
                                          :toward-x (+ 50 (first toward))
                                          :toward-y (+ 50 (second toward))
                                          :transform-glyphs transform-glyphs)))
                      (force-output pane))))))
         (holds ink)
         (with-bounding-rectangle* (x1 y1 x2 y2)
             (transform-region (sheet-native-transformation pane)
                               (bounding-rectangle record))
           (holds (destructuring-bind (left top right bottom) ink
                    (and (<= (- x1 2) left) (<= (- y1 2) top)
                         (<= right (+ x2 2)) (<= bottom (+ y2 2))))
                  "the text is at ~S, its record at ~S" ink
                  (mapcar #'round (list x1 y1 x2 y2)))))))))

(defun growth-colors-inside (session x1 y1 x2 y2)
  "The colors that the window shows inside a rectangle of the pane, without its edges."
  (let ((pixels (robust-window-pixels (growth-session-window session)))
        (native (sheet-native-transformation (growth-session-pane session)))
        (colors '()))
    (loop for y from 2 below 198
          do (loop for x from 2 below 198
                   do (multiple-value-bind (u v)
                          (untransform-position native (+ x 1/2) (+ y 1/2))
                        (when (and (< (+ x1 2) u (- x2 2)) (< (+ y1 2) v (- y2 2)))
                          (pushnew (aref pixels y x) colors)))))
    colors))

(defproperty repaint.filled-areas-are-filled
    ((transformation (gen-member :move :fraction :scaling :flip :rotation))
     (width (gen-integer-in 40 110)) (height (gen-integer-in 40 110)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify transformation)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (growth-session-pane session)))
       (setf (sheet-transformation pane) (growth-transformation transformation)
             (sheet-region pane) (make-rectangle* 0 0 width height))
       (holds (equal (growth-colors-inside session 0 0 width height) '(#xffffffff)))
       (draw-rectangle* pane 10 10 30 30 :ink +red+)
       (force-output pane)
       (holds (equal (growth-colors-inside session 10 10 30 30) '(#xffff0000)))))))

(defproperty repaint.any-part-of-a-rotated-pane-is-repainted-alike
    ((width (gen-integer-in 40 120)) (height (gen-integer-in 40 120))
     (parts (list (tuple (gen-integer-in 0 110) (gen-integer-in 0 110)
                         (gen-integer-in 1 90) (gen-integer-in 1 90))
                  :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let* ((pane (growth-session-pane session))
            (window (growth-session-window session))
            (sheet (sheets-window-sheet window)))
       (setf (sheet-transformation pane) (growth-transformation :rotation)
             (sheet-region pane) (make-rectangle* 0 0 width height))
       (robust-repaint-differences window)
       (loop for (x y part-width part-height) in parts
             for region = (make-rectangle* x y (+ x part-width) (+ y part-height))
             do (holds (null (robust-differences
                              window
                              (lambda ()
                                (handle-event sheet (make-instance 'window-repaint-event
                                                                   :sheet sheet
                                                                   :region region)))))
                       "the repaint of ~S changes pixels" (list x y part-width part-height)))))
   #'growth-draw))

(defun growth-overlap (a b)
  "How wide or high, whichever is less, the bounds of A and B overlap. Below zero they are apart,
and near zero rounding decides whether they meet."
  (with-bounding-rectangle* (ax1 ay1 ax2 ay2) a
    (with-bounding-rectangle* (bx1 by1 bx2 by2) b
      (min (- (min ax2 bx2) (max ax1 bx1))
           (- (min ay2 by2) (max ay1 by1))))))

(defproperty repaint.rotated-sheet-gets-the-repaint-region-uncut
    ((part (tuple (gen-integer-in 0 190) (gen-integer-in 0 190)
                  (gen-integer-in 1 90) (gen-integer-in 1 90))))
    (:suite :mcclim.properties.repaint)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (growth-session-pane session)))
       (setf (sheet-transformation pane) (growth-transformation :rotation)
             (sheet-region pane) (make-rectangle* 0 0 60 50))
       (destructuring-bind (x y width height) part
         (let* ((native (sheet-native-transformation pane))
                (window-part (make-rectangle* x y (+ x width) (+ y height)))
                (region (untransform-region native window-part))
                (overlap (growth-overlap (transform-region native (sheet-region pane))
                                         window-part))
                (repainted (climi::sheet-repaint-region pane region)))
           (cond ((< (abs overlap) 1/256)
                  (classify :at-the-edge)
                  (holds (member repainted (list region +nowhere+))))
                 ((plusp overlap)
                  (classify :inside)
                  (holds (eq region repainted)))
                 (t
                  (classify :elsewhere)
                  (holds (eq +nowhere+ repainted))))))))))

(defproperty repaint.nested-clips-on-a-rotated-sheet-stay-simple
    ((rectangles (list (tuple (gen-integer-in 0 40) (gen-integer-in 0 40)
                              (gen-integer-in 50 90) (gen-integer-in 50 90))
                       :min-length 1 :max-length 6)))
    (:suite :mcclim.properties.repaint)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (growth-session-pane session)))
       (setf (sheet-transformation pane) (growth-transformation :rotation)
             (sheet-region pane) (make-rectangle* 0 0 120 110))
       (let ((edge (sheet-native-region pane))
             (native (sheet-native-transformation pane)))
         (labels ((clip (rest)
                    (if rest
                        (with-drawing-options (pane :clipping-region
                                                    (apply #'make-rectangle* (first rest)))
                          (clip (rest rest)))
                        (let ((clip (climi::sheet-device-region pane)))
                          (holds (member edge (region-set-regions clip)))
                          (holds (= 2 (length (region-set-regions clip))))
                          (loop for x from 3 below 120 by 9
                                do (loop for y from 4 below 110 by 9
                                         do (multiple-value-bind (u v)
                                                (transform-position native (+ x 1/3) (+ y 1/3))
                                              (when (and (< 0 u 200) (< 0 v 200))
                                                (holds (eq (loop for (x1 y1 x2 y2) in rectangles
                                                                 always (and (< x1 (+ x 1/3) x2)
                                                                             (< y1 (+ y 1/3) y2)))
                                                           (and (region-contains-position-p
                                                                 clip u v)
                                                                t)))))))))))
           (clip rectangles)))))))

;;; A picture that is always wrong equals its own repaint. The transformation of the sheet and
;;; that of the medium take different ways to the same place.

(defun growth-draw-operation (pane operation)
  "Glyphs always follow the sheet, and the medium only if they are told to."
  (if (eq (first operation) :draw-text)
      (destructuring-bind (string x y ink text-style) (rest operation)
        (draw-text* pane string x y :ink (realize ink) :text-style (realize text-style)
                                    :transform-glyphs t))
      (draw-op pane operation)))

(defun growth-operations-pixels (kind operations clip sheetp)
  "The window with OPERATIONS under the transformation KIND of the sheet or of its medium."
  (let ((transformation (growth-transformation kind)))
    (growth-call-with-pane
     :plain
     (lambda (session)
       (let ((pane (growth-session-pane session)))
         (setf (sheet-transformation pane) (if sheetp transformation +identity-transformation+)
               (sheet-region pane) (if sheetp
                                       (make-rectangle* -10 -10 75 75)
                                       (make-rectangle* 0 0 200 200)))
         (with-drawing-options (pane :transformation (if sheetp
                                                         +identity-transformation+
                                                         transformation))
           (with-drawing-options (pane :clipping-region (if clip (realize clip) +everywhere+))
             (dolist (operation operations)
               (growth-draw-operation pane operation))))
         (force-output pane)
         (robust-window-pixels (growth-session-window session)))))))

(defun growth-pixel-distance (a b)
  (loop for position from 0 below 24 by 8
        maximize (abs (- (ldb (byte 8 position) a) (ldb (byte 8 position) b)))))

;;; The renderer asks for a point next to the center of a pixel whether it is in the clip. If the turned
;;; edge of the clip runs through that point, rounding decides, and both answers are right.
(defun growth-clip-tie-p (kind clip x y)
  "Whether an edge of CLIP runs through the point of the pixel at X and Y that decides."
  (when (and clip (eq kind :rotation))
    (let ((center (+ 1/2 (- (expt 2 -10)))))
      (multiple-value-bind (u v)
          (untransform-position (growth-transformation kind) (+ x center) (+ y center))
        (with-bounding-rectangle* (x1 y1 x2 y2) (realize clip)
          (flet ((near-p (a b) (< (abs (- a b)) 1/10000)))
            (or (near-p u x1) (near-p u x2) (near-p v y1) (near-p v y2))))))))

(defun growth-operations-differences (kind operations clip)
  "Pixels inside the transformed sheet that differ by more than the rounding of a blend."
  (let ((sheet (growth-operations-pixels kind operations clip t))
        (medium (growth-operations-pixels kind operations clip nil))
        (transformation (growth-transformation kind)))
    (loop for y from 2 below 198
          nconc (loop for x from 2 below 198
                      for (u v) = (multiple-value-list
                                   (untransform-position transformation (+ x 1/2) (+ y 1/2)))
                      when (and (< -7 u 72) (< -7 v 72)
                                (< 2 (growth-pixel-distance (aref sheet y x)
                                                            (aref medium y x)))
                                (not (growth-clip-tie-p kind clip x y)))
                        collect (list x y (aref sheet y x) (aref medium y x))))))

(defun growth-stroke-p (operation)
  (or (member (first operation) '(:draw-line :draw-point))
      (and (not (eq (first operation) :draw-text)) (not (third operation)))))

;;; The renderer scales the thickness of a line with the sheet and not with the medium, so lines
;;; are left out of the scaled sheets.
(defun growth-comparable-operation-p (kind operation)
  (case kind
    (:scaling (not (growth-stroke-p operation)))
    (t t)))

(defproperty repaint.transformed-sheet-equals-transformed-medium
    ((kind (gen-member :move :fraction :scaling :flip :rotation))
     (operations (list (gen-draw-op) :min-length 1 :max-length 3))
     (clip (frequency (2 nil) (1 (gen-canvas-rectangle)))))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify kind)
  (let ((differences (growth-operations-differences
                      kind (remove-if-not (lambda (operation)
                                            (growth-comparable-operation-p kind operation))
                                          operations)
                      clip)))
    (holds (null differences) "~D pixels differ, the first ones ~S" (length differences)
           (subseq differences 0 (min 4 (length differences))))))

(define-regression repaint.transformed-sheet-equals-transformed-medium.tie-at-the-clip
  repaint.transformed-sheet-equals-transformed-medium
  :rotation ((:draw-polygon (:polygon (0 25) (4 0) (39 2)) nil (:rgb 0 0 0)
              (:line-style 5 :butt :round nil)))
  (:rect 10 3 62 36))

(defproperty repaint.dashes-of-an-upright-rectangle-start-at-the-same-place
    ((kind (gen-member :flip :quarter)) (width (gen-integer-in 10 60))
     (height (gen-integer-in 10 60)) (dashes (gen-integer-in 0 8)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify kind)
  (holds (null (growth-operations-differences
                kind `((:draw-rectangle (:rect 0 0 ,width ,height) nil (:rgb 0 0 0)
                                        (:line-style 1 :butt :miter ,dashes)))
                nil))))

(defproperty repaint.scrolling-moves-pixels
    ((distances (list (gen-member 1 7 30 100 -1 -7 -30 -100) :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (growth-perform session '(:lines 60))
     (growth-perform session '(:scroll -300))
     (dolist (distance distances)
       (let ((before (growth-move-count session)))
         (growth-perform session (list :scroll distance))
         (holds (= (1+ before) (growth-move-count session)) "all was repainted")
         (growth-check session))))))

(defproperty repaint.the-wheel-moves-pixels
    ((lines (gen-member 4 19/5 1/3 73/48))
     (steps (list (gen-integer-in -10 10) :min-length 1 :max-length 4)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (find-pane-named (growth-session-frame session) 'scrolled))
           (climi::*mouse-scroll-distance* lines))
       (flet ((place ()
                (nth-value 1 (bounding-rectangle-position (pane-viewport-region pane)))))
         (growth-perform session '(:lines 60))
         (scroll-extent pane 0 300)
         (dolist (tenths steps)
           (let ((before (growth-move-count session)) (from (place)))
             (climi::scroll-sheet pane 0 (/ tenths 10))
             (holds (= (if (= from (place)) before (1+ before)) (growth-move-count session))
                    "all was repainted")
             (growth-check session))))))))

(define-regression repaint.the-wheel-moves-pixels.pin-1
  repaint.the-wheel-moves-pixels 73/48 (3 -7))

;;; An error in one record. The window is painted again after it, and then only that record is left
;;; out.

(defvar *failing-part* nil "What of a FAILING-RECORD signals an error.")

(defclass failing-record (displayed-output-record)
  ((parent :initform nil :accessor output-record-parent)))

(defmethod bounding-rectangle* ((record failing-record))
  (when (eq *failing-part* :rectangle)
    (error "The rectangle of a record fails."))
  (values 20 20 60 50))

(defmethod replay-output-record ((record failing-record) stream
                                 &optional region (x-offset 0) (y-offset 0))
  (declare (ignore stream region x-offset y-offset))
  (when (eq *failing-part* :replay)
    (error "The replay of a record fails.")))

(defproperty repaint.a-failing-record-costs-only-itself
    ((part (gen-member :replay :rectangle)) (grouped (gen-boolean)) (count (gen-integer-in 1 3)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let* ((*failing-part* nil)
            (window (growth-session-window session))
            (sheet (sheets-window-sheet window))
            (pane (find-pane-named (growth-session-frame session) 'scrolled)))
       (flet ((put-all ()
                (dotimes (index count)
                  (draw-rectangle* pane 5 (+ 5 (* 30 index)) 40 (+ 20 (* 30 index)) :ink +red+)
                  (stream-add-output-record pane (make-instance 'failing-record)))
                (draw-circle* pane 60 60 15 :ink +blue+)))
         (if grouped (with-new-output-record (pane) (put-all)) (put-all)))
       (finish-output pane)
       (loop for event = (event-read-no-hang sheet)
             while event do (handle-event (event-sheet event) event))
       (robust-repaint-differences window)
       (robust-check-differences
        window
        (robust-differences
         window
         (lambda ()
           (let ((image (robust-window-image window)) (errors 0))
             (robust-fill-image image 0 0 (image-width image) (image-height image))
             (setf *failing-part* part)
             (handler-case (climi::repaint-window sheet +everywhere+)
               (error () (incf errors)))
             (loop for event = (event-read-no-hang sheet)
                   while event
                   do (handler-case (handle-event (event-sheet event) event)
                        (error () (incf errors))))
             (holds (= errors 1) "~D errors" errors)))))))))

(define-regression repaint.a-failing-record-costs-only-itself.replay
  repaint.a-failing-record-costs-only-itself :replay nil 2)

(define-regression repaint.a-failing-record-costs-only-itself.rectangle
  repaint.a-failing-record-costs-only-itself :rectangle nil 1)

(define-regression repaint.a-failing-record-costs-only-itself.group
  repaint.a-failing-record-costs-only-itself :rectangle t 2)

(defproperty repaint.a-record-that-fails-is-not-added ()
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let* ((pane (find-pane-named (growth-session-frame session) 'scrolled))
            (history (stream-output-history pane))
            (count (output-record-count history)))
       (let ((*failing-part* :rectangle))
         (holds (nth-value 1 (ignore-errors
                              (stream-add-output-record pane (make-instance 'failing-record)))))
         (holds (= count (output-record-count history)))
         (growth-check session))))))

(define-regression repaint.a-record-that-fails-is-not-added.pin
  repaint.a-record-that-fails-is-not-added)

;;; A pane that is scrolled to its end stands on whole pixels, but its place is a sum of floats: the
;;; height of what is above it and the place that is scrolled to. An edge in the middle of a pixel
;;; has to be rounded the same way after each step, as the pixels are copied.

(defun head-beside-no-center (millionths)
  "The height of MILLIONTHS of a pixel, or the half pixel if it ends less than a thousandth before one.
There the renderer rounds the edge of a clip of several rectangles, as scrolling leaves them, to
another row than that of a single one, and the row at the top of the pane is not repainted."
  (multiple-value-bind (whole part) (floor millionths 1000000)
    (/ (if (<= 499000 part 500000) (+ (* whole 1000000) 500000) millionths) 1f6)))

(defun scroll-below-a-head (session head length fraction)
  "Give the scrolled pane HEAD pixels less at its top and rows down to LENGTH, whose edges are at
FRACTION of a pixel, and scroll to its end."
  (let* ((pane (find-pane-named (growth-session-frame session) 'scrolled))
         (scroller (sheet-parent (pane-viewport pane))))
    (move-sheet scroller 200 head)
    (allocate-space scroller 100 (- 200 head))
    (with-output-recording-options (pane :record t :draw nil)
      (loop for y from (max 0 (- length 400)) below (- length 10) by 7
            do (draw-rectangle* pane 5 (+ y fraction) 30 (+ y 3) :ink +red+)
               (draw-rectangle* pane 40 (+ y fraction) 60 (+ y 4 fraction) :filled nil)
               (draw-circle* pane 70 (+ y 3) (+ 2 fraction)))
      (draw-rectangle* pane 0 (1- length) 90 length))
    (change-space-requirements pane :width 90 :height length :resize-frame nil)
    (growth-scroll pane length)
    (finish-output pane)
    (robust-repaint-differences (growth-session-window session))
    pane))

(defproperty repaint.edges-keep-their-pixels-when-scrolled
    ((millionths (frequency (1 (gen-member 0 19498344 20500000 7333333 10500010))
                            (2 (gen-integer-in 0 40000000))))
     (length (frequency (4 (gen-integer-in 200 600)) (1 (gen-member 1000 10000 65700 100000))))
     (fraction (gen-member 0 1/4 1/3 1/2 0.5 2/3))
     (distances (list (gen-integer-in -40 13) :min-length 1 :max-length 5)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (scroll-below-a-head session (head-beside-no-center millionths) length fraction)))
       (flet ((place ()
                (nth-value 1 (transform-position (sheet-native-transformation pane) 0 0))))
         (dolist (distance distances)
           (let ((before (place)))
             (growth-perform session (list :scroll distance))
             (growth-check session)
             (when (<= (nth-value 1 (bounding-rectangle-position (pane-viewport-region pane))) 0)
               (classify :at-the-top)
               (return))
             (holds (integerp (- (rational (place)) (rational before)))
                    "from ~S to ~S" before (place)))))))))

(defproperty repaint.many-steps-leave-no-error
    ((millionths (gen-integer-in 0 40000000))
     (whole (gen-integer-in -100000 100000))
     (part (gen-member 0 1/4 1/3 1/2 2/3))
     (steps (list (gen-integer-in -100 100) :min-length 1 :max-length 40))
     (kind (gen-member :scaling :flip :quarter :rotation)))
    (:suite :mcclim.properties.repaint)
  (let ((parent (make-instance 'climi::bboard-pane))
        (child (make-instance 'climi::bboard-pane))
        (head (/ millionths 1f6))
        (asked (+ whole part)))
    (sheet-adopt-child parent child)
    (move-sheet child 0 (float asked 1f0))
    (flet ((place ()
             (nth-value 1 (transform-position
                           (climi::native-transformation-of-child
                            (make-translation-transformation 0 head)
                            (sheet-transformation child))
                           0 0))))
      (let ((first (place)) (way 0))
        (loop repeat 25
              do (dolist (step steps)
                   (incf way step)
                   (move-sheet child 0 (float (+ asked way) 1f0))
                   (holds (= way (- (rational (place)) (rational first)))
                          "~D pixels from ~S to ~S" way first (place))))
        (holds (< (abs (- (rational (place)) (rational head) asked way)) 1/20))))
    (let ((native (make-translation-transformation 0 head))
          (transformation (growth-transformation kind)))
      (holds (transformation-equal (compose-transformations native transformation)
                                   (climi::native-transformation-of-child native transformation))))))

(defproperty repaint.the-wheel-keeps-its-rests-at-any-place
    ((millionths (frequency (1 (gen-integer-in 0 40000000))
                            (2 (gen-member 20000010 19999990 7000100 32999950))))
     (length (gen-integer-in 300 600))
     (fraction (gen-member 0 1/4 1/3 0.3))
     (way (gen-member -13 -13.5 -20.5))
     (pixels (gen-member 1/3 2/5 3/4 5/4))
     (steps (gen-integer-in 3 12)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (scroll-below-a-head session (head-beside-no-center millionths) length fraction)))
       (growth-perform session (list :scroll way))
       (flet ((place ()
                (nth-value 1 (bounding-rectangle-position (pane-viewport-region pane)))))
         (let ((climi::*mouse-scroll-distance* (/ pixels (climi::scroll-quantum pane)))
               (from (place)))
           (loop repeat steps do (climi::scroll-sheet pane 0 -1))
           (holds (< (abs (- from (place) (* steps pixels))) 101/100)
                  "~D times ~S pixels from ~S to ~S" steps pixels from (place))
           (growth-check session)))))))

(define-regression repaint.edges-keep-their-pixels-when-scrolled.menu-bar
  repaint.edges-keep-their-pixels-when-scrolled 19498344 293 1/2 (-13 -13 -13))

(define-regression repaint.edges-keep-their-pixels-when-scrolled.float-edges
  repaint.edges-keep-their-pixels-when-scrolled 36889796 225 0.5 (-3 -19 -23))

(define-regression repaint.edges-keep-their-pixels-when-scrolled.place-only
  repaint.edges-keep-their-pixels-when-scrolled 23120228 267 0.5 (-27 -33 -19))

(define-regression repaint.edges-keep-their-pixels-when-scrolled.half
  repaint.edges-keep-their-pixels-when-scrolled 20500000 330 0 (-13 -100 7))

(define-regression repaint.edges-keep-their-pixels-when-scrolled.far
  repaint.edges-keep-their-pixels-when-scrolled 19498344 65700 1/2 (-13 -100 7))

(define-regression repaint.edges-keep-their-pixels-when-scrolled.quarter
  repaint.edges-keep-their-pixels-when-scrolled 82843 214 1/4 (-1))

(define-regression repaint.edges-keep-their-pixels-when-scrolled.no-step
  repaint.edges-keep-their-pixels-when-scrolled 9903 1000 0 (1))

(define-regression repaint.many-steps-leave-no-error.menu-bar
  repaint.many-steps-leave-no-error 19498344 -131 0 (-13 40 -100 27) :rotation)

(define-regression repaint.many-steps-leave-no-error.far-third
  repaint.many-steps-leave-no-error 7333333 -65530 1/3 (-1 3 -40) :scaling)

(define-regression repaint.the-wheel-keeps-its-rests-at-any-place.below-a-whole-pixel
  repaint.the-wheel-keeps-its-rests-at-any-place 20000010 330 0 -13.5 1/3 7)

(define-regression repaint.the-wheel-keeps-its-rests-at-any-place.above-a-whole-pixel
  repaint.the-wheel-keeps-its-rests-at-any-place 7000100 330 0 -13.5 2/5 7)

(define-regression repaint.grown-pane-equals-repaint.late-exposure
  repaint.grown-pane-equals-repaint
  :plain ((:lines 40) (:scroll -100) (:late-expose 50 40 30)))

(define-regression repaint.scrolling-moves-pixels.pin-1
  repaint.scrolling-moves-pixels (30 -7))

(define-planted-defect repaint.a-failing-record-costs-its-pane
    (:suite :mcclim.properties.repaint :function climi::map-over-records-that-may-fail)
  (lambda (function record)
    (map-over-output-records function record)))

(define-planted-defect repaint.a-step-keeps-the-noise-of-its-places
    (:suite :mcclim.properties.repaint :function climi::whole-step)
  (lambda (from to) (- to from)))

(define-planted-defect repaint.the-wheel-takes-the-noise-for-a-step
    (:suite :mcclim.properties.repaint :function climi::no-step-p)
  #'=)

(define-planted-defect repaint.places-are-added-as-single-floats
    (:suite :mcclim.properties.repaint :function climi::exact-sum)
  (lambda (a b) (float (+ a b) 1f0)))

(define-planted-defect repaint.old-exposures-are-trusted
    (:suite :mcclim.properties.repaint
     :method (climi::window-event-region (window-repaint-event)))
  (lambda (event)
    (untransform-region (sheet-native-transformation (event-sheet event))
                        (climi::window-event-native-region event))))

(define-planted-defect repaint.the-wheel-stops-within-a-pixel
    (:suite :mcclim.properties.repaint :function climi::wheel-place)
  (lambda (place rest distance first last)
    (declare (ignore rest))
    (values (alexandria:clamp (+ (rational place) distance) first last) 0)))

(define-planted-defect repaint.scrolling-leaves-the-gap
    (:suite :mcclim.properties.repaint :function climi::move-pixels)
  (lambda (&rest arguments)
    (and (apply #'call-original arguments) +nowhere+)))

(define-planted-defect repaint.growth-ignores-own-drawing
    (:suite :mcclim.properties.repaint :function climi::drawn-by-stream-methods-p)
  (constantly t))

(define-planted-defect repaint.growth-is-not-repainted
    (:suite :mcclim.properties.repaint :function climi::sheet-growth)
  (lambda (sheet old new)
    (and (call-original sheet old new) +nowhere+)))

(define-planted-defect repaint.growth-partly-in-sight-is-not-painted
    (:suite :mcclim.properties.repaint :function climi::growth-out-of-sight-p)
  (lambda (parent grown &rest shown)
    (or (apply #'call-original parent grown shown)
        (multiple-value-bind (left top right bottom) (climi::pixels-around* parent)
          (with-bounding-rectangle* (x1 y1 x2 y2) grown
            (or (< x1 left) (< y1 top) (< right x2) (< bottom y2)))))))

(define-planted-defect repaint.the-last-pixel-of-the-parent-is-not-seen
    (:suite :mcclim.properties.repaint :function climi::pixels-around*)
  (lambda (sheet)
    (climi::whole-pixels* (transform-region (sheet-native-transformation sheet)
                                            (sheet-region sheet)))))

(define-planted-defect repaint.growth-out-of-sight-is-painted
    (:suite :mcclim.properties.repaint :function climi::growth-out-of-sight-p)
  (constantly nil))

(define-regression repaint.grown-pane-equals-repaint.unseen-then-scrolled
  repaint.grown-pane-equals-repaint
  :plain ((:lines 30) (:scroll -400) (:below 60) (:scroll 400)))

(define-regression repaint.grown-pane-equals-repaint.unseen-then-a-larger-view
  repaint.grown-pane-equals-repaint
  :plain ((:board 0 0 40 40) (:grow 0 0 60 60) (:board 0 0 200 200) (:view 100.7) (:below 60)
          (:view 150)))

(define-regression repaint.grown-pane-equals-repaint.unseen-while-deferred
  repaint.grown-pane-equals-repaint
  :plain ((:lines 30) (:scroll -400) (:deferred (:below 60) (:scroll 400))
          (:board 0 0 40 40) (:deferred (:grow 0 0 60 60) (:board 0 0 200 200))))

(define-regression repaint.grown-pane-equals-repaint.partly-out-of-sight
  repaint.grown-pane-equals-repaint
  :plain ((:board 0 0 100.7 100.7) (:grow 0 0 60 60)))

(define-regression repaint.grown-pane-equals-repaint.edge-within-a-pixel
  repaint.grown-pane-equals-repaint
  :plain ((:board 10.4 10.4 60 60) (:transform :move) (:resize 30 40) (:grow 0 0 60 60)
          (:board 0 0 200 200)))

(define-regression repaint.growth-out-of-sight-is-not-painted.below
  repaint.growth-out-of-sight-is-not-painted (0 0) (0 0 60 60) 0 0 0 60)

(define-regression repaint.growth-out-of-sight-is-not-painted.last-pixel
  repaint.growth-out-of-sight-is-not-painted (0 0) (0 0 100.7 60) -0.7 10 7 0)

(define-planted-defect repaint.growth-misses-the-old-edge
    (:suite :mcclim.properties.repaint :function climi::sheet-growth)
  (lambda (sheet old new)
    (and (call-original sheet old new)
         (region-difference
          (climi::rounded-bounding-rectangle (transform-region (sheet-transformation sheet) new))
          (climi::rounded-bounding-rectangle
           (transform-region (sheet-transformation sheet) old))))))

(define-planted-defect repaint.growth-trusts-new-sheets
    (:suite :mcclim.properties.repaint :function climi::sheet-growth)
  (lambda (sheet old new)
    (setf (climi::sheet-shown-whole-p sheet) t)
    (call-original sheet old new)))

(define-regression repaint.grown-pane-equals-repaint.border
  repaint.grown-pane-equals-repaint :bordered ((:grow 0 1 0 0)))

(define-regression repaint.grown-pane-equals-repaint.centred
  repaint.grown-pane-equals-repaint :cornered ((:grow 0 0 26 26)))

(define-regression repaint.grown-pane-equals-repaint.right
  repaint.grown-pane-equals-repaint :plain ((:grow 0 0 1 0)))

(define-regression repaint.grown-pane-equals-repaint.left-and-top
  repaint.grown-pane-equals-repaint :plain ((:transform :move) (:grow 26 26 0 0)))

(define-regression repaint.grown-pane-equals-repaint.adopted
  repaint.grown-pane-equals-repaint :plain ((:adopt 1 0)))

(define-regression repaint.grown-pane-equals-repaint.part-of-a-pixel
  repaint.grown-pane-equals-repaint :plain ((:transform :fraction) (:grow 0 0 7 26)))

(define-regression repaint.grown-pane-equals-repaint.scaled-text
  repaint.grown-pane-equals-repaint
  :plain ((:grow 0 0 0 26) (:transform :scaling) (:grow 0 0 1 7) (:grow 0 0 0 26)))

(define-regression repaint.grown-pane-equals-repaint.scrolled
  repaint.grown-pane-equals-repaint :plain ((:lines 12) (:lines 12)))

(define-regression repaint.rotated-pane-equals-repaint.pin-1
  repaint.rotated-pane-equals-repaint :plain)

(define-regression repaint.text-in-a-scaled-pane-equals-repaint.pin-1
  repaint.text-in-a-scaled-pane-equals-repaint :plain :scaling 1)

(define-regression repaint.text-is-drawn-inside-its-record.scaled-pane
  repaint.text-is-drawn-inside-its-record :scaling (1 0) nil)

(define-regression repaint.text-is-drawn-inside-its-record.turned-text
  repaint.text-is-drawn-inside-its-record :move (0 1) nil)

(define-planted-defect repaint.turned-text-is-transformed-twice
    (:suite :mcclim.properties.repaint :function mcclim-render::draw-glyphs/ugly)
  (lambda (font codes length medium x y transformation &rest arguments)
    (apply #'call-original font codes length medium x y
           (compose-transformations (climi::medium-native-transformation medium) transformation)
           arguments)))

(define-regression repaint.changed-rotated-pane-equals-repaint.child
  repaint.changed-rotated-pane-equals-repaint :plain (:child))

(define-regression repaint.changed-rotated-pane-equals-repaint.hidden
  repaint.changed-rotated-pane-equals-repaint :plain (:toggle))

(define-planted-defect repaint.slanted-edges-are-painted-in-part
    (:suite :mcclim.properties.repaint :function climi::region-of-rectangles)
  #'identity)

(define-regression repaint.grown-pane-equals-repaint.pin-1
  repaint.grown-pane-equals-repaint :plain ((:transform :rotation) (:adopt 38 13)))

(define-regression repaint.filled-areas-are-filled.pin-1
  repaint.filled-areas-are-filled :rotation 60 50)

(define-planted-defect repaint.background-follows-the-repaint
    (:suite :mcclim.properties.repaint :function climi::background-area)
  (lambda (sheet region)
    (region-intersection region (climi::sheet-visible-region sheet))))

(define-planted-defect repaint.slanted-rectangles-are-outlines
    (:suite :mcclim.properties.repaint
     :method (medium-draw-rectangle* (mcclim-render::render-medium-mixin t t t t t)))
  (lambda (medium x1 y1 x2 y2 filled)
    (call-original medium x1 y1 x2 y2
                   (and filled (rectilinear-transformation-p
                                (climi::medium-device-transformation medium))))))

(define-regression repaint.grown-pane-equals-repaint.pin-2
  repaint.grown-pane-equals-repaint
  :plain ((:transform :scaling) (:resize 102 21) (:transform :rotation)))

(define-regression repaint.grown-pane-equals-repaint.pin-3
  repaint.grown-pane-equals-repaint
  :plain ((:transform :flip) (:resize 167 169) (:transform :rotation)))

(define-regression repaint.any-part-of-a-rotated-pane-is-repainted-alike.pin-1
  repaint.any-part-of-a-rotated-pane-is-repainted-alike 97 83 ((40 30 60 50) (3 61 90 17)))

(define-regression repaint.rotated-sheet-gets-the-repaint-region-uncut.pin-1
  repaint.rotated-sheet-gets-the-repaint-region-uncut (60 20 40 40))

(define-regression repaint.rotated-sheet-gets-the-repaint-region-uncut.at-the-corner
  repaint.rotated-sheet-gets-the-repaint-region-uncut (58 5 11 5))

(define-regression repaint.rotated-sheet-gets-the-repaint-region-uncut.pin-2
  repaint.rotated-sheet-gets-the-repaint-region-uncut (50 6 19 4))

(define-regression repaint.rotated-sheet-gets-the-repaint-region-uncut.beside
  repaint.rotated-sheet-gets-the-repaint-region-uncut (58 4 11 5))

(define-regression repaint.nested-clips-on-a-rotated-sheet-stay-simple.pin-1
  repaint.nested-clips-on-a-rotated-sheet-stay-simple
  ((10 10 60 60) (20 5 70 55) (0 15 50 80)))

(define-planted-defect repaint.slanted-edges-are-cut-twice
    (:suite :mcclim.properties.repaint :function climi::region-to-draw)
  (lambda (sheet region visible)
    (declare (ignore visible))
    (region-intersection (climi::sheet-visible-region sheet) region)))

(define-planted-defect repaint.slanted-clips-are-cut-out
    (:suite :mcclim.properties.repaint :function climi::unmerged-intersection)
  (lambda (a b)
    (region-intersection a b)))

(define-regression repaint.transformed-sheet-equals-transformed-medium.rectangle
  repaint.transformed-sheet-equals-transformed-medium
  :rotation ((:draw-rectangle (:rect 10 10 40 30) t (:rgb 0 0 1) (:line-style 1 :butt :miter nil)))
  nil)

(define-planted-defect repaint.slanted-sheets-outline-rectangles
    (:suite :mcclim.properties.repaint
     :method (medium-draw-rectangle* (mcclim-render::render-medium-mixin t t t t t)))
  (lambda (medium x1 y1 x2 y2 filled)
    (call-original medium x1 y1 x2 y2
                   (and filled (rectilinear-transformation-p
                                (climi::medium-native-transformation medium))))))

(define-regression repaint.dashes-of-an-upright-rectangle-start-at-the-same-place.mirrored
  repaint.dashes-of-an-upright-rectangle-start-at-the-same-place :flip 10 10 1)

(define-regression repaint.dashes-of-an-upright-rectangle-start-at-the-same-place.quarter-turn
  repaint.dashes-of-an-upright-rectangle-start-at-the-same-place :quarter 30 20 5)

(define-regression repaint.transformed-sheet-equals-transformed-medium.dash-ends-at-a-corner
  repaint.transformed-sheet-equals-transformed-medium
  :rotation ((:draw-rectangle (:rect -2 26 22 8) nil (:rgb 0 0 0) (:line-style 1 :butt :miter 6)))
  nil)

(defun thin-region (kind direction place)
  "A region along the line at PLACE, thinner than any shade of a pixel."
  (let ((line (if (eq direction :horizontal)
                  (make-line* 10 place 90 place)
                  (make-line* place 10 place 90))))
    (ecase kind
      (:line line)
      (:bounds (bounding-rectangle line))
      (:thousandth
       (let ((start (- place 1/2000)) (end (+ place 1/2000)))
         (if (eq direction :horizontal)
             (make-rectangle* 10 start 90 end)
             (make-rectangle* start 10 end 90)))))))

(defproperty repaint.thin-requests-are-painted
    ((request (gen-member '(:pane :line) '(:pane :bounds) '(:pane :thousandth)
                          '(:parent :line) '(:parent :thousandth)))
     (direction (gen-member :horizontal :vertical))
     (place (gen-integer-in 5 90)) (small-units (gen-boolean)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "Only what rounding leaves of a wider request may be left out."
  (classify request)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (destructuring-bind (target kind) request
       (let* ((pane (growth-session-pane session))
              (window (growth-session-window session))
              (image (robust-window-image window))
              (scale (if small-units 1/1000 1))
              (region (transform-region (make-scaling-transformation (/ scale) (/ scale))
                                        (thin-region kind direction (+ place 1/2)))))
         (setf (sheet-transformation pane)
               (compose-transformations (make-translation-transformation 20 20)
                                        (make-scaling-transformation scale scale))
               (sheet-region pane)
               (make-rectangle* 0 0 (/ 100 scale) (/ 100 scale)))
         (robust-fill-image image 0 0 (image-width image) (image-height image))
         (holds (robust-differences
                 window
                 (lambda ()
                   (if (eq target :pane)
                       (dispatch-repaint pane region)
                       (dispatch-repaint (growth-session-board session)
                                         (transform-region (sheet-transformation pane)
                                                           region)))))))))))

(define-regression repaint.thin-requests-are-painted.horizontal-line
  repaint.thin-requests-are-painted (:parent :line) :horizontal 20 nil)

(define-regression repaint.thin-requests-are-painted.vertical-line
  repaint.thin-requests-are-painted (:parent :line) :vertical 20 nil)

(define-regression repaint.thin-requests-are-painted.small-units
  repaint.thin-requests-are-painted (:parent :line) :horizontal 20 t)

(define-regression repaint.thin-requests-are-painted.no-height
  repaint.thin-requests-are-painted (:pane :bounds) :horizontal 20 nil)

(define-regression repaint.thin-requests-are-painted.no-width-in-small-units
  repaint.thin-requests-are-painted (:pane :bounds) :vertical 20 t)

(define-regression repaint.thin-requests-are-painted.thousandth
  repaint.thin-requests-are-painted (:parent :thousandth) :vertical 20 t)

(define-regression repaint.thin-requests-are-painted.pin-1
  repaint.thin-requests-are-painted (:parent :thousandth) :horizontal 5 t)

(define-planted-defect repaint.thin-requests-are-left-out
    (:suite :mcclim.properties.repaint :function climi::left-over-p)
  (lambda (sheet shown visible region)
    (declare (ignore visible region))
    (call-original sheet shown +everywhere+ +everywhere+)))

(defvar *repainted-sheets*)

(defclass repaint-noting-pane (growth-pane) ())

(defmethod handle-repaint :before ((pane repaint-noting-pane) region)
  (declare (ignore region))
  (when (boundp '*repainted-sheets*)
    (push pane *repainted-sheets*)))

(defproperty repaint.neighbour-of-a-rounded-edge-stays
    ((place (gen-integer-in 0 240)) (size (gen-integer-in 3 240))
     (direction (gen-member :vertical :horizontal)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A pane that is repainted leaves the one before it alone. Both have edges at thirds, in floats."
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let* ((frame (growth-session-frame session))
            (start (/ (float place 1.0) 3))
            (length (/ (float size 1.0) 3))
            (end (/ (float (+ place size) 1.0) 3)))
       (flet ((adopt (start length)
                (let ((pane (with-look-and-feel-realization ((frame-manager frame) frame)
                              (make-pane 'repaint-noting-pane))))
                  (sheet-adopt-child (growth-session-board session) pane)
                  (if (eq direction :vertical)
                      (move-and-resize-sheet pane 80 start 30 length)
                      (move-and-resize-sheet pane start 80 length 30))
                  pane)))
         (let ((first (adopt start length))
               (second (adopt end 30.0))
               (*repainted-sheets* '()))
           (dispatch-repaint second +everywhere+)
           (holds (member second *repainted-sheets*))
           (holds (not (member first *repainted-sheets*)))))))))

(define-regression repaint.neighbour-of-a-rounded-edge-stays.below
  repaint.neighbour-of-a-rounded-edge-stays 184 193 :vertical)

(define-regression repaint.neighbour-of-a-rounded-edge-stays.beside
  repaint.neighbour-of-a-rounded-edge-stays 188 6 :horizontal)

(define-planted-defect repaint.neighbour-of-a-rounded-edge-is-repainted
    (:suite :mcclim.properties.repaint :function climi::left-over-p)
  (constantly nil))

(define-planted-defect repaint.dashes-start-at-the-mirrored-corner
    (:suite :mcclim.properties.repaint :function mcclim-render::rectangle-path)
  (lambda (transformation x1 y1 x2 y2)
    (declare (ignore transformation))
    (call-original +identity-transformation+ x1 y1 x2 y2)))

(define-regression repaint.transformed-sheet-equals-transformed-medium.mirrored-arc
  repaint.transformed-sheet-equals-transformed-medium
  :flip ((:draw-ellipse (:ellipse 0 0 1 0 0 4 0.0d0 1.1780972450961724d0) nil (:rgb 0 0 0)
                        (:line-style 1 :butt :miter 0)))
  nil)

(define-regression repaint.transformed-sheet-equals-transformed-medium.mirrored-ellipse
  repaint.transformed-sheet-equals-transformed-medium
  :flip ((:draw-ellipse (:ellipse 30 30 20 0 5 12 nil nil) nil (:rgb 0 0 0)
                        (:line-style 1 :butt :miter 5)))
  nil)

(define-regression repaint.transformed-sheet-equals-transformed-medium.turned-ellipse
  repaint.transformed-sheet-equals-transformed-medium
  :rotation ((:draw-ellipse (:ellipse 30 30 20 0 5 12 nil nil) nil (:rgb 0 0 0)
                            (:line-style 1 :butt :miter 5)))
  nil)

(define-planted-defect repaint.dashes-follow-the-mirrored-arc
    (:suite :mcclim.properties.repaint :function mcclim-render::arc-path)
  (lambda (transformation &rest arguments)
    (declare (ignore transformation))
    (apply #'call-original +identity-transformation+ arguments)))

;;; A pixel shows a shape that covers it in part if its center is in the clipping region, also
;;; if the shape itself is outside of that region.

(define-regression repaint.transformed-sheet-equals-transformed-medium.clip-at-a-common-edge
  repaint.transformed-sheet-equals-transformed-medium
  :rotation ((:draw-rectangle (:rect 0 0 40 1) t (:rgb 0 0 0) (:line-style 1 :butt :miter nil)))
  (:rect 40 0 1 1))

(define-regression repaint.transformed-sheet-equals-transformed-medium.clip-at-a-higher-edge
  repaint.transformed-sheet-equals-transformed-medium
  :rotation ((:draw-rectangle (:rect 0 0 15 2) t (:rgb 0 0 0) (:line-style 1 :butt :miter nil)))
  (:rect 15 0 1 2))

(define-regression repaint.transformed-sheet-equals-transformed-medium.clip-at-the-edge-of-a-line
  repaint.transformed-sheet-equals-transformed-medium
  :rotation ((:draw-line (:line 0 54 10 54) (:rgb 0 0 0) (:line-style 4 :square :miter nil)))
  (:rect 0 56 2 1))

(define-regression repaint.transformed-sheet-equals-transformed-medium.clip-half-a-unit-away
  repaint.transformed-sheet-equals-transformed-medium
  :rotation ((:draw-rectangle (:rect 0 0 31 39) nil (:rgb 0 0 0) (:line-style 5 :butt :miter nil)))
  (:rect 0 42 3 2))

(define-regression repaint.transformed-sheet-equals-transformed-medium.clip-between-two-pixels
  repaint.transformed-sheet-equals-transformed-medium
  :fraction ((:draw-polygon (:polygon (66 26) (18 42) (-6 42) (50 -7)) t (:rgb 1/2 1/2 1/2)
                            (:line-style 5 :butt :miter 3)))
  (:rect -4 42 66 18))

(defproperty repaint.shape-beside-its-clip-keeps-its-shade
    ((kind (gen-member :fraction :scaling :flip :rotation))
     (shape (gen-member :draw-rectangle :draw-polygon))
     (side (gen-member :left :right :above :below))
     (place (tuple (gen-integer-in 20 40) (gen-integer-in 20 40)))
     (size (tuple (gen-integer-in 1 15) (gen-integer-in 1 15))))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify kind)
  (destructuring-bind ((x y) (width height)) (list place size)
    (holds (null (growth-operations-differences
                  kind
                  (list (list shape
                              (if (eq shape :draw-rectangle)
                                  (list :rect x y width height)
                                  (list :polygon (list x y) (list (+ x width) y)
                                        (list (+ x width) (+ y height)) (list x (+ y height))))
                              t '(:rgb 0 0 0) '(:line-style 1 :butt :miter nil)))
                  (ecase side
                    (:left (list :rect (- x 5) y 5 height))
                    (:right (list :rect (+ x width) y 5 height))
                    (:above (list :rect x (- y 5) width 5))
                    (:below (list :rect x (+ y height) width 5))))))))

(define-regression repaint.shape-beside-its-clip-keeps-its-shade.turned
  repaint.shape-beside-its-clip-keeps-its-shade :rotation :draw-rectangle :right (20 20) (15 2))

(define-regression repaint.shape-beside-its-clip-keeps-its-shade.moved
  repaint.shape-beside-its-clip-keeps-its-shade :fraction :draw-polygon :below (20 20) (15 2))

(define-regression repaint.shape-beside-its-clip-keeps-its-shade.left
  repaint.shape-beside-its-clip-keeps-its-shade :fraction :draw-polygon :left (20 20) (1 1))

(defproperty repaint.shape-beside-its-clip-has-no-extent-on-whole-pixels
    ((kind (gen-member :move :flip :left)) (side (gen-member :left :right :above :below))
     (size (tuple (gen-integer-in 1 30) (gen-integer-in 1 30))))
    (:suite :mcclim.properties.repaint)
  (classify kind)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (growth-session-pane session)))
       (setf (sheet-transformation pane) (growth-transformation kind))
       (destructuring-bind (width height) size
         (let ((record (with-new-output-record (pane)
                         (with-drawing-options
                             (pane :clipping-region
                                   (ecase side
                                     (:left (make-rectangle* 0 10 10 20))
                                     (:right (make-rectangle* (+ 10 width) 10 80 20))
                                     (:above (make-rectangle* 10 0 20 10))
                                     (:below (make-rectangle* 10 (+ 10 height) 20 80))))
                           (draw-rectangle* pane 10 10 (+ 10 width) (+ 10 height))))))
           (holds (climi::null-bounding-rectangle-p record))))))))

(define-regression repaint.shape-beside-its-clip-has-no-extent-on-whole-pixels.pin-1
  repaint.shape-beside-its-clip-has-no-extent-on-whole-pixels :flip :left (5 5))

;;; An edge of a clipping region on the center of a pixel goes to the next pixel. What a pane shows
;;; at such an edge is the same when it is drawn first and when its record is replayed. The
;;; bounds of a filled shape are whole units, so only a line can be recorded beside its clip.

(defun growth-draw-at-half (stream shape x y width height clip)
  "Draw SHAPE, which fills the rectangle at X and Y. All numbers count half units."
  (let ((x1 (/ x 2)) (y1 (/ y 2)) (x2 (/ (+ x width) 2)) (y2 (/ (+ y height) 2)))
    (with-drawing-options (stream :clipping-region clip :ink +black+)
      (ecase shape
        (:rectangle (draw-rectangle* stream x1 y1 x2 y2))
        (:polygon (draw-polygon* stream (list x1 y1 x2 y1 x2 y2 x1 y2)))
        (:row (let ((y (/ (+ y1 y2) 2)))
                (draw-line* stream x1 y x2 y :line-thickness (- y2 y1))))
        (:column (let ((x (/ (+ x1 x2) 2)))
                   (draw-line* stream x y1 x y2 :line-thickness (- x2 x1))))))))

(defun growth-half-pixels (draw)
  "The pixels of a window after DRAW was called with its pane, and those after a repaint."
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (growth-session-pane session)) (window (growth-session-window session)))
       (funcall draw pane)
       (force-output pane)
       (let ((drawn (robust-window-pixels window)))
         (robust-repaint-differences window)
         (values drawn (robust-window-pixels window)
                 (sheet-native-transformation pane)))))))

(defproperty repaint.clip-edge-on-a-center-is-replayed
    ((shape (gen-member :rectangle :polygon :row :column))
     (place (tuple (gen-integer-in 20 50) (gen-integer-in 20 50)))
     (size (tuple (gen-integer-in 2 20) (gen-integer-in 2 20)))
     (side (gen-member :left :right :above :below)) (overlap (gen-integer-in 0 3)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify (if (zerop overlap) :beside :across))
  (destructuring-bind ((x y) (width height)) (list place size)
    (let* ((clip (multiple-value-bind (x1 y1 x2 y2)
                     (ecase side
                       (:left (values 0 0 (+ x overlap) 100))
                       (:right (values (- (+ x width) overlap) 0 120 100))
                       (:above (values 0 0 120 (+ y overlap)))
                       (:below (values 0 (- (+ y height) overlap) 120 100)))
                   (make-rectangle* (/ x1 2) (/ y1 2) (/ x2 2) (/ y2 2))))
           (blank (growth-half-pixels (constantly nil)))
           (open (growth-half-pixels
                  (lambda (pane)
                    (growth-draw-at-half pane shape x y width height +everywhere+)))))
      (multiple-value-bind (drawn repainted native)
          (growth-half-pixels
           (lambda (pane) (growth-draw-at-half pane shape x y width height clip)))
        (with-bounding-rectangle* (x1 y1 x2 y2) (transform-region native clip)
          (dotimes (row (array-dimension drawn 0))
            (dotimes (column (array-dimension drawn 1))
              (let ((wanted (aref (if (and (< x1 (+ column 1/2)) (<= (+ column 1/2) x2)
                                           (< y1 (+ row 1/2)) (<= (+ row 1/2) y2))
                                      open
                                      blank)
                                  row column)))
                (holds (= wanted (aref drawn row column)) "drawn at ~D ~D" column row)
                (holds (= wanted (aref repainted row column)) "replayed at ~D ~D"
                       column row)))))))))

(define-regression repaint.clip-edge-on-a-center-is-replayed.above-a-line
  repaint.clip-edge-on-a-center-is-replayed :row (20 21) (20 4) :above 0)

(define-regression repaint.clip-edge-on-a-center-is-replayed.left-of-a-line
  repaint.clip-edge-on-a-center-is-replayed :column (21 20) (4 20) :left 0)

(define-regression repaint.clip-edge-on-a-center-is-replayed.below-a-line
  repaint.clip-edge-on-a-center-is-replayed :row (20 21) (20 4) :below 0)

(define-regression repaint.clip-edge-on-a-center-is-replayed.across
  repaint.clip-edge-on-a-center-is-replayed :rectangle (20 20) (11 11) :below 2)

(define-regression repaint.clip-edge-on-a-center-is-replayed.ink-below-the-bounds
  repaint.clip-edge-on-a-center-is-replayed :row (20 20) (20 2) :below 0)

(define-regression repaint.clip-edge-on-a-center-is-replayed.ink-right-of-the-bounds
  repaint.clip-edge-on-a-center-is-replayed :column (20 20) (2 20) :right 0)

(define-regression repaint.clip-edge-on-a-center-is-replayed.thick-ink-below-the-bounds
  repaint.clip-edge-on-a-center-is-replayed :row (20 20) (20 6) :below 0)

(define-planted-defect repaint.clips-of-records-round-down
    (:suite :mcclim.properties.repaint :function climi::shows-pixels-of-p)
  (lambda (clip shape native &optional strokes-p)
    (let ((step (make-translation-transformation -1/1024 -1/1024)))
      (call-original (transform-region step clip) shape native strokes-p))))

(define-planted-defect repaint.lines-keep-to-their-bounds
    (:suite :mcclim.properties.repaint :function climi::strokes-p)
  (constantly nil))

(define-planted-defect repaint.records-beside-their-clip-are-empty
    (:suite :mcclim.properties.repaint :function climi::shade-in-clip)
  (constantly +nowhere+))

(define-planted-defect repaint.records-beside-their-clip-have-an-extent
    (:suite :mcclim.properties.repaint :function climi::shows-pixels-of-p)
  (constantly t))

;;; The ink of a stroke at a half can lie a pixel outside of the bounds of its record

(defun growth-draw-stroke (pane stroke)
  "Draw STROKE as a record of its own. It has a kind, a place in quarters of a unit, a length
and a thickness."
  (destructuring-bind (kind quarters-x quarters-y length thickness) stroke
    (let ((x (/ quarters-x 4)) (y (/ quarters-y 4)))
      (with-new-output-record (pane)
        (with-drawing-options (pane :line-thickness thickness)
          (ecase kind
            (:row (draw-line* pane x y (+ x length) y))
            (:column (draw-line* pane x y x (+ y length)))
            (:outline (draw-rectangle* pane x y (+ x length) (+ y length) :filled nil))))))))

(defproperty repaint.strokes-leave-no-trace
    ((strokes (list (tuple (gen-member :row :column :outline)
                           (gen-integer-in 20 160)
                           (gen-integer-in 20 120)
                           (gen-integer-in 3 14) (gen-integer-in 1 4))
                    :min-length 1 :max-length 5))
     (beside (tuple (gen-integer-in -2 2) (gen-integer-in -2 2)))
     (order (gen-member :neighbour-first :strokes-first)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "Strokes stay whole when a square beside them comes and goes, and are gone when erased."
  (classify order)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let* ((pane (growth-session-pane session))
            (records (loop for stroke in strokes
                           collect (growth-draw-stroke pane stroke)))
            (square (destructuring-bind (kind x y length thickness) (first strokes)
                      (declare (ignore kind length thickness))
                      (let ((left (+ (floor x 4) (first beside)))
                            (top (+ (floor y 4) (second beside))))
                        (with-new-output-record (pane)
                          (draw-rectangle* pane left top (+ left 6) (+ top 6) :ink +red+))))))
       (flet ((check ()
                (finish-output pane)
                (growth-check session)))
         (check)
         (dolist (record (if (eq order :neighbour-first)
                             (list* square records)
                             (append records (list square))))
           (erase-output-record record pane)
           (check)))))))

(define-regression repaint.strokes-leave-no-trace.row
  repaint.strokes-leave-no-trace ((:row 40 58 12 1)) (0 1) :neighbour-first)

(define-regression repaint.strokes-leave-no-trace.column
  repaint.strokes-leave-no-trace ((:column 58 40 12 1)) (1 0) :neighbour-first)

(define-regression repaint.strokes-leave-no-trace.outline
  repaint.strokes-leave-no-trace ((:outline 42 42 8 3)) (-1 -1) :strokes-first)

(define-planted-defect repaint.repaints-keep-to-the-extents
    (:suite :mcclim.properties.repaint :function climi::region-of-whole-pixels)
  (lambda (sheet region)
    (declare (ignore sheet))
    (if (typep region '(or climi::everywhere-region climi::nowhere-region))
        region
        (with-bounding-rectangle* (x1 y1 x2 y2) region
          (make-rectangle* (floor x1) (floor y1) (ceiling x2) (ceiling y2))))))

(defun draw-beside-its-clip (stream)
  "A line that ends at 25.25. The bounds of a filled shape would be rounded to whole units."
  (with-new-output-record (stream)
    (with-drawing-options (stream :clipping-region (make-rectangle* 10 25.25 40 40))
      (draw-line* stream 10 24.75 40 24.75))))

(defproperty repaint.documents-have-no-shade-beside-a-clip
    ((type (gen-member :pdf :ps :svg)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify type)
  (uiop:with-temporary-file (:pathname file :type (string-downcase type))
    (with-output-to-drawing-stream (stream type file)
      (holds (climi::null-bounding-rectangle-p (draw-beside-its-clip stream)))
      (draw-point* stream 5 5))))

(define-regression repaint.documents-have-no-shade-beside-a-clip.pdf
  repaint.documents-have-no-shade-beside-a-clip :pdf)

(define-regression repaint.documents-have-no-shade-beside-a-clip.ps
  repaint.documents-have-no-shade-beside-a-clip :ps)

(define-regression repaint.documents-have-no-shade-beside-a-clip.svg
  repaint.documents-have-no-shade-beside-a-clip :svg)

(define-planted-defect repaint.documents-have-pixels
    (:suite :mcclim.properties.repaint
     :method (climi::pixel-transformation (climb:output-copying-stream-mixin)))
  (lambda (stream)
    (sheet-native-transformation stream)))

(defproperty repaint.sheet-scaled-to-nothing-records-clips
    ((x-scale (gen-member 0 1)))
    (:suite :mcclim.properties.repaint)
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (growth-session-pane session)))
       (setf (sheet-enabled-p pane) nil
             (sheet-transformation pane) (make-scaling-transformation x-scale 0))
       (holds (climi::null-bounding-rectangle-p
               (with-output-to-output-record (pane)
                 (draw-beside-its-clip pane))))))))

(define-regression repaint.sheet-scaled-to-nothing-records-clips.pin-1
  repaint.sheet-scaled-to-nothing-records-clips 0)

(define-planted-defect repaint.singular-transformations-are-inverted
    (:suite :mcclim.properties.repaint :method (climi::pixel-transformation (t)))
  (lambda (sheet)
    (sheet-native-transformation sheet)))

(defproperty repaint.pieces-on-a-rotated-sheet-become-one
    ((pieces (list (tuple (gen-integer-in 0 60) (gen-integer-in 0 60)
                          (gen-integer-in 1 9) (gen-integer-in 1 9))
                   :min-length 1 :max-length 6)))
    (:suite :mcclim.properties.repaint)
  "To unite many slanted rectangles takes longer than to paint what is between them."
  (growth-call-with-pane
   :plain
   (lambda (session)
     (let ((pane (growth-session-pane session)))
       (setf (sheet-transformation pane) (growth-transformation :rotation))
       (let* ((rectangles (loop for (x y width height) in pieces
                                collect (make-rectangle* x y (+ x width) (+ y height))))
              (grown (climi::region-of-whole-pixels pane (reduce #'region-union rectangles))))
         (holds (typep grown 'polygon))
         (holds (= 4 (length (polygon-points grown))))
         (dolist (rectangle rectangles)
           (with-bounding-rectangle* (x1 y1 x2 y2) rectangle
             (loop for (x y) in (list (list x1 y1) (list x2 y1) (list x2 y2) (list x1 y2))
                   do (holds (region-contains-position-p grown x y))))))))))

(define-regression repaint.pieces-on-a-rotated-sheet-become-one.pin-1
  repaint.pieces-on-a-rotated-sheet-become-one ((0 0 5 5) (40 10 5 5) (10 50 5 5)))

(define-planted-defect repaint.slanted-pieces-are-united-one-by-one
    (:suite :mcclim.properties.repaint :function climi::region-of-whole-pixels)
  (lambda (sheet region)
    (reduce #'region-union
            (mapcar (lambda (part) (call-original sheet part)) (region-set-regions region)))))

;;; Whether a program paints a pane itself is kept until a method or a class changes

(defclass own-painting-mixin () ())

(defmethod handle-repaint ((pane own-painting-mixin) region)
  (declare (ignore region))
  (call-next-method))

(defclass asked-pane (climi::clim-stream-pane) ())

(defvar *asked-pane* nil)

(defparameter *asked-methods*
  '((handle-repaint (asked-pane) ())
    (handle-repaint (asked-pane) (:after))
    (handle-repaint ((eql *asked-pane*)) ())
    (repaint-sheet (asked-pane) (:before))
    (repaint-sheet ((eql *asked-pane*)) (:around))
    (handle-repaint (climi::clim-stream-pane) (:after))))

(defun asked-method (number)
  "The generic function of a method of *ASKED-METHODS*, and the method if it is defined."
  (destructuring-bind (name (specializer) qualifiers) (nth number *asked-methods*)
    (let ((function (fdefinition name)))
      (values function
              (find-method function qualifiers
                           (list (if (consp specializer)
                                     (c2mop:intern-eql-specializer *asked-pane*)
                                     (find-class specializer))
                                 (find-class t))
                           nil)))))

(defun remove-asked-method (number)
  (multiple-value-bind (function method) (asked-method number)
    (when method
      (remove-method function method))))

(defun evaluate-quietly (form)
  (let ((sb-ext:*evaluator-mode* :interpret))
    (handler-bind ((warning #'muffle-warning))
      (eval form))))

(defun perform-asked-step (kind number)
  (ecase kind
    (:define
     (destructuring-bind (name (specializer) qualifiers) (nth number *asked-methods*)
       (evaluate-quietly
        `(defmethod ,name ,@qualifiers ((pane ,specializer) region)
           (declare (ignorable region))
           ,(if (member (first qualifiers) '(:before :after)) nil '(call-next-method))))))
    (:remove (remove-asked-method number))
    (:class
     (evaluate-quietly
      `(defclass asked-pane ,(if (evenp number)
                                 '(climi::clim-stream-pane)
                                 '(own-painting-mixin climi::clim-stream-pane))
         ())))))

(defun asked-lists ()
  (list (c2mop:generic-function-methods #'handle-repaint)
        (c2mop:generic-function-methods #'repaint-sheet)
        (c2mop:class-precedence-list (find-class 'asked-pane))))

(defproperty repaint.kept-answer-about-painting-is-the-fresh-one
    ((steps (list (frequency (4 (tuple :define (gen-integer-in 0 5)))
                             (2 (tuple :remove (gen-integer-in 0 5)))
                             (1 (tuple :class (gen-integer-in 0 1))))
                  :min-length 1 :max-length 10)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A program defines, defines again and removes methods for a class or for one pane, and defines
the class again. SBCL never changes a list of methods or classes that somebody holds."
  (let ((*asked-pane* (make-instance 'asked-pane)))
    (unwind-protect
         (loop for (kind number) in steps
               for lists = (asked-lists)
               for copies = (mapcar #'copy-list lists)
               do (climi::painted-by-stream-methods-p *asked-pane*)
                  (perform-asked-step kind number)
                  (classify kind)
                  (loop for old in lists
                        for copy in copies
                        do (holds (equal old copy) "a list of ~D was changed" (length old)))
                  (let ((fresh (and (climi::drawn-by-stream-methods-p *asked-pane*
                                                                      #'handle-repaint)
                                    (climi::drawn-by-stream-methods-p *asked-pane*
                                                                      #'repaint-sheet))))
                    (classify (if fresh :painted-by-us :painted-by-the-program))
                    (holds (eq fresh (climi::painted-by-stream-methods-p *asked-pane*)))))
      (dotimes (number (length *asked-methods*))
        (remove-asked-method number))
      (perform-asked-step :class 0))))

(define-regression repaint.kept-answer-about-painting-is-the-fresh-one.class-and-pane
  repaint.kept-answer-about-painting-is-the-fresh-one
  ((:define 0) (:define 0) (:remove 0) (:define 2) (:remove 2) (:define 4) (:remove 4)))

(define-regression repaint.kept-answer-about-painting-is-the-fresh-one.other-superclass
  repaint.kept-answer-about-painting-is-the-fresh-one ((:class 1) (:class 0) (:class 1)))

(define-planted-defect repaint.the-first-answer-about-painting-is-kept
    (:suite :mcclim.properties.repaint :function climi::painted-by-stream-methods-p)
  (lambda (pane)
    (let ((kept (slot-value pane 'climi::kept-painting)))
      (if kept (first kept) (call-original pane)))))
