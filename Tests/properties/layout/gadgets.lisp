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

(defun turn-wheel (pane distance &optional (sideways 0))
  (handle-event pane (make-instance 'climi::pointer-scroll-event
                                    :sheet pane :pointer nil :x 5 :y 5
                                    :button +pointer-wheel-up+ :modifier-state 0
                                    :delta-x sideways :delta-y distance)))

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

;;; The wheel over a pane in a scroller

(defun wheel-scrolled-place (pane)
  (mapcar #'rational (multiple-value-list
                      (bounding-rectangle-position (climi::pane-viewport-region pane)))))

(defun wheel-scrolled-ends (pane)
  "The first and the last place of the viewport from top to bottom."
  (with-bounding-rectangle* (nil top nil bottom) (sheet-region pane)
    (list (rational top)
          (- (rational bottom)
             (rational (bounding-rectangle-height (climi::pane-viewport-region pane)))))))

(defun call-with-wheel-scrolled-pane (function top width height lines)
  "Call FUNCTION with a pane, whose region goes from TOP to HEIGHT, and the distance of one step.
A stream pane rounds the edges of its output, but other panes and programs do not."
  (layout-with-wrapped (frame :application :width 200 :height 200 :scroll-bars t)
    (layout-frame frame 240 240)
    (let ((pane (layout-wrapped-pane frame 'clim-stream-pane))
          (climi::*mouse-scroll-distance* lines))
      (setf (sheet-region pane) (make-rectangle* 0 top width height))
      (holds (region-equal (sheet-region pane) (make-rectangle* 0 top width height)))
      (funcall function pane (* lines (rational (climi::scroll-quantum pane)))))))

(defun wheel-model (place rest distance ends)
  "The place after DISTANCE, a whole pixel between ENDS, and what is left of a pixel."
  (let ((exact (+ place distance (if (minusp (* rest distance)) 0 rest)))
        (first (ceiling (first ends)))
        (last (floor (second ends))))
    (cond ((<= exact first) (list first 0))
          ((>= exact last) (list last 0))
          ((minusp (if (zerop distance) rest distance)) (multiple-value-list (ceiling exact)))
          (t (multiple-value-list (floor exact))))))

(defun gen-wheel-lines ()
  (gen-member 4 19/5 1/3 73/48))

(defproperty layout.scroller.wheel-goes-by-whole-pixels
    ((above (gen-integer-in -3 5)) (quarters (gen-integer-in 0 3)) (lines (gen-wheel-lines))
     (operations (list (frequency
                        (6 (tuple :wheel (gen-integer-in -25 25)
                                  (gen-member :rational :single :double)))
                        (2 (tuple :program (gen-integer-in 0 4000)))
                        (1 (tuple :bar (gen-member -1 1))))
                       :min-length 1 :max-length 12)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "What is left of a pixel goes to the next step in the same direction, and is dropped when
something else scrolls the pane."
  (call-with-wheel-scrolled-pane
   (lambda (pane step)
     (let ((ends (wheel-scrolled-ends pane))
           (bar (slot-value (climi::pane-scroller pane) 'climi::vscrollbar))
           (rest 0))
       (loop for (kind amount type) in operations
             for before = (second (wheel-scrolled-place pane))
             do (classify kind)
                (ecase kind
                  (:wheel
                   (turn-wheel pane (wheel-distance amount type))
                   (destructuring-bind (expected left)
                       (wheel-model before rest (* step (/ amount 10)) ends)
                     (setf rest left)
                     (let ((place (second (wheel-scrolled-place pane))))
                       (holds (integerp place) "The pane stands at ~S" place)
                       (holds (= expected place) "At ~S, not at ~S" place expected))))
                  (:program (scroll-extent pane 0 (/ amount 4)))
                  (:bar (climi::scroll-line-callback bar amount)))
                (unless (or (eq kind :wheel) (= before (second (wheel-scrolled-place pane))))
                  (setf rest 0)))))
   (- (/ above 4)) 300 (+ 1000 (/ quarters 4)) lines))

(defproperty layout.scroller.small-steps-of-the-wheel-go-as-far-as-a-large-one
    ((lines (gen-wheel-lines)) (start (gen-integer-in 300 700))
     (tenths (list (gen-integer-in 0 6) :min-length 2 :max-length 10))
     (up (gen-boolean)) (type (gen-member :rational :single :double)) (sideways (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (call-with-wheel-scrolled-pane
   (lambda (pane step)
     (declare (ignore step))
     (flet ((place-after (steps)
              (scroll-extent pane 0 0)
              (scroll-extent pane start start)
              (dolist (step steps)
                (let ((distance (wheel-distance (if up (- step) step) type)))
                  (if sideways
                      (turn-wheel pane 0 distance)
                      (turn-wheel pane distance))))
              (wheel-scrolled-place pane)))
       (let ((small (place-after tenths))
             (large (place-after (list (reduce #'+ tenths)))))
         (holds (equal small large) "~S by small steps and ~S by one" small large))))
   0 1500 1500 lines))

(defproperty layout.scroller.a-step-back-of-a-bar-undoes-a-step
    ((bars (gen-member :both :vertical :horizontal)) (sideways (gen-boolean))
     (corner (tuple (gen-integer-in -9 9) (gen-integer-in -9 9)))
     (start (tuple (gen-integer-in 0 2000) (gen-integer-in 0 2000)))
     (spacing (gen-member 0 1/2 3/4)) (pages (gen-boolean)) (steps (gen-integer-in 1 4)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The pane keeps its part of a pixel, stays within its ends and does not move the other way."
  (let ((sideways (if (eq bars :both) sideways (eq bars :horizontal))))
    (layout-with-wrapped (frame :application :width 200 :height 200 :scroll-bars bars
                                             :vertical-spacing spacing)
      (layout-frame frame 240 240)
      (let* ((pane (layout-wrapped-pane frame 'clim-stream-pane))
             (scroller (climi::pane-scroller pane))
             (bar (slot-value scroller (if sideways 'climi::hscrollbar 'climi::vscrollbar)))
             (callback (if pages #'climi::scroll-page-callback #'climi::scroll-line-callback)))
        (destructuring-bind (left top) (mapcar (lambda (quarters) (/ quarters 4)) corner)
          (setf (sheet-region pane) (make-rectangle* left top (+ left 3000) (+ top 3000)))
          (scroll-extent pane (+ left (/ (first start) 4)) (+ top (/ (second start) 4)))
          (flet ((place ()
                   (destructuring-bind (x y) (wheel-scrolled-place pane)
                     (if sideways (list x y) (list y x)))))
            (destructuring-bind (first other) (place)
              (flet ((check-place ()
                       (destructuring-bind (now other-now) (place)
                         (holds (integerp (- now first)) "From ~S to ~S" first now)
                         (holds (<= (if sideways left top) now) "At ~S, before the first" now)
                         (holds (= other other-now) "The other way from ~S to ~S"
                                other other-now))))
                (loop repeat steps do (funcall callback bar -1) (check-place))
                (loop repeat steps do (funcall callback bar 1) (check-place))
                (holds (= first (first (place))) "From ~S back to ~S"
                       first (first (place)))))))))))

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

;;; Boxes of buttons

(defun gen-box-step ()
  "To select some of the buttons, with or without a callback, or to press one."
  (generator (frequency (2 (tuple :select (list (gen-natural) :max-length 3) (gen-boolean)))
                        (3 (tuple :press (gen-natural))))))

(defun same-set-p (one other)
  (null (set-exclusive-or one other)))

(defproperty layout.gadget.box-and-buttons-agree
    ((type (gen-member :radio-box :check-box)) (count (gen-integer-in 1 4))
     (start (gen-natural)) (steps (list (gen-box-step) :max-length 6)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The selection of a box is the buttons that are on, and a change is told once."
  (classify type)
  (let* ((calls '())
         (radiop (eq type :radio-box))
         (choices (loop for i below count collect (format nil "choice ~D" i))))
    (layout-with-wrapped (frame type :choices choices
                                     :value-changed-callback
                                     (lambda (gadget value)
                                       (declare (ignore gadget))
                                       (push value calls)))
      (layout-frame frame 300 300)
      (let* ((box (layout-wrapped-pane frame (if radiop 'radio-box 'check-box)))
             (buttons (if radiop (radio-box-selections box) (check-box-selections box)))
             (expected '()))
        (holds (equal choices (mapcar #'gadget-label buttons)))
        (flet ((button (index) (nth (mod index count) buttons))
               (selection ()
                 (if radiop
                     (alexandria:ensure-list (radio-box-current-selection box))
                     (check-box-current-selection box)))
               (select (selection callback)
                 (cond (callback
                        (setf (gadget-value box :invoke-callback t)
                              (if radiop (first selection) selection)))
                       (radiop
                        (setf (radio-box-current-selection box) (first selection)))
                       (t
                        (setf (check-box-current-selection box) selection)))))
          (loop for (kind argument callback) in (cons (list :select (list start) nil) steps)
                for before = expected
                do (setf calls '())
                   (ecase kind
                     (:select
                      (setf expected (remove-duplicates (mapcar #'button argument)))
                      (when radiop
                        (setf expected (when expected (list (first expected)))))
                      (select expected callback)
                      (holds (= (if callback 1 0) (length calls))
                             "~D callbacks for one selection" (length calls)))
                     (:press
                      (let ((button (button argument)))
                        (setf expected (cond (radiop (list button))
                                             ((member button before) (remove button before))
                                             (t (cons button before)))
                              (gadget-value button :invoke-callback t)
                              (not (gadget-value button)))
                        (holds (= (if (same-set-p before expected) 0 1) (length calls))
                               "~D callbacks for one press" (length calls)))))
                   (holds (same-set-p expected (selection)))
                   (when calls
                     (holds (same-set-p expected (alexandria:ensure-list (first calls)))))
                   (dolist (button buttons)
                     (holds (eq (and (member button expected) t) (gadget-value button))))))))))

(defproperty layout.gadget.box-value-is-its-selection
    ((type (gen-member :radio-box :check-box)) (count (gen-integer-in 2 5))
     (indices (list (gen-natural) :min-length 2 :max-length 5)) (invoke-callback (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The value given to a box is its current selection, the very buttons, and only they are on."
  (classify type)
  (let ((radiop (eq type :radio-box)))
    (layout-with-wrapped (frame type :choices (loop for i below count
                                                    collect (format nil "choice ~D" i)))
      (layout-frame frame 300 300)
      (let* ((box (layout-wrapped-pane frame (if radiop 'radio-box 'check-box)))
             (buttons (if radiop (radio-box-selections box) (check-box-selections box))))
        (holds (= count (length buttons)))
        (dolist (index indices)
          (let ((button (nth (mod index count) buttons)))
            (setf (gadget-value box :invoke-callback invoke-callback)
                  (if radiop button (list button)))
            (if radiop
                (holds (eq button (radio-box-current-selection box)))
                (holds (equal (list button) (check-box-current-selection box))))
            (holds (equal (list button) (remove nil buttons :key #'gadget-value)))))))))

(defproperty layout.gadget.box-starts-with-the-named-buttons
    ((type (gen-member :radio-box :check-box)) (count (gen-integer-in 1 5))
     (indices (list (gen-natural) :max-length 3)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "A string among the choices is a button with that label and id, and a string selects its button."
  (classify type)
  (let* ((radiop (eq type :radio-box))
         (choices (loop for i below count collect (format nil "choice ~D" i)))
         (names (remove-duplicates (loop for index in (if radiop (alexandria:ensure-list (first indices))
                                                          indices)
                                         collect (copy-seq (nth (mod index count) choices)))
                                   :test #'equal)))
    (layout-with-wrapped (frame type :choices choices
                                     :current-selection (if radiop (first names) names))
      (layout-frame frame 300 300)
      (let* ((box (layout-wrapped-pane frame (if radiop 'radio-box 'check-box)))
             (buttons (if radiop (radio-box-selections box) (check-box-selections box)))
             (selection (alexandria:ensure-list (gadget-value box))))
        (holds (equal choices (mapcar #'gadget-label buttons)))
        (holds (equal choices (mapcar #'gadget-id buttons)))
        (dolist (button buttons)
          (holds (eq (if radiop :one-of :some-of) (climi::gadget-indicator-type button))))
        (holds (same-set-p selection (remove nil buttons :key #'gadget-value)))
        (holds (null (set-exclusive-or names (mapcar #'gadget-label selection) :test #'equal)))))))

(defproperty layout.gadget.box-refuses-an-unknown-name
    ((type (gen-member :radio-box :check-box)) (count (gen-integer-in 0 3)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The value of a box is made of its buttons, so a string that is no choice is an error."
  (let ((choices (loop for i below count collect (format nil "choice ~D" i))))
    (holds (handler-case
               (layout-with-wrapped (frame type :choices choices
                                                :current-selection (if (eq type :radio-box)
                                                                       "another"
                                                                       '("another")))
                 (progn frame nil))
             (error () t)))))

;;; Ranges

(defun gen-range-step ()
  (generator (frequency (1 (tuple :min (gen-integer-in 0 9)))
                        (1 (tuple :max (gen-integer-in 10 20)))
                        (1 (tuple :value (gen-integer-in 0 20))))))

(defproperty layout.gadget.value-stays-in-its-range
    ((type (gen-member :slider :scroll-bar)) (steps (list (gen-range-step) :max-length 8)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (let ((minimum 0) (maximum 20) (value 10))
    (layout-with-wrapped (frame type :min-value minimum :max-value maximum :value value)
      (layout-frame frame 300 300)
      (let ((pane (layout-wrapped-pane frame 'climi::range-gadget)))
        (loop for (kind number) in steps
              do (ecase kind
                   (:min (setf minimum number
                               (gadget-min-value pane) number))
                   (:max (setf maximum number
                               (gadget-max-value pane) number))
                   (:value (setf value (alexandria:clamp number minimum maximum)
                                 (gadget-value pane) value)))
                 (setf value (alexandria:clamp value minimum maximum))
                 (holds (= minimum (gadget-min-value pane)))
                 (holds (= maximum (gadget-max-value pane)))
                 (holds (= (- maximum minimum) (gadget-range pane)))
                 (holds (= value (gadget-value pane))))))))

(defun gen-fraction-step ()
  (generator (frequency (1 (tuple :value (gen-integer-in 0 10)))
                        (1 (tuple :size (gen-integer-in 1 9))))))

(defproperty layout.gadget.scroll-bar-fractions
    ((minimum (gen-integer-in -5 5)) (range (gen-member 1/2 1 3 100))
     (steps (list (gen-fraction-step) :max-length 6)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The part before the visible one, and the visible one, are what they were set to. The visible
part does not go past the end."
  (layout-with-wrapped (frame :scroll-bar :min-value minimum :max-value (+ minimum range)
                                          :value minimum :thumb-size (/ range 4))
    (layout-frame frame 20 300)
    (let ((pane (layout-wrapped-pane frame 'climi::scroll-bar-pane)) (value 0) (size 1/5))
      (loop for (kind tenths) in steps
            for fraction = (/ tenths 10)
            do (if (eq kind :value)
                   (setf value fraction
                         (scroll-bar-current-value pane) fraction)
                   (setf size fraction
                         (scroll-bar-current-size pane) fraction))
               (setf value (min value (- 1 size)))
               (holds (= size (scroll-bar-current-size pane)))
               (holds (= value (scroll-bar-current-value pane)))
               (multiple-value-bind (y1 y2 y3) (climi::scroll-bar/thumb-bed* pane)
                 (holds (< (* 5 climi::*minimum-thumb-size*) (- y3 y1)))
                 (holds (<= (abs (- (- y3 y2)
                                    (max climi::*minimum-thumb-size* (* size (- y3 y1)))))
                            1)
                        "the thumb is not as large as the visible part"))))))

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

;;; The buttons of a radio box and of a check box in a dialog

(defvar *layout-choices*)

(defun layout-draw-choice (name stream)
  (draw-rectangle* stream 0 0 (* 10 (length name)) 30 :ink +red+))

(defun layout-display-choices (frame pane)
  (declare (ignore frame))
  (destructuring-bind (type view) *layout-choices*
    (accept type :stream pane :prompt "Choice" :view view)))

(defproperty layout.dialog.buttons-of-choices
    ((box (gen-member '(completion climi::radio-box-view)
                      '(subset-completion climi::check-box-view)))
     (names (gen-member '("a") '("a" "bcd") '("abc" "de" "f")))
     (printer-p (gen-boolean))
     (background (gen-member nil +red+)) (foreground (gen-member nil +blue+))
     (style (gen-member nil '(:fix :bold 20))))
    (:suite :mcclim.properties.layout :cost :heavy)
  (destructuring-bind (type view) box
    (let* ((style (and style (parse-text-style style)))
           (*layout-choices*
             (list (if printer-p `((,type ,names) :printer layout-draw-choice) `(,type ,names))
                   (append (list view)
                           (and background (list :background background))
                           (and foreground (list :foreground foreground))
                           (and style (list :text-style style)))))
           (buttons '()))
      (layout-with-wrapped
          (frame 'climi::accept-values-pane
                 :display-time :command-loop
                 :display-function '(climi::accept-values-pane-displayer
                                     :displayer layout-display-choices))
        (layout-frame frame 400 300)
        (let ((pane (layout-wrapped-pane frame 'climi::accept-values-pane)))
          (redisplay-frame-pane frame pane :force-p t)
          (map-over-sheets (lambda (sheet)
                             (when (typep sheet 'toggle-button)
                               (push sheet buttons)))
                           pane)
          (holds (alexandria:set-equal names (mapcar #'gadget-id buttons) :test #'equal))
          (dolist (button buttons)
            (let ((name (gadget-id button)) (label (gadget-label button)))
              (if printer-p
                  (multiple-value-bind (width height) (climi::label-picture-size label)
                    (holds (and width (= width (* 10 (length name))) (= height 30))
                           "The label of ~S is ~S" name label))
                  (holds (equal name label))))
            (when background
              (holds (eq background (pane-background button))))
            (when foreground
              (holds (eq foreground (pane-foreground button))))
            (when style
              (holds (climi::text-style-equalp style (pane-text-style button))))))))))

(defproperty layout.dialog.panes-of-choices
    ((box (gen-member '(completion climi::option-pane-view) '(completion climi::list-pane-view)
                      '(subset-completion climi::list-pane-view)))
     (names (gen-member '("a") '("a" "bcd") '(1 22 333) '(:solid :dashed)))
     (printer-p (gen-boolean)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (destructuring-bind (type view) box
    (when (and printer-p (notevery #'stringp names))
      (discard))
    (let ((*layout-choices* (list `((,type ,names)
                                    :name-key identity
                                    ,@(when printer-p '(:printer layout-draw-choice)))
                                  (list view))))
      (layout-with-wrapped
          (frame 'climi::accept-values-pane
                 :display-time :command-loop
                 :display-function '(climi::accept-values-pane-displayer
                                     :displayer layout-display-choices))
        (layout-frame frame 400 300)
        (redisplay-frame-pane frame (layout-wrapped-pane frame 'climi::accept-values-pane)
                              :force-p t)
        (let* ((pane (layout-wrapped-pane frame 'climi::meta-list-pane))
               (space (compose-space pane))
               (labels (if (typep pane 'climi::generic-list-pane)
                           (coerce (climi::generic-list-pane-item-strings pane) 'list)
                           (climi::generic-option-pane-labels pane))))
          (loop for name in names
                for label in labels
                for (width height) = (multiple-value-list (climi::label-picture-size label))
                do (cond (printer-p
                          (holds (and width (= width (* 10 (length name))) (= height 30))
                                 "The label of ~S is ~S" name label)
                          (holds (< width (space-requirement-width space)))
                          (holds (< height (space-requirement-height space))))
                         (t
                          (holds (equal label (princ-to-string name)))))))))))

(defun layout-place (sheet)
  "The upper left corner of SHEET in its parent."
  (bounding-rectangle* (transform-region (sheet-transformation sheet) (sheet-region sheet))))

(defproperty layout.dialog.choices-in-rows-and-columns
    ((box (gen-member '(completion climi::radio-box-view)
                      '(subset-completion climi::check-box-view)))
     (count (gen-integer-in 1 9))
     (rows (gen-member nil 1 2 3 9)) (columns (gen-member nil 1 2 3 9))
     (spacing (gen-member 0 1 7)))
    (:suite :mcclim.properties.layout :cost :heavy)
  (unless (or rows columns)
    (discard))
  (destructuring-bind (type view) box
    (let ((*layout-choices*
            (list `(,type ,(loop for index below count
                                 collect (format nil "~V@{~D~:*~}" (1+ (mod index 4)) index)))
                  `(,view :spacing ,spacing ,@(and rows (list :rows rows))
                          ,@(and columns (list :columns columns)))))
          (width (min count (or columns (ceiling count rows))))
          (buttons '()))
      (layout-with-wrapped
          (frame 'climi::accept-values-pane
                 :display-time :command-loop
                 :display-function '(climi::accept-values-pane-displayer
                                     :displayer layout-display-choices))
        (layout-frame frame 400 300)
        (let ((pane (layout-wrapped-pane frame 'climi::accept-values-pane)))
          (redisplay-frame-pane frame pane :force-p t)
          (map-over-sheets (lambda (sheet)
                             (when (typep sheet '(or radio-box check-box))
                               (setf buttons (climi::box-buttons sheet))))
                           pane)
          (holds (= count (length buttons)))
          (loop for (button . rest) on buttons
                for index from 0
                for below = (nth (1- width) rest)
                do (with-bounding-rectangle* (x1 nil x2 y2)
                       (transform-region (sheet-transformation button) (sheet-region button))
                     (when (and rest (plusp (mod (1+ index) width)))
                       (holds (< (abs (- (+ x2 spacing) (layout-place (first rest)))) 1/100)
                              "Button ~D ends at ~S" index x2))
                     (when below
                       (multiple-value-bind (x y) (layout-place below)
                         (holds (and (< (abs (- x x1)) 1/100) (< (abs (- y y2 spacing)) 1/100))
                                "Button ~D is above ~S, ~S" index x y))))))))))
