(cl:in-package #:clim-properties)

;;; Space allocation, section 29.3.4

(defun layout-within (fraction preferred min max)
  "A size between MIN and MAX, or up to 100 over PREFERRED if MAX is larger."
  (+ min (* fraction (- (min max (+ preferred 100)) min))))

(defun layout-fit (tree x-fraction y-fraction)
  "A width and a height within the bounds the model gives TREE."
  (destructuring-bind (horizontal vertical) (layout-model tree)
    (values (apply #'layout-within x-fraction horizontal)
            (apply #'layout-within y-fraction vertical))))

(defmacro layout-with-allocated ((pane tree x-fraction y-fraction) &body body)
  "Run BODY after giving TREE a size that its requirement permits."
  (alexandria:with-gensyms (frame width height)
    `(layout-with-frame (,frame ,tree)
       (multiple-value-bind (,width ,height) (layout-fit ,tree ,x-fraction ,y-fraction)
         (layout-frame ,frame ,width ,height))
       (let ((,pane (frame-panes ,frame)))
         ,@body))))

(defun layout-children (pane)
  (remove nil (mapcar #'cdr (layout-node-parts pane))))

(defun layout-kind (pane)
  (first (layout-node-descriptor pane)))

(defun layout-sizes (pane)
  (cddr (layout-rectangle pane)))

(defun layout-inside-p (child pane)
  (destructuring-bind (x y width height) (layout-rectangle child)
    (destructuring-bind (pane-width pane-height) (layout-sizes pane)
      (and (<= 0 x) (<= 0 y)
           (<= (+ x width) pane-width) (<= (+ y height) pane-height)))))

(defun layout-permitted-p (pane &key (width t) (height t))
  "True if the size of PANE is within its own requirement."
  (destructuring-bind (actual-width actual-height) (layout-sizes pane)
    (destructuring-bind (horizontal vertical) (layout-model (layout-node-descriptor pane))
      (and (or (not width) (<= (second horizontal) actual-width (third horizontal)))
           (or (not height) (<= (second vertical) actual-height (third vertical)))))))

(defun layout-disjoint-p (rectangle other x-spacing y-spacing)
  (destructuring-bind (x y width height) rectangle
    (destructuring-bind (other-x other-y other-width other-height) other
      (or (<= (+ x width x-spacing) other-x) (<= (+ other-x other-width x-spacing) x)
          (<= (+ y height y-spacing) other-y) (<= (+ other-y other-height y-spacing) y)))))

(defun layout-overlaps (pane x-spacing y-spacing)
  "Pairs of children that are closer than the spacing or overlap."
  (loop for (rectangle . others) on (mapcar #'layout-rectangle (layout-children pane))
        append (loop for other in others
                     unless (layout-disjoint-p rectangle other x-spacing y-spacing)
                       collect (list rectangle other))))

(defun layout-major-spans (pane)
  "Start and size of each child of a box along its major dimension."
  (loop for child in (layout-children pane)
        for (x y width height) = (layout-rectangle child)
        collect (ecase (layout-kind pane)
                  ((:hbox :hrack) (list x width))
                  ((:vbox :vrack) (list y height)))))

(defun layout-in-order-p (spans spacing)
  (loop for ((start size) (next)) on spans
        always (or (null next) (<= (+ start size spacing) next))))

(defun layout-major-size (pane)
  (destructuring-bind (width height) (layout-sizes pane)
    (ecase (layout-kind pane)
      ((:hbox :hrack) width)
      ((:vbox :vrack) height))))

(defun layout-check-box (pane)
  (let ((spans (layout-major-spans pane))
        (spacing (second (layout-node-descriptor pane)))
        (rack (member (layout-kind pane) '(:hrack :vrack)))
        (horizontal (member (layout-kind pane) '(:hbox :hrack))))
    (holds (layout-in-order-p spans spacing))
    (loop for (content . child) in (layout-node-parts pane)
          for major = (not (and rack (eq (first content) :stretch)))
          when child
            do (holds (layout-inside-p child pane) "~S in ~S" (layout-rectangle child)
                      (layout-sizes pane))
               (holds (layout-permitted-p child :width (if horizontal major (not rack))
                                                :height (if horizontal (not rack) major))
                      "~S for ~S" (layout-sizes child) (layout-node-descriptor child))
               (when rack
                 (holds (if horizontal
                            (= (second (layout-sizes child)) (second (layout-sizes pane)))
                            (= (first (layout-sizes child)) (first (layout-sizes pane)))))))
    spans))

(defun layout-check-filled (pane)
  (let ((spans (layout-check-box pane)))
    (holds (= (layout-major-size pane)
              (+ (reduce #'+ spans :key #'second)
                 (layout-model-spacing (second (layout-node-descriptor pane))
                                       (length spans)))))))

(defun layout-check-wrapper (pane)
  (destructuring-bind (thickness align-x align-y child) (rest (layout-node-descriptor pane))
    (destructuring-bind (horizontal vertical) (layout-model child)
      (flet ((place (available bound alignment)
               (let* ((space (- available (* 2 thickness)))
                      (size (alexandria:clamp space (second bound) (third bound))))
                 (list (+ thickness (ecase alignment
                                      ((:left :top) 0)
                                      (:center (/ (- space size) 2))
                                      ((:right :bottom) (- space size))))
                       size))))
        (destructuring-bind (width height) (layout-sizes pane)
          (destructuring-bind (x child-width) (place width horizontal align-x)
            (destructuring-bind (y child-height) (place height vertical align-y)
              (holds (equal (list x y child-width child-height)
                            (layout-rectangle (first (layout-children pane))))))))))))

(defproperty layout.allocate.tree
    ((tree (gen-layout-tree :kinds '(:leaf :box :wrapper :restraining)))
     (x-fraction (gen-layout-fraction)) (y-fraction (gen-layout-fraction)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-allocated (root tree x-fraction y-fraction)
    (dolist (pane (layout-panes root))
      (when (layout-permitted-p pane)
        (classify (layout-kind pane))
        (ecase (layout-kind pane)
          (:leaf)
          ((:hbox :vbox :hrack :vrack) (layout-check-filled pane))
          ((:spacing :border :outlined) (layout-check-wrapper pane))
          (:restraining
           (holds (equal (list* 0 0 (layout-sizes pane))
                         (layout-rectangle (first (layout-children pane)))))))))))

(defun layout-preferred-major (tree)
  (first (ecase (first tree)
           ((:hbox :hrack) (first (layout-model tree)))
           ((:vbox :vrack) (second (layout-model tree))))))

(defproperty layout.allocate.fill-surplus
    ((tree (gen-layout-box :contents '(:pane :gap :fill :stretch)))
     (x-surplus (gen-natural)) (y-surplus (gen-natural)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame tree)
    (destructuring-bind (horizontal vertical) (layout-model tree)
      (layout-frame frame (min (third horizontal) (+ (first horizontal) x-surplus))
                    (min (third vertical) (+ (first vertical) y-surplus))))
    (let ((pane (frame-panes frame)))
      (when (find-if (lambda (content) (member (first content) '(:fill :stretch)))
                     (cddddr tree))
        (classify :fill)
        (layout-check-box pane)
        (loop for (content . child) in (layout-node-parts pane)
              for (preferred) = (when child
                                  (funcall (if (member (first tree) '(:hbox :hrack))
                                               #'first
                                               #'second)
                                           (layout-model (layout-content-pane content))))
              when (and child (not (eq (first content) :stretch)))
                do (holds (= preferred
                             (if (member (first tree) '(:hbox :hrack))
                                 (first (layout-sizes child))
                                 (second (layout-sizes child))))))))))

(defproperty layout.allocate.fill-deficit
    ((tree (gen-layout-box :contents '(:pane :pane :fill :stretch)))
     (x-fraction (gen-layout-fraction)) (y-fraction (gen-layout-fraction)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-allocated (pane tree x-fraction y-fraction)
    (layout-check-box pane)))

(defproperty layout.allocate.fill-gives-way
    ((kind (gen-member :hrack :vrack)) (before (gen-natural)) (leaf (gen-layout-leaf))
     (after (gen-natural)) (rest (gen-natural)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (flet ((rigid (size) (list :leaf size size size size size size)))
    (layout-with-pane (pane `(,kind 0 :left :top ,(rigid before) (:stretch ,leaf) ,(rigid after)))
      (let ((size (+ before rest after)))
        (layout-allocate-directly pane size size)
        (holds (equal (list (list 0 before) (list before rest) (list (+ before rest) after))
                      (layout-major-spans pane)))))))

(defproperty layout.allocate.fixed-content
    ((kind (gen-member :hbox :vbox :hrack :vrack)) (size (gen-natural))
     (leaf (gen-layout-leaf)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((size (1+ size)))
    (layout-with-pane (pane `(,kind 0 :left :top (:fixed ,size ,leaf)))
      (holds (equal (list (list 0 size)) (layout-major-spans pane))))))

(defproperty layout.allocate.shares
    ((kind (gen-member :hbox :vbox :hrack :vrack)) (numerator (gen-integer-in 1 7))
     (width (gen-natural)) (height (gen-natural)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((leaf '(:leaf 0 0 :fill 0 0 :fill))
         (share (/ numerator 8))
         (tree `(,kind 0 :left :top (:share ,share ,leaf) (:share ,(- 1 share) ,leaf))))
    (layout-with-frame (frame tree)
      (layout-frame frame width height)
      (let* ((pane (frame-panes frame))
             (size (layout-major-size pane)))
        (holds (equal (list (list 0 (* share size))
                            (list (* share size) (* (- 1 share) size)))
                      (layout-major-spans pane)))))))

(defun layout-check-table (pane)
  (destructuring-bind (kind x-spacing y-spacing &rest contents) (layout-node-descriptor pane)
    (declare (ignore kind contents))
    (holds (null (layout-overlaps pane x-spacing y-spacing)))
    (dolist (child (layout-children pane))
      (holds (layout-inside-p child pane) "~S in ~S" (layout-rectangle child)
             (layout-sizes pane)))))

(defun layout-allocate-directly (pane width height)
  (climi::%layout-sheet pane width height))

(defproperty layout.allocate.table
    ((tree (gen-layout-table))
     (x-fraction (gen-layout-fraction)) (y-fraction (gen-layout-fraction)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-pane (pane tree)
    (multiple-value-call #'layout-allocate-directly pane
      (layout-fit tree x-fraction y-fraction))
    (layout-check-table pane)
    (dolist (child (layout-children pane))
      (holds (layout-permitted-p child)))))

(defun layout-check-grid (pane)
  (layout-check-table pane)
  (dolist (child (layout-children pane))
    (holds (equal (layout-sizes (first (layout-children pane))) (layout-sizes child)))))

(defproperty layout.allocate.grid
    ((tree (gen-layout-table :kind :grid :max-spacing 0))
     (x-fraction (gen-layout-fraction)) (y-fraction (gen-layout-fraction)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-allocated (pane tree x-fraction y-fraction)
    (layout-check-grid pane)))

(defproperty layout.allocate.grid-spacing
    ((tree (gen-layout-table :kind :grid))
     (x-fraction (gen-layout-fraction)) (y-fraction (gen-layout-fraction)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-allocated (pane tree x-fraction y-fraction)
    (layout-check-grid pane)))

;;; Scroller panes, section 29.3.3

(defun layout-viewport (scroller)
  (pane-viewport (first (layout-children scroller))))

(defun layout-check-viewport (scroller)
  (let ((viewport (layout-viewport scroller))
        (child (first (layout-children scroller))))
    (holds (layout-inside-p viewport scroller) "~S in ~S" (layout-rectangle viewport)
           (layout-sizes scroller))
    (holds (every #'<= (layout-sizes viewport) (layout-sizes child)))
    (dolist (sibling (remove viewport (sheet-children scroller)))
      (holds (layout-inside-p sibling scroller))
      (holds (layout-disjoint-p (layout-rectangle viewport) (layout-rectangle sibling) 0 0)))))

(defproperty layout.scroller.viewport
    ((tree (gen-layout-scroller :min-size 64))
     (width (gen-integer-in 64 300)) (height (gen-integer-in 64 300)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-pane (pane tree)
    (layout-allocate-directly pane width height)
    (layout-check-viewport pane)))

(defproperty layout.scroller.permitted-size
    ((tree (gen-layout-scroller))
     (x-fraction (gen-layout-fraction)) (y-fraction (gen-layout-fraction)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame tree)
    (let ((pane (frame-panes frame)))
      (destructuring-bind (width min-width max-width height min-height max-height)
          (layout-requirement pane)
        (layout-frame frame (layout-within x-fraction width min-width max-width)
                      (layout-within y-fraction height min-height max-height)))
      (layout-check-viewport pane))))

(defproperty layout.scroller.scroll-extent
    ((tree (gen-layout-scroller :min-size 64))
     (positions (list (tuple (gen-coordinate) (gen-coordinate)) :max-length 5)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-pane (pane tree)
    (let ((child (first (layout-children pane)))
          (viewport (layout-viewport pane)))
      (loop for (x y) in positions
            do (scroll-extent child x y)
               (holds (equal (loop for position in (list x y)
                                   for size in (layout-sizes child)
                                   for visible in (layout-sizes viewport)
                                   collect (- (alexandria:clamp position 0 (- size visible))))
                             (subseq (layout-rectangle child) 0 2)))))))

;;; The requirement of a scroller must not depend on the size its child has now.

(defun gen-layout-nested-scroller ()
  (gen-layout-scroller
   :pane (lambda () (gen-layout-tree :depth 1 :kinds '(:leaf :scroller)))))

(defproperty layout.scroller.compose-repeatable ((tree (gen-layout-nested-scroller)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-check-repeatable tree))

;;; Panes that CLIM wraps in a scroller of their own

(define-application-frame layout-wrapped-frame ()
  ((options :initarg :options :reader layout-wrapped-options))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (wrapped (destructuring-bind (type &rest options)
                       (layout-wrapped-options *application-frame*)
                     (if (eq type :application)
                         (apply #'make-clim-stream-pane options)
                         (apply #'make-pane type options)))))
  (:layouts (default wrapped)))

(defun layout-call-with-wrapped (function &rest options)
  (layout-call-with-frame (make-application-frame 'layout-wrapped-frame :options options)
                          function))

(defmacro layout-with-wrapped ((frame &rest options) &body body)
  `(layout-call-with-wrapped (lambda (,frame) ,@body) ,@options))

(defun layout-wrapped-pane (frame type)
  (climi::map-over-sheets (lambda (sheet)
                            (when (typep sheet type)
                              (return-from layout-wrapped-pane sheet)))
                          (frame-top-level-sheet frame)))

(defproperty layout.scroller.shows-negative-contents
    ((left (gen-integer-in 0 100)) (top (gen-integer-in 0 100))
     (right (gen-integer-in 1 60)) (bottom (gen-integer-in 1 60))
     (resize (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-wrapped (frame :application :width 200 :height 200 :scroll-bars t)
    (layout-frame frame 240 240)
    (let ((pane (layout-wrapped-pane frame 'clim-stream-pane)))
      (draw-rectangle* pane (- left) (- top) right bottom)
      (if resize
          (layout-frame frame 250 250)
          (change-space-requirements pane))
      (with-bounding-rectangle* (x y) (sheet-region pane)
        (holds (= (- left) x))
        (holds (= (- top) y)))
      (with-bounding-rectangle* (x y) (climi::sheet-visible-region pane)
        (holds (<= x (- left)))
        (holds (<= y (- top)))))))

(defproperty layout.text-gadget.follows-the-frame
    ((type (gen-member :text-field :text-editor))
     (extra-width (gen-integer-in 0 300)) (extra-height (gen-integer-in 0 300))
     (max-width (gen-member nil 0 500)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-wrapped (frame type :max-width (or max-width +fill+))
    (let ((pane (layout-wrapped-pane frame 'climi::text-editing-gadget))
          (scroller (frame-panes frame)))
      (destructuring-bind (width min-width scroller-max height &rest heights)
          (layout-requirement scroller)
        (declare (ignore heights))
        (holds (= scroller-max (if max-width (max min-width max-width) +fill+)))
        (layout-frame frame (+ width extra-width) (+ height extra-height))
        (holds (equal (list (+ width extra-width) (+ height extra-height))
                      (layout-sizes pane)))))))

;;; Panes with text, on the raster port, which has font metrics

(defproperty layout.label.holds-text
    ((label (gen-ascii-string)) (child (gen-layout-leaf))
     (alignment (gen-member :top :bottom)) (surplus (gen-natural)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (with-raster-image (stream)
    (layout-with-frame (frame child)
      (with-look-and-feel-realization ((frame-manager frame) frame)
        (let* ((leaf (layout-build child))
               (pane (make-pane 'label-pane :label label :label-alignment alignment
                                            :contents (list leaf)))
               (sheet (sheet-parent stream)))
          (sheet-disown-child sheet stream)
          (sheet-adopt-child sheet pane)
          (unwind-protect
               (multiple-value-bind (text-width text-height)
                   (text-size pane label :text-style (pane-text-style pane))
                 (destructuring-bind (width min-width max-width
                                      height min-height max-height)
                     (layout-requirement pane)
                   (holds (<= text-width min-width width max-width))
                   (holds (<= text-height min-height height max-height))
                   (layout-allocate-directly pane (min max-width (+ min-width surplus))
                                             (min max-height (+ min-height surplus)))
                   (holds (layout-inside-p leaf pane))
                   (holds (<= (+ text-height (fourth (layout-rectangle leaf)))
                              (second (layout-sizes pane))))))
            (sheet-disown-child sheet pane)
            (sheet-adopt-child sheet stream)))))))
