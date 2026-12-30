(cl:in-package #:clim-properties)

;;; The foreground, the background and the text style that a frame gives to its panes.

(defclass own-color-pane (climi::push-button-pane)
  ()
  (:default-initargs :background +yellow+))

(define-application-frame color-frame ()
  ((descriptors :initarg :descriptors :reader color-frame-descriptors))
  (:menu-bar nil)
  (:panes (first (make-color-pane 0))
          (second (make-color-pane 1))
          (third (make-color-pane 2)))
  (:layouts (all (vertically () first second third))
            (one (vertically () second))))

(defun display-color-text (frame stream)
  (declare (ignore frame))
  (write-string "abc" stream))

(defun make-color-pane (index)
  (apply #'make-pane (nth index (color-frame-descriptors *application-frame*))))

(defun gen-color-ink ()
  (gen-member nil +black+ +white+ +red+ +royalblue4+ +lemonchiffon+
              (make-gray-color .75) (make-gray-color .5) (make-gray-color .45)))

(defun gen-color-style ()
  (generator (or (gen-member nil '(nil :bold nil))
                 (tuple (gen-member :fix :serif) (gen-member :roman :bold) (gen-member 5 14)))))

(defun gen-color-kind ()
  (gen-member '(push-button :label "abc")
              '(toggle-button :label "abc" :value t)
              '(slider :value 3 :min-value 0 :max-value 9 :show-value-p t :label "abc")
              '(list-pane :items ("ab" "cdefg" "h") :value "h")
              '(option-pane :items ("ab" "cdefg" "h") :value "h")
              '(text-field :value "abc")
              '(scroll-bar :min-value 0 :max-value 9 :value 3 :thumb-size 3 :orientation :vertical)
              '(label-pane :label "abc")
              '(own-color-pane :label "abc")
              '(title-pane :title-string "abc")
              '(application-pane :display-function display-color-text)))

(defun gen-color-pane ()
  (generator (tuple (gen-color-kind) (gen-color-ink) (gen-color-ink) (gen-color-style))))

(defun gen-color-options ()
  (generator (tuple (gen-color-ink) (gen-color-ink) (gen-color-style))))

(defun color-descriptor (pane)
  (destructuring-bind (kind foreground background text-style) pane
    (append kind
            (and foreground (list :foreground foreground))
            (and background (list :background background))
            (and text-style (list :text-style (parse-text-style text-style))))))

(defun call-with-color-frame (function panes options &rest initargs)
  (let* ((*measured-texts* t)
         (port (find-port :server-path '(:null)))
         (frame (apply #'make-application-frame 'color-frame
                       :frame-manager (find-frame-manager :port port)
                       :descriptors (mapcar #'color-descriptor panes)
                       (append (loop for key in '(:foreground :background :text-style)
                                     for value in options
                                     when value collect key and collect value)
                               initargs)))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (funcall function frame))
      (destroy-frame frame))))

(defmacro with-color-frame ((frame panes options &rest initargs) &body body)
  `(call-with-color-frame (lambda (,frame) ,@body) ,panes ,options ,@initargs))

(defun color-frame-pane (frame index)
  (cdr (nth index (climi::frame-panes-for-layout frame))))

(defun set-frame-options (frame options)
  (destructuring-bind (foreground background text-style) options
    (setf (frame-foreground frame) foreground
          (frame-background frame) background
          (frame-text-style frame) text-style)))

;;; What is drawn, with the ground below each text.

(defvar *color-drawing* nil
  "A list whose rest collects (SHEET KIND INK TEXT-STYLE . GEOMETRY), last first, or NIL.")

(defun ink-value (ink)
  (typecase ink
    (color (multiple-value-list (color-rgb ink)))
    (climi::cursor-ink (ink-value (climi::indirect-ink-ink ink)))
    (t ink)))

(defun note-color-drawing (medium kind &rest geometry)
  (when *color-drawing*
    (let ((ink (medium-ink medium)))
      (push (list* (medium-sheet medium) kind
                   (ink-value (cond ((eq ink +foreground-ink+) (medium-foreground medium))
                                    ((eq ink +background-ink+) (medium-background medium))
                                    (t ink)))
                   (and (eq kind :text) (climi::medium-merged-text-style medium))
                   geometry)
            (rest *color-drawing*)))))

(defmethod medium-draw-text* :after
    ((medium clim-null:null-medium) string x y start end align-x align-y
     toward-x toward-y transform-glyphs)
  (declare (ignore align-x toward-x toward-y transform-glyphs))
  (note-color-drawing medium :text x (if (eq align-y :top) (1+ y) y)
                      (subseq (string string) start end)))

(defmethod medium-draw-rectangle* :after
    ((medium clim-null:null-medium) left top right bottom filled)
  (when filled
    (note-color-drawing medium :ground left top right bottom)))

(defmethod medium-draw-line* :after ((medium clim-null:null-medium) x1 y1 x2 y2)
  (note-color-drawing medium :edge x1 y1 x2 y2))

(defmethod medium-draw-lines* :after ((medium clim-null:null-medium) positions)
  (apply #'note-color-drawing medium :edge (coerce positions 'list)))

(defmethod medium-draw-polygon* :after
    ((medium clim-null:null-medium) positions closed filled)
  (declare (ignore closed filled))
  (apply #'note-color-drawing medium :edge (coerce positions 'list)))

(defun color-drawing (function)
  (let ((*color-drawing* (list :drawing)))
    (funcall function)
    (reverse (rest *color-drawing*))))

(defun color-picture (frame)
  (color-drawing
   (lambda ()
     (map-over-sheets (lambda (sheet)
                        (when (typep sheet 'climi::basic-pane)
                          (dispatch-repaint sheet +everywhere+)))
                      (frame-top-level-sheet frame)))))

(defun nameless-picture (frame)
  (mapcar (lambda (drawing) (cons (type-of (first drawing)) (rest drawing)))
          (color-picture frame)))

(defun check-visible-texts (frame)
  (let ((grounds '()))
    (loop for (sheet kind ink nil . geometry) in (color-picture frame)
          do (case kind
               (:ground (push (list* sheet ink geometry) grounds))
               (:text
                 (destructuring-bind (x y text) geometry
                   (let ((ground (find-if (lambda (ground)
                                            (destructuring-bind (other ink x1 y1 x2 y2) ground
                                              (declare (ignore ink))
                                              (and (eq sheet other)
                                                   (<= x1 x x2) (<= y1 y y2))))
                                          grounds)))
                     (holds (not (equalp ink (if ground
                                                 (second ground)
                                                 (ink-value (pane-background sheet)))))
                            "~S of ~S is drawn in the color ~S it stands on"
                            text sheet ink))))))))

(defun gave-unreadable-colors-p (pane options)
  "Whether the program gave PANE a color that is the other one it gave or the default beside it."
  (destructuring-bind ((class . arguments) foreground background text-style) pane
    (declare (ignore arguments text-style))
    (let ((background (or background (and (eq class 'own-color-pane) +yellow+))))
      (unless (or foreground background (member class '(list-pane text-field)))
        (setf foreground (first options)
              background (second options)))
      (and (or foreground background)
           (equalp (ink-value (or foreground +black+))
                   (ink-value (or background
                                  (if (member class '(list-pane text-field title-pane
                                                      application-pane))
                                      +white+
                                      climi::*3d-normal-color*))))))))

(defproperty layout.colors.order
    ((panes (tuple (gen-color-pane) (gen-color-pane) (gen-color-pane)))
     (options (gen-color-options)))
    (:suite :mcclim.properties.layout)
  (with-color-frame (frame panes options)
    (destructuring-bind (frame-foreground frame-background frame-style) options
      (loop for ((class) foreground background text-style) in panes
            for index from 0
            for pane = (climi::find-pane-of-type
                        (color-frame-pane frame index)
                        (find-class (case class
                                      ((own-color-pane title-pane application-pane) class)
                                      (t 'climi::basic-pane))))
            for given-background = (or background (and (eq class 'own-color-pane) +yellow+))
            unless (member class '(list-pane text-field))
              do (multiple-value-bind (wanted-foreground wanted-background)
                     (if (or foreground given-background)
                         (values foreground given-background)
                         (values frame-foreground frame-background))
                   (when wanted-foreground
                     (holds (eq wanted-foreground (pane-foreground pane))
                            "~S has the foreground ~S" pane (pane-foreground pane)))
                   (when wanted-background
                     (holds (eq wanted-background (pane-background pane))
                            "~S has the background ~S" pane (pane-background pane))))
                 (when (and frame-style (null text-style))
                   (let ((wanted (parse-text-style frame-style)))
                     (holds (eq (merge-text-styles wanted (pane-text-style pane))
                                (pane-text-style pane))
                            "~S has the text style ~S" pane (pane-text-style pane))))))))

;;; Panes in panes.

(define-application-frame nested-color-frame ()
  ((nest :initarg :nest :reader color-frame-nest))
  (:menu-bar nil)
  (:panes (holder (make-pane 'vrack-pane
                             :contents (list (if (color-frame-nest *application-frame*)
                                                 (make-color-nest *application-frame*)
                                                 (make-pane 'push-button :label "first"))))))
  (:layouts (default holder)))

(defun make-color-nest (frame)
  (labels ((make (panes)
             (destructuring-bind (pane . inner) panes
               (apply #'make-pane (append (color-descriptor pane)
                                          (and inner (list :contents (list (make inner)))))))))
    (make (color-frame-nest frame))))

(defun gen-color-container ()
  (generator (tuple (gen-member '(vrack-pane) '(hrack-pane) '(spacing-pane :thickness 2)
                                '(climi::raised-pane) '(outlined-pane :thickness 2)
                                '(label-pane :label "abc"))
                    (gen-color-ink) (gen-color-ink) (gen-color-style))))

(defun gen-color-leaf ()
  (generator (tuple (gen-member '(push-button :label "abc") '(label-pane :label "abc")
                                '(application-pane :display-function display-color-text))
                    (gen-color-ink) (gen-color-ink) (gen-color-style))))

(defun inherited-colors (kind around options)
  "What a pane of KIND takes when it gives no color. AROUND are the panes that hold it."
  (declare (ignore around))
  (destructuring-bind (foreground background style) options
    (declare (ignore style))
    (if (eq kind 'outlined-pane)
        (list foreground foreground)
        (list foreground background))))

(defun check-color-nest (panes options holder)
  (loop for around = '() then (cons descriptor around)
        for descriptor in panes
        for ((kind) foreground background style) = descriptor
        for pane = (first (sheet-children holder)) then (first (sheet-children pane))
        for (wanted-foreground wanted-background)
          = (if (or foreground background)
                (list foreground background)
                (inherited-colors kind around options))
        do (when wanted-foreground
             (holds (eq wanted-foreground (pane-foreground pane))
                    "~S has the foreground ~S" pane (pane-foreground pane)))
           (when wanted-background
             (holds (eq wanted-background (pane-background pane))
                    "~S has the background ~S" pane (pane-background pane)))
           (when (third options)
             (unless style
               (holds (eq (merge-text-styles (third options) (pane-text-style pane))
                          (pane-text-style pane))
                      "~S has the text style ~S" pane (pane-text-style pane))))
           (with-sheet-medium (medium pane)
             (holds (and (eq (medium-foreground medium) (pane-foreground pane))
                         (eq (medium-background medium) (pane-background pane)))
                    "The medium of ~S has other colors" pane))))

(defproperty layout.colors.nested-panes-ask-themselves-and-the-frame
    ((containers (list (gen-color-container) :min-length 1 :max-length 4))
     (leaf (gen-color-leaf))
     (options (gen-color-options))
     (while-it-runs (gen-boolean)))
    (:suite :mcclim.properties.layout)
  (destructuring-bind (foreground background style) options
    (let* ((panes (append containers (list leaf)))
           (frame (make-application-frame
                   'nested-color-frame
                   :frame-manager (find-frame-manager
                                   :port (find-port :server-path '(:null)))
                   :foreground foreground :background background :text-style style
                   :nest (if while-it-runs '() panes)))
           (*application-frame* frame))
      (unwind-protect
           (let ((holder (find-pane-named frame 'holder)))
             (enable-frame frame)
             (when while-it-runs
               (setf (slot-value frame 'nest) panes)
               (sheet-disown-child holder (first (sheet-children holder)))
               (with-look-and-feel-realization ((frame-manager frame) frame)
                 (sheet-adopt-child holder (make-color-nest frame))))
             (check-color-nest panes options holder))
        (destroy-frame frame)))))

(defproperty layout.colors.menus-follow-their-frame
    ((options (gen-color-options)) (new (gen-color-options))
     (own-foreground (gen-color-ink)) (own-background (gen-color-ink)))
    (:suite :mcclim.properties.layout)
  (let ((panes '(((application-pane) nil nil nil) ((push-button :label "abc") nil nil nil)
                 ((push-button :label "abc") nil nil nil))))
    (with-color-frame (frame panes options)
      (with-menu (menu (color-frame-pane frame 0))
        (when own-foreground
          (setf (pane-foreground menu) own-foreground))
        (when own-background
          (setf (pane-background menu) own-background))
        (dolist (options (list options new))
          (set-frame-options frame options)
          (destructuring-bind (foreground background)
              (if (or own-foreground own-background)
                  (list own-foreground own-background)
                  (subseq options 0 2))
            (when foreground
              (holds (eq foreground (pane-foreground menu))
                     "The menu has the foreground ~S" (pane-foreground menu)))
            (when background
              (holds (eq background (pane-background menu))
                     "The menu has the background ~S" (pane-background menu))))
          (when (third options)
            (holds (eq (merge-text-styles (third options) (pane-text-style menu))
                       (pane-text-style menu))
                   "The menu has the text style ~S" (pane-text-style menu)))
          (check-media-follow menu))))))

(defproperty layout.colors.texts-are-visible
    ((panes (tuple (gen-color-pane) (gen-color-pane) (gen-color-pane)))
     (options (gen-color-options))
     (armed (gen-integer-in 0 2)))
    (:suite :mcclim.properties.layout)
  (when (some (lambda (pane) (gave-unreadable-colors-p pane options)) panes)
    (discard))
  (with-color-frame (frame panes options)
    (let ((pane (color-frame-pane frame armed)))
      (when (typep pane 'gadget)
        (climi::arm-gadget pane)))
    (check-visible-texts frame)))

(defproperty layout.colors.setters-show-at-once
    ((panes (tuple (gen-color-pane) (gen-color-pane) (gen-color-pane)))
     (old (gen-color-options))
     (new (gen-color-options))
     (absent (gen-boolean))
     (reinitialize (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (with-color-frame (wanted panes new :current-layout 'all)
    (with-color-frame (frame panes old :current-layout (if absent 'one 'all))
      (let ((drawn (color-drawing (lambda ()
                                    (if reinitialize
                                        (reinitialize-instance
                                         frame :foreground (first new) :background (second new)
                                               :text-style (third new))
                                        (set-frame-options frame new))))))
        (map-over-sheets
         (lambda (sheet)
           (when (typep sheet 'climi::basic-pane)
             (with-sheet-medium (medium sheet)
               (holds (and (eq (medium-foreground medium) (pane-foreground sheet))
                           (eq (medium-background medium) (pane-background sheet)))
                      "The medium of ~S keeps its colors" sheet))))
         (frame-top-level-sheet frame))
        (unless (or absent (equalp (subseq old 0 2) (subseq new 0 2)))
          (loop for index below 3
                for (nil foreground background) in panes
                for pane = (color-frame-pane frame index)
                when (and (typep pane 'climi::push-button-pane)
                          (not (typep pane 'own-color-pane))
                          (not foreground) (not background))
                  do (holds (find pane drawn :key #'first) "~S is not drawn again" pane))))
      (dolist (each (list wanted frame))
        (dotimes (index 3)
          (let ((pane (color-frame-pane each index)))
            (when (typep pane 'application-pane)
              (write-line "word" pane)
              (finish-output pane)))))
      (when absent
        (setf (frame-current-layout frame) 'all))
      (let ((size (multiple-value-list
                   (bounding-rectangle-size (frame-top-level-sheet wanted)))))
        (layout-frame frame (first size) (second size)))
      (holds (nearly-equalp (nameless-picture wanted) (nameless-picture frame))
             "Another picture than with the options from the start"))))

(defproperty layout.colors.dialogs-take-them-from-the-calling-frame
    ((panes (tuple (gen-color-pane) (gen-color-pane) (gen-color-pane)))
     (options (gen-color-options))
     (new (gen-color-options)))
    (:suite :mcclim.properties.layout)
  (with-color-frame (wanted panes new)
    (with-color-frame (caller panes options)
      (with-color-frame (dialog panes '(nil nil nil) :calling-frame caller)
        (set-frame-options caller new)
        (loop for index below 3
              do (dolist (reader (list #'pane-foreground #'pane-background #'pane-text-style))
                   (let ((pane (color-frame-pane dialog index))
                         (other (color-frame-pane wanted index)))
                     (holds (eq (funcall reader pane) (funcall reader other))
                            "~S is ~S and not ~S" reader
                            (funcall reader pane) (funcall reader other)))))))))

(defproperty layout.colors.panes-without-a-frame-answer
    ((kind (gen-member 'climi::push-button-pane 'climi::label-pane 'title-pane
                       'climi::scroll-bar-pane 'application-pane)))
    (:suite :mcclim.properties.layout)
  (let ((pane (make-instance kind :frame nil)))
    (holds (typep (pane-foreground pane) 'color) "No foreground")
    (holds (typep (pane-background pane) 'color) "No background")
    (holds (text-style-p (pane-text-style pane)) "No text style")))

(defproperty layout.colors.recorded-output-follows-the-setter
    ((steps (list (or (tuple (gen-member :write) (gen-member nil +green+))
                      (tuple (gen-member :color) (gen-member +white+ +red+ +blue+)))
                  :min-length 1 :max-length 6))
     (of-frame (gen-boolean)))
    (:suite :mcclim.properties.layout)
  (let ((panes '(((application-pane :height 200) nil nil nil)
                 ((push-button :label "abc") nil nil nil)
                 ((push-button :label "abc") nil nil nil)))
        (inks '())
        (foreground +black+))
    (with-color-frame (frame panes '(nil nil nil))
      (let ((stream (color-frame-pane frame 0)))
        (loop for (operation ink) in steps
              do (ecase operation
                   (:write
                    (if ink
                        (with-drawing-options (stream :ink ink)
                          (write-line "abc" stream))
                        (write-line "abc" stream))
                    (finish-output stream)
                    (push ink inks))
                   (:color
                    (setf foreground ink)
                    (if of-frame
                        (setf (frame-foreground frame) ink)
                        (setf (pane-foreground stream) ink)))))
        (let ((wanted (loop for ink in (reverse inks)
                            collect (ink-value (or ink foreground))))
              (drawn (loop for (sheet kind ink)
                             in (color-drawing
                                 (lambda () (dispatch-repaint stream +everywhere+)))
                           when (and (eq sheet stream) (eq kind :text))
                             collect ink)))
          (holds (equalp wanted drawn) "The lines are ~S and not ~S" drawn wanted))))))

;;; Each body that is recorded has a medium of its own.

(defun medium-slots (medium)
  (loop for slot in (c2mop:class-slots (class-of medium))
        for name = (c2mop:slot-definition-name slot)
        collect (cons name (if (slot-boundp medium name) (slot-value medium name) :unbound))))

(defun medium-made-anew (stream outer)
  "A new medium of STREAM that gets the options of OUTER one by one."
  (let ((medium (climi::make-context-medium stream)))
    (setf (climi::graphics-state medium) outer)
    (setf (climi::followed-text-style medium) (or (climi::followed-text-style outer)
                                                  (climi::stream-own-text-style stream))
          (climi::text-style-bindings medium) (climi::text-style-bindings outer))
    medium))

(defun gen-body-steps ()
  "What a program does before and in bodies that are recorded one in the other."
  (generator (list (or (tuple (gen-member :body) (gen-boolean))
                       (tuple (gen-member :pane-foreground :frame-foreground :medium-foreground
                                          :medium-background :ink)
                              (gen-color-ink))
                       (tuple (gen-member :pane-style :bound-style :default-style) (gen-color-style))
                       (tuple (gen-member :unrecorded) (gen-member t))
                       (tuple (gen-member :move :clip :thickness) (gen-integer-in 1 9)))
                   :min-length 1 :max-length 8)))

(defun call-with-body-steps (steps frame stream)
  (when steps
    (destructuring-bind ((operation value) . more) steps
      (flet ((go-on () (call-with-body-steps more frame stream)))
        (ecase operation
          (:body
           (let ((outer (sheet-medium stream)))
             (with-output-recording-options (stream :record t :draw value)
               (let* ((medium (sheet-medium stream)) (found (medium-slots medium)))
                 (holds (not (eq medium outer)) "The body has the medium around it")
                 (loop for (name . wanted) in (medium-slots (medium-made-anew stream outer))
                       for slot = (cdr (assoc name found))
                       do (holds (equalp slot wanted) "~S is ~S and not ~S" name slot wanted)))
               (go-on))))
          (:pane-foreground (setf (pane-foreground stream) value) (go-on))
          (:frame-foreground (setf (frame-foreground frame) value) (go-on))
          (:medium-foreground (when value (setf (medium-foreground stream) value)) (go-on))
          (:medium-background (when value (setf (medium-background stream) value)) (go-on))
          (:ink (with-drawing-options (stream :ink (or value +red+)) (go-on)))
          (:pane-style (setf (pane-text-style stream) (and value (parse-text-style value))) (go-on))
          (:default-style
           (when value
             (setf (medium-default-text-style stream)
                   (merge-text-styles (parse-text-style value) *default-text-style*)))
           (go-on))
          (:unrecorded (with-output-recording-options (stream :record nil :draw value) (go-on)))
          (:bound-style (with-text-style (stream (parse-text-style value)) (go-on)))
          (:move (with-translation (stream value value) (go-on)))
          (:clip (with-drawing-options (stream :clipping-region (make-rectangle* 0 0 value 9))
                   (go-on)))
          (:thickness (with-drawing-options (stream :line-thickness value) (go-on))))))))

(defproperty layout.colors.a-body-has-a-medium-like-a-new-one
    ((steps (gen-body-steps)))
    (:suite :mcclim.properties.layout)
  (with-color-frame (frame '(((application-pane :height 200) nil nil nil)
                             ((push-button :label "abc") nil nil nil)
                             ((push-button :label "abc") nil nil nil))
                        '(nil nil nil))
    (call-with-body-steps steps frame (color-frame-pane frame 0))))

(defclass own-medium (climi::basic-medium)
  ((notes :reader own-medium-notes)))

(defmethod initialize-instance :after ((medium own-medium) &key)
  (setf (slot-value medium 'notes) (list medium)))

(defclass own-medium-pane (application-pane) ())

(defmethod climi::make-context-medium ((pane own-medium-pane))
  (make-instance 'own-medium :port (port pane) :stream pane))

(defproperty layout.colors.a-medium-of-a-program-is-made-for-each-body
    ((bodies (list (gen-boolean) :min-length 1 :max-length 5)))
    (:suite :mcclim.properties.layout)
  "The bodies are recorded one in the other, some of them are drawn too."
  (with-color-frame (frame '(((own-medium-pane :height 200) nil nil nil)
                             ((push-button :label "abc") nil nil nil)
                             ((push-button :label "abc") nil nil nil))
                        '(nil nil nil))
    (let ((stream (color-frame-pane frame 0)))
      (labels ((run (bodies)
                 (let ((medium (sheet-medium stream)))
                   (holds (typep medium 'own-medium))
                   (holds (eq medium (first (own-medium-notes medium)))
                          "The medium has the notes of another one"))
                 (when bodies
                   (with-output-recording-options (stream :record t :draw (first bodies))
                     (run (rest bodies))))))
        (run bodies)))))

(defparameter *recording-stream-kinds*
  '(application-pane interactor-pane title-pane pointer-documentation-pane :raster :ps :pdf :svg))

(defun call-with-recording-stream (kind function)
  (ecase kind
    (:raster (with-raster-image (stream) (funcall function stream)))
    (:ps (with-output-to-drawing-stream (stream :ps (make-broadcast-stream))
           (funcall function stream)))
    (:pdf (flexi-streams:with-output-to-sequence (output)
            (with-output-to-drawing-stream (stream :pdf output)
              (funcall function stream))))
    (:svg (with-output-to-drawing-stream (stream :svg nil :width 100 :height 80)
            (funcall function stream)))
    ((application-pane interactor-pane title-pane pointer-documentation-pane)
     (with-color-frame (frame `(((,kind) nil nil nil)
                                ((push-button :label "abc") nil nil nil)
                                ((push-button :label "abc") nil nil nil))
                           '(nil nil nil))
       (funcall function (color-frame-pane frame 0))))))

(defproperty layout.colors.our-recording-media-are-copied
    ((kind (apply #'gen-member *recording-stream-kinds*)))
    (:suite :mcclim.properties.layout)
  "A medium of another class than the one that is named is made anew for each body."
  (call-with-recording-stream
   kind
   (lambda (stream)
     (let ((made (class-of (climi::make-context-medium stream)))
           (named (climi::context-medium-class stream)))
       (holds (eq made named) "~S makes ~S and names ~S" kind made named)))))

(defproperty layout.colors.each-way-to-make-a-recording-medium-is-tested
    ((kinds (gen-member *recording-stream-kinds*)))
    (:suite :mcclim.properties.layout)
  (let ((classes (loop for method in (c2mop:generic-function-methods #'climi::make-context-medium)
                       for class = (first (c2mop:method-specializers method))
                       unless (eq (symbol-package (class-name class))
                                  (find-package '#:clim-properties))
                         collect class)))
    (dolist (kind kinds)
      (call-with-recording-stream
       kind
       (lambda (stream)
         (setf classes (remove-if (lambda (class) (typep stream class)) classes)))))
    (holds (null classes) "No kind of stream here is a ~S" classes)))

;;; Programs that use the names of the options for something of their own.

(define-application-frame own-accessors-frame ()
  ((foreground :initform +red+ :accessor frame-foreground)
   (background :initform +green+ :accessor frame-background)
   (text-style :initform '(:fix :bold 14) :accessor frame-text-style))
  (:menu-bar nil)
  (:panes (button (make-pane 'push-button :label "abc")))
  (:layouts (default button)))

(define-application-frame own-initargs-frame ()
  ((ink :initarg :foreground :reader own-ink)
   (ground :initarg :background :reader own-ground)
   (style :initarg :text-style :reader own-style))
  (:menu-bar nil)
  (:panes (button (make-pane 'push-button :label "abc")))
  (:layouts (default button)))

(defun call-with-own-frame (function class &rest initargs)
  (let ((frame (apply #'make-application-frame class
                      :frame-manager (find-frame-manager
                                      :port (find-port :server-path '(:null)))
                      initargs)))
    (unwind-protect (funcall function frame (find-pane-named frame 'button))
      (destroy-frame frame))))

(defproperty layout.colors.accessors-of-a-program-are-its-own
    ((ink (gen-member +red+ +blue+ +white+)) (style (gen-member '(:fix :bold 14) '(:serif nil 5))))
    (:suite :mcclim.properties.layout)
  (call-with-own-frame
   (lambda (frame pane)
     (let ((before (list (pane-foreground pane) (pane-background pane) (pane-text-style pane))))
       (setf (frame-foreground frame) ink
             (frame-background frame) ink
             (frame-text-style frame) style)
       (holds (equal (list ink ink style)
                     (list (frame-foreground frame) (frame-background frame)
                           (frame-text-style frame))))
       (holds (equal (list +black+ climi::*3d-normal-color*) (subseq before 0 2)))
       (holds (equal before
                     (list (pane-foreground pane) (pane-background pane)
                           (pane-text-style pane))))))
   'own-accessors-frame))

(defproperty layout.colors.initargs-of-a-program-reach-the-panes-too
    ((ink (gen-member +red+ +blue+ +white+)) (ground (gen-member +black+ +green+)))
    (:suite :mcclim.properties.layout)
  (let ((style (make-text-style :fix :bold 14)))
    (call-with-own-frame
     (lambda (frame pane)
       (holds (equal (list ink ground style)
                     (list (own-ink frame) (own-ground frame) (own-style frame))))
       (holds (equal (list ink ground style)
                     (list (pane-foreground pane) (pane-background pane)
                           (pane-text-style pane)))))
     'own-initargs-frame :foreground ink :background ground :text-style style)))

;;; Edges, and texts of inactive gadgets, are drawn in shades of the background.

(defun usual-greys ()
  (mapcar #'ink-value (list climi::*3d-dark-color* climi::*3d-normal-color*
                            climi::*3d-light-color* climi::*3d-inner-color*)))

(defun gen-strong-ink ()
  (gen-member +black+ +white+ +red+ +royalblue4+ +lemonchiffon+))

(defun gen-grey-pane ()
  "A gadget that is black on the usual grey without any option."
  (generator (tuple (gen-member '(push-button :label "abc")
                                '(toggle-button :label "abc" :value t)
                                '(slider :value 3 :min-value 0 :max-value 9
                                         :show-value-p t :label "abc")
                                '(option-pane :items ("ab" "cdefg" "h") :value "h")
                                '(scroll-bar :min-value 0 :max-value 9 :value 3 :thumb-size 3
                                             :orientation :vertical))
                    (gen-member nil) (gen-member nil) (gen-member nil))))

(defun deactivate-panes (frame)
  (map-over-sheets (lambda (sheet)
                     (when (typep sheet 'gadget)
                       (deactivate-gadget sheet)))
                   (frame-top-level-sheet frame)))

(defproperty layout.colors.inactive-texts-are-visible
    ((panes (tuple (gen-color-pane) (gen-color-pane) (gen-color-pane)))
     (options (gen-color-options)))
    (:suite :mcclim.properties.layout)
  (when (some (lambda (pane) (gave-unreadable-colors-p pane options)) panes)
    (discard))
  (with-color-frame (frame panes options)
    (deactivate-panes frame)
    (let ((visible (make-hash-table :test #'equal)))
      (loop for (sheet kind ink nil nil nil text) in (color-picture frame)
            when (eq kind :text)
              do (setf (gethash (list sheet text) visible)
                       (or (gethash (list sheet text) visible)
                           (not (equalp ink (ink-value (pane-background sheet)))))))
      (maphash (lambda (key seen)
                 (holds seen "The inactive text ~A of ~S cannot be seen" (second key) (first key)))
               visible))))

;;; Pictures as labels

(defun picture-label (kind width height)
  "A red picture of WIDTH by HEIGHT."
  (ecase kind
    (:pattern (make-pattern (make-array (list height width) :initial-element 0) (list +red+)))
    (:record
     (let ((label nil))
       (clime:with-output-to-drawing-stream (stream :raster :pattern :width 10 :height 10)
         (setf label (with-output-to-output-record (stream)
                       (draw-rectangle* stream 7 9 (+ 7 width) (+ 9 height) :ink +red+))))
       label))))

(defun fades-to-p (ink color)
  "Whether INK is COLOR with half of its opacity."
  (and (typep ink 'climi::uniform-compositum)
       (climi::design-equalp color (climi::compositum-ink ink))
       (= 1/2 (opacity-value (climi::compositum-mask ink)))))

(defproperty layout.colors.inactive-pictures-are-faded
    ((class (gen-member 'toggle-button 'push-button)) (kind (gen-member :pattern :record))
     (width (gen-integer-in 1 40)) (height (gen-integer-in 1 40)) (active (gen-boolean)))
    (:suite :mcclim.properties.layout)
  (let ((panes `(((,class :label ,(picture-label kind width height)) nil nil nil)
                 ((push-button :label "abc") nil nil nil)
                 ((push-button :label "abc") nil nil nil))))
    (with-color-frame (frame panes (list nil nil nil))
      (unless active
        (deactivate-panes frame))
      (let* ((button (color-frame-pane frame 0))
             (covers (loop for (sheet drawn ink nil . geometry) in (color-picture frame)
                           when (and (eq sheet button) (eq drawn :ground)
                                     (fades-to-p ink (pane-background button)))
                             collect geometry)))
        (holds (eq active (null covers)) "~S" covers)
        (loop for (left top right bottom) in covers
              do (holds (<= width (- right left)))
                 (holds (<= height (- bottom top))))))))

(defproperty layout.gadget.room-for-an-indicator
    ((kind (gen-member :pattern :record)) (width (gen-integer-in 1 40))
     (height (gen-integer-in 1 40)))
    (:suite :mcclim.properties.layout)
  (let ((panes `(((toggle-button :label ,(picture-label kind width height)) nil nil nil)
                 ((toggle-button :label "abc") nil nil nil)
                 ((push-button :label "abc") nil nil nil))))
    (with-color-frame (frame panes (list nil nil nil))
      (flet ((height-of (index)
               (space-requirement-height (compose-space (color-frame-pane frame index)))))
        (holds (<= (height-of 1) (height-of 0)))
        (holds (< height (height-of 0)))))))

(defproperty layout.colors.edges-are-shades-of-the-background
    ((panes (tuple (gen-grey-pane) (gen-grey-pane) (gen-grey-pane)))
     (foreground (gen-strong-ink)) (background (gen-strong-ink)) (active (gen-boolean)))
    (:suite :mcclim.properties.layout)
  (with-color-frame (frame panes (list foreground background nil))
    (unless active
      (deactivate-panes frame))
    (loop for (sheet kind ink) in (color-picture frame)
          do (holds (not (member ink (usual-greys) :test #'equalp))
                    "~S draws a ~(~A~) in the usual grey ~S" sheet kind ink))))

(defun visible-picture (frame)
  "The picture of FRAME without grounds that the next drawing of the same sheet covers."
  (loop for (drawing . later) on (color-picture frame)
        for (sheet kind nil nil . geometry) = drawing
        for next = (find sheet later :key #'first)
        unless (and (eq kind :ground) next (eq (second next) :ground)
                    (equal geometry (nthcdr 4 next)))
          collect (cons (type-of sheet) (rest drawing))))

(defproperty layout.colors.usual-grey-gives-the-usual-picture
    ((panes (tuple (gen-grey-pane) (gen-grey-pane) (gen-grey-pane))) (active (gen-boolean)))
    (:suite :mcclim.properties.layout)
  (flet ((picture (options)
           (with-color-frame (frame panes options)
             (unless active
               (deactivate-panes frame))
             (visible-picture frame))))
    (holds (equalp (picture '(nil nil nil))
                   (picture (list +black+ climi::*3d-normal-color* nil))))))

(define-application-frame bordered-frame () ()
  (:menu-bar nil)
  (:panes (button (make-pane 'push-button :label "abc")))
  (:layouts (default (raising () (lowering () (outlining () button))))))

(defproperty layout.colors.borders-follow-the-frame
    ((foreground (gen-strong-ink)) (background (gen-strong-ink)))
    (:suite :mcclim.properties.layout)
  (call-with-own-frame
   (lambda (frame button)
     (declare (ignore frame))
     (let* ((outlined (sheet-parent button))
            (lowered (sheet-parent outlined))
            (raised (sheet-parent lowered)))
       (holds (equal (list foreground background background)
                     (mapcar #'pane-background (list outlined lowered raised))))
       (dolist (pane (list lowered raised))
         (multiple-value-bind (dark normal light) (climi::frame-shades pane)
           (declare (ignore dark light))
           (holds (eq normal background))))))
   'bordered-frame :foreground foreground :background background))

(defun gen-strong-frame-ink ()
  (generator (or (gen-strong-ink) (gen-member nil))))

(defproperty layout.colors.shades-by-the-source-of-the-background
    ((own (gen-strong-frame-ink)) (given (gen-strong-frame-ink)) (copy-p (gen-boolean)))
    (:suite :mcclim.properties.layout)
  (let ((given (if (and given copy-p)
                   (multiple-value-call #'make-rgb-color (color-rgb given))
                   given)))
    (with-color-frame (frame `(((push-button :label "abc") nil ,own nil)
                               ((scroll-bar :min-value 0 :max-value 9 :value 3 :thumb-size 3)
                                nil ,own nil)
                               ((push-button :label "abc") nil nil nil))
                             (list +black+ given nil))
      (flet ((shades-p (index)
               (nth-value 4 (climi::frame-shades (color-frame-pane frame index)))))
        (holds (eq (and given (not own)) (shades-p 0)))
        (holds (eq (and given (not own)) (shades-p 1)))
        (holds (eq (and given t) (shades-p 2)))))))

;;; Changes in two processes at once, or during a repaint.

(defvar *color-hook* nil
  "A function that a HOOKED-COLOR-PANE calls once when it adopts colors or is painted, or NIL.")

(defclass hooked-color-pane (application-pane)
  ())

(defmethod climi::adopt-colors :before ((pane hooked-color-pane) foreground background)
  (declare (ignore foreground background))
  (when *color-hook*
    (funcall (shiftf *color-hook* nil))))

(defmethod handle-repaint :before ((pane hooked-color-pane) region)
  (declare (ignore region))
  (when *color-hook*
    (funcall (shiftf *color-hook* nil))))

(defun check-media-follow (pane)
  "Check the medium that paints PANE and the one that MEDIUM-BACKGROUND asks. For a stream that
records they are two, and each process has its own of the second kind."
  (let ((expected (list (pane-foreground pane) (pane-background pane) (pane-text-style pane))))
    (flet ((drawing (medium)
             (list (medium-foreground medium) (medium-background medium) (medium-text-style medium))))
      (holds (equal expected (drawing pane))
             "The pane has ~S, its medium ~S" expected (drawing pane))
      (alexandria:when-let ((medium (climi::%sheet-medium pane)))
        (holds (equal expected (drawing medium))
               "The pane has ~S, the medium that paints it ~S" expected (drawing medium))))))

(defun wait-for-medium-background (pane ink)
  "Wait until another process has given INK to the medium of PANE. That process cannot always
finish: this one can be repainting a stream, and then it holds the lock of the output history."
  (loop repeat 2000
        until (eq ink (medium-background pane))
        do (sleep 1/100)
        finally (holds (eq ink (medium-background pane)))))

(defproperty layout.colors.the-last-setter-wins
    ((old (gen-strong-ink)) (new (gen-strong-ink)) (last (gen-strong-ink))
     (during (gen-member :setter :repaint :update)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "In the case :UPDATE no repaint follows that could put a wrong color right."
  (when (eq old new)
    (discard))
  (with-color-frame (frame '(((push-button :label "abc") nil nil nil) ((push-button :label "abc") nil nil nil)
                             ((hooked-color-pane) nil nil nil))
                           (list nil old nil))
    (let ((pane (color-frame-pane frame 2))
          (process nil))
      (let ((*color-hook* (lambda ()
                            (setf process (start-own-process
                                           (lambda ()
                                             (setf (frame-background frame) last))))
                            (ecase during
                              ((:setter :update)
                               (holds (not (eq :late (join-own-process process :timeout 5
                                                                               :default :late)))
                                      "The other setter waits for this one"))
                              (:repaint
                               (wait-for-medium-background pane last))))))
        (ecase during
          (:setter (setf (frame-background frame) new))
          (:repaint (dispatch-repaint pane +everywhere+))
          (:update (climi::update-pane-colors pane :again t))))
      (holds process)
      (join-own-process process :timeout 60)
      (holds (eq last (frame-background frame)))
      (holds (eq last (pane-background pane)))
      (check-media-follow pane))))

(defproperty layout.colors.hidden-panes-of-dialogs-follow
    ((options (gen-color-options)) (new (gen-color-options)) (shown-before (gen-boolean)))
    (:suite :mcclim.properties.layout)
  (let ((panes '(((application-pane :display-function display-color-text) nil nil nil)
                 ((push-button :label "abc") nil nil nil)
                 ((push-button :label "abc") nil nil nil))))
    (with-color-frame (frame panes options)
      (with-color-frame (dialog panes '(nil nil nil) :calling-frame frame
                                                     :current-layout (if shown-before 'all 'one))
        (let ((pane (color-frame-pane dialog 0)))
          (setf (frame-current-layout dialog) 'one)
          (write-line "word" pane)
          (finish-output pane)
          (set-frame-options frame new)
          (holds (not (sheet-grafted-p pane)))
          (check-media-follow pane)
          (setf (frame-current-layout dialog) 'all)
          (holds (eq pane (color-frame-pane dialog 0)))
          (check-media-follow pane))))))

(defproperty layout.colors.media-of-other-processes-follow
    ((options (gen-color-options)) (new (gen-color-options))
     (own (gen-member :nothing :foreground :background :options)))
    (:suite :mcclim.properties.layout)
  (with-color-frame (frame '(((application-pane :display-function display-color-text) nil nil nil)
                             ((push-button :label "abc") nil nil nil)
                             ((push-button :label "abc") nil nil nil))
                           options)
    (let ((pane (color-frame-pane frame 0))
          (ink (make-rgb-color 1/10 2/10 3/10)))
      (flet ((change ()
               (call-in-own-process (lambda () (set-frame-options frame new)))
               (write-line "word" pane)))
        (write-line "word" pane)
        (check-media-follow pane)
        (ecase own
          (:nothing
           (change)
           (check-media-follow pane))
          (:options
           (with-drawing-options (pane :ink +red+)
             (change))
           (check-media-follow pane))
          (:foreground
           (setf (medium-foreground pane) ink)
           (change)
           (holds (eq ink (medium-foreground pane)))
           (holds (eq (pane-background pane) (medium-background pane))))
          (:background
           (setf (medium-background pane) ink)
           (change)
           (holds (eq ink (medium-background pane)))
           (holds (eq (pane-foreground pane) (medium-foreground pane)))))))))

(defun gen-unsuitable-ink ()
  "Names of inks that cannot be written to a file, and values that are no inks."
  (gen-member :flipping :other-flipping :background :foreground "red" 7))

(defun unsuitable-ink (name)
  (case name
    (:flipping +flipping-ink+)
    (:other-flipping (make-flipping-ink +blue+ +green+))
    (:background +background-ink+)
    (:foreground +foreground-ink+)
    (t name)))

(defproperty layout.colors.unsuitable-inks-change-nothing
    ((panes (tuple (gen-color-pane) (gen-color-pane) (gen-color-pane)))
     (options (gen-color-options)) (name (gen-unsuitable-ink))
     (key (gen-member :foreground :background)) (way (gen-member :setter :reinitialize :make)))
    (:suite :mcclim.properties.layout)
  (let ((ink (unsuitable-ink name)))
    (flet ((refused-p (function)
             (handler-case (progn (funcall function) nil)
               (error () t))))
      (if (eq way :make)
          (holds (refused-p (lambda ()
                              (make-application-frame 'color-frame :frame-manager nil
                                                                   :descriptors '() key ink))))
          (with-color-frame (frame panes options)
            (let ((before (nameless-picture frame)))
              (holds (refused-p (lambda ()
                                  (cond ((eq way :reinitialize)
                                         (reinitialize-instance frame key ink))
                                        ((eq key :foreground)
                                         (setf (frame-foreground frame) ink))
                                        (t
                                         (setf (frame-background frame) ink))))))
              (holds (equal (subseq options 0 2)
                            (list (frame-foreground frame) (frame-background frame))))
              (holds (nearly-equalp before (nameless-picture frame)))))))))
