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

(defvar *growth-writes-scaled-text* nil
  "Whether to write into a pane that is scaled.")

(defun growth-partial-repaint-p (session)
  "Whether repainting a part of the pane is right. Text is not scaled with its record."
  (translation-transformation-p (sheet-transformation (growth-session-pane session))))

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
         (when (or *growth-writes-scaled-text* (growth-partial-repaint-p session))
           (format pane "line ~D~%" (incf (growth-session-lines session)))
           (force-output pane)))
        (:lines
         (dotimes (index (first arguments))
           (format scrolled "line ~D of the scrolled pane~%"
                   (incf (growth-session-lines session))))
         (force-output scrolled))
        (:expose
         (destructuring-bind (x y width height)
             (if (growth-partial-repaint-p session) arguments '(0 0 300 200))
           (let* ((window (growth-session-window session))
                  (sheet (sheets-window-sheet window)))
             (robust-fill-image (robust-window-image window) x y (+ x width) (+ y height))
             (handle-event sheet
                           (make-instance 'window-repaint-event
                                          :sheet sheet
                                          :region (make-rectangle* x y (+ x width)
                                                                   (+ y height)))))))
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

(define-generator gen-growth-operation () (constantly t)
  (frequency
   (8 (tuple :grow (gen-growth-amount) (gen-growth-amount)
             (gen-growth-amount) (gen-growth-amount)))
   (2 (tuple :resize (gen-integer-in 1 220) (gen-integer-in 1 220)))
   (2 (tuple :transform (gen-member :move :fraction :left :scaling :flip)))
   (2 (tuple :write))
   (2 (tuple :lines (gen-integer-in 1 12)))
   (1 (tuple :expose (gen-integer-in 0 250) (gen-integer-in 0 180)
             (gen-integer-in 1 150) (gen-integer-in 1 150)))
   (1 (tuple :toggle))
   (1 (tuple :adopt (gen-integer-in 1 60) (gen-integer-in 0 60)))
   (1 (tuple :child))))

(defun growth-check (session)
  (let ((window (growth-session-window session)))
    (robust-check-differences window (robust-repaint-differences window))))

(defun growth-run (kind operations)
  "Perform OPERATIONS on a pane of KIND. The window always equals a full repaint."
  (classify kind)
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
                (growth-draw pane))
              (move-and-resize-sheet pane 10 10 60 50)
              (robust-repaint-differences (growth-session-window session))
              (dolist (operation operations)
                (growth-perform session operation)
                (growth-check session)))
         (disown-frame manager frame))))))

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
     (operation (gen-member '(:child) '(:toggle))))
    (:suite :mcclim.properties.repaint :cost :heavy
     :known-failure "a change in a rotated pane leaves wrong pixels")
  (growth-run kind (list '(:transform :rotation) operation)))

(defproperty repaint.text-in-a-scaled-pane-equals-repaint
    ((kind (gen-member :plain :bordered :cornered)) (transformation (gen-member :scaling :flip))
     (lines (gen-integer-in 1 4)))
    (:suite :mcclim.properties.repaint :cost :heavy
     :known-failure "text that is written into a scaled pane leaves wrong pixels")
  (let ((*growth-writes-scaled-text* t))
    (growth-run kind `((:write) (:transform ,transformation)
                       ,@(make-list lines :initial-element '(:write))))))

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

(define-regression repaint.changed-rotated-pane-equals-repaint.child
  repaint.changed-rotated-pane-equals-repaint :plain (:child))

(define-regression repaint.changed-rotated-pane-equals-repaint.hidden
  repaint.changed-rotated-pane-equals-repaint :plain (:toggle))
