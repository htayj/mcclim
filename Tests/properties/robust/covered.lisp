(cl:in-package #:clim-properties)

;;; A sheet paints its background only where no child paints its own

(defvar *covered-drawings* nil "The sheets that drew their background.")

(defclass covered-board (climi::bboard-pane) ())
(defclass covered-pane (climi::bboard-pane) ())
(defclass covered-drawing-pane (covered-pane) ())
(defclass covered-decorated-pane (covered-pane) ())
(defclass covered-bare-pane (covered-pane) ())
(defclass covered-late-pane (covered-pane) ())
(defclass covered-absent-pane (covered-pane) ())
(defclass covered-never-pane (climi::never-repaint-background-mixin covered-pane) ())

(defmethod handle-repaint ((pane covered-drawing-pane) region)
  (declare (ignore region))
  (draw-circle* pane 20 20 12 :ink +red+))

(defmethod handle-repaint :after ((pane covered-decorated-pane) region)
  (declare (ignore region))
  (draw-line* pane 0 0 30 30 :ink +blue+))

(defmethod handle-repaint :around ((pane covered-bare-pane) region)
  (declare (ignore region))
  (draw-rectangle* pane 5 5 15 15 :ink +red+))

(defmethod handle-repaint :before ((pane covered-late-pane) region)
  (declare (ignore region))
  (throw 'covered-late nil))

(defmethod repaint-sheet :around ((pane covered-late-pane) region)
  (declare (ignore region))
  (catch 'covered-late (call-next-method)))

(defmethod repaint-sheet ((pane covered-absent-pane) region)
  (declare (ignore region)))

(defparameter *covered-kinds*
  '((:plain covered-pane t) (:drawing covered-drawing-pane t) (:decorated covered-decorated-pane t)
    (:bare covered-bare-pane nil) (:late covered-late-pane nil) (:absent covered-absent-pane nil)
    (:never covered-never-pane nil))
  "For each kind of pane its class, and whether it paints all of its region.")

(macrolet ((define-notes (&rest operators)
             `(progn
                ,@(loop for (operator . arguments) in operators
                        collect `(defmethod ,operator :before
                                     ((medium mcclim-raster-image::raster-image-medium) ,@arguments)
                                   (declare (ignore ,@arguments))
                                   (when (typep (medium-sheet medium) 'covered-board)
                                     (pushnew (medium-sheet medium) *covered-drawings*)))))))
  (define-notes (medium-draw-rectangle* x1 y1 x2 y2 filled)
    (medium-draw-rectangles* position-seq filled)
    (climi::medium-draw-areas* areas)))

(define-application-frame covered-frame ()
  ()
  (:menu-bar nil)
  (:panes (board (make-pane 'covered-board :background +light-blue+)))
  (:layouts (default (vertically (:width 160 :height 120) board))))

(defun covered-call-with-panes (kind depth function)
  "Call FUNCTION with a pane of KIND, the boards around it from the inside, and the window."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'covered-frame :frame-manager manager))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (let* ((boards (list (find-pane-named frame 'board)))
                   (window (sheet-mirror (frame-top-level-sheet frame))))
              (flet ((add (class ink)
                       (let ((pane (with-look-and-feel-realization (manager frame)
                                     (make-pane class :background ink)))
                             (parent (first boards)))
                         (sheet-adopt-child parent pane)
                         (with-bounding-rectangle* (:width width :height height)
                             (sheet-region parent)
                           (move-and-resize-sheet pane 0 0 width height))
                         pane)))
                (loop for index from 1 below depth
                      do (push (add 'covered-board (if (oddp index) +pink+ +khaki+)) boards))
                (funcall function (add (second (assoc kind *covered-kinds*)) +white+)
                         boards window)))
         (disown-frame manager frame))))))

