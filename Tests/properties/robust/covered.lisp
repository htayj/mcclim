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
  (with-drawing-options (pane :clipping-region region)
    (draw-rectangle* pane 5 5 15 15 :ink +red+)))

(defmethod handle-repaint :before ((pane covered-late-pane) region)
  (declare (ignore region))
  (throw 'covered-late nil))

(defmethod repaint-sheet :around ((pane covered-late-pane) region)
  (declare (ignore region))
  (catch 'covered-late (call-next-method)))

(defmethod repaint-sheet ((pane covered-absent-pane) region)
  (declare (ignore region)))

(defclass covered-skipping-pane (covered-pane) ())
(defclass covered-skipping-around-pane (covered-pane) ())
(defclass covered-failing-pane (covered-pane) ())

(defmethod repaint-sheet ((pane covered-skipping-pane) region)
  (handle-repaint pane (region-intersection region (sheet-region pane))))

(defmethod repaint-sheet :around ((pane covered-skipping-around-pane) region)
  (when (sheet-viewable-p pane)
    (handle-repaint pane (region-intersection region (sheet-region pane)))))

(defvar *covered-failing* nil "Whether a repaint of a COVERED-FAILING-PANE does not return.")

(defmethod handle-repaint ((pane covered-failing-pane) region)
  (declare (ignore region))
  (when *covered-failing*
    (throw 'covered-failing nil)))

(defclass covered-leaving-pane (covered-pane) ())
(defvar *covered-leftover* nil "The transformation that a COVERED-LEAVING-PANE leaves on its medium.")

(defmethod handle-repaint ((pane covered-leaving-pane) region)
  (declare (ignore region))
  (when *covered-leftover*
    (setf (medium-transformation pane) *covered-leftover*)))

(defparameter *covered-kinds*
  '((:plain covered-pane t) (:drawing covered-drawing-pane t) (:decorated covered-decorated-pane t)
    (:bare covered-bare-pane nil) (:late covered-late-pane nil) (:absent covered-absent-pane nil)
    (:never covered-never-pane nil) (:skipping covered-skipping-pane nil)
    (:skipping-around covered-skipping-around-pane nil) (:failing covered-failing-pane t)
    (:leaving covered-leaving-pane t))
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

(defun covered-add-child (parent class place)
  (let ((child (with-look-and-feel-realization ((frame-manager (pane-frame parent))
                                                (pane-frame parent))
                 (make-pane class :background +green+))))
    ;; Only a change of the geometry paints a sheet that is adopted in a window that is shown.
    ;; No place has this size.
    (setf (sheet-region child) (make-rectangle* 0 0 2 2))
    (sheet-adopt-child parent child)
    (apply #'move-and-resize-sheet child place)
    child))

(defun covered-perform (pane window operation)
  (destructuring-bind (operator . arguments) operation
    (classify operator)
    (ecase operator
      (:place (apply #'move-and-resize-sheet pane arguments))
      (:transform (setf (sheet-transformation pane) (growth-transformation (first arguments))))
      (:toggle (setf (sheet-enabled-p pane) (not (sheet-enabled-p pane))))
      (:background (setf (climi::pane-background pane) (first arguments)))
      (:sibling
       (covered-add-child (sheet-parent pane) 'covered-drawing-pane arguments))
      (:child
       (covered-add-child pane 'covered-drawing-pane arguments))
      (:stream-child
       (let ((child (covered-add-child pane 'application-pane (rest arguments))))
         (format (if (first arguments)
                     (make-instance 'climi::standard-encapsulating-stream :stream child)
                     child)
                 "abc~%def")
         (finish-output child)))
      (:medium
       (setf (medium-transformation (sheet-medium pane))
             (apply #'make-translation-transformation arguments)))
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
   (2 (tuple :child (gen-covered-place) (gen-covered-place)
             (gen-covered-size) (gen-covered-size)))
   (1 (tuple :stream-child (gen-boolean) (gen-covered-place) (gen-covered-place)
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

(defun covered-handle-events (window)
  (loop with sheet = (sheets-window-sheet window)
        for event = (event-read-no-hang sheet)
        while event
        do (handle-event (event-sheet event) event)))

(defun covered-adopt (parent child place)
  "Give CHILD its PLACE while it is in no window, so that adoption changes no geometry."
  (destructuring-bind (x y width height) place
    (setf (sheet-transformation child) (make-translation-transformation x y)
          (sheet-region child) (make-rectangle* 0 0 width height)))
  (sheet-adopt-child parent child))

(defproperty repaint.adopted-and-disowned-panes-equal-repaint
    ((depth (gen-integer-in 1 2)) (drawing (gen-boolean))
     (place (tuple (gen-covered-place) (gen-covered-place) (gen-covered-size) (gen-covered-size)))
     (operations (list (gen-member :disown :adopt :toggle) :max-length 5)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A pane that is adopted in an open window is painted without a change of its place, and
what lies below a pane that is disowned is painted, before the window waits for an event."
  (covered-call-with-panes
   :plain depth
   (lambda (parent boards window)
     (declare (ignore boards))
     (let* ((frame (pane-frame parent))
            (child (with-look-and-feel-realization ((frame-manager frame) frame)
                     (make-pane (if drawing 'covered-drawing-pane 'covered-pane)
                                :background +green+))))
       (covered-handle-events window)
       (dolist (operation (list* :adopt operations))
         (let ((adopted (sheet-parent child)))
           (case operation
             (:adopt (unless adopted (covered-adopt parent child place)))
             (:disown (when adopted (sheet-disown-child parent child)))
             (:toggle (setf (sheet-enabled-p child) (not (sheet-enabled-p child))))))
         (classify operation)
         (covered-handle-events window)
         (robust-check-differences window (robust-repaint-differences window)))))))

(defvar *covered-repaints* 0 "How often a COVERED-COUNTING-PANE was repainted.")
(defclass covered-counting-pane (covered-pane) ())

(defmethod handle-repaint ((pane covered-counting-pane) region)
  (declare (ignore region))
  (incf *covered-repaints*))

(defproperty repaint.adopted-panes-are-painted-once
    ((first-place (tuple (gen-member 0 3) (gen-member 0 40) (gen-member 17 100) (gen-member 17 60)))
     (place (tuple (gen-member 0 3 10) (gen-member 0 40) (gen-member 17 60 100) (gen-member 17 60))))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A pane that gets its place after it was adopted is not painted there a second time."
  (covered-call-with-panes
   :plain 1
   (lambda (parent boards window)
     (declare (ignore boards))
     (covered-handle-events window)
     (let* ((*covered-repaints* 0)
            (frame (pane-frame parent))
            (child (with-look-and-feel-realization ((frame-manager frame) frame)
                     (make-pane 'covered-counting-pane :background +green+))))
       (covered-adopt parent child first-place)
       (apply #'move-and-resize-sheet child place)
       (covered-handle-events window)
       (holds (= *covered-repaints* 1) "painted ~D times" *covered-repaints*)))))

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

(defun covered-picture (window everywhere-p &optional attempts)
  "What WINDOW shows when it is filled with garbage and repainted, after ATTEMPTS attempts or
after all of them. If EVERYWHERE-P, each pane paints its background also below its children."
  (let* ((image (robust-window-image window))
         (sheet (sheets-window-sheet window))
         (*covered-failing* t)
         (climi::*most-covering-children* (if everywhere-p -1 climi::*most-covering-children*)))
    (loop while (event-read-no-hang sheet))
    (robust-fill-image image 0 0 (image-width image) (image-height image))
    (loop for attempt from 1
          for event = (make-instance 'window-repaint-event
                                     :sheet sheet
                                     :region (make-rectangle* 0 0 (image-width image)
                                                              (image-height image)))
            then (event-read-no-hang sheet)
          while event
          when (or (null attempts) (<= attempt attempts))
            do (catch 'covered-failing (handle-event (event-sheet event) event)))
    (robust-window-pixels window)))

(defproperty repaint.covered-panes-look-as-if-all-were-painted
    ((kind (apply #'gen-member (mapcar #'first *covered-kinds*)))
     (depth (gen-integer-in 1 3))
     (operations (list (frequency
                        (6 (gen-covered-operation))
                        (1 (tuple :medium (gen-member 0 15 -7.5) (gen-member 0 10 3.25))))
                       :max-length 6)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (classify kind)
  (covered-call-with-panes
   kind depth
   (lambda (pane boards window)
     (declare (ignore boards))
     (dolist (operation operations)
       (covered-perform pane window operation))
     (holds (equalp (covered-picture window nil) (covered-picture window t))
            "Another picture than with all backgrounds painted"))))

(defproperty repaint.failed-panes-paint-their-background
    ((attempts (gen-integer-in 2 4)) (depth (gen-integer-in 1 3)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A pane whose handler did not return paints all of its background in the next attempt,
because it may not come to its children again. Nothing can be known in the first attempt."
  (covered-call-with-panes
   :failing depth
   (lambda (pane boards window)
     (declare (ignore boards))
     (covered-add-child pane 'covered-pane '(10 10 60 50))
     (holds (equalp (covered-picture window nil attempts) (covered-picture window t attempts))
            "Another picture after ~D attempts" attempts))))

(defproperty repaint.panes-beside-a-failed-one-are-painted
    ((attempts (gen-integer-in 3 4)) (failing-first (gen-boolean)) (depth (gen-integer-in 1 2)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A pane whose handler does not return is left out after two attempts, and then the panes that
come after it are painted. Until then their place shows what lies below."
  (covered-call-with-panes
   :plain depth
   (lambda (pane boards window)
     (declare (ignore boards))
     (let ((children '((covered-failing-pane (0 0 30 30)) (covered-pane (40 40 30 30)))))
       (loop for (class place) in (if failing-first children (reverse children))
             do (covered-add-child pane class place)))
     (holds (equalp (covered-picture window nil attempts) (covered-picture window t attempts))
            "Another picture after ~D attempts" attempts))))

(defun covered-leftover (kind)
  (ecase kind
    (:moved (make-translation-transformation 15 10))
    (:moved-by-fractions (make-translation-transformation -7.5 3.25))
    (:scaled (make-scaling-transformation 1/2 1/2))
    (:turned (make-rotation-transformation 1/3))))

(defproperty repaint.background-ignores-the-state-of-the-medium
    ((depth (gen-integer-in 1 2)) (kind (gen-member :moved :moved-by-fractions :scaled :turned)) (clip (gen-boolean))
     (places (list (tuple (gen-covered-place) (gen-covered-place)
                          (gen-covered-size) (gen-covered-size))
                   :max-length 2)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "The background belongs to the sheet: it covers all of it, whatever transformation and
clipping region a program has left on the medium."
  (covered-call-with-panes
   :plain depth
   (lambda (pane boards window)
     (declare (ignore boards))
     (dolist (place places)
       (covered-add-child pane 'covered-pane place))
     (let ((picture (covered-picture window nil))
           (medium (sheet-medium pane))
           (transformation (covered-leftover kind)))
       (setf (medium-transformation medium) transformation)
       (when clip
         (setf (medium-clipping-region medium) (make-rectangle* 5 5 20 20)))
       (let ((clipping-region (medium-clipping-region medium)))
         (holds (equalp (covered-picture window nil) picture) "The background is another one")
         (holds (transformation-equal (medium-transformation medium) transformation))
         (holds (region-equal (medium-clipping-region medium) clipping-region)))))))

(defproperty repaint.handlers-keep-the-clipping-region
    ((kind (gen-member :moved :moved-by-fractions :scaled :turned)) (clip (gen-boolean)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A repaint gives the medium its clipping region back where it was, also when the handler
leaves another transformation."
  (covered-call-with-panes
   :leaving 1
   (lambda (pane boards window)
     (declare (ignore boards))
     (let ((medium (sheet-medium pane))
           (transformation (covered-leftover kind)))
       (when clip
         (setf (medium-clipping-region medium) (make-rectangle* 5 5 20 20)))
       (let ((region (climi::medium-region medium))
             (*covered-leftover* transformation))
         (covered-picture window nil)
         (holds (transformation-equal (medium-transformation medium) transformation)
                "The handler did not run")
         (holds (region-equal (climi::medium-region medium) region)
                "The clipping region is another one"))))))

(define-regression repaint.handlers-keep-the-clipping-region.moved
    repaint.handlers-keep-the-clipping-region
  :moved t)

(define-regression repaint.background-ignores-the-state-of-the-medium.moved
    repaint.background-ignores-the-state-of-the-medium
  1 :moved nil ())

(define-regression repaint.background-ignores-the-state-of-the-medium.clipped-and-turned
    repaint.background-ignores-the-state-of-the-medium
  1 :turned t ((10.5 3 40.5 17)))

(define-regression repaint.covered-panes-look-as-if-all-were-painted.parent-paints-no-children
    repaint.covered-panes-look-as-if-all-were-painted
  :skipping 2 ((:child 10 10 60 50)))

(define-regression repaint.covered-panes-look-as-if-all-were-painted.around-paints-no-children
    repaint.covered-panes-look-as-if-all-were-painted
  :skipping-around 2 ((:child 10 10 60 50)))

(define-regression repaint.covered-panes-look-as-if-all-were-painted.medium-has-a-transformation
    repaint.covered-panes-look-as-if-all-were-painted
  :plain 2 ((:place 10 10 60 50) (:medium 15 10)))

(define-regression repaint.covered-panes-look-as-if-all-were-painted.medium-of-the-parent-has-one
    repaint.covered-panes-look-as-if-all-were-painted
  :plain 1 ((:child 0 0 1 1) (:medium 0 10)))

(define-regression repaint.covered-panes-look-as-if-all-were-painted.stream-in-an-encapsulation
    repaint.covered-panes-look-as-if-all-were-painted
  :plain 2 ((:stream-child t 10 10 60 50)))

(define-regression repaint.failed-panes-paint-their-background.first-failure
    repaint.failed-panes-paint-their-background
  2 1)

(define-regression repaint.panes-beside-a-failed-one-are-painted.failing-first
    repaint.panes-beside-a-failed-one-are-painted
  3 t 1)

(define-regression repaint.panes-beside-a-failed-one-are-painted.failing-last
    repaint.panes-beside-a-failed-one-are-painted
  3 nil 1)

(define-regression repaint.covered-panes-paint-no-background.drawing
    repaint.covered-panes-paint-no-background
  :drawing 4 0)

(define-regression repaint.covered-panes-paint-no-background.gap
    repaint.covered-panes-paint-no-background
  :plain 4 5)

(define-regression repaint.covered-panes-paint-no-background.rounding-error
    repaint.covered-panes-paint-no-background
  :plain 2 1/100000)

(define-regression repaint.adopted-panes-are-painted-once.placed-later
    repaint.adopted-panes-are-painted-once
  (0 0 100 60) (10 40 60 17))

(define-regression repaint.adopted-and-disowned-panes-equal-repaint.adopted
    repaint.adopted-and-disowned-panes-equal-repaint
  1 t (0 0 100 100) ())

(define-regression repaint.adopted-and-disowned-panes-equal-repaint.disowned
    repaint.adopted-and-disowned-panes-equal-repaint
  1 t (0 0 100 100) (:toggle :toggle :disown))

(define-regression repaint.adopted-and-disowned-panes-equal-repaint.adopted-again
    repaint.adopted-and-disowned-panes-equal-repaint
  2 t (0 0 100 100) (:disown :adopt))

(define-regression repaint.covered-panes-equal-repaint.own-methods-around
    repaint.covered-panes-equal-repaint
  :bare 2 ((:place 3 10.5 40.5 100)))

(define-regression repaint.covered-panes-equal-repaint.own-methods-around-a-child
    repaint.covered-panes-equal-repaint
  :bare 1 ((:toggle) (:child 0 0 17 17) (:toggle) (:expose 0 0 1 1)))

(define-regression repaint.covered-panes-equal-repaint.disabled-with-own-repaint
    repaint.covered-panes-equal-repaint
  :skipping-around 1 ((:toggle) (:transform :move)))

(define-regression repaint.covered-panes-equal-repaint.a-sibling-in-the-first-region-of-a-sheet
    repaint.covered-panes-equal-repaint
  :plain 1 ((:sibling 0 0 100 100)))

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

(define-planted-defect repaint.parents-are-taken-to-paint-their-children
    (:suite :mcclim.properties.repaint :function climi::repaints-children-p)
  (constantly t))

(define-planted-defect repaint.failed-parents-leave-out-their-background
    (:suite :mcclim.properties.repaint :function climi::uncovered-area)
  (lambda (sheet area)
    (let ((climi::*failed-repaints* '()))
      (call-original sheet area))))

(define-planted-defect repaint.failed-panes-are-never-left-out
    (:suite :mcclim.properties.repaint :function climi::repaint-one-sheet)
  (lambda (sheet region)
    (let ((climi::*failed-repaints* '()))
      (call-original sheet region))))

(define-planted-defect repaint.the-background-is-drawn-through-the-medium
    (:suite :mcclim.properties.repaint
     :method (handle-repaint :before (climi::always-repaint-background-mixin t)))
  (lambda (sheet region)
    (draw-design sheet (climi::background-area sheet region) :ink (medium-background sheet))))

(define-planted-defect repaint.the-clip-of-a-repaint-goes-through-the-medium
    (:suite :mcclim.properties.repaint
     :method (handle-repaint :around (climi::sheet-with-medium-mixin t)))
  (lambda (sheet region)
    (call-original sheet (transform-region (medium-transformation sheet) region))))

(define-planted-defect repaint.the-clip-is-given-back-through-the-medium
    (:suite :mcclim.properties.repaint
     :method (handle-repaint :around (climi::sheet-with-medium-mixin t)))
  (lambda (sheet region)
    (climi::with-sheet-medium (medium sheet)
      (climi::letf (((medium-clipping-region medium) region))
        (call-original sheet region)))))

(define-planted-defect repaint.adopted-panes-wait-for-a-change
    (:suite :mcclim.properties.repaint :function climi::note-sheet-unpainted)
  (lambda (parent child unpainted)
    (unless (eq child unpainted)
      (call-original parent child unpainted))))

(define-planted-defect repaint.disowned-panes-stay-on-the-screen
    (:suite :mcclim.properties.repaint :function climi::note-sheet-unpainted)
  (lambda (parent child unpainted)
    (when (eq child unpainted)
      (call-original parent child unpainted))))

(define-planted-defect repaint.painted-places-are-not-forgotten
    (:suite :mcclim.properties.repaint :function climi::forget-unpainted)
  (constantly nil))
