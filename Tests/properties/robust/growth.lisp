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

(define-regression repaint.grown-pane-equals-repaint.late-exposure
  repaint.grown-pane-equals-repaint
  :plain ((:lines 40) (:scroll -100) (:late-expose 50 40 30)))

(define-regression repaint.scrolling-moves-pixels.pin-1
  repaint.scrolling-moves-pixels (30 -7))

(define-planted-defect repaint.old-exposures-are-trusted
    (:suite :mcclim.properties.repaint
     :method (climi::window-event-region (window-repaint-event)))
  (lambda (event)
    (untransform-region (sheet-native-transformation (event-sheet event))
                        (climi::window-event-native-region event))))

(define-planted-defect repaint.scrolling-leaves-the-gap
    (:suite :mcclim.properties.repaint :function climi::move-pixels)
  (lambda (sheet parent old new repaints)
    (and (call-original sheet parent old new repaints) +nowhere+)))

(define-planted-defect repaint.growth-ignores-own-drawing
    (:suite :mcclim.properties.repaint :function climi::drawn-by-stream-methods-p)
  (constantly t))

(define-planted-defect repaint.growth-is-not-repainted
    (:suite :mcclim.properties.repaint :function climi::sheet-growth)
  (lambda (sheet old new)
    (and (call-original sheet old new) +nowhere+)))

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
