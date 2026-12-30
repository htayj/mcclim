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
    (:suite :mcclim.properties.layout :cost :heavy)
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
    (:suite :mcclim.properties.layout :cost :stateful)
  (layout-check-history tree operations))

(defproperty layout.frame.history-in-scroller
    ((inside (gen-layout-box)) (operations (list (gen-layout-operation) :max-length 12)))
    (:suite :mcclim.properties.layout :cost :stateful)
  (layout-check-history `(:hbox 0 :left :top (:scroller 100 100 ,inside)) operations))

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
    (:suite :mcclim.properties.layout :cost :heavy)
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
    (:suite :mcclim.properties.layout :cost :heavy)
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
    (holds (= 1 (layout-count-batched frame changes :resize-frame t)))
    (let ((leaves (length (layout-leaves (frame-panes frame)))))
      (loop for (index leaf) in changes
            do (setf tree (layout-replace-leaf tree (mod index leaves) leaf))))
    (holds (equal (layout-fresh-geometry tree) (layout-frame-geometry frame)))))

(defproperty layout.batch.keep-frame-size
    ((tree (gen-layout-tree :kinds '(:leaf :box :wrapper))) (changes (gen-layout-changes)))
    (:suite :mcclim.properties.layout :cost :heavy)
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
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame first-tree second-tree)
    (setf (frame-current-layout frame) :second)
    (layout-frame frame)
    (holds (equal (layout-fresh-geometry second-tree) (layout-frame-geometry frame)))))

(defproperty layout.select.keeps-frame-size
    ((first-tree (gen-layout-tree :depth 2)) (second-tree (gen-layout-tree :depth 2))
     (width (gen-integer-in 1 200)) (height (gen-integer-in 1 200)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-frame (frame first-tree second-tree)
    (layout-frame frame width height)
    (setf (frame-current-layout frame) :second)
    (holds (equal (list width height) (first (layout-frame-geometry frame))))))

(defproperty layout.select.layouts-survive-disown ((tree (gen-layout-leaf)))
    (:suite :mcclim.properties.layout)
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

(defproperty layout.state.setter-does-it
    ((steps (list (tuple (gen-member :enabled :disabled :shrunk) (gen-boolean)) :max-length 8)))
    (:suite :mcclim.properties.layout :cost :stateful)
  "(SETF FRAME-STATE) leaves the frame and its window as the function for the state does, also
when another process calls it."
  (flet ((states (function)
           (let ((frame (layout-make-frame '(:leaf 0 5 9 0 5 9))))
             (unwind-protect
                  (progn
                    (adopt-frame (layout-null-manager) frame)
                    (loop for (state other-process) in steps
                          do (if other-process
                                 (call-in-own-process (lambda () (funcall function frame state)))
                                 (funcall function frame state))
                          collect (list (frame-state frame)
                                        (and (sheet-enabled-p (frame-top-level-sheet frame)) t))))
               (layout-discard-frame frame)))))
    (holds (equal (states (lambda (frame state)
                            (unless (eq state (frame-state frame))
                              (ecase state
                                (:enabled (enable-frame frame))
                                (:disabled (disable-frame frame))
                                (:shrunk (shrink-frame frame))))))
                  (states (lambda (frame state)
                            (holds (eq state (setf (frame-state frame) state)))))))))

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
    (:suite :mcclim.properties.layout)
  (layout-check-stays-disowned operation used))

(defproperty layout.state.adopt-twice ((state (gen-member :disabled :enabled :shrunk)))
    (:suite :mcclim.properties.layout)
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
    (:suite :mcclim.properties.layout)
  (layout-with-frame (frame '(:leaf 0 5 9 0 5 9))
    (ecase state
      (:disabled)
      (:enabled (enable-frame frame))
      (:shrunk (shrink-frame frame)))
    (let* ((port (port frame))
           (manager (make-instance (class-of (frame-manager frame)) :port port))
           (icon (make-pattern #2A((0 1)) (list +red+ +blue+)))
           (sheet (frame-top-level-sheet frame)))
      (setf (client-setting frame :state) state
            (client-setting frame :icon) icon
            (frame-icon frame) icon)
      (holds (eq icon (sheet-icon sheet)))
      (setf (frame-manager frame) manager)
      (holds (eq manager (frame-manager frame)))
      (holds (eq manager (frame-parent frame)))
      (holds (eq (find-graft :port port) (graft frame)))
      (holds (eq icon (sheet-icon (frame-top-level-sheet frame))))
      (holds (eq icon (getf (climi::client-settings frame) :icon)))
      (holds (eq state (getf (climi::client-settings frame) :state)))
      (holds (eq state (frame-state frame))))))

(defproperty layout.frame.drag-through-a-wrapper
    ((x (gen-integer-in 5 50)) (y (gen-integer-in 5 50)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-wrapped (frame :application :scroll-bars nil)
    (layout-frame frame 100 100)
    (let* ((window (layout-wrapped-pane frame 'clim-stream-pane))
           (wrapper (make-instance 'standard-encapsulating-stream :stream window))
           (item (make-instance 'climi::ad-hoc-presentation :object 1 :type 'integer
                                 :single-box t :x1 0 :y1 0 :x2 10 :y2 12))
           (climi::*dragged-presentation* item)
           (climi::*drag-outline* nil))
      (multiple-value-bind (left top right bottom) (output-record-hit-detection-rectangle* item)
        (holds (and (<= left x right) (<= top y bottom))))
      (frame-drag-and-drop-feedback frame item wrapper 2 3 x y :highlight)
      (holds (equalp climi::*drag-outline* (list window (- x 2) (- y 3) (+ x 8) (+ y 9))))
      (with-output-to-string (plain)
        (frame-drag-and-drop-feedback frame item plain 2 3 x y :unhighlight)
        (holds climi::*drag-outline*))
      (frame-drag-and-drop-feedback frame item wrapper 2 3 x y :unhighlight)
      (holds (null climi::*drag-outline*)))))

(defproperty layout.window.help-keeps-the-stream-and-values
    ((width (gen-integer-in 50 200)) (height (gen-integer-in 50 200)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((clim-sys:*multiprocessing-p* nil) (window nil) (calls 0))
    (flet ((help (stream)
             (incf calls)
             (holds (eq stream window))
             (draw-rectangle* stream 0 0 width height)
             (values width height)))
      (unwind-protect
           (let ((result
                   (multiple-value-list
                    (invoke-with-output-to-drawing-stream
                     (lambda (stream)
                       (setf window stream)
                       (let ((frame (pane-frame stream)))
                         (holds (eq :enabled (frame-state frame)))
                         (frame-manager-display-help (frame-manager frame) frame stream #'help)))
                     '(:null) nil :width width :height height))))
             (holds (= calls 1))
             (holds (equal (list width height) result)))
        (when window (close window))))))

(defproperty layout.stream-pane.preedit-tracks-composition
    ((edits (list (gen-string-of "abc") :max-length 8)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-wrapped (frame :application :scroll-bars nil)
    (let* ((stream (layout-wrapped-pane frame 'clim-stream-pane))
           (port (port stream))
           (before (ime-composing-p port)))
      (unwind-protect
           (dolist (text (append edits '("")))
             (handle-event stream (make-instance 'window-ime-preedit-event
                                                 :sheet stream :text text))
             (holds (eq (plusp (length text)) (ime-composing-p port))))
        (setf (ime-composing-p port) before)))))

;;; Stream panes without a viewport

(defclass layout-stream-pane (application-pane) ())

(defmethod allocate-space :after ((pane layout-stream-pane) width height)
  (declare (ignore width height))
  (incf *layout-allocations*))

(defun layout-stream-axis (extent user limit)
  "The size, the least and the greatest size of a pane that shows EXTENT pixels."
  (let* ((size (case user
                 ((nil) 100)
                 (:compute (min extent (or limit +fill+)))
                 (t user)))
         (least (if user size 0))
         (most (max least (or limit +fill+))))
    (list (climi::clamp size least most) least most)))

(defun gen-layout-stream-options ()
  (generator (tuple (gen-member nil :compute 60) (gen-member nil 40 500))))

(defproperty layout.stream-pane.only-compute-follows-the-output
    ((across (gen-layout-stream-options)) (down (gen-layout-stream-options))
     (right (gen-integer-in 1 300)) (bottom (gen-integer-in 1 300))
     (more (gen-integer-in 0 200)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (destructuring-bind ((width max-width) (height max-height)) (list across down)
    (layout-with-wrapped (frame 'layout-stream-pane
                                :width width :max-width max-width
                                :height height :max-height max-height)
      (layout-frame frame 200 200)
      (let ((pane (layout-wrapped-pane frame 'clim-stream-pane)))
        (flet ((show (right bottom)
                 (prog1 (layout-counting ()
                          (draw-rectangle* pane 0 0 right bottom)
                          (finish-output pane))
                   (holds (equal (append (layout-stream-axis right width max-width)
                                         (layout-stream-axis bottom height max-height))
                                 (layout-requirement pane))))))
          (show right bottom)
          (holds (zerop (show right bottom)))
          (let ((before (layout-requirement pane))
                (allocations (show (+ right more) (+ bottom more))))
            (holds (eq (zerop allocations) (equal before (layout-requirement pane))))))))))

(define-application-frame layout-shared-scroller-frame ()
  ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (upper (make-pane 'application-pane))
          (lower (make-pane 'application-pane)))
  (:layouts (default (scrolling () (vertically () upper lower)))))

(defproperty layout.stream-pane.panes-that-share-a-scroller-grow
    ((heights (tuple (gen-integer-in 1 600) (gen-integer-in 1 600)))
     (widths (tuple (gen-integer-in 1 600) (gen-integer-in 1 600))))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-call-with-frame
   (make-application-frame 'layout-shared-scroller-frame)
   (lambda (frame)
     (layout-frame frame 200 200)
     (let ((panes (list (find-pane-named frame 'upper) (find-pane-named frame 'lower))))
       (loop for pane in panes
             for width in widths
             for height in heights
             do (draw-rectangle* pane 0 0 width height)
                (finish-output pane))
       (loop for pane in panes
             for width in widths
             for height in heights
             do (holds (region-contains-region-p (sheet-region pane)
                                                 (make-rectangle* 0 0 width height))))
       (holds (<= (reduce #'+ heights)
                  (second (layout-sizes (sheet-parent (first panes))))))))))

(defproperty layout.stream-pane.larger-window-shows-what-was-cut-off
    ((right (gen-integer-in 1 300)) (bottom (gen-integer-in 1 300)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-wrapped (frame 'application-pane)
    (layout-frame frame 50 50)
    (let ((pane (layout-wrapped-pane frame 'clim-stream-pane)))
      (draw-rectangle* pane 0 0 right bottom)
      (finish-output pane)
      (holds (equal '(50 50) (mapcar #'round (layout-sizes pane))))
      (layout-frame frame 300 300)
      (holds (region-contains-region-p (climi::sheet-visible-region pane)
                                       (stream-output-history pane)))
      (holds (region-equal (make-rectangle* 0 0 right bottom)
                           (bounding-rectangle (stream-output-history pane)))))))

(defproperty layout.stream-pane.kinds-that-follow-their-output
    ((type (gen-member 'title-pane 'command-menu-pane 'climi::accept-values-pane))
     (width (gen-member nil 60)) (right (gen-integer-in 1 300)) (bottom (gen-integer-in 1 300)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-with-wrapped (frame type :display-function nil :width (or width :compute))
    (layout-frame frame 200 200)
    (let ((pane (layout-wrapped-pane frame 'clim-stream-pane)))
      (draw-rectangle* pane 0 0 right bottom)
      (finish-output pane)
      (let ((size (or width right)))
        (holds (equal (list size size +fill+ bottom bottom bottom)
                      (layout-requirement pane)))))))

;;; The display before the window opens

(defvar *layout-display-time* t)

(define-application-frame layout-measured-frame ()
  ((shows :initarg :shows :reader layout-measured-shows
          :documentation "Functions of the pane, for WIDE and for TALL.")
   (calls :initform '() :accessor layout-measured-calls)
   (openings :initform 0 :accessor layout-measured-openings)
   (observer :initarg :observer :reader layout-measured-observer))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (wide (make-pane 'application-pane :width :compute
                                             :display-function 'layout-display-measured))
          (tall (make-pane 'application-pane :height :compute
                                             :display-time *layout-display-time*
                                             :display-function 'layout-display-measured)))
  (:layouts (default (vertically () wide tall))))

(defun layout-display-measured (frame pane)
  (push (list (pane-name pane) (frame-state frame)
              (layout-sizes pane)
              (list *standard-output* *application-frame* *standard-input* *query-io*
                    *pointer-documentation-output*
                    (medium-text-style pane) (medium-ink pane)
                    (multiple-value-list (text-size pane "Some text"))
                    (multiple-value-list (stream-cursor-position pane))))
        (layout-measured-calls frame))
  (funcall (funcall (if (eq (pane-name pane) 'wide) #'first #'second)
                    (layout-measured-shows frame))
           pane))

(defmethod read-frame-command ((frame layout-measured-frame) &key stream)
  (declare (ignore stream))
  (funcall (layout-measured-observer frame) frame)
  (frame-exit frame))

(defun layout-run-measured (shows observer &rest options)
  "Run a frame until it would read a command, call OBSERVER with it and return its value."
  (let ((result :not-observed))
    (run-frame-top-level
     (apply #'make-application-frame 'layout-measured-frame
            :shows shows
            :observer (lambda (frame) (setf result (funcall observer frame)))
            :frame-manager (layout-null-manager) options))
    (holds (not (eq result :not-observed)))
    result))

(defun layout-show-rectangle (width height)
  (lambda (pane) (draw-rectangle* pane 0 0 width height)))

(defun layout-calls-of (frame name)
  (reverse (remove name (layout-measured-calls frame) :key #'first :test-not #'eq)))

(defun layout-history (pane)
  (let ((records '()))
    (labels ((visit (record)
               (with-bounding-rectangle* (x1 y1 x2 y2) record
                 (push (list (type-of record) x1 y1 x2 y2) records))
               (map-over-output-records #'visit record)))
      (visit (stream-output-history pane)))
    (nreverse records)))

(defproperty layout.open.window-has-the-size-of-the-output
    ((width (gen-integer-in 1 300)) (height (gen-integer-in 1 300))
     (given (gen-member nil '(:width 150) '(:height 170) '(:width 150 :height 170))))
    (:suite :mcclim.properties.layout :cost :heavy)
  (apply #'layout-run-measured
         (list (layout-show-rectangle width 10) (layout-show-rectangle 10 height))
         (lambda (frame)
           (let* ((both (= 4 (length given)))
                  (final-width (getf given :width (max width 100)))
                  (wide (layout-calls-of frame 'wide))
                  (tall (layout-calls-of frame 'tall)))
             (holds (equal (list final-width (getf given :height (+ 100 height)))
                           (mapcar #'round (layout-sizes (frame-top-level-sheet frame)))))
             (holds (eq :enabled (frame-state frame)))
             (loop for name in '(wide tall)
                   for given-size in (list #'second #'first)
                   for calls in (list wide tall)
                   do (holds (= (funcall given-size (third (first (last calls))))
                                (funcall given-size
                                         (layout-sizes (find-pane-named frame name))))))
             (cond (both
                    (holds (equal '(:enabled) (mapcar #'second wide)))
                    (holds (equal '(:enabled) (mapcar #'second tall))))
                   (t
                    (holds (eq :disabled (second (first wide))))
                    (holds (eq :disabled (second (first tall))))
                    (holds (<= (length wide) 2))
                    (unless given
                      (holds (= 1 (length wide)))
                      (holds (= (if (< 100 width) 2 1) (length tall))))))))
         given))

(defproperty layout.open.display-is-like-any-other
    ((width (gen-integer-in 1 300)) (height (gen-integer-in 1 300)) (text (gen-ascii-string)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-run-measured
   (list (layout-show-rectangle width 10)
         (lambda (pane)
           (draw-rectangle* pane 0 0 10 height)
           (write-string text pane)
           (terpri pane)
           (present 42 'integer :stream pane)))
   (lambda (frame)
     (dolist (name '(wide tall))
       (let* ((pane (find-pane-named frame name))
              (ahead (layout-history pane))
              (seen (fourth (first (layout-calls-of frame name)))))
         (redisplay-frame-pane frame pane :force-p t)
         (holds (equal ahead (layout-history pane)))
         (let ((calls (layout-calls-of frame name)))
           (holds (eq :enabled (second (first (last calls)))))
           (holds (equalp seen (fourth (first (last calls)))))))))))

(defproperty layout.open.second-call-replaces-the-first
    ((width (gen-integer-in 1 300)) (*layout-display-time* (gen-member t :no-clear)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-run-measured
   (list (layout-show-rectangle width 10)
         (lambda (pane)
           (with-output-as-gadget (pane)
             (make-pane 'push-button :label "Button"))))
   (lambda (frame)
     (holds (= 1 (length (sheet-children (find-pane-named frame 'tall))))))))

(define-condition layout-display-error (error) ())

(defproperty layout.open.window-opens-after-an-error
    ((restart (gen-member 'climi::skip-redisplay 'climi::clear-pane 'abort))
     (failing (gen-member 'wide 'tall)) (width (gen-integer-in 1 300)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (flet ((show (name)
           (if (eq name failing)
               (lambda (pane)
                 (declare (ignore pane))
                 (error 'layout-display-error))
               (layout-show-rectangle width 10))))
    (handler-bind ((layout-display-error
                     (lambda (condition)
                       (invoke-restart (find-restart restart condition)))))
      (layout-run-measured
       (list (show 'wide) (show 'tall))
       (lambda (frame)
         (holds (eq :enabled (frame-state frame)))
         (holds (sheet-enabled-p (frame-top-level-sheet frame)))
         (let ((other (find-pane-named frame (if (eq failing 'wide) 'tall 'wide))))
           (holds (= width (bounding-rectangle-width (stream-output-history other))))))))))

(defclass layout-small-graft (clim-null:null-graft) ())

(defmethod graft-width ((graft layout-small-graft) &key units)
  (declare (ignore units))
  400)

(defmethod graft-height ((graft layout-small-graft) &key units)
  (declare (ignore units))
  300)

(defun layout-call-with-small-graft (function)
  (let* ((graft (find-graft :port (port (layout-null-manager))))
         (class (class-of graft)))
    (change-class graft 'layout-small-graft)
    (unwind-protect (funcall function)
      (change-class graft class))))

(defvar *layout-large-minimum* 0)

(define-application-frame layout-large-frame ()
  ((shown :initarg :shown :reader layout-large-shown)
   (observer :initarg :observer :reader layout-measured-observer))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (large (make-pane 'application-pane
                            :height :compute
                            :min-height *layout-large-minimum*
                            :display-function (lambda (frame pane)
                                                (funcall (layout-large-shown frame) pane))))
          (fixed (make-pane 'application-pane :height 50 :min-height 50 :max-height 50)))
  (:layouts (above (vertically () fixed large))
            (below (vertically () large fixed))))

(defmethod read-frame-command ((frame layout-large-frame) &key stream)
  (declare (ignore stream))
  (funcall (layout-measured-observer frame) frame)
  (frame-exit frame))

(defproperty layout.open.window-fits-on-the-screen
    ((height (gen-integer-in 1 900)) (layout (gen-member 'above 'below))
     (given (gen-member nil '(:height 600)))
     (*layout-large-minimum* (gen-member 0 :compute)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((observed nil))
    (layout-call-with-small-graft
     (lambda ()
       (run-frame-top-level
        (apply #'make-application-frame 'layout-large-frame
               :shown (layout-show-rectangle 10 height)
               :current-layout layout
               :frame-manager (layout-null-manager)
               :observer
               (lambda (frame)
                 (setf observed t)
                 (let* ((top (frame-top-level-sheet frame))
                        (fixed (find-pane-named frame 'fixed))
                        (window-height (second (layout-sizes top))))
                   (holds (= (round window-height)
                             (getf given :height (min 300 (+ 50 height)))))
                   (holds (= 50 (round (second (layout-sizes fixed)))))
                   (when (eql 0 *layout-large-minimum*)
                     (holds (region-contains-region-p
                             (sheet-region top)
                             (transform-region (sheet-delta-transformation fixed top)
                                               (sheet-region fixed)))))))
               given))))
    (holds observed)))

(defmethod climi::note-frame-enabled :after (manager (frame layout-measured-frame))
  (declare (ignore manager))
  (incf (layout-measured-openings frame)))

(defun layout-leave-display (frame way)
  (ecase way
    (:frame-exit (frame-exit frame))
    (:exit-frame (invoke-restart 'climi::exit-frame))
    (:return-to-top-level (invoke-restart 'climi::return-to-top-level))
    (:outer-restart (invoke-restart 'layout-leave))))

(defun layout-run-and-leave (way adopted leaving-pane &rest options)
  "Leave the first display of LEAVING-PANE by WAY. Return the frame, the values of its top
level, its state and how often its window opened, and a function that runs it again."
  (let* ((leaving t)
         (observed 0)
         (frame nil))
    (flet ((show (name width height)
             (lambda (pane)
               (draw-rectangle* pane 0 0 width height)
               (when (and leaving (eq name leaving-pane))
                 (setf leaving nil)
                 (layout-leave-display (pane-frame pane) way))))
           (run ()
             (multiple-value-list
              (restart-case (run-frame-top-level frame :port (port (layout-null-manager)))
                (layout-leave () :left)))))
      (setf frame (apply #'make-application-frame 'layout-measured-frame
                         :shows (list (show 'wide 250 10) (show 'tall 10 180))
                         :observer (lambda (frame)
                                     (incf observed)
                                     (holds (equal '(250 280)
                                                   (mapcar #'round
                                                           (layout-sizes
                                                            (frame-top-level-sheet frame)))))
                                     (dolist (name '(wide tall))
                                       (holds (= 1 (output-record-count
                                                    (stream-output-history
                                                     (find-pane-named frame name)))))))
                         :frame-manager (layout-null-manager)
                         :state (if adopted :disabled :disowned)
                         options))
      (let ((values (run)))
        (values frame values (frame-state frame) (layout-measured-openings frame)
                (lambda ()
                  (setf observed 0)
                  (run)
                  observed))))))

(defproperty layout.open.frame-is-left-before-its-window-opens
    ((way (gen-member :frame-exit :exit-frame :outer-restart))
     (adopted (gen-boolean))
     (leaving-pane (gen-member 'wide 'tall))
     (*layout-display-time* (gen-member t :no-clear)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (multiple-value-bind (frame returned state openings run-again)
      (layout-run-and-leave way adopted leaving-pane)
    (multiple-value-bind (usual-frame usual-returned usual-state usual-openings)
        (layout-run-and-leave way adopted leaving-pane :width 250 :height 280)
      (holds (equal usual-returned returned))
      (holds (eq usual-state state))
      (holds (= 1 usual-openings))
      (layout-disown usual-frame))
    (holds (zerop openings))
    (holds (eq (if adopted :disabled :disowned) state))
    (holds (= 1 (funcall run-again)))
    (holds (= 1 (layout-measured-openings frame)))
    (layout-disown frame)))

(defproperty layout.open.top-level-restart-opens-the-window
    ((adopted (gen-boolean)) (leaving-pane (gen-member 'wide 'tall))
     (*layout-display-time* (gen-member t :no-clear)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (multiple-value-bind (frame returned state openings)
      (layout-run-and-leave :return-to-top-level adopted leaving-pane)
    (declare (ignore returned))
    (holds (= 1 openings))
    (holds (eq (if adopted :disabled :disowned) state))
    (layout-disown frame)))

;;; What is left of a frame when its top level returns

(define-application-frame layout-leaving-frame ()
  ((leave :initarg :leave :reader layout-leaving-function)
   (runs :initform 0 :accessor layout-leaving-runs))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (shown (make-pane 'application-pane :width 50 :height 50)))
  (:layouts (default shown)))

(defmethod read-frame-command ((frame layout-leaving-frame) &key stream)
  (declare (ignore stream))
  (when (< 5 (incf (layout-leaving-runs frame)))
    (invoke-restart 'layout-leave))
  (funcall (layout-leaving-function frame) frame))

(defun layout-leave-by (way)
  (lambda (frame)
    (ecase way
      (:frame-exit (frame-exit frame))
      (:close-button
       (let ((sheet (frame-top-level-sheet frame)))
         (handle-event sheet (make-instance 'window-manager-delete-event :sheet sheet))))
      (:abort (invoke-restart 'layout-leave))
      (:error (handler-bind ((error (lambda (condition)
                                      (declare (ignore condition))
                                      (invoke-restart 'climi::exit-frame))))
                (error "The command failed"))))))

(defun layout-make-leaving-frame (state leave)
  (make-application-frame 'layout-leaving-frame :leave leave :state state
                                                :frame-manager (layout-null-manager)))

(defun layout-run (frame)
  (restart-case (run-frame-top-level frame :port (port (layout-null-manager)))
    (layout-leave ())))

(defproperty layout.run.frame-is-closed-when-its-top-level-returns
    ((before (gen-member :disowned :disabled :enabled :shrunk))
     (ways (list (gen-member :frame-exit :close-button :abort :error)
                 :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((remaining ways)
         (frame (layout-make-leaving-frame
                 before (lambda (frame) (funcall (layout-leave-by (pop remaining)) frame)))))
    (holds (eq before (frame-state frame)))
    (loop for number from 1 to (length ways)
          do (layout-run frame)
             (holds (= number (layout-leaving-runs frame)))
             (holds (eq (if (eq before :disowned) :disowned :disabled) (frame-state frame)))
             (holds (or (eq before :disowned)
                        (not (sheet-enabled-p (frame-top-level-sheet frame)))))
             (holds (null (climi::frame-process frame))))
    (layout-disown frame)))

(defvar *layout-gate* nil
  "In the process of a caller, a function to call after it has looked who runs the frame.")

(defun layout-call-with-gates (function)
  (sb-int:encapsulate 'climi::process-running-p 'layout-gate
                      (lambda (original process)
                        (prog1 (funcall original process)
                          (when *layout-gate*
                            (funcall (shiftf *layout-gate* nil))))))
  (unwind-protect (funcall function)
    (sb-int:unencapsulate 'climi::process-running-p 'layout-gate)))

(defun layout-wait (predicate seconds)
  (loop repeat (ceiling seconds 1/100)
        thereis (funcall predicate)
        do (sleep 1/100)))

(defproperty layout.run.one-of-two-processes-runs-the-frame
    ((before (gen-member :disowned :disabled :enabled)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((clim-sys:*multiprocessing-p* t)
         (arrived (list 0))
         (returned (list 0))
         (frame (layout-make-leaving-frame
                 before
                 (lambda (frame)
                   (layout-wait (lambda () (plusp (car returned))) 5)
                   (frame-exit frame)))))
    (flet ((gate ()
             (sb-ext:atomic-incf (car arrived))
             (layout-wait (lambda () (= 2 (car arrived))) 1/5)))
      (layout-call-with-gates
       (lambda ()
         (let ((processes
                 (loop repeat 2
                       collect (start-own-process
                                (lambda ()
                                  (let ((clim-sys:*multiprocessing-p* t) (*layout-gate* #'gate))
                                    (unwind-protect (layout-run frame)
                                      (sb-ext:atomic-incf (car returned)))))))))
           (mapc #'sb-thread:join-thread processes)
           (mapc #'join-own-process processes)))))
    (holds (= 1 (layout-leaving-runs frame)))
    (holds (eq (if (eq before :disowned) :disowned :disabled) (frame-state frame)))
    (layout-disown frame)))

(defproperty layout.run.second-call-returns-at-once
    ((before (gen-member :disowned :disabled :enabled :shrunk)) (other-process (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((answer '())
         (frame (layout-make-leaving-frame
                 before
                 (lambda (frame)
                   (flet ((call ()
                            (let ((clim-sys:*multiprocessing-p* t))
                              (multiple-value-list (layout-run frame)))))
                     (setf answer (if other-process
                                      (join-own-process (start-own-process #'call)
                                                        :timeout 5 :default :waits)
                                      (call))))
                   (holds (eq (if (eq before :shrunk) :shrunk :enabled) (frame-state frame)))
                   (frame-exit frame)))))
    (let ((clim-sys:*multiprocessing-p* t))
      (layout-run frame))
    (holds (equal '(nil) answer))
    (holds (= 1 (layout-leaving-runs frame)))
    (layout-disown frame)))

(defproperty layout.run.frame-of-a-dead-process-runs-again
    ((before (gen-member :disowned :disabled :enabled :shrunk)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((dead (start-own-process (constantly nil)))
        (frame (layout-make-leaving-frame before (layout-leave-by :frame-exit))))
    (sb-thread:join-thread dead)
    (setf (climi::frame-process frame) dead
          (climi::frame-runner frame) dead)
    (holds (null (climi::frame-process frame)))
    (layout-run frame)
    (holds (= 1 (layout-leaving-runs frame)))
    (layout-disown frame)))

;;; Stream panes with a size given alone, as CLIM on Genera lays them out: see
;;; genera/small-window.lisp and genera/small-window-more.lisp.

(define-application-frame layout-column-frame ()
  ((specs :initarg :specs :reader layout-column-specs))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:layouts (default (make-pane 'vbox-pane
                                :contents (mapcar (lambda (options)
                                                    (apply #'make-clim-stream-pane
                                                           :type 'application-pane options))
                                                  (layout-column-specs *application-frame*))))))

(defun layout-column-boxes (frame)
  "The boxes of the stream panes of FRAME from top to bottom."
  (let ((column (layout-wrapped-pane frame 'vbox-pane)))
    (sort (copy-list (sheet-children column)) #'< :key (lambda (box) (second (layout-rectangle box))))))

(defproperty layout.stream-pane.size-alone-is-the-least-size
    ((upper (gen-integer-in 80 400)) (lower (gen-integer-in 80 400))
     (scroll-bars (gen-member nil :both :vertical))
     (percent (gen-integer-in 10 200)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (layout-call-with-frame
   (make-application-frame 'layout-column-frame
                           :specs `((:height ,upper :scroll-bars ,scroll-bars)
                                    (:height ,lower :scroll-bars ,scroll-bars)
                                    (:scroll-bars ,scroll-bars)))
   (lambda (frame)
     (let* ((boxes (layout-column-boxes frame))
            (asked (mapcar (lambda (box) (nthcdr 3 (layout-requirement box))) boxes))
            (preferred (mapcar #'first asked))
            (least (mapcar #'second asked))
            (natural (reduce #'+ preferred))
            (height (round (* natural percent) 100)))
       (flet ((heights ()
                (mapcar (lambda (box) (fourth (layout-rectangle box))) boxes))
              (bottoms ()
                (mapcar (lambda (box)
                          (destructuring-bind (x y width height) (layout-rectangle box)
                            (declare (ignore x width))
                            (+ y height)))
                        boxes)))
         (holds (equal (list upper lower) (subseq preferred 0 2)))
         (holds (every (lambda (requirement) (>= (third requirement) +fill+)) asked))
         (if scroll-bars
             (holds (= (first least) (second least) (third least)))
             (holds (equal (list upper lower) (subseq least 0 2))))
         (holds (every (lambda (size wanted) (< (abs (- size wanted)) 1)) (heights) preferred))
         (layout-frame frame 300 height)
         (let ((got (heights)))
           (when (>= height (reduce #'+ least))
             (holds (every (lambda (bottom) (<= bottom (+ height 1))) (bottoms)))
             (holds (every (lambda (size smallest) (>= size (- smallest 1))) got least))
             (if (>= upper lower)
                 (holds (>= (first got) (- (second got) 1)))
                 (holds (>= (second got) (- (first got) 1))))
             (when (<= height natural)
               (let ((room (reduce #'+ (mapcar #'- preferred least)))
                     (missing (- natural height)))
                 (holds (every (lambda (size wanted smallest)
                                 (< (abs (- size (- wanted (if (plusp room)
                                                               (/ (* (- wanted smallest) missing) room)
                                                               0))))
                                    2))
                               got preferred least)))))
           (when (>= height natural)
             (holds (every (lambda (size wanted) (>= size (- wanted 1))) got preferred)))))))))

;;; The window opens after the :BEFORE methods of the top level

(define-application-frame layout-prepared-frame ()
  ((prepared :accessor layout-prepared-size)
   (action :initarg :action :reader layout-prepared-action)
   (notes :initform '() :accessor layout-prepared-notes))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (given (make-pane 'application-pane :width 60 :height 40
                                              :display-function 'layout-display-prepared))
          (computed (make-pane 'application-pane :width :compute :height :compute
                                                 :display-function 'layout-display-prepared)))
  (:layouts (given given) (computed computed)))

(define-application-frame layout-own-top-level-frame (layout-prepared-frame) ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (given (make-pane 'application-pane :width 60 :height 40
                                              :display-function 'layout-display-prepared))
          (computed (make-pane 'application-pane :width :compute :height :compute
                                                 :display-function 'layout-display-prepared)))
  (:layouts (given given) (computed computed)))

(defun layout-note-prepared (frame event &rest facts)
  (push (cons event facts) (layout-prepared-notes frame)))

(defun layout-notes-of (frame event)
  (loop for (each . facts) in (reverse (layout-prepared-notes frame))
        when (eq each event)
          collect facts))

(defun layout-display-prepared (frame pane)
  (layout-note-prepared frame :display (slot-boundp frame 'prepared))
  (when (slot-boundp frame 'prepared)
    (destructuring-bind (width height) (layout-prepared-size frame)
      (draw-rectangle* pane 0 0 width height))))

(defun layout-window-size (frame)
  (mapcar #'round (layout-sizes (frame-top-level-sheet frame))))

(defmethod climi::note-frame-enabled :after (manager (frame layout-prepared-frame))
  (declare (ignore manager))
  (layout-note-prepared frame :open (layout-window-size frame)))

(defmethod run-frame-top-level :before ((frame layout-prepared-frame) &key)
  (let ((pane (find-pane-named frame (frame-current-layout frame))))
    (layout-note-prepared frame :before (frame-state frame) (mapcar #'round (layout-sizes pane))))
  (setf (layout-prepared-size frame) (list 170 130))
  (when (eq (layout-prepared-action frame) :enable)
    (enable-frame frame)))

(defun layout-observe-prepared (frame)
  (layout-note-prepared frame :top-level (frame-state frame) (layout-window-size frame)))

(defmethod run-frame-top-level ((frame layout-own-top-level-frame) &key)
  (layout-observe-prepared frame))

(defmethod read-frame-command ((frame layout-prepared-frame) &key stream)
  (declare (ignore stream))
  (layout-observe-prepared frame)
  (frame-exit frame))

(defproperty layout.run.window-opens-after-the-before-methods
    ((class (gen-member 'layout-prepared-frame 'layout-own-top-level-frame))
     (before (gen-member :disowned :disabled :enabled :shrunk))
     (layout (gen-member 'given 'computed))
     (action (gen-member :nothing :enable)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((hidden (member before '(:disowned :disabled)))
         (opened-size (if (eq layout 'computed) '(170 130) '(60 40)))
         (frame (make-application-frame class :action action :state before
                                              :current-layout layout
                                              :frame-manager (layout-null-manager))))
    (run-frame-top-level frame :port (port (layout-null-manager)))
    (holds (every #'first (layout-notes-of frame :display)))
    (destructuring-bind ((state size)) (layout-notes-of frame :before)
      (holds (eq (if hidden :disabled before) state))
      (when (eq layout 'given)
        (holds (equal '(60 40) size))))
    (destructuring-bind ((state size)) (layout-notes-of frame :top-level)
      (holds (eq (if (and (eq before :shrunk) (eq action :nothing)) :shrunk :enabled) state))
      (when hidden
        (holds (equal opened-size size))
        (holds (equal (list (list opened-size)) (layout-notes-of frame :open)))
        (holds (equal '(:before :open :top-level)
                      (remove :display (mapcar #'first (reverse (layout-prepared-notes frame))))))))
    (layout-disown frame)))

;;; The panes while a frame is initialized

(defvar *layout-asking* nil
  "A function that the initialization of a LAYOUT-ASKING-FRAME calls with the frame and :AFTER or
:AROUND.")

(defvar *layout-panes-made* 0)

(define-application-frame layout-asking-frame ()
  ((size :initform 10 :accessor layout-asking-size))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (shown (progn
                   (incf *layout-panes-made*)
                   (make-pane 'application-pane :width (layout-asking-size *application-frame*)
                                                :height 20))))
  (:layouts (default shown)))

(defmethod initialize-instance :after ((frame layout-asking-frame) &key)
  (setf (layout-asking-size frame) 70)
  (funcall *layout-asking* frame :after))

(defmethod initialize-instance :around ((frame layout-asking-frame) &key)
  (call-next-method)
  (funcall *layout-asking* frame :around))

(defmethod read-frame-command ((frame layout-asking-frame) &key stream)
  (declare (ignore stream))
  (frame-exit frame))

(defun layout-ask-for-pane (frame way)
  (ecase way
    (:get-frame-pane (get-frame-pane frame 'shown))
    (:find-pane-named (find-pane-named frame 'shown))
    (:frame-panes (climi::find-pane-of-type (frame-panes frame) 'application-pane))))

(define-condition layout-initialization-error (error) ())

(defproperty layout.make.panes-are-found-while-the-frame-is-initialized
    ((ways (list (gen-member :get-frame-pane :find-pane-named :frame-panes) :max-length 3))
     (place (gen-member :after :around))
     (managed (gen-boolean))
     (failing (gen-boolean))
     (runs (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((manager (layout-null-manager))
         (climi::*default-frame-manager* manager)
         (*layout-panes-made* 0)
         (found '())
         (asked nil)
         (*layout-asking* (lambda (frame here)
                            (when (eq here place)
                              (setf asked frame)
                              (dolist (way ways)
                                (push (layout-ask-for-pane frame way) found))
                              (when failing
                                (error 'layout-initialization-error)))))
         (frame (handler-case (apply #'make-application-frame 'layout-asking-frame
                                     (and managed (list :frame-manager manager)))
                  (layout-initialization-error () nil))))
    (holds (= (length ways) (length found)))
    (holds (every (lambda (pane) (and pane (eq pane (first found)))) found))
    (holds (eq failing (null frame)))
    (when failing
      (holds (null (frame-manager asked)))
      (holds (not (member asked (frame-manager-frames manager)))))
    (when frame
      (let ((adopted (or managed (and ways t))))
        (holds (eq (if adopted :disabled :disowned) (frame-state frame)))
        (holds (= (if adopted 1 0) *layout-panes-made*))
        (when adopted
          (let ((pane (find-pane-named frame 'shown)))
            (holds (= 70 (round (first (layout-sizes pane)))))
            (when found
              (holds (eq pane (first found)))))))
      (when runs
        (run-frame-top-level frame)
        (holds (eq (if managed :disabled :disowned) (frame-state frame)))
        (holds (= 1 *layout-panes-made*)))
      (layout-disown frame))))
