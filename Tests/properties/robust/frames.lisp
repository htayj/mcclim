(cl:in-package #:clim-properties)

;;; The frames that are fuzzed. Together they have the panes, gadgets, dialogs and
;;; input contexts that applications use. No command may signal.

;;; Gadgets

(define-application-frame robust-gadgets ()
  ((events :initform 0 :accessor robust-gadget-events))
  (:menu-bar nil)
  (:panes
   (button :push-button :label "Push" :activate-callback 'robust-note-gadget)
   (toggle :toggle-button :label "Toggle" :value nil
                          :value-changed-callback 'robust-note-value)
   (slider :slider :min-value 0 :max-value 10 :value 3 :show-value-p t
                   :orientation :horizontal
                   :value-changed-callback 'robust-note-value
                   :drag-callback 'robust-note-value)
   (choice (with-radio-box (:value-changed-callback 'robust-note-value) "One" "Two"))
   (option :option-pane :items '("Red" "Green" "Blue") :value "Red"
                        :value-changed-callback 'robust-note-value)
   (items :list-pane :items '("Ant" "Bee" "Cat" "Dog" "Elk" "Fox" "Gnu" "Hen")
                     :mode :nonexclusive :value '("Bee")
                     :value-changed-callback 'robust-note-value)
   (field :text-field :value "text" :value-changed-callback 'robust-note-value
                      :activate-callback 'robust-note-gadget))
  (:layouts (default (vertically (:width 260 :height 220)
                       (horizontally () button toggle option)
                       choice
                       slider
                       field
                       (+fill+ (scrolling (:scroll-bars :vertical) items))))))

(defun robust-note-gadget (gadget)
  (incf (robust-gadget-events (gadget-client gadget))))

(defun robust-note-value (gadget value)
  (declare (ignore value))
  (robust-note-gadget gadget))

;;; A document with incremental redisplay, presentations and an interactor

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type robust-row ()))

(defstruct (robust-item (:conc-name robust-row-) (:copier nil)) (id 0) (value 0))

(defun robust-check-row (row)
  (holds (robust-item-p row) "~S was taken for a row" row))

(define-presentation-method present (row (type robust-row) stream (view textual-view) &key)
  (robust-check-row row)
  (format stream "row ~D" (robust-row-id row)))

(define-presentation-method accept ((type robust-row) stream (view textual-view) &key)
  (values (completing-from-suggestions (stream)
            (dolist (row (robust-rows *application-frame*))
              (suggest (format nil "row ~D" (robust-row-id row)) row)))))

(define-application-frame robust-document ()
  ((rows :initform (loop for id below 4 collect (make-robust-item :id id :value id))
         :accessor robust-rows)
   (next-id :initform 4 :accessor robust-next-id))
  (:pointer-documentation t)
  (:panes
   (document :application :display-function 'robust-display-document
                          :incremental-redisplay t :scroll-bars :both
                          :end-of-line-action :allow)
   (interactor :interactor :scroll-bars :vertical))
  (:layouts (default (vertically (:width 280 :height 240)
                       (2/3 document) (1/3 interactor)))
            (wide (horizontally (:width 280 :height 240)
                    (1/2 document) (1/2 interactor)))))

(defun robust-display-document (frame stream)
  (dolist (row (robust-rows frame))
    (updating-output (stream :unique-id (robust-row-id row)
                             :cache-value (robust-row-value row))
      (with-output-as-presentation (stream row 'robust-row :single-box t)
        (format stream "Row ~D: ~D " (robust-row-id row) (robust-row-value row))
        (multiple-value-bind (x y) (stream-cursor-position stream)
          (draw-rectangle* stream x (+ y 2) (+ x 5 (* 10 (robust-row-value row))) (+ y 9)
                           :ink +blue+)))
      (terpri stream))))

(define-robust-document-command (com-robust-add :name "Add" :menu t :keystroke (#\n :control))
    ()
  (with-accessors ((rows robust-rows) (next-id robust-next-id)) *application-frame*
    (setf rows (append rows (list (make-robust-item :id next-id :value (mod next-id 7)))))
    (incf next-id)))

(define-robust-document-command (com-robust-remove :name "Remove" :menu t) ()
  (pop (robust-rows *application-frame*)))

(define-robust-document-command (com-robust-increment :name "Increment")
    ((row 'robust-row :gesture :select))
  (robust-check-row row)
  (setf (robust-row-value row) (mod (1+ (robust-row-value row)) 12)))

(define-robust-document-command (com-robust-delete :name "Delete")
    ((row 'robust-row :gesture :delete))
  (alexandria:removef (robust-rows *application-frame*) row))

(define-robust-document-command (com-robust-swap :name "Swap")
    ((first 'robust-row) (second 'robust-row))
  (rotatef (robust-row-value first) (robust-row-value second)))

(define-robust-document-command (com-robust-print :name "Print")
    ((count 'integer :default 2) (text 'string))
  (dotimes (i (mod count 5))
    (format (find-pane-named *application-frame* 'interactor) "~A~%" text)))

(define-robust-document-command (com-robust-layout :name "Layout" :menu t) ()
  (with-accessors ((layout frame-current-layout)) *application-frame*
    (setf layout (if (eq layout 'default) 'wide 'default))))

(define-robust-document-command (com-robust-clear :name "Clear" :menu t) ()
  (window-clear (find-pane-named *application-frame* 'interactor)))

;;; Dialogs, menus and pointer tracking

(define-application-frame robust-dialogs ()
  ((answer :initform '() :accessor robust-answer))
  (:panes (output :application :display-function 'robust-display-answer
                               :scroll-bars :vertical
                               :width 280 :height 200))
  (:layouts (default output)))

(defun robust-dialog-output ()
  (holds (typep *application-frame* 'robust-dialogs) "the command runs in ~S" *application-frame*)
  (find-pane-named *application-frame* 'output))

(defun robust-set-answer (&rest values)
  (setf (robust-answer *application-frame*) values)
  (values))

(defun robust-display-answer (frame stream)
  (format stream "~{~A~%~}" (robust-answer frame))
  (dolist (word '("alpha" "beta"))
    (present word 'string :stream stream)
    (terpri stream)))

(define-robust-dialogs-command (com-robust-dialog :menu "Dialog") ()
  (let ((number 3) (name "name") (kind :small) (flag nil)
        (stream (robust-dialog-output)))
    (accepting-values (stream :resynchronize-every-pass t)
      (setf number (accept 'integer :stream stream :prompt "Number" :default number))
      (terpri stream)
      (setf name (accept 'string :stream stream :prompt "Name" :default name))
      (terpri stream)
      (setf kind (accept '(member :small :large) :stream stream :prompt "Kind" :default kind))
      (terpri stream)
      (when (eq kind :large)
        (setf flag (accept 'boolean :stream stream :prompt "Flag" :default flag))
        (terpri stream)))
    (robust-set-answer number name kind flag)))

(define-robust-dialogs-command (com-robust-own-window :menu "Window") ()
  (let ((number 3))
    (accepting-values (*query-io* :own-window t :label "Own window")
      (setf number (accept '(integer 0 9) :stream *query-io* :prompt "Digit" :default number)))
    (robust-set-answer number)))

(define-robust-dialogs-command (com-robust-choose :menu "Choose") ()
  (robust-set-answer (menu-choose '(("First" :value 1) ("Second" :value 2)
                                    ("More" :items (("Third" :value 3) ("Fourth" :value 4)))))))

(define-robust-dialogs-command (com-robust-track :menu "Track") ()
  (let ((stream (robust-dialog-output)) (moves 0))
    (tracking-pointer (stream)
      (:pointer-motion (x y)
       (incf moves)
       (draw-point* stream x y :line-thickness 3))
      (:pointer-button-release () (return-from com-robust-track nil))
      (:keyboard (gesture) (declare (ignore gesture))
       (robust-set-answer moves)
       (return-from com-robust-track nil)))))

(define-robust-dialogs-command (com-robust-drag :menu "Drag") ()
  (let ((stream (robust-dialog-output)))
    (dragging-output (stream :finish-on-release t)
      (draw-rectangle* stream 5 5 25 25 :ink +red+))))

(define-robust-dialogs-command (com-robust-pick :menu "Pick") ()
  (robust-set-answer (accept 'string :stream (robust-dialog-output)
                                     :prompt "Pick")))

;;; Nested menus, gadgets that resize panes, a text editor, formatted output and
;;; commands that change the frame

(define-command-table robust-inner-menu
  :menu (("Rename" :command com-robust-rename)
         ("Toggle" :command com-robust-toggle)))

(define-command-table robust-state-menu
  :menu (("Inner" :menu robust-inner-menu)
         ("Hide" :command com-robust-hide)
         ("Size" :command com-robust-size)))

(define-application-frame robust-workbench ()
  ((marks :initform '(1 2) :accessor robust-marks))
  (:menu-bar robust-workbench-menu)
  (:panes
   (nodes :application :display-function 'robust-display-nodes :scroll-bars :both)
   (table :application :display-function 'robust-display-table
                       :display-time :command-loop :scroll-bars nil)
   (editor :text-editor :value (format nil "one~%two~%three") :nlines 3))
  (:layouts (default (vertically (:width 280 :height 260)
                       (1/2 nodes)
                       (make-pane 'clime:box-adjuster-gadget)
                       (1/4 table)
                       (1/4 editor)))))

(make-command-table 'robust-workbench-menu
                    :menu '(("State" :menu robust-state-menu)
                            ("Mark" :command com-robust-mark))
                    :errorp nil)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type robust-mark () :inherit-from 'integer))

(defun robust-display-nodes (frame stream)
  (format-graph-from-roots
   (list :top)
   (lambda (node stream)
     (if (integerp node)
         (with-output-as-presentation (stream node 'robust-mark)
           (surrounding-output-with-border (stream :shape :oval)
             (format stream "~D" node)))
         (write-string "top" stream)))
   (lambda (node)
     (when (eq node :top)
       (robust-marks frame)))
   :stream stream))

(defun robust-display-table (frame stream)
  (formatting-table (stream :x-spacing 8)
    (dolist (mark (robust-marks frame))
      (formatting-row (stream)
        (formatting-cell (stream) (present mark 'robust-mark :stream stream))
        (formatting-cell (stream :align-x :right)
          (with-text-face (stream :bold)
            (format stream "~R" mark)))))))

(define-robust-workbench-command (com-robust-mark :name t) ()
  (let ((marks (robust-marks *application-frame*)))
    (setf (robust-marks *application-frame*)
          (if (< (length marks) 6) (append marks (list (1+ (reduce #'max marks :initial-value 0)))) '()))))

(define-robust-workbench-command (com-robust-join :name t)
    ((from 'robust-mark) (to 'robust-mark))
  (alexandria:removef (robust-marks *application-frame*) from)
  (alexandria:removef (robust-marks *application-frame*) to)
  (push (+ from to) (robust-marks *application-frame*)))

(defvar *robust-drag-tester* (constantly nil)
  "Called with each event for which the translator of a drag is tested.")

(define-drag-and-drop-translator robust-drag-mark
    (robust-mark command robust-mark robust-workbench
     :gesture :select :menu nil
     :tester ((object event)
              (declare (ignore object))
              (funcall *robust-drag-tester* event)
              t))
    (object destination-object)
  `(com-robust-join ,object ,destination-object))

(define-robust-workbench-command (com-robust-rename :name t) ()
  (setf (frame-pretty-name *application-frame*) (format nil "~{~D~}" (robust-marks *application-frame*))))

(define-robust-workbench-command (com-robust-toggle :name t) ()
  (setf (command-enabled 'com-robust-mark *application-frame*)
        (not (command-enabled 'com-robust-mark *application-frame*))))

(define-robust-workbench-command (com-robust-hide :name t) ()
  (disable-frame *application-frame*)
  (enable-frame *application-frame*))

(define-robust-workbench-command (com-robust-size :name t) ()
  (layout-frame *application-frame* 240 230))

(defparameter *robust-frames*
  '((:gadgets robust-gadgets)
    (:document robust-document
     (com-robust-add) (com-robust-remove) (com-robust-layout) (com-robust-clear)
     (com-robust-print 3 "text"))
    (:dialogs robust-dialogs
     (com-robust-dialog) (com-robust-own-window) (com-robust-choose)
     (com-robust-track) (com-robust-drag) (com-robust-pick))
    (:workbench robust-workbench
     (com-robust-mark) (com-robust-rename) (com-robust-toggle) (com-robust-hide)
     (com-robust-size) (com-robust-join 1 2)))
  "For each kind its frame class and the commands a script can send.")

(defclass robust-lookup-frame (layout-wrapped-frame)
  ((lookups :initform nil :accessor robust-lookups)
   (reject :initform nil :accessor robust-reject-p)))

(defmethod frame-find-innermost-applicable-presentation :around
    ((frame robust-lookup-frame) context stream x y &key event)
  (push (list context stream x y event) (robust-lookups frame))
  (unless (robust-reject-p frame)
    (call-next-method)))

(defun robust-check-frame-lookup (frame stream contexts motion press)
  (let* ((thrown nil)
         (*input-context*
           (loop for name in contexts for index from 0
                 collect (let ((index index))
                           (cons (presentations-standard-name name)
                                 (lambda (object type event options)
                                   (declare (ignore object type options))
                                   (push (list index event) thrown))))))
         (x (pointer-event-x press)) (y (pointer-event-y press))
         (hover (find-innermost-applicable-presentation
                 *input-context* stream x y :frame frame
                 :modifier-state (event-modifier-state motion)))
         (hit (find-innermost-applicable-presentation
               *input-context* stream x y :frame frame :event press)))
    (holds (eq hit (frame-find-innermost-applicable-presentation
                    frame *input-context* stream x y :event press)))
    (multiple-value-bind (presentation translator context)
        (climi::find-innermost-presentation-context *input-context* stream x y
                                                    :frame frame :event press)
      (declare (ignore translator))
      (holds (eq hit presentation))
      (classify (cond ((null hit) :miss) ((eq context (first *input-context*)) :inner)
                      (t :outer)))
      (dolist (reject '(nil t))
        (setf (robust-reject-p frame) reject (robust-lookups frame) nil thrown nil)
        (climi::frame-input-context-wait-handler frame stream motion)
        (holds (equal (robust-lookups frame) (list (list *input-context* stream x y motion))))
        (holds (eq (and (not reject) hover) (car (climi::frame-highlited-presentation frame))))
        (setf (robust-lookups frame) nil)
        (frame-input-context-button-press-handler frame stream press)
        (holds (equal (robust-lookups frame) (list (list *input-context* stream x y press))))
        (holds (equal thrown (when (and hit (not reject))
                               (list (list (position context *input-context*) press)))))))))

(defproperty robust.frame.lookup-controls-hover-and-press
    ((translators (list (gen-presentations-translator
                         :from (lambda () (gen-member :integer :rational :real))
                         :gestures '(:select :edit) :priority (lambda () (gen-member 0 1 10)))
                        :min-length 1 :max-length 6))
     (presented (list (tuple (presentations-gen-numeric-name) (gen-integer-in 4 20))
                      :min-length 1 :max-length 4))
     (contexts (list (presentations-gen-numeric-name) :min-length 1 :max-length 3))
     (x (gen-integer-in 1 12)) (y (gen-integer-in 1 12))
     (modifiers (gen-member 0 0 +shift-key+)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (layout-call-with-frame
   (make-application-frame 'layout-wrapped-frame :frame-class 'robust-lookup-frame
                           :command-table (presentations-table-chain (list translators))
                           :options '(:application :scroll-bars nil))
   (lambda (frame)
     (layout-frame frame 100 100)
     (let ((stream (layout-wrapped-pane frame 'clim-stream-pane)))
       (loop for (name size) in presented
             do (add-output-record (make-instance 'standard-presentation
                                                  :object 1 :type (presentations-standard-name name)
                                                  :view +textual-view+ :single-box t
                                                  :x1 0 :y1 0 :x2 size :y2 size)
                                   (stream-output-history stream)))
       (robust-check-frame-lookup
        frame stream contexts
        (make-instance 'pointer-motion-event :sheet stream :x x :y y :modifier-state modifiers)
        (make-instance 'pointer-button-press-event :sheet stream :x x :y y
                       :button +pointer-left-button+ :modifier-state modifiers))))))
