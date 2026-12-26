(cl:in-package #:clim-properties)

;;; Setters of panes that are shown: the frame looks as if the pane had been made with
;;; the new value, and the window keeps its size.

(defvar *setter-drawing* nil
  "A list whose rest collects what is drawn, last first, or NIL.")

(defun note-setter-drawing (medium &rest operation)
  (when *setter-drawing*
    (push (list* (sheet-pretty-name (medium-sheet medium))
                 (if (eq (medium-ink medium) +foreground-ink+)
                     (medium-foreground medium)
                     (medium-ink medium))
                 (medium-text-style medium) operation)
          (rest *setter-drawing*))))

(defun sheet-pretty-name (sheet)
  (if (panep sheet) (pane-name sheet) (type-of sheet)))

(defmethod medium-draw-text* :before
    ((medium clim-null:null-medium) string x y start end align-x align-y
     toward-x toward-y transform-glyphs)
  (declare (ignore align-x align-y toward-x toward-y transform-glyphs))
  (note-setter-drawing medium :text (subseq (string string) start end) x y))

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
  "EQUALP, but numbers may differ by what the rounding of floats leaves."
  (cond ((and (numberp first) (numberp second))
         (< (abs (- first second)) 1/100))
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
                             (sb-thread:join-thread
                              (sb-thread:make-thread
                               (lambda ()
                                 (let ((*setter-drawing* cell) (*measured-texts* t))
                                   (funcall change frame)))))))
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
            unless (equal old new)
              do (holds (not (null painted)) "Pane ~D was not painted" name)
                 (holds (subsetp (remove name picture :key #'first :test-not #'eql)
                                 drawing :test #'nearly-equalp)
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
     (labels (tuple (gen-setter-label) (gen-setter-label)))
     (index (gen-natural))
     (other-process (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((descriptors (cons first others))
         (index (mod index (length descriptors)))
         (new (copy-list descriptors)))
    (setf (nth index new)
          (descriptor-with (nth index new) :label (alexandria:lastcar labels)))
    (check-setter-frame direction descriptors new
                        (lambda (frame)
                          (dolist (label labels)
                            (setf (gadget-label (setter-pane frame index)) label)))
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
