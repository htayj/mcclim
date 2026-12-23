(take-results)

(defun leaf-rectangles (record)
  (let ((leaves '()))
    (labels ((walk (record x y)
               (multiple-value-bind (left top right bottom) (bounding-rectangle* record)
                 (if (displayed-output-record-p record)
                     (when (visible-record-p record)
                       (push (list (+ left x) (+ top y) (+ right x) (+ bottom y)) leaves))
                     (multiple-value-bind (dx dy) (child-offset record)
                       (map-over-output-records #'(lambda (child) (walk child (+ x dx) (+ y dy)))
                                                record))))))
      (walk record 0 0))
    leaves))

(defun relative-origins (rectangles)
  (let ((sorted (sort (copy-list rectangles) #'< :key #'(lambda (r) (- (third r) (first r)))))
        (left (reduce #'min (mapcar #'first rectangles)))
        (top (reduce #'min (mapcar #'second rectangles))))
    (mapcar #'(lambda (r) (list (- (first r) left) (- (second r) top))) sorted)))

(defun box (stream width height)
  (draw-rectangle* stream 0 0 width height :filled t))

(defun origins-of (function)
  (call-with-parity-stream
   #'(lambda (stream)
       (funcall function stream)
       (relative-origins (leaf-rectangles (stream-output-history stream))))))

(defun bounds-of (function)
  (call-with-parity-stream
   #'(lambda (stream)
       (funcall function stream)
       (let ((leaves (leaf-rectangles (stream-output-history stream))))
         (list (reduce #'min (mapcar #'first leaves))
               (reduce #'min (mapcar #'second leaves))
               (reduce #'max (mapcar #'third leaves))
               (reduce #'max (mapcar #'fourth leaves)))))))

(defun draw-table (stream options cell-options)
  (apply #'invoke-table stream cell-options options))

(defun invoke-table (stream cell-options &key (x-spacing 10) (y-spacing 6) equalize)
  (formatting-table (stream :x-spacing x-spacing :y-spacing y-spacing
                            :equalize-column-widths equalize :move-cursor nil)
    (dolist (row '(((20 10) (44 12) (30 26)) ((40 22) (24 14) (36 10))))
      (formatting-row (stream)
        (dolist (cell row)
          (formatting-cell (stream :align-x (getf cell-options :align-x :left)
                                   :align-y (getf cell-options :align-y :top)
                                   :min-width (getf cell-options :min-width 0)
                                   :min-height (getf cell-options :min-height 0))
            (box stream (first cell) (second cell))))))))

(dolist (case '((:plain () ()) (:spacing (:x-spacing 25 :y-spacing 15) ())
                (:equal (:equalize t) ()) (:right () (:align-x :right))
                (:center () (:align-x :center)) (:bottom () (:align-y :bottom))
                (:middle () (:align-y :center)) (:min-width () (:min-width 60))
                (:min-height () (:min-height 50))))
  (probe (name-of "table" (first case))
    (origins-of #'(lambda (stream) (draw-table stream (second case) (third case))))))

(probe "table.columns"
  (origins-of
   #'(lambda (stream)
       (formatting-table (stream :x-spacing 10 :y-spacing 6 :move-cursor nil)
         (dolist (column '(((20 10) (40 22)) ((44 12) (24 14))))
           (formatting-column (stream)
             (dolist (cell column)
               (formatting-cell (stream) (box stream (first cell) (second cell))))))))))

(defvar *item-sizes* '((20 10) (22 10) (24 10) (26 10) (28 10) (30 10) (32 10)))

(defun draw-items (stream items &key n-columns n-rows max-width (row-wise t) (initial-spacing t))
  (formatting-item-list (stream :x-spacing 8 :y-spacing 5 :n-columns n-columns :n-rows n-rows
                                :max-width max-width :row-wise row-wise
                                :initial-spacing initial-spacing :move-cursor nil)
    (dolist (item items)
      (formatting-cell (stream) (box stream (first item) (second item))))))

(defvar *item-cases*
  '((:three-columns :n-columns 3) (:two-rows :n-rows 2) (:one-column :n-columns 1)
    (:column-wise :n-columns 3 :row-wise nil) (:max-width :max-width 110)
    (:no-initial-spacing :n-columns 2 :initial-spacing nil)))

(dolist (case *item-cases*)
  (probe (name-of "items" (first case))
    (origins-of #'(lambda (stream) (apply #'draw-items stream *item-sizes* (rest case)))))
  (probe (name-of "items-full" (first case))
    (origins-of #'(lambda (stream) (apply #'draw-items stream (butlast *item-sizes*) (rest case))))))

(defvar *graph* '((:a 20 :b :c) (:b 24 :d) (:c 28 :d :e) (:d 32) (:e 36)))

(defun draw-graph (stream &rest options)
  (apply #'format-graph-from-roots '(:a)
         #'(lambda (node stream) (box stream (second (assoc node *graph*)) 12))
         #'(lambda (node) (cddr (assoc node *graph*)))
         :stream stream :move-cursor nil
         :generation-separation 40 :within-generation-separation 14
         options))

(dolist (case '((:tree ()) (:merged (:merge-duplicates t))
                (:vertical (:orientation :vertical))
                (:vertical-merged (:orientation :vertical :merge-duplicates t))
                (:centered (:center-nodes t)) (:cutoff (:cutoff-depth 2))
                (:digraph (:graph-type :digraph :merge-duplicates t))
                (:dag (:graph-type :dag :merge-duplicates t))))
  (probe (name-of "graph.nodes" (first case))
    (origins-of
     #'(lambda (stream)
         (apply #'draw-graph stream
                :arc-drawer #'(lambda (&rest ignore) (declare (ignore ignore)) nil)
                (second case)))))
  (probe (name-of "graph.arcs" (first case))
    (let ((count 0))
      (call-with-parity-stream
       #'(lambda (stream)
           (apply #'draw-graph stream
                  :arc-drawer #'(lambda (&rest ignore) (declare (ignore ignore)) (incf count))
                  (second case))))
      count)))

(dolist (case '((:point draw-point* 20 30) (:line draw-line* 10 10 50 40)
                (:thick-line draw-line* 10 10 50 10 :line-thickness 5)
                (:rectangle draw-rectangle* 20 20 150 64)
                (:rectangle-outline draw-rectangle* 20 20 150 64 :filled nil)
                (:rectangle-thick draw-rectangle* 20 20 150 64 :filled nil :line-thickness 6)
                (:polygon draw-polygon* (10 10 60 10 35 50))
                (:polygon-outline draw-polygon* (10 10 60 10 35 50) :filled nil)
                (:polyline draw-polygon* (10 10 60 10 35 50) :filled nil :closed nil)
                (:circle draw-circle* 50 50 20)
                (:circle-outline draw-circle* 50 50 20 :filled nil)
                (:ellipse draw-ellipse* 50 50 30 0 0 10)
                (:ellipse-tilted draw-ellipse* 50 50 20 20 -5 5)
                (:arc draw-ellipse* 50 50 20 0 0 20 :start-angle 0 :end-angle 1 :filled nil)
                (:oval draw-oval* 50 50 30 10)
                (:arrow draw-arrow* 10 10 60 10)
                (:points draw-points* (10 10 40 20))
                (:lines draw-lines* (10 10 40 20 15 5 30 60))
                (:rectangles draw-rectangles* (10 10 40 20 50 50 70 60))))
  (probe (name-of "bounds" (first case))
    (bounds-of #'(lambda (stream) (apply (second case) stream (cddr case))))))

(probe "bounds.translated"
  (bounds-of #'(lambda (stream)
                 (with-translation (stream 100 50) (box stream 20 10)))))
(probe "bounds.scaled"
  (bounds-of #'(lambda (stream)
                 (with-scaling (stream 2 3) (draw-rectangle* stream 5 5 20 10)))))
(probe "bounds.nested-records"
  (bounds-of #'(lambda (stream)
                 (with-new-output-record (stream)
                   (box stream 20 10)
                   (with-new-output-record (stream)
                     (draw-rectangle* stream 40 40 60 55))))))
(probe "bounds.record-moved"
  (call-with-parity-stream
   #'(lambda (stream)
       (let ((record (with-new-output-record (stream) (box stream 20 10))))
         (setf (output-record-position record) (values 30 35))
         (multiple-value-list (bounding-rectangle* record))))))

(take-results)
