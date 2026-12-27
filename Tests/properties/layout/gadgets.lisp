(cl:in-package #:clim-properties)

;;; Gadgets with an initial value

(defparameter *layout-value-gadgets*
  '((:text-field :value "one")
    (:text-editor :value "one")
    (:toggle-button :value t)
    (:slider :min-value 0 :max-value 10 :value 3)
    (:list-pane :items ("one" "two") :value "two")
    (:list-pane :items ("one" "two") :mode :nonexclusive :value ("two"))
    (:option-pane :items ("one" "two") :value "two")
    (:radio-box :choices ("one" "two") :current-selection "two")
    (:check-box :choices ("one" "two") :current-selection ("two"))
    (:scroll-bar :min-value 0 :max-value 10 :value 3)))

(defproperty layout.gadget.creation-calls-no-callback
    ((gadget (apply #'gen-member *layout-value-gadgets*)) (again (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (destructuring-bind (type &rest options) gadget
    (classify type)
    (let ((calls '()))
      (flet ((note (&rest arguments) (push (rest arguments) calls)))
        (apply #'layout-call-with-wrapped
               (lambda (frame)
                 (layout-frame frame 300 300)
                 (holds (null calls) "making the gadget calls with ~S" calls)
                 (let ((pane (layout-wrapped-pane frame 'value-gadget)))
                   (when again
                     (setf (gadget-value pane :invoke-callback t) (gadget-value pane))
                     (holds calls "a new value calls nothing"))))
               type :value-changed-callback #'note options)))))

(defproperty layout.gadget.wheel-moves-an-option-by-one
    ((count (gen-integer-in 1 5))
     (start (gen-natural))
     (distances (list (gen-member -1 1 0 -1.0 1.0 0.0 -0.25 2.5 -3.0d0) :max-length 6)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((items (alexandria:iota count))
        (position (mod start count)))
    (layout-call-with-wrapped
     (lambda (frame)
       (layout-frame frame 300 300)
       (let ((pane (layout-wrapped-pane frame 'value-gadget)))
         (dolist (distance distances)
           (handle-event pane (make-instance 'climi::pointer-scroll-event
                                             :sheet pane :pointer nil :x 5 :y 5
                                             :button +pointer-wheel-up+ :modifier-state 0
                                             :delta-x 0 :delta-y distance))
           (setf position (alexandria:clamp (+ position (cond ((plusp distance) 1)
                                                              ((minusp distance) -1)
                                                              (t 0)))
                                            0 (1- count)))
           (holds (eql position (gadget-value pane))))))
     :option-pane :items items :value position)))

;;; Dialogs in a pane

(defvar *layout-fields*)
(defvar *layout-field-values*)

(defun layout-field-identifier (kind row)
  "An identifier that is made again at each display, if its kind allows that."
  (ecase kind
    (:symbol (nth row '(first second third fourth)))
    (:number row)
    (:string (format nil "field ~D" row))
    (:list (list row (format nil "field ~D" row)))))

(defparameter *layout-field-types*
  '((:string string "one") (:text-editor string "one") (:integer integer 7)
    (:slider (integer 0 10) 7) (:boolean boolean t)
    (:option (member :one :two) :two)))

(defun layout-display-fields (frame pane)
  (declare (ignore frame))
  (destructuring-bind (identifier type defaultp rows) *layout-fields*
    (setf *layout-field-values* '())
    (destructuring-bind (ptype default) (rest (assoc type *layout-field-types*))
      (dotimes (row rows)
        (push (multiple-value-list
               (apply #'accept ptype :stream pane :prompt "Field"
                                     :query-identifier (layout-field-identifier identifier row)
                                     (append (when defaultp (list :default default))
                                             (when (eq type :text-editor)
                                               (list :view +text-editor-view+)))))
              *layout-field-values*)
        (fresh-line pane)))))

(defun layout-check-fields (pane)
  (destructuring-bind (identifier type defaultp rows) *layout-fields*
    (let ((queries (coerce (climi::queries pane) 'list)))
      (holds (equal (loop for row below rows collect (layout-field-identifier identifier row))
                    (mapcar #'climi::query-identifier queries)))
      (dolist (query queries)
        (let ((record (climi::query-record query)))
          (holds (climi::output-record-ancestor-p (stream-output-history pane) record)
                 "the record of a field is not in the pane")
          (holds (climi::output-record-complete-p record))
          (holds (= 1 (output-record-count record)))))
      (when defaultp
        (loop with default = (third (assoc type *layout-field-types*))
              for (value nil changedp) in *layout-field-values*
              do (holds (equal default value))
                 (holds (not changedp) "a field that nobody touched counts as changed")))
      (mapcar #'climi::query-record queries))))

(defproperty layout.dialog.fields-are-displayed-again
    ((identifier (gen-member :symbol :number :string :list))
     (type (gen-member :string :text-editor :integer :slider :boolean :option))
     (defaultp (gen-boolean))
     (rows (gen-integer-in 1 3))
     (passes (list (tuple (gen-member :forced :plain :resynchronize) (gen-integer-in 0 4))
                   :max-length 4)))
    (:suite :mcclim.properties.layout :cost :stateful)
  (classify type)
  (let ((*layout-fields* (list identifier type defaultp rows))
        (*layout-field-values* '()))
    (layout-with-wrapped
        (frame 'climi::accept-values-pane
               :display-time :command-loop
               :display-function '(climi::accept-values-pane-displayer
                                   :displayer layout-display-fields))
      (layout-frame frame 300 300)
      (let ((pane (layout-wrapped-pane frame 'climi::accept-values-pane)))
        (redisplay-frame-pane frame pane :force-p t)
        (layout-check-fields pane)
        (loop for (pass new-rows) in passes
              do (setf (fourth *layout-fields*) new-rows)
                 (ecase pass
                   (:forced (redisplay-frame-pane frame pane :force-p t))
                   (:plain (redisplay-frame-pane frame pane))
                   (:resynchronize (climi::accept-values-resynchronize pane)))
                 (layout-check-fields pane))))))

(defproperty layout.dialog.fields-keep-their-records
    ((identifier (gen-member :symbol :number :string :list)) (rows (gen-integer-in 1 4)))
    (:suite :mcclim.properties.layout :cost :stateful)
  (let ((*layout-fields* (list identifier :integer t rows))
        (*layout-field-values* '()))
    (layout-with-wrapped
        (frame 'climi::accept-values-pane
               :display-time :command-loop
               :display-function '(climi::accept-values-pane-displayer
                                   :displayer layout-display-fields))
      (layout-frame frame 300 300)
      (let ((pane (layout-wrapped-pane frame 'climi::accept-values-pane)))
        (redisplay-frame-pane frame pane :force-p t)
        (let ((records (layout-check-fields pane)))
          (climi::fresh-queries pane)
          (redisplay (climi::av-record pane) pane)
          (holds (equal records (layout-check-fields pane))))))))
