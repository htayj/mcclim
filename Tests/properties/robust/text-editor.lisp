(cl:in-package #:clim-properties)

;;; A text editor repaints only the lines that look different after an event

(defvar *editor-drawn-texts* 0)

(defclass editor-counted-pane (text-editor-pane) ())

(defmethod medium-draw-text* :before ((medium mcclim-raster-image::raster-image-medium)
                                      string x y start end align-x align-y toward-x toward-y
                                      transform-glyphs)
  (declare (ignore string x y start end align-x align-y toward-x toward-y transform-glyphs))
  (when (typep (medium-sheet medium) 'editor-counted-pane)
    (incf *editor-drawn-texts*)))

(define-application-frame editor-frame ()
  ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'editor-counted-pane :ncolumns 12 :nlines 8 :value "")))
  (:layouts (default (vertically (:width 200 :height 160)
                       (scrolling (:scroll-bars :both) editor)))))

(define-application-frame editor-hiding-frame ()
  ()
  (:menu-bar nil)
  (:panes (editor (make-pane 'editor-counted-pane :ncolumns 12 :nlines 8 :value ""))
          (other (make-pane 'label-pane :label "other")))
  (:layouts (default (vertically (:width 200 :height 160)
                       (scrolling (:scroll-bars :both) editor)))
            (hidden (vertically (:width 200 :height 160) other))))

(defun editor-text (count)
  (format nil "~{~A~^~%~}"
          (loop for index below count
                collect (format nil "~D ~A" index
                                (subseq "gjpqy ÅÊ lines of text" 0 (mod (* 7 index) 22))))))

(defun editor-call-with-pane (count function &optional (name 'editor-frame))
  "Call FUNCTION with a text editor that shows COUNT lines and its window."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame name :frame-manager manager))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (let ((pane (find-pane-named frame 'editor))
                  (window (sheet-mirror (frame-top-level-sheet frame))))
              (setf (gadget-value pane) (editor-text count))
              (robust-repaint-differences window)
              (funcall function pane window))
         (disown-frame manager frame))))))

(defun editor-pointer-event (pane class x y)
  (with-bounding-rectangle* (x1 y1 x2 y2) (climi::sheet-visible-region pane)
    (let ((x (+ x1 (* (- x2 x1) x 1/100))) (y (+ y1 (* (- y2 y1) y 1/100))))
      (multiple-value-bind (native-x native-y)
          (transform-position (sheet-native-transformation pane) x y)
        (make-instance class :sheet pane :pointer (port-pointer (port pane))
                             :button +pointer-left-button+
                             :button-state (if (eq class 'pointer-motion-event)
                                               +pointer-left-button+
                                               0)
                             :modifier-state 0 :x native-x :y native-y)))))

(defun editor-compose (pane text &optional (start 0) (end (min 1 (length text))))
  (handle-event pane (make-instance 'climi::window-ime-preedit-event
                                    :sheet pane :text text
                                    :cursor-start start :cursor-end end)))

(defun editor-commit (pane text)
  (handle-event pane (make-instance 'climi::window-ime-commit-event :sheet pane :text text)))

(defun editor-perform (pane window operation)
  (destructuring-bind (kind . arguments) operation
    (classify kind)
    (ecase kind
      (:type (handle-event pane (input-character-event pane (first arguments))))
      (:command (handle-event pane (input-command-event pane (first arguments))))
      (:drag
       (destructuring-bind (x1 y1 x2 y2) arguments
         (handle-event pane (editor-pointer-event pane 'pointer-button-press-event x1 y1))
         (handle-event pane (editor-pointer-event pane 'pointer-motion-event x1 y1))
         (handle-event pane (editor-pointer-event pane 'pointer-motion-event x2 y2))
         (classify (if (gadget-current-selection pane) :selection :no-selection))
         (handle-event pane (editor-pointer-event pane 'pointer-button-release-event x2 y2))))
      (:compose (editor-compose pane (first arguments)))
      (:compose-unmarked
       (destructuring-bind (text start) arguments
         (editor-compose pane text start (1- start))))
      (:value (setf (gadget-value pane) (editor-text (first arguments))))
      (:scroll (growth-scroll pane (first arguments)))
      (:expose
       (destructuring-bind (x y width height) arguments
         (let ((sheet (sheets-window-sheet window)))
           (robust-fill-image (robust-window-image window) x y (+ x width) (+ y height))
           (handle-event sheet
                         (make-instance 'window-repaint-event
                                        :sheet sheet
                                        :region (make-rectangle* x y (+ x width)
                                                                 (+ y height))))))))))

(define-generator gen-editor-operation () #'consp
  (frequency
   (6 (tuple :type (gen-member #\a #\b #\Space)))
   (10 (tuple :command
              (gen-member :forward :backward :bol :eol :bob :eob :next-line :previous-line
                          :delete :erase :erase-word :kill-line :newline :open-line
                          :yank :scroll-forward :scroll-backward :transpose :clear)))
   (4 (tuple :drag (gen-integer-in 0 99) (gen-integer-in 0 99)
             (gen-integer-in 0 99) (gen-integer-in 0 99)))
   (2 (tuple :compose (gen-member "" "x" "gjy")))
   (1 (tuple :compose-unmarked (gen-member "x" "gjy") (gen-member -1 0)))
   (1 (tuple :value (gen-integer-in 0 30)))
   (2 (tuple :scroll (gen-growth-distance)))
   (1 (tuple :expose (gen-integer-in 0 150) (gen-integer-in 0 120)
             (gen-integer-in 1 100) (gen-integer-in 1 100)))))

(defun editor-check-extent (pane)
  "Compare the extent of the text with the sizes of its lines, measured here."
  (let ((widest 0) (count 0))
    (climi::map-over-lines (lambda (line)
                             (setf widest (max widest (text-size pane (climi::shown-line-string line))))
                             (incf count))
                           (climi::editor-buffer pane))
    (multiple-value-bind (width height) (climi::edward-buffer-extent pane)
      (holds (= width widest))
      (holds (= height (* count (text-style-height (medium-text-style pane) pane)))))))

(defproperty repaint.text-editor-equals-repaint
    ((count (gen-integer-in 0 30))
     (operations (list (gen-editor-operation) :min-length 1 :max-length 12)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (let ((climi::*kill-ring* (make-instance 'climi::kill-ring-history)))
    (editor-call-with-pane
     count
     (lambda (pane window)
       (dolist (operation operations)
         (editor-perform pane window operation)
         (robust-check-differences window (robust-repaint-differences window)))))))

(defproperty input.gadget.extent-follows-the-text-and-its-style
    ((count (gen-integer-in 0 30))
     (operations (list (gen-editor-operation) :min-length 1 :max-length 12))
     (size (gen-member :tiny :normal :huge)))
    (:suite :mcclim.properties.input :cost :heavy)
  (let ((climi::*kill-ring* (make-instance 'climi::kill-ring-history)))
    (editor-call-with-pane
     count
     (lambda (pane window)
       (dolist (operation operations)
         (editor-perform pane window operation)
         (editor-check-extent pane))
       (climi::edward-buffer-extent pane)
       (setf (pane-text-style pane) (make-text-style :sans-serif :roman size))
       (editor-check-extent pane)))))

(defvar *editor-measured-texts* 0)

(defmethod text-size :before ((pane editor-counted-pane) string &rest more)
  (declare (ignore string more))
  (incf *editor-measured-texts*))

(defproperty input.gadget.a-key-measures-the-lines-that-change
    ((command (gen-member :forward :next-line :delete :kill-line :newline))
     (count (gen-integer-in 20 60)))
    (:suite :mcclim.properties.input :cost :heavy)
  (editor-call-with-pane
   count
   (lambda (pane window)
     (declare (ignore window))
     (handle-event pane (input-command-event pane :bob))
     (let ((*editor-measured-texts* 0))
       (handle-event pane (input-command-event pane command))
       (holds (<= *editor-measured-texts* 12) "~D texts are measured for ~S in ~D lines"
              *editor-measured-texts* command count)))))

(define-regression input.gadget.a-key-measures-the-lines-that-change.pin
    input.gadget.a-key-measures-the-lines-that-change
  :delete 60)

(define-regression input.gadget.extent-follows-the-text-and-its-style.pin
    input.gadget.extent-follows-the-text-and-its-style
  3 ((:command :bob) (:type #\a) (:type #\b) (:command :newline) (:command :eol)
     (:command :delete) (:command :kill-line)) :huge)

(define-planted-defect input.gadget.measures-all-lines
    (:suite :mcclim.properties.input :function climi::text-measures)
  (lambda (editor)
    (copy-list (call-original editor))))

;;; The width of a text style is that of an m, so this font has the width and height of the one
;;; that it stands in for.
(defclass editor-wide-i-font (mcclim-truetype::cached-truetype-font) ())

(defmethod mcclim-truetype::font-generate-glyph (port (font editor-wide-i-font) code direction)
  (call-next-method port font
                    (if (eql (mcclim-truetype::glyph-code-char code) #\i)
                        (mcclim-truetype::char-glyph-code #\W nil)
                        code)
                    direction))

(defun editor-wide-i-font (font)
  (make-instance 'editor-wide-i-font
                 :face (mcclim-truetype::font-face font)
                 :size (mcclim-truetype::font-size font)
                 :dpi (mcclim-truetype::font-dpi (robust-font-port))))

(defproperty input.gadget.extent-follows-the-font
    ((text (gen-member "i" "mi" "iii")))
    (:suite :mcclim.properties.input)
  (editor-call-with-pane
   0
   (lambda (pane window)
     (declare (ignore window))
     (setf (pane-text-style pane) (make-text-style :sans-serif :roman :normal)
           (gadget-value pane) text)
     (let* ((port (port pane))
            (style (medium-merged-text-style (sheet-medium pane)))
            (font (text-style-mapping port style))
            (size (list (text-style-width style pane) (text-style-height style pane)))
            (width (values (climi::edward-buffer-extent pane))))
       (unwind-protect
            (progn
              (setf (text-style-mapping port style) (editor-wide-i-font font))
              (holds (equal size (list (text-style-width style pane)
                                       (text-style-height style pane))))
              (editor-check-extent pane)
              (holds (< width (values (climi::edward-buffer-extent pane)))))
         (setf (text-style-mapping port style) font))))))

(define-regression input.gadget.extent-follows-the-font.pin
    input.gadget.extent-follows-the-font
  "mi")

;;; An editor that is in no window

(defun editor-picture-after-hiding (before after size changed-while)
  "The picture and the extent of an editor that is hidden and shown again. Its value and text
style change while it is :SHOWN or while it is :HIDDEN."
  (let ((picture nil))
    (editor-call-with-pane
     before
     (lambda (pane window)
       (flet ((change ()
                (setf (gadget-value pane) (editor-text after)
                      (pane-text-style pane) (make-text-style :sans-serif :roman size))
                (editor-check-extent pane)))
         (when (eq changed-while :shown) (change))
         (setf (frame-current-layout (pane-frame pane)) 'hidden)
         (when (eq changed-while :hidden) (change))
         (setf (frame-current-layout (pane-frame pane)) 'default)
         (editor-check-extent pane)
         (holds (null (robust-repaint-differences window)))
         (setf picture (list (robust-window-pixels window)
                             (multiple-value-list (climi::edward-buffer-extent pane))))))
     'editor-hiding-frame)
    picture))

(defproperty input.gadget.a-hidden-editor-changes-like-a-shown-one
    ((before (gen-integer-in 0 20)) (after (gen-integer-in 0 20))
     (size (gen-member :tiny :normal :huge)))
    (:suite :mcclim.properties.input :cost :heavy)
  (destructuring-bind ((shown shown-extent) (hidden hidden-extent))
      (list (editor-picture-after-hiding before after size :shown)
            (editor-picture-after-hiding before after size :hidden))
    (holds (equal shown-extent hidden-extent))
    (let ((same-picture-p (equalp shown hidden)))
      (holds same-picture-p))))

(define-regression input.gadget.a-hidden-editor-changes-like-a-shown-one.pin
    input.gadget.a-hidden-editor-changes-like-a-shown-one
  12 5 :huge)

(define-planted-defect input.gadget.measures-only-in-a-window
    (:suite :mcclim.properties.input :function climi::text-measures)
  (lambda (editor)
    (port (sheet-medium editor))
    (call-original editor)))

(define-planted-defect input.gadget.keeps-the-widths-of-the-old-font
    (:suite :mcclim.properties.input :function climi::text-measures)
  (let ((kept '()))
    (lambda (editor)
      (let ((measures (call-original editor)))
        (if (and kept (equal (butlast kept) (butlast measures)))
            kept
            (setf kept measures))))))

(define-planted-defect input.gadget.keeps-the-first-width-of-a-line
    (:suite :mcclim.properties.input :function climi::edward-line-width)
  (let ((widths (make-hash-table :test #'eq)))
    (lambda (editor line measures)
      (alexandria:ensure-gethash line widths (call-original editor line measures)))))

(defun editor-key-texts (count command)
  "How many texts are drawn for COMMAND in the first of COUNT lines."
  (editor-call-with-pane
   count
   (lambda (pane window)
     (declare (ignore window))
     (handle-event pane (input-command-event pane :bob))
     (handle-event pane (input-command-event pane :forward))
     (let ((*editor-drawn-texts* 0))
       (handle-event pane (input-command-event pane command))
       *editor-drawn-texts*))))

;;; A newline makes the pane larger and moves lines, and each paints the 13 lines that are
;;; visible and those beside them.
(defproperty repaint.text-editor-draws-the-lines-that-change
    ((command (gen-member :forward :next-line :delete :kill-line :newline))
     (count (gen-integer-in 20 60)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (let ((texts (editor-key-texts count command))
        (limit (if (eq command :newline) 32 6)))
    (holds (<= 1 texts limit) "~D texts are drawn for ~S in ~D lines" texts command count)))

(define-regression repaint.text-editor-equals-repaint.lines-are-split-and-joined
    repaint.text-editor-equals-repaint
  20 ((:command :next-line) (:command :forward) (:command :newline) (:command :bol)
      (:command :erase) (:command :kill-line) (:command :yank)))

(define-regression repaint.text-editor-equals-repaint.selection-and-pre-edit
    repaint.text-editor-equals-repaint
  20 ((:drag 5 10 60 70) (:command :next-line) (:compose "gjy") (:compose "x") (:compose "")))

(define-regression repaint.text-editor-equals-repaint.pre-edited-text-is-erased
    repaint.text-editor-equals-repaint
  0 ((:compose "x") (:command :erase)))

(define-regression repaint.text-editor-equals-repaint.pre-edited-text-is-cut-short
    repaint.text-editor-equals-repaint
  1 ((:command :eob) (:compose "gjy") (:command :erase) (:command :erase) (:type #\a)))

(define-regression repaint.text-editor-equals-repaint.a-value-between-two-equal-texts
    repaint.text-editor-equals-repaint
  3 ((:command :bob) (:type #\a) (:value 3) (:command :bob) (:type #\a) (:scroll 30)
     (:command :eob) (:type #\b)))

;;; The first and the last of these three hold also without PAINTED-ROW-COUNT. A new value ends
;;; the pre-edited text, so the next one does not replace it, and a text that is long enough to be
;;; scrolled gets a smaller pane when it is cleared, which paints all of the pane.
(define-regression repaint.text-editor-equals-repaint.a-value-replaced-by-pre-edited-text
    repaint.text-editor-equals-repaint
  0 ((:compose "x") (:value 2) (:compose "x")))

(define-regression repaint.text-editor-equals-repaint.a-new-value-is-cleared
    repaint.text-editor-equals-repaint
  0 ((:value 6) (:command :clear)))

(define-regression repaint.text-editor-equals-repaint.lines-that-came-by-scrolling-are-cleared
    repaint.text-editor-equals-repaint
  30 ((:command :bob) (:scroll 30) (:command :clear)))

(define-regression repaint.text-editor-equals-repaint.a-value-for-pre-edited-text-is-cleared
    repaint.text-editor-equals-repaint
  0 ((:compose "x") (:value 6) (:compose "x") (:command :clear)))

(define-regression repaint.text-editor-equals-repaint.pre-edited-text-without-a-marked-part
    repaint.text-editor-equals-repaint
  1 ((:compose-unmarked "gjy" 0) (:compose-unmarked "gjy" -1) (:compose "")))

(define-regression repaint.text-editor-draws-the-lines-that-change.motion
    repaint.text-editor-draws-the-lines-that-change
  :forward 60)

(define-regression repaint.text-editor-draws-the-lines-that-change.edit
    repaint.text-editor-draws-the-lines-that-change
  :delete 60)

(define-regression repaint.text-editor-draws-the-lines-that-change.newline
    repaint.text-editor-draws-the-lines-that-change
  :newline 60)

(define-planted-defect repaint.text-editor-draws-all-lines
    (:suite :mcclim.properties.repaint :function climi::repaint-changed-rows)
  (lambda (gadget)
    (dispatch-repaint gadget (sheet-region gadget))))

(define-planted-defect repaint.text-editor-forgets-the-selection
    (:suite :mcclim.properties.repaint :function climi::row-look)
  (lambda (gadget line start end)
    (let ((look (call-original gadget line start end)))
      (list (first look) (second look) (fourth look)))))

(define-planted-defect repaint.text-editor-leaves-the-lines-that-are-gone
    (:suite :mcclim.properties.repaint :function climi::repaint-changed-rows)
  (lambda (gadget)
    (setf (climi::painted-row-count gadget) 0)
    (call-original gadget)))

;;; Two editors share the kill ring

(define-application-frame two-editors-frame ()
  ()
  (:menu-bar nil)
  (:panes (one (make-pane 'text-editor-pane :ncolumns 12 :nlines 4 :value ""))
          (two (make-pane 'text-editor-pane :ncolumns 12 :nlines 4 :value "")))
  (:layouts (default (vertically () one two))))

(defun editors-call-with-panes (function)
  (let ((climi::*killring-uses-clipboard* nil)
        (climi::*kill-ring* (make-instance 'climi::kill-ring-history)))
    (robust-call-with-port
     '(:robust-raster)
     (lambda (port)
       (let* ((manager (find-frame-manager :port port))
              (frame (make-application-frame 'two-editors-frame :frame-manager manager))
              (*application-frame* frame))
         (enable-frame frame)
         (unwind-protect (funcall function (find-pane-named frame 'one)
                                  (find-pane-named frame 'two))
           (disown-frame manager frame)))))))

(defstruct (editor-model (:include input-model))
  "COMPOSED is where the text of an input method in progress starts, or NIL."
  (composed nil))

(defun editor-model-kill-region (model start length)
  (let* ((start (mod start (1+ (input-model-end model))))
         (end (min (input-model-end model) (+ start length))))
    (setf (input-model-killing model) nil)
    (input-model-save model (input-model-splice model start end "") nil)
    (setf (input-model-killing model) t)))

(defun editor-kill-region (pane start length)
  (let ((cursor (climi::edit-cursor pane)))
    (setf (climi::cursor-linear-position cursor)
          (mod start (1+ (length (gadget-value pane)))))
    (handle-event pane (input-press pane :| | #\Space +control-key+))
    (loop repeat length do (handle-event pane (input-command-event pane :forward)))
    (handle-event pane (input-press pane :|w| #\w +control-key+))))

(defun editor-end-composition (pane model)
  "Cancel the text of the input method, as an empty text does."
  (when (editor-model-composed model)
    (editor-compose pane "")
    (input-model-splice model (editor-model-composed model) (input-model-point model) "")
    (setf (editor-model-composed model) nil
          (input-model-killing model) nil)))

(defun editors-perform (pane model operation)
  (destructuring-bind (kind . arguments) operation
    (classify kind)
    (unless (member kind '(:value :compose :commit))
      (editor-end-composition pane model))
    (case kind
      (:value
       (let ((text (first arguments)))
         (setf (gadget-value pane) text
               (input-model-text model) text
               (input-model-point model) (length text)
               (input-model-killing model) nil
               (editor-model-composed model) nil)))
      (:compose
       (let ((start (or (editor-model-composed model) (input-model-point model))))
         (editor-compose pane (first arguments))
         (input-model-splice model start (input-model-point model) (first arguments))
         (setf (editor-model-composed model) start
               (input-model-killing model) nil)))
      (:commit
       (destructuring-bind (text order) arguments
         (let ((start (or (editor-model-composed model) (input-model-point model))))
           (when (eq order :after-empty) (editor-compose pane ""))
           (editor-commit pane text)
           (when (eq order :before-empty) (editor-compose pane ""))
           (input-model-splice model start (input-model-point model) text)
           (setf (editor-model-composed model) nil
                 (input-model-killing model) nil))))
      (:kill-region
       (apply #'editor-kill-region pane arguments)
       (apply #'editor-model-kill-region model arguments))
      (t
       (dolist (event (input-operation-events pane operation))
         (handle-event pane event))
       (input-model-operation model operation)))))

(define-generator gen-editors-operation () #'consp
  (frequency
   (8 (gen-input-line-operation))
   (1 (tuple :command (gen-member :newline)))
   (4 (tuple :command (gen-member :kill-line :erase-word :delete-word :yank)))
   (2 (tuple :value (gen-input-text)))
   (2 (tuple :compose (gen-member "x" "xy")))
   (2 (tuple :commit (gen-member "y" "yz") (gen-member :after-empty :before-empty)))
   (2 (tuple :kill-region (gen-natural) (gen-integer-in 0 5)))))

(defproperty input.gadget.two-editors-match-the-model
    ((operations (list (tuple (gen-member 0 1) (gen-editors-operation)) :max-length 20)))
    (:suite :mcclim.properties.input :cost :heavy)
  "A kill joins the one before it only if both are in the same editor."
  (editors-call-with-panes
   (lambda (&rest panes)
     (let ((models (list (make-editor-model) (make-editor-model)))
           (ring '())
           (killer nil))
       (loop for (index operation) in operations
             for model = (nth index models)
             do (setf (input-model-ring model) ring)
                (unless (eql killer index)
                  (setf (input-model-killing model) nil))
                (editors-perform (nth index panes) model operation)
                (unless (eq ring (input-model-ring model))
                  (setf ring (input-model-ring model)
                        killer index))
                (loop for pane in panes
                      for model in models
                      do (holds (string= (gadget-value pane) (input-model-text model))
                                "after ~S" operation)
                         (holds (= (climi::cursor-linear-position (climi::edit-cursor pane))
                                   (input-model-point model))
                                "after ~S" operation)))))))

(defproperty input.gadget.a-new-value-is-not-yanked-over
    ((text (gen-input-text)))
    (:suite :mcclim.properties.input)
  (editors-call-with-panes
   (lambda (pane other)
     (declare (ignore other))
     (flet ((send (command) (handle-event pane (input-command-event pane command))))
       (dolist (character '(#\a #\b))
         (handle-event pane (input-character-event pane character))
         (send :bol)
         (send :kill-line))
       (send :yank)
       (setf (gadget-value pane) text)
       (send :yank-next)
       (holds (string= (gadget-value pane) text))))))

(defproperty input.gadget.a-value-that-was-read-does-not-change
    ((class (gen-member :field :editor)) (text (gen-input-lines)) (again (gen-input-lines)))
    (:suite :mcclim.properties.input)
  (let* ((gadget (input-gadget class text))
         (value (gadget-value gadget)))
    (setf (gadget-value gadget) again)
    (holds (string= (gadget-value gadget) again))
    (holds (string= value text))))

(define-input-descriptor :selected (start length)
  (and (typep start '(integer 0)) (typep length '(integer -5 5))))

(define-generator gen-editor-selection () (lambda (value) (descriptor-kind-p value :selected))
  (tuple :selected (gen-natural) (gen-integer-in -5 5)))

(defun editor-select (pane start length)
  "Select LENGTH characters from START on, or before START if LENGTH is negative."
  (setf (climi::cursor-linear-position (climi::edit-cursor pane))
        (mod start (1+ (length (gadget-value pane)))))
  (handle-event pane (input-press pane :| | #\Space +control-key+))
  (loop repeat (abs length)
        do (handle-event pane (input-command-event pane (if (minusp length)
                                                            :backward
                                                            :forward)))))

(defun editor-state (pane)
  (list (gadget-value pane)
        (climi::cursor-linear-position (climi::edit-cursor pane))
        (gadget-current-selection pane)))

;;; SDL sends the empty text before the committed one on X11 and after it on Wayland. The CLX
;;; backend has no input methods.
(defproperty input.gadget.composed-text-comes-out-once
    ((text (gen-input-text)) (selection (gen-editor-selection))
     (composed (list (gen-member "x" "xy" "xyz") :max-length 3))
     (ending (gen-member :cancelled :after-empty :before-empty)))
    (:suite :mcclim.properties.input :cost :stateful)
  (classify ending)
  (editors-call-with-panes
   (lambda (pane other)
     (declare (ignore other))
     (setf (gadget-value pane) text)
     (apply #'editor-select pane (rest selection))
     (when (gadget-current-selection pane) (classify :selection))
     (let ((before (editor-state pane)))
       (dolist (text composed) (editor-compose pane text))
       (unless (eq ending :before-empty) (editor-compose pane ""))
       (cond ((eq ending :cancelled)
              (holds (equal (editor-state pane) before)))
             (t
              (editor-commit pane "zz")
              (when (eq ending :before-empty) (editor-compose pane ""))
              (destructuring-bind (text position selected) before
                (declare (ignore selected))
                (holds (equal (editor-state pane)
                              (list (concatenate 'string (subseq text 0 position) "zz"
                                                 (subseq text position))
                                    (+ position 2)
                                    nil))))))))))

(defproperty input.editor.composed-text-comes-out-once
    ((text (gen-input-text)) (position (gen-natural))
     (composed (list (gen-member "x" "xy" "xyz") :max-length 3))
     (ending (gen-member :cancelled :after-empty :before-empty)))
    (:suite :mcclim.properties.input)
  (let ((position (mod position (1+ (length text)))))
    (input-call-with-editor
     (lambda (editor)
       (flet ((compose (text)
                (input-send editor (make-instance 'climi::window-ime-preedit-event
                                                  :sheet editor :text text
                                                  :cursor-start 0 :cursor-end 0))))
         (input-send-text editor text)
         (setf (stream-insertion-pointer editor) position)
         (mapc #'compose composed)
         (unless (eq ending :before-empty) (compose ""))
         (unless (eq ending :cancelled)
           (input-send editor (make-instance 'climi::window-ime-commit-event
                                             :sheet editor :text "zz")))
         (when (eq ending :before-empty) (compose ""))
         (let ((committed (if (eq ending :cancelled) "" "zz")))
           (holds (string= (input-editor-text editor)
                           (concatenate 'string (subseq text 0 position) committed
                                        (subseq text position))))
           (holds (= (stream-insertion-pointer editor)
                     (+ position (length committed))))))))))

(define-regression input.gadget.composed-text-comes-out-once.cancelled
    input.gadget.composed-text-comes-out-once
  "ab ab" (:selected 1 2) ("x" "xy") :cancelled)

(define-regression input.gadget.composed-text-comes-out-once.committed-on-x11
    input.gadget.composed-text-comes-out-once
  "ab ab" (:selected 3 -2) ("x" "xy") :after-empty)

(define-regression input.gadget.composed-text-comes-out-once.committed-on-wayland
    input.gadget.composed-text-comes-out-once
  "ab ab" (:selected 1 2) ("x" "xy") :before-empty)

(define-regression input.editor.composed-text-comes-out-once.cancelled
    input.editor.composed-text-comes-out-once
  "ab" 1 ("x" "xy") :cancelled)

(define-regression input.editor.composed-text-comes-out-once.committed-on-x11
    input.editor.composed-text-comes-out-once
  "ab" 1 ("x" "xy") :after-empty)

(define-regression input.gadget.two-editors-match-the-model.kills-in-turn
    input.gadget.two-editors-match-the-model
  ((0 (:value "ab a")) (1 (:value "b")) (0 (:command :erase-word)) (1 (:command :erase-word))
   (0 (:command :erase-word)) (1 (:command :yank))))

(define-regression input.gadget.two-editors-match-the-model.a-value-while-text-is-composed
    input.gadget.two-editors-match-the-model
  ((0 (:compose "x")) (0 (:value "ab")) (0 (:compose "xy"))))

(define-regression input.gadget.two-editors-match-the-model.a-value-between-two-kills
    input.gadget.two-editors-match-the-model
  ((0 (:value "a")) (0 (:command :erase-word)) (0 (:value "b")) (0 (:command :erase-word))
   (0 (:command :yank))))

(define-regression input.gadget.a-new-value-is-not-yanked-over.pin
    input.gadget.a-new-value-is-not-yanked-over
  "ab")

(define-regression input.gadget.a-value-that-was-read-does-not-change.pin
    input.gadget.a-value-that-was-read-does-not-change
  :editor "ab" "b")

(define-planted-defect input.gadget.kills-join-across-editors
    (:suite :mcclim.properties.input :function climi::kill-ring-kill-count)
  (lambda (ring)
    (declare (ignore ring))
    0))

(define-planted-defect input.gadget.a-new-value-goes-on-with-the-last-commands
    (:suite :mcclim.properties.input :function climi::forget-last-commands)
  (lambda (editor)
    (climi::detach-mark (climi::find-slide editor :select))))

(define-planted-defect input.gadget.gives-away-the-string-of-its-buffer
    (:suite :mcclim.properties.input :method (gadget-value (climi::text-editing-gadget)))
  (lambda (gadget)
    (climi::internal-buffer-string (climi::editor-buffer gadget))))

(define-planted-defect input.composed-text-stays-when-the-method-ends
    (:suite :mcclim.properties.input :function climi::replace-pre-edit)
  (lambda (editor text)
    (or (string= text "")
        (call-original editor text))))

;;; A part that is drawn wrong is drawn as wrong by a full repaint, so this looks at the part.
(defproperty input.gadget.marks-only-a-part-that-is-there
    ((start (gen-integer-in -1 3)) (end (gen-integer-in -1 3)))
    (:suite :mcclim.properties.input)
  (editor-call-with-pane
   0
   (lambda (pane window)
     (declare (ignore window))
     (editor-compose pane "gjy" start end)
     (let ((properties (climi::mark-properties (climi::find-slide pane :pre-edit))))
       (holds (equal (list (getf properties :cursor-start) (getf properties :cursor-end))
                     (if (< -1 start end)
                         (list start end)
                         (list nil nil))))))))

(define-regression input.gadget.marks-only-a-part-that-is-there.pin
    input.gadget.marks-only-a-part-that-is-there
  -1 -1)

(define-planted-defect input.gadget.marks-a-part-that-is-none
    (:suite :mcclim.properties.input :function climi::marked-part)
  (lambda (start end)
    (values start end)))

;;; Return with Shift

(define-application-frame return-frame ()
  ((ended :initform nil :accessor return-frame-ended))
  (:menu-bar nil)
  (:panes (editor :text-editor :ncolumns 12 :nlines 4 :value "ab")
          (field :text-field :value "ab"
                             :activate-callback (lambda (gadget)
                                                  (setf (return-frame-ended (pane-frame gadget)) t))))
  (:layouts (default (vertically (:width 200 :height 160) editor field))))

(defun gadget-after-return (name key modifiers)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'return-frame :frame-manager manager))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (let ((gadget (find-pane-named frame name)))
              (setf (climi::cursor-linear-position (climi::edit-cursor gadget)) 2)
              (handle-event gadget (input-press gadget key #\Return modifiers))
              (list (gadget-value gadget) (return-frame-ended frame)))
         (disown-frame manager frame))))))

(defun input-line-after-return (key modifiers)
  (input-call-with-pane
   (lambda (pane)
     (loop for character across "ab"
           do (climi::stream-append-gesture pane (input-character-event pane character)))
     (climi::stream-append-gesture pane (input-press pane key #\Return modifiers))
     (handler-case (list (accept 'string :stream pane :prompt nil) t)
       (climi::sheet-is-mute-for-input () (list "ab" nil))))))

(defun text-after-return (place key modifiers)
  "The text that is left by KEY after ab in PLACE, and whether that ended the input."
  (if (eq place :input-line)
      (input-line-after-return key modifiers)
      (gadget-after-return place key modifiers)))

(defproperty input.editor.return-with-shift-is-return
    ((place (gen-member 'editor 'field :input-line)) (key (gen-member :return :kp-enter)))
    (:suite :mcclim.properties.input :cost :stateful)
  (let ((expected (if (eq place 'editor)
                      (list (format nil "ab~%") nil)
                      (list "ab" t))))
    (holds (equal (text-after-return place key 0) expected))
    (holds (equal (text-after-return place key +shift-key+) expected))))

(define-regression input.editor.return-with-shift-is-return.editor
    input.editor.return-with-shift-is-return
  editor :return)

(define-regression input.editor.return-with-shift-is-return.field
    input.editor.return-with-shift-is-return
  field :return)

(define-regression input.editor.return-with-shift-is-return.input-line
    input.editor.return-with-shift-is-return
  :input-line :return)

(define-planted-defect input.shift-keeps-return-from-ending-the-input
    (:suite :mcclim.properties.input :function climi::activation-gesture-p)
  (lambda (gesture)
    (and (not (and (typep gesture 'keyboard-event)
                   (eql (event-modifier-state gesture) +shift-key+)))
         (call-original gesture))))
