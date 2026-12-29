(cl:in-package #:clim-properties)

;;; Setters of panes that are shown: the frame looks as if the pane had been made with
;;; the new value, and the window keeps its size.

(defvar *setter-drawing* nil
  "A list whose rest collects what is drawn, last first, or NIL.")

(defun note-setter-drawing (medium &rest operation)
  (when *setter-drawing*
    (push (list* (setter-sheet-name (medium-sheet medium))
                 (if (eq (medium-ink medium) +foreground-ink+)
                     (medium-foreground medium)
                     (medium-ink medium))
                 (medium-text-style medium) operation)
          (rest *setter-drawing*))))

(defvar *drawn-edges* nil
  "A list whose rest collects what each drawing covers as (LEFT TOP RIGHT BOTTOM), or NIL.")

(defun note-drawn-edges (left top right bottom)
  (when *drawn-edges*
    (push (list left top right bottom) (rest *drawn-edges*))))

(defun setter-sheet-name (sheet)
  (if (panep sheet) (pane-name sheet) (type-of sheet)))

(defmethod medium-draw-text* :before
    ((medium clim-null:null-medium) string x y start end align-x align-y
     toward-x toward-y transform-glyphs)
  (declare (ignore toward-x toward-y transform-glyphs))
  (note-setter-drawing medium :text (subseq (string string) start end) x y)
  (when *drawn-edges*
    (multiple-value-bind (width height cursor-dx cursor-dy ascent)
        (text-size medium string :start start :end end)
      (declare (ignore cursor-dx cursor-dy))
      (let ((left (ecase align-x
                    ((:left :baseline) x) (:center (- x (/ width 2))) (:right (- x width))))
            (top (ecase align-y
                   (:top y) (:center (- y (/ height 2))) (:bottom (- y height))
                   (:baseline (- y ascent)))))
        (note-drawn-edges left top (+ left width) (+ top height))))))

(defmethod medium-draw-polygon* :before
    ((medium clim-null:null-medium) coord-seq closed filled)
  (declare (ignore closed filled))
  (loop for (x y) on (coerce coord-seq 'list) by #'cddr
        do (note-drawn-edges x y x y)))

(defmethod medium-draw-ellipse* :before
    ((medium clim-null:null-medium) center-x center-y radius-1-dx radius-1-dy
     radius-2-dx radius-2-dy start-angle end-angle filled)
  (declare (ignore start-angle end-angle filled))
  (let ((width (max (abs radius-1-dx) (abs radius-2-dx)))
        (height (max (abs radius-1-dy) (abs radius-2-dy))))
    (note-drawn-edges (- center-x width) (- center-y height)
                      (+ center-x width) (+ center-y height))))

(defmethod medium-draw-rectangle* :before
    ((medium clim-null:null-medium) left top right bottom filled)
  (note-setter-drawing medium :rectangle left top right bottom filled))

;;; A text on the null medium is always one wide. While a setter is checked it is as wide as
;;; it is long, times the size of its text style.

(defvar *measured-texts* nil)

(defun text-measure (text-style)
  (let ((size (text-style-size (merge-text-styles text-style *default-text-style*))))
    (if (realp size) size 12)))

(macrolet ((define-measure (name &rest parameters)
             `(defmethod ,name :around
                  (text-style (medium clim-null:null-medium) ,@parameters)
                (declare (ignore ,@parameters))
                (if *measured-texts* (text-measure text-style) (call-next-method)))))
  (define-measure text-style-ascent)
  (define-measure text-style-descent)
  (define-measure text-style-character-width character))

(defmethod text-size :around
    ((medium clim-null:null-medium) string &key text-style (start 0) end)
  (if *measured-texts*
      (let* ((string (string string))
             (measure (text-measure (or text-style (medium-text-style medium))))
             (width (* measure (- (or end (length string)) start))))
        (values width (* 2 measure) width 0 measure))
      (call-next-method)))

(define-application-frame setter-frame ()
  ((descriptors :initarg :descriptors :reader setter-frame-descriptors)
   (direction :initarg :direction :reader setter-frame-direction))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:pane (let ((panes (loop for descriptor in (setter-frame-descriptors *application-frame*)
                            for name from 0
                            collect (apply #'make-pane (first descriptor) :name name
                                           (rest descriptor)))))
           (ecase (setter-frame-direction *application-frame*)
             (:row (make-pane 'hbox-pane :contents panes))
             (:column (make-pane 'vbox-pane :contents panes))))))

(defun call-with-setter-frame (function direction descriptors)
  (let* ((*measured-texts* t)
         (port (find-port :server-path '(:null)))
         (frame (make-application-frame 'setter-frame
                                        :frame-manager (find-frame-manager :port port)
                                        :direction direction :descriptors descriptors))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (funcall function frame))
      (destroy-frame frame))))

(defmacro with-setter-frame ((frame direction descriptors) &body body)
  `(call-with-setter-frame (lambda (,frame) ,@body) ,direction ,descriptors))

(defun setter-pane (frame name)
  (find name (sheet-children (frame-panes frame)) :key #'pane-name))

(defun setter-geometry (frame)
  (list (multiple-value-list (bounding-rectangle-size (frame-top-level-sheet frame)))
        (mapcar #'layout-rectangle (sheet-children (frame-panes frame)))))

(defun setter-size (frame)
  (first (setter-geometry frame)))

(defun drawn-in-setter-frame (function)
  "What FUNCTION draws, first to last."
  (let ((*setter-drawing* (list :drawing)))
    (funcall function)
    (reverse (rest *setter-drawing*))))

(defun setter-picture (frame)
  "What the panes of FRAME draw when all of them are painted."
  (drawn-in-setter-frame
   (lambda ()
     (dolist (pane (sheet-children (frame-panes frame)))
       (dispatch-repaint pane +everywhere+)))))

(defun nearly-equalp (first second)
  "EQUALP, but numbers may differ by what the rounding of floats leaves, and equal inks may be
different objects: an inactive gadget mixes its inks whenever it is painted."
  (cond ((and (numberp first) (numberp second))
         (< (abs (- first second)) 1/100))
        ((and (designp first) (designp second))
         (clime:design-equalp first second))
        ((and (consp first) (consp second))
         (and (nearly-equalp (car first) (car second))
              (nearly-equalp (cdr first) (cdr second))))
        (t
         (equalp first second))))

(defun check-setter-frame (direction descriptors new-descriptors change &key other-process)
  "CHANGE sets the panes of a shown frame made with DESCRIPTORS so that it should look like
one made with NEW-DESCRIPTORS and laid out in the same window."
  (with-setter-frame (frame direction descriptors)
    (let* ((size (setter-size frame))
           (drawing (drawn-in-setter-frame
                     (if other-process
                         (lambda ()
                           (let ((cell *setter-drawing*))
                             (call-in-own-process
                              (lambda ()
                                (let ((*setter-drawing* cell) (*measured-texts* t))
                                  (funcall change frame))))))
                         (lambda () (funcall change frame)))))
           (geometry (setter-geometry frame))
           (picture (setter-picture frame)))
      (holds (equalp size (setter-size frame)) "The window changed its size")
      (with-setter-frame (fresh direction new-descriptors)
        (apply #'layout-frame fresh size)
        (holds (nearly-equalp (setter-geometry fresh) geometry))
        (holds (nearly-equalp (setter-picture fresh) picture)))
      (loop for name from 0
            for old in descriptors
            for new in new-descriptors
            for painted = (find name drawing :key #'first)
            for own-picture = (remove name picture :key #'first :test-not #'eql)
            unless (equal old new)
              do (holds (if own-picture painted drawing) "Pane ~D was not painted" name)
                 (holds (subsetp own-picture drawing :test #'nearly-equalp)
                        "Pane ~D was painted with an old value or place" name)))))

(defun gen-setter-label ()
  (gen-string-of "abc WM" :max-length 20))

(defun gen-label-button ()
  (generator
   (map (lambda (class label width)
          `(,class :label ,label ,@(when width `(:width ,width))))
        (gen-member 'push-button 'toggle-button)
        (gen-setter-label)
        (gen-member nil nil nil 30))))

(defun descriptor-with (descriptor &rest options)
  (list* (first descriptor)
         (loop with rest = (copy-list (rest descriptor))
               for (key value) on options by #'cddr
               do (setf (getf rest key) value)
               finally (return rest))))

(defproperty layout.setter.label
    ((direction (gen-member :row :column))
     (first (gen-label-button))
     (others (list (gen-label-button) :max-length 4))
     (texts (tuple (gen-setter-label) (gen-setter-label)))
     (index (gen-natural))
     (other-process (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((descriptors (cons first others))
         (index (mod index (length descriptors)))
         (new (copy-list descriptors)))
    (setf (nth index new)
          (descriptor-with (nth index new) :label (alexandria:lastcar texts)))
    (check-setter-frame direction descriptors new
                        (lambda (frame)
                          (dolist (text texts)
                            (setf (gadget-label (setter-pane frame index)) text)))
                        :other-process other-process)))

(defproperty layout.setter.same-label ((button (gen-label-button)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (with-setter-frame (frame :row (list button))
    (let ((label (getf (rest button) :label)))
      (holds (null (drawn-in-setter-frame
                    (lambda ()
                      (setf (gadget-label (setter-pane frame 0)) (copy-seq label)))))))))

;;; Colors and text styles

(defun gen-setter-pane ()
  (gen-member '(push-button :label "abc")
              '(push-button :label "abc" :width 90)
              '(toggle-button :label "abc" :value t)
              '(slider :value 3 :min-value 0 :max-value 9 :show-value-p t :label "abc")
              '(list-pane :items ("ab" "cdefg" "h") :value "h")
              '(option-pane :items ("ab" "cdefg" "h") :value "h")
              '(text-field :value "abc def")
              '(text-editor :value "abc def" :ncolumns 9 :nlines 2)
              '(label-pane :label "abc")))

(defun gen-setter-style ()
  (generator (tuple (gen-member :fix :serif) (gen-member :roman :bold) (gen-member 5 9 14))))

(defun check-pane-setter (setter option direction descriptors values index other-process
                          &key (key #'identity))
  (let* ((index (mod index (length descriptors)))
         (new (copy-list descriptors)))
    (setf (nth index new) (descriptor-with (nth index new) option
                                             (funcall key (alexandria:lastcar values))))
    (check-setter-frame direction descriptors new
                        (lambda (frame)
                          (dolist (value values)
                            (funcall setter value (setter-pane frame index))))
                        :other-process other-process)))

(defproperty layout.setter.text-style
    ((direction (gen-member :row :column))
     (first (gen-setter-pane))
     (others (list (gen-setter-pane) :max-length 3))
     (styles (tuple (gen-setter-style) (gen-setter-style)))
     (index (gen-natural))
     (other-process (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (check-pane-setter #'(setf pane-text-style) :text-style direction (cons first others)
                     styles index other-process
                     :key (lambda (style) (apply #'make-text-style style))))

(defproperty layout.setter.foreground
    ((direction (gen-member :row :column))
     (first (gen-setter-pane))
     (others (list (gen-setter-pane) :max-length 3))
     (inks (tuple (gen-member +red+ +blue+) (gen-member +green+ +yellow+)))
     (index (gen-natural))
     (other-process (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (check-pane-setter #'(setf pane-foreground) :foreground direction (cons first others)
                     inks index other-process))

(defproperty layout.setter.editable
    ((first (gen-member '(text-field :value "abc") '(text-editor :value "abc")))
     (others (list (gen-setter-pane) :max-length 2))
     (old (gen-boolean))
     (other-process (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (check-pane-setter #'(setf silica:gadget-editable-p) :editable-p :row
                     (cons (descriptor-with first :editable-p old) others)
                     (list (not old)) 0 other-process))

;;; Settings of gadgets

(defun gadget-setting (name)
  "The setter for NAME, its option, its values, and gadgets that have it."
  (ecase name
    (:active
     (values #'(setf gadget-active-p) :active '(t nil)
             '((push-button :label "abc") (toggle-button :label "abc" :value t)
               (slider :value 3 :min-value 0 :max-value 9)
               (list-pane :items ("ab" "cdefg") :value "ab"))))
    (:orientation
     (values #'(setf gadget-orientation) :orientation '(:vertical :horizontal)
             '((slider :value 3 :min-value 0 :max-value 9 :show-value-p t)
               (scroll-bar :value 3 :min-value 0 :max-value 9)
               (radio-box :choices ("a" "bcd" "ef")) (check-box :choices ("a" "bcd")))))
    (:alignment
     (values #'(setf silica:gadget-alignment) :align-x '(:left :center :right)
             '((push-button :label "abc" :width 90) (toggle-button :label "abc" :width 200))))
    (:indicator-type
     (values #'(setf gadget-indicator-type) :indicator-type '(:one-of :some-of)
             '((toggle-button :label "abc" :value t))))
    (:columns
     (values #'(setf silica:gadget-columns) :ncolumns '(5 9 20 nil)
             '((text-editor :value "abc" :nlines 2))))
    (:lines
     (values #'(setf silica:gadget-lines) :nlines '(1 2 5 nil)
             '((text-editor :value "abc" :ncolumns 9))))
    ((:min-value :max-value)
     (values (if (eq name :min-value) #'(setf gadget-min-value) #'(setf gadget-max-value))
             name (if (eq name :min-value) '(0 1 -20) '(9 4 1000))
             '((slider :value 3 :min-value 0 :max-value 9)
               (slider :value 3 :min-value 0 :max-value 9 :show-value-p t)
               (scroll-bar :value 3 :min-value 0 :max-value 9 :thumb-size 2))))))

(defun gen-gadget-setting ()
  (gen-member :active :orientation :alignment :indicator-type :columns :lines
              :min-value :max-value))

(defproperty layout.setter.gadget-setting
    ((name (gen-gadget-setting))
     (which (gen-natural)) (old (gen-natural)) (new (tuple (gen-natural) (gen-natural)))
     (direction (gen-member :row :column))
     (others (list (gen-setter-pane) :max-length 2))
     (other-process (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (classify name)
  (multiple-value-bind (setter option values gadgets) (gadget-setting name)
    (flet ((pick (index list)
             (elt list (mod index (length list)))))
      (check-pane-setter setter option direction
                         (cons (descriptor-with (pick which gadgets) option (pick old values))
                               others)
                         (loop for index in new collect (pick index values))
                         0 other-process))))

(defproperty layout.setter.same-gadget-setting
    ((name (gen-gadget-setting)) (which (gen-natural)) (index (gen-natural)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (multiple-value-bind (setter option values gadgets) (gadget-setting name)
    (let ((value (elt values (mod index (length values))))
          (gadget (elt gadgets (mod which (length gadgets)))))
      (with-setter-frame (frame :row (list (descriptor-with gadget option value)))
        (holds (null (drawn-in-setter-frame
                      (lambda ()
                        (funcall setter value (setter-pane frame 0))))))))))

(defproperty layout.setter.text-size-is-checked
    ((option (gen-member :ncolumns :nlines))
     (value (gen-member nil 0 1 7 5/2 2.5 -1 :many "3" '(3 :line))))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The setter takes what the option takes, and changes nothing for anything else."
  (with-setter-frame (frame :row '((text-editor :value "abc" :ncolumns 9 :nlines 2)
                                   (push-button :label "abc")))
    (let* ((pane (setter-pane frame 0))
           (goodp (typep value '(or null (real 0))))
           (geometry (setter-geometry frame))
           (picture (setter-picture frame)))
      (flet ((takes-p (function)
               (handler-case (progn (funcall function) t)
                 (type-error () nil)))
             (size ()
               (if (eq option :ncolumns)
                   (silica:gadget-columns pane)
                   (silica:gadget-lines pane))))
        (let ((old (size)))
          (holds (eq goodp (takes-p (lambda () (make-pane 'text-editor option value)))))
          (holds (eq goodp (takes-p (lambda ()
                                      (if (eq option :ncolumns)
                                          (setf (silica:gadget-columns pane) value)
                                          (setf (silica:gadget-lines pane) value))))))
          (holds (eql (if goodp value old) (size)))
          (unless goodp
            (holds (equalp geometry (setter-geometry frame)))
            (holds (nearly-equalp picture (setter-picture frame))))
          (holds (typep (compose-space pane) 'space-requirement)))))))

;;; The contents of a scroller, and labels around a pane

(defun gen-scrolled-pane ()
  (generator (map (lambda (pane size) (append pane size))
                  (gen-setter-pane)
                  (gen-member '() '(:width 300 :height 20) '(:width 20 :height 200)
                              '(:width 250 :height 300)))))

(define-application-frame scroller-setter-frame ()
  ((contents :initarg :contents :reader setter-frame-contents)
   (scroll-bars :initarg :scroll-bars :reader setter-frame-scroll-bars)
   (direction :initarg :direction :reader setter-frame-direction))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:pane (let ((panes (list (make-pane 'scroller-pane
                                       :name :scroller :width 100 :height 80
                                       :scroll-bars (setter-frame-scroll-bars *application-frame*)
                                       :contents (list (make-pane
                                                        'climi::viewport-pane
                                                        :contents (list (make-scrolled-pane
                                                                         *application-frame*)))))
                            (make-pane 'push-button :label "abc" :name :beside))))
           (ecase (setter-frame-direction *application-frame*)
             (:row (make-pane 'hbox-pane :contents panes))
             (:column (make-pane 'vbox-pane :contents panes))))))

(defun make-scrolled-pane (frame &optional (descriptor (setter-frame-contents frame)))
  (with-look-and-feel-realization ((frame-manager frame) frame)
    (apply #'make-pane (first descriptor) :name :contents (rest descriptor))))

(defun call-with-scroller-frame (function &rest initargs)
  (let* ((*measured-texts* t)
         (port (find-port :server-path '(:null)))
         (frame (apply #'make-application-frame 'scroller-setter-frame
                       :frame-manager (find-frame-manager :port port) initargs))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (funcall function frame (setter-pane frame :scroller)))
      (destroy-frame frame))))

(defun scroller-bars (scroller)
  (remove nil (list (silica:scroller-pane-vertical-scroll-bar scroller)
                    (silica:scroller-pane-horizontal-scroll-bar scroller))))

(defun scroller-look (frame scroller)
  "The places of all panes in FRAME, the scroll bars, and what is drawn."
  (let ((places '()))
    (map-over-sheets (lambda (sheet)
                       (push (list (type-of sheet) (layout-rectangle sheet)) places))
                     (frame-panes frame))
    (list places
          (loop for bar in (scroller-bars scroller)
                collect (list (gadget-min-value bar) (gadget-max-value bar) (gadget-value bar)
                              (climi::scroll-bar-thumb-size bar)))
          (setter-picture frame))))

(defproperty layout.setter.scroller-contents
    ((direction (gen-member :row :column)) (scroll-bars (gen-member t :vertical :horizontal nil))
     (old (gen-scrolled-pane)) (new (tuple (gen-scrolled-pane) (gen-scrolled-pane)))
     (scrolled (gen-boolean)) (other-process (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The scroller looks and scrolls like one made with the new contents."
  (flet ((next-page (scroller)
           (dolist (bar (scroller-bars scroller))
             (climi::scroll-page-callback bar -1))))
    (call-with-scroller-frame
     (lambda (frame scroller)
       (when scrolled
         (scroll-extent (silica:pane-contents scroller) 40 30))
       (let* ((size (multiple-value-list
                     (bounding-rectangle-size (frame-top-level-sheet frame))))
              (drawing
                (drawn-in-setter-frame
                 (lambda ()
                   (let ((cell *setter-drawing*))
                     (flet ((change ()
                              (let ((*setter-drawing* cell) (*measured-texts* t))
                                (dolist (descriptor new)
                                  (setf (silica:pane-contents scroller)
                                        (make-scrolled-pane frame descriptor))))))
                       (if other-process
                           (call-in-own-process #'change)
                           (change)))))))
              (look (scroller-look frame scroller)))
         (holds (subsetp (remove :contents (third look) :key #'first :test-not #'eql)
                         drawing :test #'nearly-equalp)
                "The new contents were not painted")
         (next-page scroller)
         (call-with-scroller-frame
          (lambda (fresh fresh-scroller)
            (apply #'layout-frame fresh size)
            (holds (nearly-equalp (scroller-look fresh fresh-scroller) look))
            (next-page fresh-scroller)
            (holds (nearly-equalp (scroller-look fresh fresh-scroller)
                                  (scroller-look frame scroller))
                   "The scroll bars do not scroll the new contents"))
          :direction direction :scroll-bars scroll-bars :contents (second new))))
     :direction direction :scroll-bars scroll-bars :contents old)))

(defun sorted-look (frame scroller)
  "The look of FRAME, whatever the order in which SCROLLER got its scroll bars."
  (destructuring-bind (places bars picture) (scroller-look frame scroller)
    (flet ((sorted (list)
             (sort (copy-list list) #'string< :key #'prin1-to-string)))
      (list (sorted places) bars (sorted picture)))))

(defproperty layout.setter.scroll-bars
    ((direction (gen-member :row :column))
     (old (gen-member t :vertical :horizontal nil)) (new (gen-member t :vertical :horizontal nil))
     (exchange (gen-boolean)) (contents (gen-scrolled-pane)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "A scroller whose bars are taken away, added or exchanged is like one made with the new ones."
  (call-with-scroller-frame
   (lambda (frame scroller)
     (flet ((bar-for (orientation old-bar)
              (cond ((not (member new (list orientation t))) nil)
                    ((and old-bar (not exchange)) old-bar)
                    (t (with-look-and-feel-realization ((frame-manager frame) frame)
                         (make-pane 'scroll-bar))))))
       (let ((size (multiple-value-list
                    (bounding-rectangle-size (frame-top-level-sheet frame)))))
         (setf (silica:scroller-pane-vertical-scroll-bar scroller)
               (bar-for :vertical (silica:scroller-pane-vertical-scroll-bar scroller))
               (silica:scroller-pane-horizontal-scroll-bar scroller)
               (bar-for :horizontal (silica:scroller-pane-horizontal-scroll-bar scroller)))
         (call-with-scroller-frame
          (lambda (fresh fresh-scroller)
            (apply #'layout-frame fresh size)
            (holds (nearly-equalp (sorted-look fresh fresh-scroller) (sorted-look frame scroller)))
            (dolist (scroller (list scroller fresh-scroller))
              (dolist (bar (scroller-bars scroller))
                (climi::scroll-page-callback bar -1)))
            (holds (nearly-equalp (sorted-look fresh fresh-scroller) (sorted-look frame scroller))
                   "The new scroll bars do not scroll"))
          :direction direction :scroll-bars new :contents contents))))
   :direction direction :scroll-bars old :contents contents))

(defproperty layout.setter.viewport-region
    ((x (gen-integer-in -20 300)) (y (gen-integer-in -20 400))
     (size (gen-integer-in 1 50)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The region is what SCROLL-EXTENT shows from the same corner, and the scroll bars follow."
  (flet ((look (function)
           (call-with-scroller-frame
            (lambda (frame scroller)
              (let* ((contents (silica:pane-contents scroller))
                     (viewport (pane-viewport contents)))
                (funcall function contents viewport)
                (cons (multiple-value-list
                       (bounding-rectangle* (viewport-viewport-region viewport)))
                      (scroller-look frame scroller))))
            :direction :row :scroll-bars t
            :contents '(push-button :label "abc" :width 250 :height 300))))
    (holds (nearly-equalp (look (lambda (contents viewport)
                                  (declare (ignore viewport))
                                  (scroll-extent contents x y)))
                          (look (lambda (contents viewport)
                                  (declare (ignore contents))
                                  (setf (viewport-viewport-region viewport)
                                        (make-bounding-rectangle x y (+ x size) (+ y size)))))))))

(define-application-frame labelled-setter-frame ()
  ((label :initarg :label :reader setter-frame-label)
   (scroll-bars :initarg :scroll-bars :reader setter-frame-scroll-bars)
   (borders :initarg :borders :reader setter-frame-borders))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (output (make-clim-stream-pane
                   :name 'output :width 100 :height 50
                   :label (setter-frame-label *application-frame*)
                   :scroll-bars (setter-frame-scroll-bars *application-frame*)
                   :borders (setter-frame-borders *application-frame*)))
          (beside :push-button :label "abc"))
  (:layouts (default (vertically () output beside))))

(defun call-with-labelled-frame (function &rest initargs)
  (let* ((*measured-texts* t)
         (port (find-port :server-path '(:null)))
         (frame (apply #'make-application-frame 'labelled-setter-frame
                       :frame-manager (find-frame-manager :port port) initargs))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (funcall function frame (climi::find-pane-of-type (frame-panes frame)
                                                            'clim-stream-pane)))
      (destroy-frame frame))))

(defun labelled-look (frame)
  (let ((places '()))
    (map-over-sheets (lambda (sheet)
                       (push (list (type-of sheet) (layout-rectangle sheet)) places))
                     (frame-panes frame))
    (list places (setter-picture frame))))

(defproperty layout.setter.window-label
    ((old (gen-setter-label)) (new (gen-setter-label))
     (scroll-bars (gen-member nil t :vertical)) (borders (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (call-with-labelled-frame
   (lambda (frame stream)
     (let ((size (multiple-value-list (bounding-rectangle-size (frame-top-level-sheet frame)))))
       (holds (equal old (window-label stream)))
       (let ((drawing (drawn-in-setter-frame (lambda () (setf (window-label stream) new)))))
         (holds (equal new (window-label stream)))
         (holds (eq (equal old new) (null drawing))
                "The label was not painted, or for nothing"))
       (holds (null (drawn-in-setter-frame (lambda () (setf (window-label stream) new)))))
       (let ((look (labelled-look frame)))
         (call-with-labelled-frame
          (lambda (fresh stream)
            (declare (ignore stream))
            (apply #'layout-frame fresh size)
            (holds (nearly-equalp (labelled-look fresh) look)))
          :label new :scroll-bars scroll-bars :borders borders))))
   :label old :scroll-bars scroll-bars :borders borders))

;;; Deactivation

(defvar *gadget-calls* '())

(defun note-gadget-call (gadget &rest arguments)
  (declare (ignore gadget))
  (push arguments *gadget-calls*))

(defun gen-pressed-gadget ()
  (gen-member '(push-button :label "abc" :activate-callback note-gadget-call)
              '(toggle-button :label "abc" :value nil :value-changed-callback note-gadget-call)
              '(slider :value 50 :min-value 0 :max-value 100 :orientation :horizontal
                       :value-changed-callback note-gadget-call :drag-callback note-gadget-call)
              '(scroll-bar :value 50 :min-value 0 :max-value 100 :thumb-size 20
                           :orientation :vertical :height 200
                           :value-changed-callback note-gadget-call
                           :drag-callback note-gadget-call)
              '(clim-extensions:box-adjuster-gadget)))

(defun send-pointer-event (pane class x y)
  (multiple-value-bind (x y) (transform-position (sheet-native-transformation pane) x y)
    (handle-event pane
                  (if (subtypep class 'pointer-button-event)
                      (make-instance class :sheet pane :pointer (port-pointer (port pane))
                                           :button +pointer-left-button+
                                           :x x :y y :modifier-state 0)
                      (make-instance class :sheet pane :pointer (port-pointer (port pane))
                                           :button-state 0 :x x :y y :modifier-state 0)))))

(defproperty layout.gadget.deactivation-ends-a-press
    ((gadget (gen-pressed-gadget)) (dragged (gen-integer-in 0 9))
     (released-while-inactive (gen-boolean)) (setter (gen-boolean)) (leaves (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "What the pointer does after an activation has nothing to do with the press before. A toggle
button changes at each release above it, so the pointer leaves it first."
  (with-setter-frame (frame :row `((push-button :label "a") ,gadget (push-button :label "b")))
    (let* ((pane (setter-pane frame 1)) (*gadget-calls* '())
           (leaves (or leaves (typep pane 'toggle-button))))
      (multiple-value-bind (x y) (bounding-rectangle-center* pane)
        (flet ((send (class distance &optional (pane pane))
                 (send-pointer-event pane class (+ x distance) (+ y distance))))
          (send 'pointer-enter-event 0)
          (send 'pointer-button-press-event 0)
          (unless (zerop dragged)
            (send 'pointer-motion-event dragged))
          (setf *gadget-calls* '())
          (if setter
              (setf (gadget-active-p pane) nil)
              (deactivate-gadget pane))
          (when released-while-inactive
            (send 'pointer-button-release-event dragged))
          (activate-gadget pane)
          (let ((value (when (typep pane 'value-gadget) (gadget-value pane)))
                (geometry (setter-geometry frame)))
            (send 'pointer-enter-event 0)
            (send 'pointer-motion-event 5)
            (when leaves
              (send 'pointer-exit-event 0))
            (send 'pointer-button-release-event 5)
            (holds (null *gadget-calls*))
            (holds (equalp geometry (setter-geometry frame)))
            (when value
              (holds (eql value (gadget-value pane))))
            (with-setter-frame (fresh :row `((push-button :label "a")
                                             ,(if (typep pane 'value-gadget)
                                                  (descriptor-with gadget :value value)
                                                  gadget)
                                             (push-button :label "b")))
              (when (zerop dragged)
                (holds (nearly-equalp (setter-geometry fresh) geometry)))
              (unless leaves
                (send 'pointer-enter-event 0 (setter-pane fresh 1)))
              (flet ((picture (frame)
                       (remove 1 (setter-picture frame) :key #'first :test-not #'eql)))
                (holds (nearly-equalp (picture fresh) (picture frame)))))))))))

(defclass failing-client () ())

(define-condition client-failure (error) ())

(defmethod note-gadget-activated ((client failing-client) gadget)
  (declare (ignore gadget))
  (error 'client-failure))

(defmethod note-gadget-deactivated ((client failing-client) gadget)
  (declare (ignore gadget))
  (error 'client-failure))

(defproperty layout.gadget.failing-client-leaves-no-old-look
    ((gadget (gen-member '(push-button :label "abc") '(toggle-button :label "abc")
                         '(slider :value 3 :min-value 0 :max-value 9 :show-value-p t)
                         '(list-pane :items ("ab" "cdefg") :value "ab")
                         '(radio-box :choices ("a" "bcd"))))
     (active (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "An error of the client reaches the caller, and the gadget looks as it is."
  (with-setter-frame (frame :row (list gadget))
    (let ((pane (setter-pane frame 0)))
      (when active
        (deactivate-gadget pane))
      (setf (slot-value pane 'climi::client) (make-instance 'failing-client))
      (let ((drawing (drawn-in-setter-frame
                      (lambda ()
                        (holds (handler-case (progn (setf (gadget-active-p pane) active) nil)
                                 (client-failure () t)))))))
        (holds (eq active (gadget-active-p pane)))
        (when (typep pane 'radio-box)
          (dolist (child (sheet-children pane))
            (holds (eq active (gadget-active-p child)))))
        (holds drawing "Nothing was painted")
        (holds (subsetp (setter-picture frame) drawing :test #'nearly-equalp))))))

;;; Labels that are not there

(defproperty layout.gadget.missing-label-is-empty
    ((class (gen-member 'push-button 'toggle-button 'climi::menu-button-pane
                        'climi::label-pane 'title-pane))
     (others (list (gen-setter-pane) :max-length 2)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (flet ((look (label)
           (with-setter-frame (frame :row (cons (list class (if (eq class 'title-pane)
                                                                :title-string
                                                                :label)
                                                      label)
                                                others))
             (list (setter-geometry frame) (setter-picture frame)
                   (when (eq class 'title-pane)
                     (drawn-in-setter-frame
                      (lambda ()
                        (climi::display-title frame (setter-pane frame 0)))))))))
    (holds (nearly-equalp (look "") (look nil)))))

(defproperty layout.gadget.slider-stays-in-its-space
    ((orientation (gen-member :vertical :horizontal))
     (min-label (gen-member nil "a" "abcd")) (max-label (gen-member nil "a" "abcd"))
     (tick-marks (gen-member nil 2 5)) (show-value-p (gen-boolean))
     (value (gen-integer-in 0 100)) (active (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (with-setter-frame (frame :row `((slider :min-value 0 :max-value 100 :value ,value
                                           :active ,active
                                           :orientation ,orientation
                                           :min-label ,min-label :max-label ,max-label
                                           :number-of-tick-marks ,tick-marks
                                           :show-value-p ,show-value-p)))
    (let* ((pane (setter-pane frame 0))
           (*drawn-edges* (list :edges)))
      (dispatch-repaint pane +everywhere+)
      (holds (rest *drawn-edges*) "Nothing was drawn")
      (multiple-value-bind (width height) (bounding-rectangle-size pane)
        (loop for (left top right bottom) in (rest *drawn-edges*)
              do (holds (<= 0 left right width))
                 (holds (<= 0 top bottom height)))))))

;;; The text style of a stream pane counts for the later output of every thread, but not
;;; where a text style is bound.

(define-application-frame stream-setter-frame ()
  ()
  (:menu-bar nil)
  (:panes (output :application :scroll-bars nil :width 300 :height 200
                               :text-style (make-text-style :fix :roman 8)))
  (:layouts (default output)))

(defun gen-stream-steps ()
  (generator (list (gen-stream-step 2) :max-length 6)))

(defun gen-stream-step (depth)
  (let ((size (gen-member 8 10 12))
        (thread (gen-member :frame :frame :new)))
    (if (zerop depth)
        (generator (or (tuple (gen-member :set) thread size)
                       (tuple (gen-member :write) thread)))
        (generator (or (tuple (gen-member :set) thread size)
                       (tuple (gen-member :write) thread)
                       (tuple (gen-member :style) size
                              (list (gen-stream-step (1- depth)) :max-length 4))
                       (tuple (gen-member :ink :record) (gen-member nil)
                              (list (gen-stream-step (1- depth)) :max-length 4)))))))

(defun fixed-style (size)
  (make-text-style :fix :roman size))

(defun call-in-setter-thread (thread function)
  (ecase thread
    (:frame (funcall function))
    (:new (call-in-own-process function))))

(defun run-stream-steps (stream steps)
  "Run STEPS on STREAM and return the text sizes that the lines should have."
  (let ((own-size 8)
        (sizes '()))
    (labels ((run (steps bound-size)
               (loop for (operation argument value) in steps
                     do (run-step operation argument value bound-size)))
             (run-step (operation argument value bound-size)
               (ecase operation
                 (:set
                  (call-in-setter-thread
                   argument (lambda () (setf (pane-text-style stream) (fixed-style value))))
                  (setf own-size value))
                 (:write
                  (call-in-setter-thread
                   argument (lambda () (write-line "word" stream) (finish-output stream)))
                  (push (if (eq argument :frame) (or bound-size own-size) own-size) sizes))
                 (:style
                  (with-text-style (stream (fixed-style argument))
                    (run value argument)))
                 (:ink
                  (with-drawing-options (stream :ink +blue+)
                    (run value bound-size)))
                 (:record
                  (with-output-recording-options (stream :record t)
                    (run value bound-size))))))
      (run steps nil))
    (reverse sizes)))

(defun recorded-text-sizes (stream)
  (let ((sizes '()))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (loop for chunk across (climi::text-output-record-chunks record)
                         do (push (text-style-size
                                   (climi::graphics-state-text-style chunk))
                                  sizes))
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history stream)))
    (reverse sizes)))

(defproperty layout.setter.stream-text-style ((steps (gen-stream-steps)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((port (find-port :server-path '(:null)))
         (frame (make-application-frame 'stream-setter-frame
                                        :frame-manager (find-frame-manager :port port)))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (let* ((stream (find-pane-named frame 'output))
                  (expected (run-stream-steps stream steps)))
             (holds (equal expected (recorded-text-sizes stream)))))
      (destroy-frame frame))))
