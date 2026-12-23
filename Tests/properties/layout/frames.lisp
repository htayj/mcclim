(cl:in-package #:clim-properties)

(defun layout-frame-geometry (frame)
  (list* (cddr (layout-rectangle (frame-top-level-sheet frame)))
         (layout-geometry (frame-panes frame))))

(defun layout-fresh-geometry (tree &optional width height)
  (layout-with-frame (frame tree)
    (if width
        (layout-frame frame width height)
        (layout-frame frame))
    (layout-frame-geometry frame)))

;;; layout-frame, section 28.3

(defparameter *layout-frame-kinds* '(:leaf :box :table :grid :wrapper :restraining :scroller))

(defun gen-layout-frame-tree (&key (kinds *layout-frame-kinds*))
  (gen-layout-tree :depth 2 :kinds kinds
                   :contents '(:pane :pane :gap :fill :stretch :fixed :share)))

(defproperty layout.frame.preferred-size ((tree (gen-layout-tree)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame tree)
    (let ((preferred (mapcar #'first (layout-model tree))))
      (holds (equal preferred (first (layout-frame-geometry frame))))
      (layout-frame frame 7 7)
      (layout-frame frame)
      (holds (equal preferred (first (layout-frame-geometry frame)))))))

(defproperty layout.frame.resize-idempotent
    ((tree (gen-layout-frame-tree)) (width (gen-integer-in 0 300))
     (height (gen-integer-in 0 300)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame tree)
    (layout-frame frame width height)
    (let ((once (layout-frame-geometry frame)))
      (layout-frame frame width height)
      (holds (equal once (layout-frame-geometry frame))))))

(defun layout-check-restored (tree width height)
  (layout-with-frame (frame tree)
    (layout-frame frame)
    (let ((original (layout-frame-geometry frame)))
      (destructuring-bind (original-width original-height) (first original)
        (layout-frame frame width height)
        (layout-frame frame original-width original-height)
        (holds (equal original (layout-frame-geometry frame)))))))

(defproperty layout.frame.resize-restores
    ((tree (gen-layout-frame-tree :kinds (remove :scroller *layout-frame-kinds*)))
     (width (gen-integer-in 0 300)) (height (gen-integer-in 0 300)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-check-restored tree width height))

(defproperty layout.scroller.resize-restores
    ((tree (gen-layout-nested-scroller)) (width (gen-integer-in 0 300))
     (height (gen-integer-in 0 300)))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "the maximum of a scroller includes the current size of its child")
  (layout-check-restored tree width height))

;;; Changes to a live frame must lead to the geometry of a frame built anew.

(define-generator gen-layout-operation (&key (names '(:change :resize :relayout)))
    #'consp
  (chain ((name (apply #'gen-member names)))
    (ecase name
      (:change (generator (tuple :change (gen-natural) (gen-layout-leaf))))
      (:resize (generator (tuple :resize (gen-integer-in 1 200) (gen-integer-in 1 200))))
      (:relayout (generator (tuple :relayout)))
      (:select (generator (tuple :select (gen-member :first :second)))))))

(defun layout-run-operations (frame tree operations)
  "Perform OPERATIONS and return the tree and the frame size they lead to."
  (destructuring-bind (width height) (first (layout-frame-geometry frame))
    (loop for (name . arguments) in operations
          do (ecase name
               (:change
                (destructuring-bind (index leaf) arguments
                  (let* ((leaves (layout-leaves (frame-panes frame)))
                         (index (mod index (length leaves))))
                    (setf tree (layout-replace-leaf tree index leaf))
                    (apply #'change-space-requirements (nth index leaves)
                           (layout-leaf-options leaf)))))
               (:resize
                (setf (values width height) (values-list arguments))
                (layout-frame frame width height))
               (:relayout
                (layout-frame frame width height))))
    (values tree width height)))

(defun layout-check-history (tree operations)
  (layout-with-frame (frame tree)
    (multiple-value-bind (tree width height) (layout-run-operations frame tree operations)
      (holds (equal (layout-fresh-geometry tree width height)
                    (layout-frame-geometry frame))))))

(defproperty layout.frame.history
    ((tree (gen-layout-tree :depth 2 :kinds '(:leaf :box :table :wrapper)
                            :contents '(:pane :pane :share)))
     (operations (list (gen-layout-operation) :max-length 12)))
    (:suite :mcclim.properties.layout :cost :stateful)
  (layout-check-history tree operations))

(defproperty layout.frame.history-in-grid
    ((tree (gen-layout-table :kind :grid :max-spacing 0 :pane #'gen-layout-box))
     (operations (list (gen-layout-operation) :max-length 12)))
    (:suite :mcclim.properties.layout :cost :stateful
     :known-failure "a grid does not lay out a child again if its cell keeps its size")
  (layout-check-history tree operations))

(defproperty layout.restraining.outside-keeps
    ((before (gen-layout-leaf)) (inside (gen-layout-box)) (after (gen-layout-leaf))
     (index (gen-natural)) (leaf (gen-layout-leaf)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame `(:hbox 0 :left :top ,before (:restraining ,inside) ,after))
    (let* ((outside (layout-children (frame-panes frame)))
           (leaves (layout-leaves (second outside)))
           (original (mapcar #'layout-rectangle outside)))
      (setf (layout-frame-layout-count frame) 0)
      (apply #'change-space-requirements (nth (mod index (length leaves)) leaves)
             (layout-leaf-options leaf))
      (holds (zerop (layout-frame-layout-count frame)))
      (holds (equal original (mapcar #'layout-rectangle outside))))))

(defproperty layout.restraining.inside-follows
    ((inside (gen-layout-box)) (index (gen-natural)) (leaf (gen-layout-leaf)))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "a change inside a restraining pane does not lay out its contents")
  (layout-with-frame (frame `(:restraining ,inside))
    (let* ((leaves (layout-leaves (frame-panes frame)))
           (index (mod index (length leaves)))
           (box (first (layout-children (frame-panes frame)))))
      (destructuring-bind (width height) (layout-sizes box)
        (apply #'change-space-requirements (nth index leaves) (layout-leaf-options leaf))
        (holds (equal (layout-with-pane (fresh (layout-replace-leaf inside index leaf))
                        (layout-allocate-directly fresh width height)
                        (layout-geometry fresh))
                      (layout-geometry box)))))))

;;; Work done by one layout

(defmacro layout-counting (() &body body)
  "Run BODY and return the calls to allocate-space and compose-space it made."
  `(let ((*layout-allocations* 0) (*layout-compositions* 0))
     ,@body
     (values *layout-allocations* *layout-compositions*)))

(defun gen-layout-nest ()
  (generator
   (map (lambda (kinds leaf)
          (reduce (lambda (kind child)
                    (ecase kind
                      (:spacing `(:spacing 1 :left :top ,child))
                      (:hbox `(:hbox 0 :left :top ,child))
                      (:vrack `(:vrack 0 :left :top ,child))))
                  kinds :from-end t :initial-value leaf))
        (list (gen-member :spacing :hbox :vrack) :max-length 10)
        (gen-layout-leaf))))

(defproperty layout.work.resize-linear ((tree (gen-layout-nest)))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "a resize allocates space quadratically often in the depth of the panes")
  (layout-with-frame (frame tree)
    (multiple-value-bind (width height)
        (values-list (first (layout-frame-geometry frame)))
      (let ((panes (length (layout-panes (frame-panes frame)))))
        (holds (<= (layout-counting () (layout-frame frame (+ width 50) (+ height 50)))
                   (* 4 panes)))))))

(defproperty layout.work.relayout-linear ((tree (gen-layout-tree)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame tree)
    (let ((panes (length (layout-panes (frame-panes frame)))))
      (layout-frame frame 100 100)
      (multiple-value-bind (allocations compositions)
          (layout-counting () (layout-frame frame 100 100))
        (holds (<= allocations (* 4 panes)))
        (holds (<= compositions (* 8 panes)))))))

(defun layout-count-batched (frame changes &rest options)
  "The layouts of FRAME that a batch of CHANGES causes."
  (let ((leaves (layout-leaves (frame-panes frame))))
    (setf (layout-frame-layout-count frame) 0)
    (changing-space-requirements ()
      (loop for (index leaf) in changes
            do (apply #'change-space-requirements (nth (mod index (length leaves)) leaves)
                      (append options (layout-leaf-options leaf))))
      (holds (zerop (layout-frame-layout-count frame))))
    (layout-frame-layout-count frame)))

(defun gen-layout-changes ()
  (gen-layout-nonempty (lambda () (generator (tuple (gen-natural) (gen-layout-leaf))))))

(defproperty layout.batch.resize-frame ((tree (gen-layout-tree)) (changes (gen-layout-changes)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame tree)
    (holds (= 1 (layout-count-batched frame changes :resize-frame t)))))

(defproperty layout.batch.keep-frame-size
    ((tree (gen-layout-tree :kinds '(:leaf :box :wrapper))) (changes (gen-layout-changes)))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "a batch lays out the frame once for each changed pane")
  (layout-with-frame (frame tree)
    (holds (= 1 (layout-count-batched frame changes)))))

(defproperty layout.change.resize-frame
    ((tree (gen-layout-tree :kinds '(:leaf :box :wrapper))) (index (gen-natural))
     (leaf (gen-layout-leaf)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame tree)
    (let* ((leaves (layout-leaves (frame-panes frame)))
           (index (mod index (length leaves))))
      (setf (layout-frame-layout-count frame) 0)
      (apply #'change-space-requirements (nth index leaves)
             :resize-frame t (layout-leaf-options leaf))
      (holds (= 1 (layout-frame-layout-count frame)))
      (holds (equal (layout-fresh-geometry (layout-replace-leaf tree index leaf))
                    (layout-frame-geometry frame))))))

;;; Layouts, section 28.3

(defproperty layout.select.restores
    ((first-tree (gen-layout-tree :depth 2)) (second-tree (gen-layout-tree :depth 2)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame first-tree second-tree)
    (layout-frame frame)
    (let ((original (layout-frame-geometry frame)))
      (setf (frame-current-layout frame) :second)
      (holds (eq :second (frame-current-layout frame)))
      (setf (frame-current-layout frame) :first)
      (layout-frame frame)
      (holds (equal original (layout-frame-geometry frame))))))

(defproperty layout.select.uses-new-requirement
    ((first-tree (gen-layout-tree :depth 2)) (second-tree (gen-layout-tree :depth 2)))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "a new layout gets the size and limits of the previous one")
  (layout-with-frame (frame first-tree second-tree)
    (setf (frame-current-layout frame) :second)
    (layout-frame frame)
    (holds (equal (layout-fresh-geometry second-tree) (layout-frame-geometry frame)))))

(defproperty layout.select.keeps-frame-size
    ((first-tree (gen-layout-tree :depth 2)) (second-tree (gen-layout-tree :depth 2))
     (width (gen-integer-in 1 200)) (height (gen-integer-in 1 200)))
    (:suite :mcclim.properties.layout :cost :heavy
     :known-failure "a layout change resizes a frame without :resize-frame")
  (layout-with-frame (frame first-tree second-tree)
    (layout-frame frame width height)
    (setf (frame-current-layout frame) :second)
    (holds (equal (list width height) (first (layout-frame-geometry frame))))))

(defproperty layout.select.layouts-survive-disown ((tree (gen-layout-leaf)))
    (:suite :mcclim.properties.layout
     :known-failure "a disowned frame has no layouts")
  (let* ((frame (layout-make-frame tree))
         (layouts (frame-all-layouts frame)))
    (layout-call-with-frame frame
      (lambda (frame) (holds (equal layouts (frame-all-layouts frame)))))
    (layout-call-with-frame frame
      (lambda (frame) (holds (equal layouts (frame-all-layouts frame)))))))

;;; Frame states, section 28.5.2

(defun layout-next-state (state operation)
  "The state OPERATION leads to, or NIL if it does not apply to STATE."
  (if (eq state :disowned)
      (and (eq operation :adopt) :disabled)
      (ecase operation
        (:adopt nil)
        (:enable :enabled)
        (:disable :disabled)
        (:shrink :shrunk)
        (:disown :disowned))))

(defun layout-change-state (frame operation)
  (ecase operation
    (:adopt (adopt-frame (layout-null-manager) frame))
    (:enable (enable-frame frame))
    (:disable (disable-frame frame))
    (:shrink (shrink-frame frame))
    (:disown (disown-frame (or (frame-manager frame) (layout-null-manager)) frame))))

(defun layout-check-state (frame state)
  (let ((adopted (not (eq state :disowned)))
        (frames (frame-manager-frames (layout-null-manager))))
    (holds (eq state (frame-state frame)))
    (holds (eq adopted (and (frame-manager frame) t)))
    (holds (= (if adopted 1 0) (count frame frames)))
    (when adopted
      (holds (sheet-grafted-p (frame-top-level-sheet frame)))
      (when (member state '(:enabled :disabled))
        (holds (eq (eq state :enabled)
                   (and (sheet-enabled-p (frame-top-level-sheet frame)) t)))))))

(defun layout-discard-frame (frame)
  "Return the null port to a state without FRAME, whatever the state of FRAME is."
  (let ((manager (layout-null-manager))
        (sheet (frame-top-level-sheet frame)))
    (when (and sheet (sheet-parent sheet))
      (sheet-disown-child (sheet-parent sheet) sheet))
    (setf (slot-value manager 'climi::frames)
          (remove frame (frame-manager-frames manager)))))

(defun gen-layout-state-operation ()
  (gen-member :adopt :enable :disable :shrink :disown))

(defproperty layout.state.follows-model
    ((operations (list (gen-layout-state-operation) :max-length 40)))
    (:suite :mcclim.properties.layout :cost :stateful)
  (let* ((tree '(:hbox 2 :left :top (:leaf 0 5 9 0 5 9) (:leaf 1 3 :fill 1 3 :fill)))
         (frame (layout-make-frame tree))
         (original (layout-fresh-geometry tree))
         (state :disowned))
    (unwind-protect
         (dolist (operation operations)
           (let ((next (layout-next-state state operation))
                 (panes (and (frame-manager frame) (layout-panes (frame-panes frame)))))
             (when next
               (classify (list state operation))
               (layout-change-state frame operation)
               (setf state next)
               (layout-check-state frame state)
               (case operation
                 (:disown (holds (notany #'sheet-grafted-p panes)))
                 (:adopt (holds (equal original (layout-frame-geometry frame))))))))
      (layout-discard-frame frame))))

(defun layout-check-stays-disowned (operation used)
  (let ((frame (layout-make-frame '(:leaf 0 5 9 0 5 9))))
    (when used
      (layout-call-with-frame frame #'identity))
    (unwind-protect
         (progn
           (handler-case (layout-change-state frame operation)
             (error () (classify :error)))
           (layout-check-state frame :disowned))
      (layout-discard-frame frame))))

(defproperty layout.state.disowned-stays
    ((operation (gen-member :shrink :disown)) (used (gen-boolean)))
    (:suite :mcclim.properties.layout)
  (layout-check-stays-disowned operation used))

(defproperty layout.state.disowned-not-enabled
    ((operation (gen-member :enable :disable)) (used (gen-boolean)))
    (:suite :mcclim.properties.layout
     :known-failure "a disowned frame becomes enabled or disabled")
  (layout-check-stays-disowned operation used))

(defproperty layout.state.adopt-twice ((state (gen-member :disabled :enabled :shrunk)))
    (:suite :mcclim.properties.layout
     :known-failure "a frame adopted twice is listed twice and keeps its first sheet grafted")
  (let ((frame (layout-make-frame '(:leaf 0 5 9 0 5 9)))
        (manager (layout-null-manager)))
    (adopt-frame manager frame)
    (ecase state
      (:disabled)
      (:enabled (enable-frame frame))
      (:shrunk (shrink-frame frame)))
    (let ((sheet (frame-top-level-sheet frame)))
      (unwind-protect
           (progn
             (handler-case (adopt-frame manager frame)
               (error () (classify :error)))
             (holds (= 1 (count frame (frame-manager-frames manager))))
             (holds (or (eq sheet (frame-top-level-sheet frame))
                        (not (sheet-grafted-p sheet)))))
        (layout-discard-frame frame)
        (when (sheet-parent sheet)
          (sheet-disown-child (sheet-parent sheet) sheet))))))

(defproperty layout.state.transfer-preserves
    ((state (gen-member :disabled :enabled :shrunk)))
    (:suite :mcclim.properties.layout
     :known-failure "a new frame manager disables the frame")
  (layout-with-frame (frame '(:leaf 0 5 9 0 5 9))
    (ecase state
      (:disabled)
      (:enabled (enable-frame frame))
      (:shrunk (shrink-frame frame)))
    (let* ((port (port frame))
           (manager (make-instance (class-of (frame-manager frame)) :port port)))
      (setf (frame-manager frame) manager)
      (holds (eq manager (frame-manager frame)))
      (holds (eq state (frame-state frame))))))