(defun covered-perform (pane window operation)
  (destructuring-bind (operator . arguments) operation
    (classify operator)
    (ecase operator
      (:place (apply #'move-and-resize-sheet pane arguments))
      (:transform (setf (sheet-transformation pane) (growth-transformation (first arguments))))
      (:toggle (setf (sheet-enabled-p pane) (not (sheet-enabled-p pane))))
      (:background (setf (climi::pane-background pane) (first arguments)))
      (:sibling
       (let ((sibling (with-look-and-feel-realization ((frame-manager (pane-frame pane))
                                                       (pane-frame pane))
                        (make-pane 'covered-drawing-pane :background +green+))))
         (sheet-adopt-child (sheet-parent pane) sibling)
         (apply #'move-and-resize-sheet sibling arguments)))
      (:expose
       (destructuring-bind (x y width height) arguments
         (let ((sheet (sheets-window-sheet window)))
           (robust-fill-image (robust-window-image window) x y (+ x width) (+ y height))
           (handle-event sheet (make-instance 'window-repaint-event
                                              :sheet sheet
                                              :region (make-rectangle* x y (+ x width)
                                                                       (+ y height))))))))))

(define-generator gen-covered-place () #'realp
  (gen-member 0 0 3 10.5 40 -7.25 80))

(define-generator gen-covered-size () #'realp
  (gen-member 1 17 40.5 100 160 0.75))

(define-generator gen-covered-operation () #'consp
  (frequency
   (5 (tuple :place (gen-covered-place) (gen-covered-place)
             (gen-covered-size) (gen-covered-size)))
   (2 (tuple :transform (gen-member :move :fraction :left :scaling :flip :rotation)))
   (2 (tuple :toggle))
   (1 (tuple :background (gen-member +yellow+ +transparent-ink+ (make-opacity 1/2))))
   (2 (tuple :sibling (gen-covered-place) (gen-covered-place)
             (gen-covered-size) (gen-covered-size)))
   (1 (tuple :expose (gen-integer-in 0 100) (gen-integer-in 0 80)
             (gen-integer-in 1 60) (gen-integer-in 1 60)))))

(defproperty repaint.covered-panes-equal-repaint
    ((kind (apply #'gen-member (mapcar #'first *covered-kinds*)))
     (depth (gen-integer-in 1 3))
     (operations (list (gen-covered-operation) :max-length 8)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify kind)
  (covered-call-with-panes
   kind depth
   (lambda (pane boards window)
     (declare (ignore boards))
     (robust-check-differences window (robust-repaint-differences window))
     (dolist (operation operations)
       (covered-perform pane window operation)
       (robust-check-differences window (robust-repaint-differences window))))))

(defproperty repaint.covered-panes-paint-no-background
    ((kind (apply #'gen-member (mapcar #'first *covered-kinds*)))
     (depth (gen-integer-in 1 4)) (gap (gen-member 0 0 1/100000 5)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify kind)
  (covered-call-with-panes
   kind depth
   (lambda (pane boards window)
     (with-bounding-rectangle* (:width width :height height) (sheet-region pane)
       (move-and-resize-sheet pane 0 0 (- width gap) height))
     (let ((*covered-drawings* '()))
       (robust-repaint-differences window)
       (let ((wanted (if (and (< gap 1/1000) (third (assoc kind *covered-kinds*)))
                         '()
                         (list (first boards)))))
         (holds (equal *covered-drawings* wanted)
                "of ~D boards around a pane of kind ~S with a gap of ~D, ~D paint" depth
                kind gap (length *covered-drawings*)))))))

(define-regression repaint.covered-panes-paint-no-background.drawing
    repaint.covered-panes-paint-no-background
  :drawing 4 0)

(define-regression repaint.covered-panes-paint-no-background.gap
    repaint.covered-panes-paint-no-background
  :plain 4 5)

(define-regression repaint.covered-panes-paint-no-background.rounding-error
    repaint.covered-panes-paint-no-background
  :plain 2 1/100000)

(define-regression repaint.covered-panes-equal-repaint.own-methods-around
    repaint.covered-panes-equal-repaint
  :bare 2 ((:place 3 10.5 40.5 100)))

(define-regression repaint.covered-panes-equal-repaint.non-local-exit
    repaint.covered-panes-equal-repaint
  :late 1 ())

(define-regression repaint.covered-panes-equal-repaint.no-repaint-at-all
    repaint.covered-panes-equal-repaint
  :absent 1 ())

(define-regression repaint.covered-panes-equal-repaint.fractions-and-turns
    repaint.covered-panes-equal-repaint
  :drawing 2 ((:place 10.5 -7.25 40.5 17) (:transform :rotation) (:toggle) (:toggle)
              (:transform :fraction)))

(define-planted-defect repaint.backgrounds-below-children-are-painted
    (:suite :mcclim.properties.repaint :function climi::uncovered-area)
  (lambda (sheet area)
    (declare (ignore sheet))
    area))

(define-planted-defect repaint.own-methods-are-taken-for-ours
    (:suite :mcclim.properties.repaint :function climi::repaints-background-p)
  (constantly t))

(define-planted-defect repaint.parts-of-pixels-are-covered
    (:suite :mcclim.properties.repaint :function climi::whole-pixels-of-child*)
  (lambda (sheet child)
    (multiple-value-bind (x1 y1 x2 y2) (call-original sheet child)
      (values (1- x1) (1- y1) (1+ x2) (1+ y2)))))
