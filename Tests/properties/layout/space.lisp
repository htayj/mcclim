(cl:in-package #:clim-properties)

;;; The reference model of space composition. A bound is (preferred min max).
;;; Section 29.3.4 gives only the rule that the preferred major size of a stack
;;; is the sum of its children's. The minor dimension follows from "a minimum
;;; size below which the pane cannot be shrunk": the largest minimum. The
;;; specification has no rule for the minor maximum; the model uses the smallest
;;; maximum, but not less than the preferred size.

(defun layout-model-bound (preferred min max)
  (list (min preferred +fill+) (min min +fill+) (min max +fill+)))

(defun layout-model-sum (bounds &optional (extra 0))
  (flet ((total (key) (+ extra (reduce #'+ bounds :key key))))
    (layout-model-bound (total #'first) (total #'second) (total #'third))))

(defun layout-model-overlay (bounds)
  (let ((preferred (reduce #'max bounds :key #'first)))
    (layout-model-bound preferred
                        (reduce #'max bounds :key #'second)
                        (max preferred (reduce #'min bounds :key #'third)))))

(defun layout-model-spacing (spacing count)
  (* spacing (max 0 (1- count))))

(defun layout-model-content (content)
  "The bounds a box content has along the major dimension, given its pane's."
  (let ((child (layout-content-pane content)))
    (lambda (key)
      (let ((bound (and child (funcall key (layout-model child)))))
        (case (first content)
          ((:gap :fixed) (let ((size (second content))) (list size size size)))
          (:fill (list 0 0 +fill+))
          (:stretch (list (first bound) (second bound) +fill+))
          (t bound))))))

(defun layout-model-box (spacing contents major minor)
  (let ((children (remove nil (mapcar #'layout-content-pane contents))))
    (values (layout-model-sum (loop for content in contents
                                    collect (funcall (layout-model-content content) major))
                              (layout-model-spacing spacing (length children)))
            (if children
                (layout-model-overlay
                 (loop for child in children collect (funcall minor (layout-model child))))
                (list 0 0 0)))))

(defun layout-model-lines (rows key across)
  "One bound for each column of ROWS if ACROSS, else for each row."
  (if across
      (loop for column below (reduce #'max rows :key #'length)
            collect (layout-model-overlay
                     (loop for row in rows
                           for child = (nth column row)
                           when child
                             collect (funcall key (layout-model child)))))
      (loop for row in rows
            collect (layout-model-overlay
                     (loop for child in row collect (funcall key (layout-model child)))))))

(defun layout-model (descriptor)
  "The width bound and the height bound DESCRIPTOR should compose to."
  (destructuring-bind (kind &rest arguments) descriptor
    (ecase kind
      (:leaf
       (destructuring-bind (min-width width max-width min-height height max-height) arguments
         (list (layout-model-bound width min-width (layout-option max-width))
               (layout-model-bound height min-height (layout-option max-height)))))
      ((:hbox :hrack)
       (multiple-value-list
        (layout-model-box (first arguments) (cdddr arguments) #'first #'second)))
      ((:vbox :vrack)
       (reverse (multiple-value-list
                 (layout-model-box (first arguments) (cdddr arguments) #'second #'first))))
      (:table
       (destructuring-bind (x-spacing y-spacing align-x align-y &rest rows) arguments
         (declare (ignore align-x align-y))
         (let ((columns (layout-model-lines rows #'first t))
               (lines (layout-model-lines rows #'second nil)))
           (list (layout-model-sum columns (layout-model-spacing x-spacing (length columns)))
                 (layout-model-sum lines (layout-model-spacing y-spacing (length lines)))))))
      (:grid
       (destructuring-bind (x-spacing y-spacing align-x align-y &rest rows) arguments
         (declare (ignore align-x align-y))
         (let ((cells (reduce #'append rows)))
           (flet ((cells-in-line (key count spacing)
                    (let ((cell (layout-model-overlay
                                 (loop for child in cells
                                       collect (funcall key (layout-model child))))))
                      (layout-model-sum (loop repeat count collect cell)
                                        (layout-model-spacing spacing count)))))
             (list (cells-in-line #'first (reduce #'max rows :key #'length) x-spacing)
                   (cells-in-line #'second (length rows) y-spacing))))))
      ((:spacing :border :outlined)
       (loop with (thickness nil nil child) = arguments
             for bound in (layout-model child)
             collect (layout-model-sum (list bound) (* 2 thickness))))
      (:restraining (layout-model (first arguments)))
      (:bboard
       (loop for size in (subseq arguments 0 2)
             collect (list size 0 +fill+))))))

(defun layout-model-requirement (descriptor)
  (reduce #'append (layout-model descriptor)))

;;; Space requirement objects

(defun layout-make-requirement (horizontal vertical)
  (make-space-requirement
   :min-width (first horizontal) :width (second horizontal)
   :max-width (layout-option (third horizontal))
   :min-height (first vertical) :height (second vertical)
   :max-height (layout-option (third vertical))))

(defun layout-components (requirement)
  (multiple-value-list (space-requirement-components requirement)))

(defproperty layout.requirement.components
    ((horizontal (gen-layout-range)) (vertical (gen-layout-range)))
    (:suite :mcclim.properties.layout)
  (let ((requirement (layout-make-requirement horizontal vertical)))
    (holds (equal (list (second horizontal) (first horizontal)
                        (layout-option (third horizontal))
                        (second vertical) (first vertical)
                        (layout-option (third vertical)))
                  (layout-components requirement)))
    (holds (equal (layout-components requirement)
                  (list (space-requirement-width requirement)
                        (space-requirement-min-width requirement)
                        (space-requirement-max-width requirement)
                        (space-requirement-height requirement)
                        (space-requirement-min-height requirement)
                        (space-requirement-max-height requirement))))))

(defproperty layout.requirement.combine
    ((a (tuple (gen-layout-range) (gen-layout-range)))
     (b (tuple (gen-layout-range) (gen-layout-range))))
    (:suite :mcclim.properties.layout)
  (let* ((a (apply #'layout-make-requirement a))
         (b (apply #'layout-make-requirement b))
         (sum (mapcar (lambda (x y) (min +fill+ (+ x y)))
                      (layout-components a) (layout-components b))))
    (holds (equal sum (layout-components (space-requirement+ a b))))
    (holds (equal sum (layout-components
                       (destructuring-bind (width min-width max-width
                                            height min-height max-height)
                           (layout-components b)
                         (space-requirement+*
                          a :width width :min-width min-width :max-width max-width
                            :height height :min-height min-height :max-height max-height)))))
    (holds (equal (mapcar #'max (layout-components a) (layout-components b))
                  (layout-components (space-requirement-combine #'max a b))))))

;;; Composition

(defproperty layout.compose.tree ((tree (gen-layout-tree :contents '(:pane :pane :share :stretch))))
    (:suite :mcclim.properties.layout :cost :heavy)
  (classify (first tree))
  (layout-with-pane (pane tree)
    (holds (equal (layout-model-requirement tree) (layout-requirement pane)))))

(defproperty layout.compose.grid ((tree (gen-layout-table :kind :grid)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-pane (pane tree)
    (holds (equal (layout-model-requirement tree) (layout-requirement pane)))))

(defproperty layout.compose.table ((tree (gen-layout-table)))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "a table is as wide as its widest row and as high as its highest column")
  (layout-with-pane (pane tree)
    (holds (equal (layout-model-requirement tree) (layout-requirement pane)))))

(defun layout-major-bound (tree requirement)
  (ecase (first tree)
    ((:hbox :hrack) (subseq requirement 0 3))
    ((:vbox :vrack) (subseq requirement 3))))

(defun layout-minor-bound (tree requirement)
  (ecase (first tree)
    ((:hbox :hrack) (subseq requirement 3))
    ((:vbox :vrack) (subseq requirement 0 3))))

(defun layout-box-panes (tree)
  (count-if #'layout-content-pane (cddddr tree)))

(defproperty layout.compose.box-major
    ((tree (gen-layout-box :contents '(:pane :pane :gap :fill :stretch :fixed :share))))
    (:suite :mcclim.properties.layout :cost :heavy)
  (when (zerop (layout-box-panes tree))
    (discard))
  (layout-with-pane (pane tree)
    (holds (equal (layout-major-bound tree (layout-model-requirement tree))
                  (layout-major-bound tree (layout-requirement pane))))))

(defproperty layout.compose.box-without-panes
    ((tree (gen-layout-box :contents '(:gap :fill))))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "a box without panes subtracts its spacing from its size")
  (layout-with-pane (pane tree)
    (holds (equal (layout-major-bound tree (layout-model-requirement tree))
                  (layout-major-bound tree (layout-requirement pane))))))

(defproperty layout.compose.gap-keeps-minor
    ((tree (gen-layout-box :contents '(:pane :pane :gap :fill))))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "a gap or fill sets the minor maximum of a box to its preferred size")
  (when (zerop (layout-box-panes tree))
    (discard))
  (layout-with-pane (pane tree)
    (holds (equal (layout-minor-bound tree (layout-model-requirement tree))
                  (layout-minor-bound tree (layout-requirement pane))))))

(defproperty layout.compose.ordered
    ((tree (gen-layout-tree :kinds '(:leaf :box :table :grid :wrapper :restraining
                                     :bboard :scroller)
                            :contents '(:pane :gap :fill :stretch :fixed :share))))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-pane (root tree)
    (dolist (pane (layout-panes root))
      (destructuring-bind (width min-width max-width height min-height max-height)
          (layout-requirement pane)
        (holds (<= 0 min-width width max-width +fill+))
        (holds (<= 0 min-height height max-height +fill+))))))

(defun layout-check-repeatable (tree)
  (layout-with-pane (pane tree)
    (let ((requirement (layout-requirement pane)))
      (holds (equal requirement (layout-requirement pane)))
      (dolist (pane (layout-panes pane))
        (setf (climi::pane-space-requirement pane) nil))
      (holds (equal requirement (layout-requirement pane))))))

(defproperty layout.compose.repeatable
    ((tree (gen-layout-tree :kinds '(:leaf :box :table :grid :wrapper :restraining
                                     :bboard)
                            :contents '(:pane :gap :fill :stretch :fixed :share))))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-check-repeatable tree))

(defproperty layout.compose.after-change
    ((tree (gen-layout-tree :kinds '(:leaf :box :wrapper))) (index (gen-natural))
     (leaf (gen-layout-leaf)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-pane (pane tree)
    (let* ((leaves (layout-leaves pane))
           (index (mod index (length leaves))))
      (compose-space pane)
      (apply #'change-space-requirements (nth index leaves) (layout-leaf-options leaf))
      (holds (equal (layout-model-requirement (layout-replace-leaf tree index leaf))
                    (layout-requirement pane))))))

;;; Space requirement options, section 29.3.1

(defun layout-lone-leaf (&rest options)
  (apply #'make-pane 'layout-leaf :descriptor nil options))

(defmacro layout-with-look-and-feel (() &body body)
  `(layout-with-frame (frame '(:leaf 0 0 0 0 0 0))
     (with-look-and-feel-realization ((frame-manager frame) frame)
       ,@body)))

(defproperty layout.options.unsupplied-limits
    ((width (gen-natural)) (height (gen-natural)))
    (:suite :mcclim.properties.layout
     :known-failure "unsupplied limits are 0 and +fill+, not the preferred size")
  (layout-with-look-and-feel ()
    (holds (equal (list width width width height height height)
                  (layout-requirement (layout-lone-leaf :width width :height height))))))

(defproperty layout.options.relative-limits
    ((width (gen-natural)) (shrink (gen-natural)) (stretch (gen-natural)))
    (:suite :mcclim.properties.layout
     :known-failure "a limit of the form (number :relative) signals an error")
  (layout-with-look-and-feel ()
    (holds (equal (list width (max 0 (- width shrink)) (+ width stretch))
                  (subseq (layout-requirement
                           (layout-lone-leaf :width width
                                             :min-width (list shrink :relative)
                                             :max-width (list stretch :relative)))
                          0 3)))))

(defproperty layout.options.change-spacing
    ((tree (gen-layout-box)) (key (gen-member :x-spacing :y-spacing)) (spacing (gen-natural)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((expected (if (eq key (if (member (first tree) '(:hbox :hrack))
                                  :x-spacing
                                  :y-spacing))
                      (list* (first tree) spacing (cddr tree))
                      tree)))
    (layout-with-pane (pane tree)
      (change-space-requirements pane key spacing)
      (holds (equal (layout-model-requirement expected) (layout-requirement pane))))))

(defproperty layout.options.change-both-spacings
    ((tree (gen-layout-box)) (spacing (gen-natural)))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "change-space-requirements ignores :spacing")
  (layout-with-pane (pane tree)
    (change-space-requirements pane :spacing spacing)
    (holds (equal (layout-model-requirement (list* (first tree) spacing (cddr tree)))
                  (layout-requirement pane)))))
