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

(defproperty layout.gadget.new-items-keep-only-available-values
    ((kind (gen-member :list-pane :option-pane))
     (mode (gen-member :exclusive :nonexclusive))
     (sequence-type (gen-member 'list 'vector 'string))
     (letters (gen-string-of "abcd")) (invoke (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((exclusive (eq mode :exclusive))
         (selected (if exclusive '("B") '("B" "C")))
         (items (map sequence-type #'identity letters))
         (expected (loop for value in selected
                         when (find (char value 0) letters :test #'char-equal)
                           collect value))
         (calls '()))
    (flet ((note (pane value) (push (list pane value) calls)))
      (layout-with-wrapped (frame kind :mode mode :items '(#\A #\B #\C)
                                 :value (if exclusive (first selected) selected)
                                 :value-key #'string :test #'string-equal
                                 :value-changed-callback #'note)
        (let ((pane (layout-wrapped-pane frame 'value-gadget)))
          (layout-frame frame 300 300)
          (setf (list-pane-items pane :invoke-callback invoke) items)
          (holds (equalp (list-pane-items pane) items))
          (let ((value (gadget-value pane)))
            (if exclusive
                (holds (equal (first expected) value))
                (holds (alexandria:set-equal expected value :test #'equal)))
            (holds (equal calls (when invoke (list (list pane value))))))
          (when (typep pane 'list-pane)
            (holds (equalp (map 'vector #'string letters)
                           (climi::generic-list-pane-item-values pane)))))))))

(defproperty layout.gadget.scroll-endpoints-call-the-right-client
    ((ends (list (gen-member :top :bottom) :min-length 1 :max-length 8)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((calls nil))
    (flet ((note (bar end) (push (list *application-frame* bar end) calls)))
      (with-setter-frame (frame :row
                                `((push-button :label "Go")
                                  (scroll-bar :min-value 0 :max-value 10 :value 5
                                   :scroll-to-top-callback (,#'note :top)
                                   :scroll-to-bottom-callback (,#'note :bottom))))
        (let ((button (setter-pane frame 0)) (bar (setter-pane frame 1)))
          (dolist (end ends)
            (let ((*application-frame* nil))
              (funcall (ecase end
                         (:top #'scroll-to-top-callback)
                         (:bottom #'scroll-to-bottom-callback))
                       bar (gadget-client bar) (gadget-id bar)))
            (holds (equal calls (list (list frame bar end))))
            (setf calls nil)
            (let ((default (eq end :top)))
              (unless (eq default (push-button-show-as-default button))
                (holds (drawn-in-setter-frame
                        (lambda () (setf (push-button-show-as-default button) default)))))
              (window-clear button)
              (holds (null (frame-input-context-button-press-handler
                            frame button (make-instance 'pointer-button-press-event
                                                        :sheet button :button +pointer-left-button+))))
              (holds (eq default (push-button-show-as-default button))))))))))

(defun turn-wheel (pane distance)
  (handle-event pane (make-instance 'climi::pointer-scroll-event
                                    :sheet pane :pointer nil :x 5 :y 5
                                    :button +pointer-wheel-up+ :modifier-state 0
                                    :delta-x 0 :delta-y distance)))

(defun gen-wheel-distances ()
  "Distances in tenths of a step, each with the type of number that a backend reports."
  (generator (list (tuple (gen-integer-in -25 25) (gen-member :rational :single :double))
                   :max-length 12)))

(defun wheel-distance (tenths type)
  (ecase type
    (:rational (/ tenths 10))
    (:single (/ tenths 10f0))
    (:double (/ tenths 10d0))))

(defun wheel-steps (distances)
  "The whole steps after each of DISTANCES. What is left is dropped where the direction turns."
  (let ((rest 0))
    (loop for (tenths) in distances
          collect (multiple-value-bind (steps left)
                      (truncate (if (minusp (* rest tenths)) tenths (+ rest tenths)) 10)
                    (setf rest left)
                    steps))))

(defproperty layout.gadget.wheel-moves-an-option-by-whole-steps
    ((count (gen-integer-in 1 9)) (start (gen-natural)) (distances (gen-wheel-distances)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((position (mod start count)))
    (layout-with-wrapped (frame :option-pane :items (alexandria:iota count) :value position)
      (layout-frame frame 300 300)
      (let ((pane (layout-wrapped-pane frame 'value-gadget)))
        (loop for (tenths type) in distances
              for steps in (wheel-steps distances)
              do (turn-wheel pane (wheel-distance tenths type))
                 (setf position (alexandria:clamp (+ position steps) 0 (1- count)))
                 (holds (eql position (gadget-value pane))))))))

(defproperty layout.gadget.wheel-moves-a-slider-by-whole-steps
    ((maximum (gen-integer-in 2 20)) (start (gen-natural)) (quantized (gen-boolean))
     (distances (gen-wheel-distances)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((width (if quantized 5 1))
         (step (mod start (1+ maximum))))
    (layout-with-wrapped (frame :slider :min-value 0 :max-value (* width maximum)
                                        :value (* width step)
                                        :number-of-quanta (and quantized (1+ maximum)))
      (layout-frame frame 300 300)
      (let ((pane (layout-wrapped-pane frame 'value-gadget)))
        (climi::arm-gadget pane)
        (loop for (tenths type) in distances
              for steps in (wheel-steps distances)
              do (turn-wheel pane (wheel-distance tenths type))
                 (setf step (alexandria:clamp (- step steps) 0 maximum))
                 (holds (eql (* width step) (gadget-value pane))))))))

(defproperty layout.gadget.wheel-moves-a-slider-in-small-ranges
    ((minimum (gen-member 0 0.0 -1 1/2 0.25d0)) (range (gen-member 1 1.0 1/2 0.5 2 2.5 5 5.0d0 30.0))
     (tenth (gen-integer-in 0 10)) (kind (gen-member :exact :single))
     (distances (gen-wheel-distances)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let* ((maximum (+ minimum range))
         (exact-start (+ (rational minimum) (* (rational range) tenth 1/10)))
         (start (if (eq kind :exact) exact-start (float exact-start 1.0)))
         (expected exact-start))
    (layout-with-wrapped (frame :slider :min-value minimum :max-value maximum :value start)
      (layout-frame frame 300 300)
      (let ((pane (layout-wrapped-pane frame 'value-gadget)))
        (climi::arm-gadget pane)
        (loop for (tenths type) in distances
              for steps in (wheel-steps distances)
              for step = (if (and (every #'integerp (list minimum maximum (gadget-value pane)))
                                  (> range 1))
                             1
                             (min 1 (/ (rational range) 10)))
              do (turn-wheel pane (wheel-distance tenths type))
                 (setf expected (alexandria:clamp (- expected (* step steps))
                                                  (rational minimum) (rational maximum)))
                 (let ((value (gadget-value pane)))
                   (when (floatp start)
                     (holds (floatp value)))
                   (if (or (= expected (rational minimum)) (= expected (rational maximum)))
                       (holds (= expected (rational value)) "~S is not the end ~S" value expected)
                       (holds (< (abs (- expected (rational value))) 1/10000)
                              "~S is not ~S" value expected))))))))

(defproperty layout.gadget.wheel-turns-pages-by-whole-steps
    ((distances (gen-wheel-distances)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((pages 0))
    (layout-with-wrapped (frame :scroll-bar
                                :scroll-up-page-callback
                                (lambda (&rest arguments)
                                  (declare (ignore arguments))
                                  (decf pages))
                                :scroll-down-page-callback
                                (lambda (&rest arguments)
                                  (declare (ignore arguments))
                                  (incf pages)))
      (layout-frame frame 300 300)
      (let ((pane (layout-wrapped-pane frame 'climi::scroll-bar-pane)))
        (loop for (tenths type) in distances
              do (turn-wheel pane (wheel-distance tenths type)))
        (holds (eql pages (reduce #'+ (wheel-steps distances))))))))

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
