(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.franz-cases
  :in :mcclim.ledger)

(defun exercise-on-port (path name exercise)
  (let* ((port (find-port :server-path path))
         (manager (find-frame-manager :port port)))
    (unwind-protect
         (with-frame-manager (manager)
           (let ((*application-frame* (make-application-frame name :frame-manager manager)))
             (unwind-protect
                  (progn
                    (unless (eq :raster (first path)) (enable-frame *application-frame*))
                    (funcall exercise *application-frame*))
               (destroy-frame *application-frame*))))
      (destroy-port port))))

(test ledger.bordered-button
  (dolist (path '((:null) (:raster :width 640 :height 480)))
    (finishes (exercise-on-port path 'parcel-desk:parcel-desk #'parcel-desk:exercise-desk))))

(test ledger.overlapping-labels
  (dolist (path '((:null) (:raster :width 640 :height 480)))
    (finishes (exercise-on-port path 'label-stack:label-stack #'label-stack:exercise-stack))))

(test ledger.print-order
  (finishes (sb-ext:with-timeout 10
              (exercise-on-port '(:null) 'print-order:print-order #'print-order:exercise-order)))
  (dolist (path '((:null) (:raster :width 640 :height 480)))
    (finishes (exercise-on-port path 'print-order:print-proof #'print-order:exercise-fields))))

(define-application-frame replacement-frame () ()
  (:panes (catalog :list-pane :items '("old") :value "old")
          (choice :option-pane :items '("old") :value "old"))
  (:layouts (default (vertically () catalog choice))))

(test ledger.replacement-then-choice
  (with-ledger-frame (frame 'replacement-frame)
    (dolist (name '(catalog choice))
      (let ((pane (find-pane-named frame name)))
        (dolist (items '((:one :two) (14 21 28) ("green" "blue")))
          (let ((value (second items)))
            (setf (set-gadget-items pane) items
                  (gadget-value pane) value)
            (is (equal items (list-pane-items pane)))
            (is (eql value (gadget-value pane)))
            (handle-repaint pane +everywhere+)
            (when (eq name 'choice)
              (is (string= (princ-to-string value)
                           (climi::generic-option-pane-label pane))))))))))

(defvar *cell-values*)

(defun display-cell-values (frame stream)
  (declare (ignore frame))
  (let ((values '()))
    (formatting-table (stream)
      (dolist (row '((:north :east) (:west :south)))
        (formatting-row (stream)
          (dolist (id row)
            (formatting-cell (stream)
              (push (accept 'integer :stream stream :prompt nil :default 0
                                     :query-identifier id)
                    values))))))
    (setf *cell-values* (nreverse values))))

(define-application-frame cell-values-frame () ()
  (:command-table (cell-values-frame :inherit-from (climi::accept-values-pane)))
  (:panes (cells climi::accept-values-pane
                 :display-function '(climi::accept-values-pane-displayer
                                     :displayer display-cell-values)))
  (:layouts (default cells)))

(test ledger.unlabelled-table-queries
  (let ((*cell-values* nil))
    (with-ledger-frame (frame 'cell-values-frame)
      (let ((stream (find-pane-named frame 'cells)))
        (redisplay-frame-pane frame stream :force-p t)
        (is (equal '(0 0 0 0) *cell-values*))
        (flet ((change (id value)
                 (climi::av-update-query (climi::find-av-query id stream) value 'integer)
                 (setf *cell-values* nil)
                 (climi::accept-values-resynchronize stream)))
          (change :west 12)
          (is (equal '(0 0 12 0) *cell-values*))
          (change :east -5)
          (is (equal '(0 -5 12 0) *cell-values*))
          (change :west 0)
          (is (equal '(0 -5 0 0) *cell-values*)))))))

(test ledger.redisplay-border-size
  (with-output-to-drawing-stream (stream :raster :pattern :width 300 :height 100)
    (let* ((text "a")
           (record (updating-output (stream)
                     (updating-output (stream :unique-id :label :cache-value text)
                       (surrounding-output-with-border (stream)
                         (write-string text stream)))))
           (initial (bounding-rectangle-width record)))
      (setf text "a longer label")
      (redisplay record stream)
      (is (> (bounding-rectangle-width record) initial))
      (setf text "a")
      (redisplay record stream)
      (is (= initial (bounding-rectangle-width record))))))

(defun graph-connections (record)
  (let ((nodes '()) (links '()))
    (labels ((visit (child)
               (cond ((graph-node-output-record-p child)
                      (push (graph-node-object child) nodes))
                     ((typep child 'climi::standard-edge-output-record)
                      (push (list (graph-node-object (climi::from-node child))
                                  (graph-node-object (climi::to-node child))) links))
                     (t (map-over-output-records #'visit child)))))
      (visit record))
    (list (sort nodes #'<) (sort links #'< :key #'second))))

(test ledger.redisplay-graph-branch
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (branch nil)
           (record (updating-output (stream)
                     (format-graph-from-root
                      1 (lambda (node stream)
                          (updating-output (stream :unique-id node :cache-value node)
                            (princ node stream)))
                      (lambda (node) (case node (1 '(2 3)) (3 branch)))
                      :stream stream)))
           (initial (graph-connections record)))
      (is (equal '((1 2 3) ((1 2) (1 3))) initial))
      (setf branch '(4 5))
      (redisplay record stream)
      (is (equal '((1 2 3 4 5) ((1 2) (1 3) (3 4) (3 5))) (graph-connections record)))
      (setf branch nil)
      (redisplay record stream)
      (is (equal initial (graph-connections record))))))

(test ledger.presentation-in-filled-text
  (with-output-to-drawing-stream (stream :raster :pattern :width 300 :height 100)
    (dotimes (offset 9)
      (let* ((record nil)
             (root (with-output-to-output-record (stream)
                     (filling-output (stream :fill-width '(8 :character))
                       (write-string (make-string offset :initial-element #\M) stream)
                       (write-char #\Space stream)
                       (setf record (with-output-as-presentation (stream "key" 'string)
                                      (write-string "key" stream)))
                       (write-string " tail" stream)))))
        (is (plusp (bounding-rectangle-width record)))
        (multiple-value-bind (x y) (bounding-rectangle-center* record)
          (is (member record (climi::sensitive-presentations root x y))
              "Not sensitive after ~D characters" offset))))))

(defun formatted-runs (pane wrapped-p operation)
  (let ((record
          (with-output-to-output-record (pane)
            (let ((out (if wrapped-p
                           (make-instance 'standard-encapsulating-stream :stream pane)
                           pane)))
              (ecase operation
                (:fill (filling-output (out :fill-width '(6 :character) :after-line-break ">")
                         (write-string "MMMM MMMM" out)))
                (:indent (indenting-output (out 7) (write-line "field" out)))
                (:table (formatting-table (out)
                          (formatting-row (out)
                            (formatting-cell (out) (write-string "units" out))
                            (formatting-cell (out) (write-string "price" out)))))))))
        (runs '()))
    (labels ((visit (child)
               (if (typep child 'climi::draw-text-output-record)
                   (push (cons (copy-seq (slot-value child 'climi::string))
                               (multiple-value-list (bounding-rectangle* child))) runs)
                   (map-over-output-records #'visit child))))
      (visit record))
    runs))

(test ledger.wrapped-formatting
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((pane (find-pane-named frame 'plain)))
      (dolist (operation '(:fill :indent :table))
        (let ((expected (formatted-runs pane nil operation)))
          (is (not (null expected)))
          (handler-case (is (equalp expected (formatted-runs pane t operation)) "~A" operation)
            (error (condition) (fail "~A: ~A" operation condition))))))))

(test ledger.dynamic-frame-manager
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((*default-frame-manager* (frame-manager frame))
           (chosen (climi::make-frame-manager (port frame))))
      (is (not (eq chosen *default-frame-manager*)))
      (with-frame-manager (chosen)
        (let ((*default-server-path* '(:unused)))
          (is (eq chosen (find-frame-manager)))
          (with-frame-manager (*default-frame-manager*)
            (is (eq *default-frame-manager* (find-frame-manager))))
          (is (eq chosen (find-frame-manager)))))
      (is (eq *default-frame-manager* (find-frame-manager))))))
