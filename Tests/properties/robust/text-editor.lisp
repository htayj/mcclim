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

(defun editor-text (count)
  (format nil "~{~A~^~%~}"
          (loop for index below count
                collect (format nil "~D ~A" index
                                (subseq "gjpqy ÅÊ lines of text" 0 (mod (* 7 index) 22))))))

(defun editor-call-with-pane (count function)
  "Call FUNCTION with a text editor that shows COUNT lines and its window."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'editor-frame :frame-manager manager))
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

(defun editor-compose (pane text)
  (handle-event pane (make-instance 'climi::window-ime-preedit-event
                                    :sheet pane :text text
                                    :cursor-start 0 :cursor-end (min 1 (length text)))))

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
   (1 (tuple :value (gen-integer-in 0 30)))
   (2 (tuple :scroll (gen-growth-distance)))
   (1 (tuple :expose (gen-integer-in 0 150) (gen-integer-in 0 120)
             (gen-integer-in 1 100) (gen-integer-in 1 100)))))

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

(define-regression repaint.text-editor-equals-repaint.a-value-replaced-by-pre-edited-text
    repaint.text-editor-equals-repaint
  0 ((:compose "x") (:value 2) (:compose "x")))

(define-regression repaint.text-editor-equals-repaint.a-new-value-is-cleared
    repaint.text-editor-equals-repaint
  0 ((:value 6) (:command :clear)))

(define-regression repaint.text-editor-equals-repaint.lines-that-came-by-scrolling-are-cleared
    repaint.text-editor-equals-repaint
  30 ((:command :bob) (:scroll 30) (:command :clear)))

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
    (:suite :mcclim.properties.repaint :function climi::repaint-changed-lines)
  (lambda (gadget)
    (dispatch-repaint gadget (sheet-region gadget))))

(define-planted-defect repaint.text-editor-forgets-the-selection
    (:suite :mcclim.properties.repaint :function climi::line-look)
  (lambda (gadget line number)
    (let ((look (call-original gadget line number)))
      (list (first look) (second look) (fourth look)))))

(define-planted-defect repaint.text-editor-leaves-the-lines-that-are-gone
    (:suite :mcclim.properties.repaint :function climi::repaint-changed-lines)
  (lambda (gadget)
    (setf (climi::painted-line-count gadget) 0)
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
  (when (editor-model-composed model)
    (editor-compose pane "")
    (setf (editor-model-composed model) nil
          (input-model-killing model) nil)))

(defun editors-perform (pane model operation)
  (destructuring-bind (kind . arguments) operation
    (classify kind)
    (unless (member kind '(:value :compose))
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
