(cl:in-package #:clim-tests)

(def-suite* :mcclim.utils
  :in :mcclim)

(test utils.partial-application
  (flet ((runtime (function &rest args)
           (declare (notinline climi::curry))
           (apply #'climi::curry function args)))
    (dolist (make (list (lambda (next) (climi::curry (funcall next #'list) (funcall next 1)))
                        (lambda (next) (runtime (funcall next #'list) (funcall next 1)))))
      (let* ((calls nil)
             (partial (funcall make (lambda (value) (push value calls) value))))
        (is (equal (list 1 #'list) calls))
        (is (equal '(1 2 3) (funcall partial 2 3)))
        (is (equal '(1 4) (funcall partial 4)))
        (is (= 2 (length calls)))))))

(defclass degraft-observer (sheet-parent-mixin sheet-multiple-child-mixin basic-sheet)
  ((ports :initform nil :accessor observed-ports)
   (on-degraft :initform nil :initarg :on-degraft :reader on-degraft)))

(defmethod climi::note-sheet-degrafted-internal :after (port (sheet degraft-observer))
  (push port (observed-ports sheet))
  (when (on-degraft sheet)
    (funcall (on-degraft sheet))))

(test utils.degraft-keeps-the-original-port
  (let* ((port (make-instance 'basic-port))
         (graft (make-instance 'graft :port port))
         (parent (make-instance 'degraft-observer))
         (root (make-instance 'degraft-observer
                              :on-degraft (lambda () (sheet-disown-child graft parent))))
         (child (make-instance 'degraft-observer))
         (leaf (make-instance 'degraft-observer)))
    (sheet-adopt-child child leaf)
    (sheet-adopt-child root child)
    (sheet-adopt-child parent root)
    (sheet-adopt-child graft parent)
    (is (eq port (port leaf)))
    (sheet-disown-child parent root)
    (is-false (port parent))
    (dolist (sheet (list parent root child leaf))
      (is (equal (list port) (observed-ports sheet))))))

(test utils.optional-arguments
  (declare (notinline climi::ensure-list climi::ensure-car climi::maybe-funcall))
  (dolist (input '(nil :single (:first :second)))
    (is (eql (climi::ensure-car input) (car (climi::ensure-list input))))
    (is (equal (climi::ensure-list input)
               (climi::maybe-funcall #'climi::ensure-list input))))
  (is-false (climi::maybe-funcall nil :unused)))

(test utils.shared-entry-presence
  (declare (notinline climi::find-shared-entry))
  (let* ((hash (constantly 0))
         (table (climi::make-shared-table #'equal hash)))
    (climi::set-shared-entry table '(a) nil)
    (climi::set-shared-entry table '(b) 42)
    (flet ((lookup (key)
             (multiple-value-list (climi::find-shared-entry table (list key) 0 #'equal))))
      (is (equal '(nil t) (lookup 'a)))
      (is (equal '(42 t) (lookup 'b)))
      (is (equal '(nil nil) (lookup 'c))))))

(test utils.protocol-equality
  (flet ((sample (n)
           (list (make-space-requirement :width n)
                 (make-rectangle* 0 0 n 3)
                 (make-rgb-color (/ n 4) 0 0)
                 (make-line-style :thickness n)
                 (make-scaling-transformation n 2))))
    (loop for a in (sample 1) for b in (sample 1) for c in (sample 2)
          do (is-true (climi::equals a b))
             (is-false (climi::equals a c)))))

(test resources.map-in-use-and-free
  (let ((climi::*resource-table* (make-hash-table :test #'eq)))
    (clim-sys:defresource map-test-object () :constructor (list nil))
    (let ((first (clim-sys:allocate-resource 'map-test-object))
          (second (clim-sys:allocate-resource 'map-test-object)))
      (clim-sys:deallocate-resource 'map-test-object first)
      (let ((seen nil))
        (clim-sys:map-resource
         (lambda (object in-use-p name)
           (is (eq name 'map-test-object))
           (push (cons object in-use-p) seen))
         'map-test-object)
        (is (= 2 (length seen)))
        (is (member first seen :key #'car))
        (is-false (cdr (assoc first seen)))
        (is-true (cdr (assoc second seen))))
      (clim-sys:deallocate-resource 'map-test-object second)
      (clim-sys:clear-resource 'map-test-object)
      (clim-sys:map-resource (lambda (&rest args) (fail "Unexpected entry: ~S" args))
                             'map-test-object))))


;;; Line splitting utility
;;; ============================================================================
(defun list-lines (string start end breaks)
  (declare (ignore end))
  (climi::collect (line)
    (do ((start start (car breaks))
         (breaks breaks (rest breaks)))
        ((null breaks)
         (line))
      (line (subseq string start (car breaks))))))

(defun lines (string &rest args &key (start 0) end margin (offset 0) count break-strategy)
  (declare (ignore margin count break-strategy))
  (list-lines string start end
              (apply #'climi::line-breaks string 1 :start start :initial-offset offset
                     (alexandria:remove-from-plist args :start :offset))))

(test line-breaks.smoke
  ;; Some cases.
  (let* ((string "ala ma kota a kot ma alę")
         (prefix "XXX XXX ")
         (suffix "XXX XXX ")
         (string1 (concatenate 'string prefix string suffix))
         (string2 (concatenate 'string prefix string))
         (string3 (concatenate 'string        string suffix))
         ;;
         (start1 (length prefix))
         (start2 start1)
         (end1 (- (length string1) (length suffix)))
         (end3 (- (length string3) (length suffix))))
    (flet ((check (margin offset result)
             (is (equal result (lines string  :margin margin :offset offset                        )))
             (is (equal result (lines string1 :margin margin :offset offset :start start1 :end end1)))
             (is (equal result (lines string2 :margin margin :offset offset :start start2          )))
             (is (equal result (lines string3 :margin margin :offset offset               :end end3)))))
      ;; Test emergency breaks with negative initial offset.
      (check 0 -3 '("ala" " " "m" "a" " " "k" "o" "t" "a" " " "a" " " "k" "o" "t" " " "m" "a" " " "a" "l" "ę"))
      ;; Similar to above but does not trigger a degenarte case where we violate the layout.
      (check 1 -2 '("ala" " " "m" "a" " " "k" "o" "t" "a" " " "a" " " "k" "o" "t" " " "m" "a" " " "a" "l" "ę"))
      ;; Usual case where each word may fit in a line.
      (check 5  1 '("ala " "ma " "kota " "a " "kot " "ma " "alę")))))

(defun gen-word ()
  (gen-one-element "lorem" "ipsum"))

(defun gen-text-element ()
  (let ((word (gen-word)))
    (lambda ()
      (case (random 10)
        (9 #\Newline)
        (t (funcall word))))))

(defun gen-text (&key (length (gen-integer :min 1 :max 20))
                      (element (gen-text-element)))
  (let ((elements (gen-list :length length :elements element)))
    (lambda ()
      (with-output-to-string (stream)
        (loop for previous = nil then element
              for element in (funcall elements)
              do (cond ((and previous (not (eql previous #\Newline)) (not (eql element #\Newline)))
                        (write-char #\Space stream)
                        (write-string element stream))
                       (t ; (and (eql previous #\Newline) (not (eql element #\Newline)))
                        (princ element stream))))))))

(defun gen-offset (&key (integer (gen-integer :min -10 :max 10)))
  (lambda ()
    (case (random 10)
      ((8 9 10) nil)
      (t        (funcall integer)))))

(defun gen-margin (&key (integer (gen-integer :min 1 :max 10)))
  (lambda ()
    (case (random 10)
      ((8 9 10) nil)
      (t        (funcall integer)))))

(defun gen-count (&key (integer (gen-integer :min 1 :max 10)))
  (lambda ()
    (case (random 10)
      ((8 9 10) nil)
      (t        (funcall integer)))))

(test line-breaks.random
  (for-all ((text     (gen-text))
            (offset   (gen-offset))
            (margin   (gen-margin))
            (count    (gen-count))
            (strategy (gen-one-element nil t)))

    (block nil
      (let* ((lines (handler-case
                        (apply #'lines text
                               :break-strategy strategy
                               (append (when offset (list :offset offset))
                                       (when margin (list :margin margin))
                                       (when count (list :count count))))
                      (error (condition)
                        (fail "For input~@
                               ~2@T~S~@
                               ~S ~S ~S ~S ~S ~S ~S ~S, signaled ~A."
                              text :offset offset :margin margin :count count :break-strategy strategy
                              condition)
                        (return))))
             (string (apply #'concatenate 'string lines)))
        (is-false (null lines)
                  "For input~@
                   ~2@T~S~@
                   ~S ~S ~S ~S ~S ~S ~S ~S, no lines were returned."
                  text :offset offset :margin margin :count count :break-strategy strategy)
        (if count
            (is-true (alexandria:starts-with-subseq string text))
            (is (string= text string)))
        (loop for line in lines
              do (is (null (find #\Newline (string-right-trim '(#\newline #\Linefeed #\return) line)))
                     "For input~@
                      ~2@T~S~@
                      ~S ~S ~S ~S ~S ~S ~S ~S, breaking into~@
                      ~2@T~S~@
                      contains a hard newline in ~S."
                     text :offset offset :margin margin :count count :break-strategy strategy
                     lines line))))))

;;; for interactive testing
(defun print-lines (string start margin &optional (offset 0) bstr
                                        &aux (pre (if (>= offset 0)
                                                      ""
                                                      (make-string (abs offset) :initial-element #\space))))
  (princ pre)
  (princ "|")
  (dotimes (i margin)
    (princ "-"))
  (princ "|")
  (let ((lines (list-lines string start (length string)
                           (climi::line-breaks string 1 :margin margin
                                                        :initial-offset offset
                                                        :start start
                                                        :break-strategy bstr)))
        (raggedness 0)
        (last-score 0))
    (format t "~16tLine width: ~s" margin)
    (flet ((pline (line off margin &aux (counter 0))
             (dotimes (i off) (princ #\space))
             (princ line)
             (dotimes (i (- margin (length line) off))
               (incf counter)
               (princ #\_))
             (princ "|")
             (format t "~16tRemaining space: ~s" counter)
             (setf last-score (expt counter 2))
             (incf raggedness last-score)))
      (terpri)
      (princ "|")
      (pline (first lines) offset margin)
      (dolist (line (rest lines))
        (terpri)
        (princ pre)
        (princ "|")
        (pline line 0 margin))
      (princ " (ignored)")
      (terpri)
      (princ pre)
      (princ "|")
      (dotimes (i margin)
        (princ "-"))
      (princ "|")
      (decf raggedness last-score)
      (format t "~16tLines: ~s; Raggedness: ~s"  (length lines) raggedness))))


(defun gen-unit ()
  (gen-one-element :character :line :point :pixel :mm))

(defun gen-invalid-space-spec ()
  (let ((value (gen-integer :min 0 :max 100))
        (unit (gen-unit)))
    (lambda ()
      (case (random 5)
        (0 :invalid-space)
        (1 #C(1 2))
        (2 (list (funcall value) :invalid-unit))
        (3 (list :invalid-real (funcall unit)))
        (4 (list (funcall value) (funcall unit) 3))))))

(defun gen-invalid-margin-spec-element ()
  (let ((anchor (gen-one-element :relative :absolute))
        (space (gen-invalid-space-spec)))
    (lambda ()
      (case (random 3)
        (0 :foo)
        (1 (list (funcall anchor) 1 2))
        (2 (list (funcall anchor) (funcall space)))))))

(defun gen-invalid-margin-spec ()
  (let ((edge (gen-one-element :left :right :top :bottom))
        (element (gen-invalid-margin-spec-element)))
    (lambda ()
      (list (funcall edge) (funcall element)))))

(test normalize-margin-spec
  (flet ((equals (spec-1 spec-2)
           (and (= (length spec-1) (length spec-2))
                (loop for (edge value) on spec-1 by #'cddr
                      always (equal value (getf spec-2 edge))))))
    (is (equals '(:left (:relative 0)
                  :top (:relative 0)
                  :right (:relative 0)
                  :bottom (:relative 0))
                (climi::normalize-margin-spec nil
                                              '(:left (:relative 0)
                                                :top (:relative 0)
                                                :right (:relative 0)
                                                :bottom (:relative 0)))))
    (is (equals '(:left (:relative 42)
                  :top (:relative 42)
                  :right (:absolute 3)
                  :bottom (:relative 0))
                (climi::normalize-margin-spec '(:left 42
                                                :top 42
                                                :right (:absolute 3)
                                                :bottom 0)
                                              '(:left (:relative 1)
                                                :top (:relative 1)
                                                :right (:relative 1)
                                                :bottom (:relative 1)))))
    (is (equals '(:left (:absolute 1)
                  :top (:relative 1)
                  :right (:absolute 1)
                  :bottom (:relative 0))
                (climi::normalize-margin-spec '(:left (:absolute 1)
                                                :top (:relative 1)
                                                :bottom 0)
                                              '(:left (:absolute 1)
                                                :top (:absolute 1)
                                                :right (:absolute 1)
                                                :bottom (:absolute 1)))))))

(test normalize-margin-spec.validation
  (for-all ((spec (gen-invalid-margin-spec)))
    (let ((default '(:left (:relative 0)
                     :top (:relative 0)
                     :right (:relative 0)
                     :bottom (:relative 0))))
      (signals error (climi::normalize-margin-spec spec default)))))

(test validate-parse-space
  (for-all ((spec (gen-invalid-space-spec)))
    (is (not (typep spec 'climi::space-spec)))))

(define-application-frame spacing-frame () ()
  (:pane :application :width 400 :height 300))

(defun call-with-spacing-pane (function)
  (let* ((port (find-port :server-path '(:null)))
         (frame (make-application-frame 'spacing-frame
                                        :frame-manager (find-frame-manager :port port))))
    (unwind-protect
         (progn (enable-frame frame)
                (funcall function (frame-standard-output frame)))
      (destroy-frame frame)
      (destroy-port port))))

(defun draw-gap (stream)
  (draw-rectangle* stream 0 0 30 20))

(defun output-size (stream function)
  (let ((record (with-output-to-output-record (stream) (funcall function stream))))
    (list (bounding-rectangle-width record) (bounding-rectangle-height record))))

(test parse-space.function
  "The space is what the function takes when it is called on the stream."
  (call-with-spacing-pane
   (lambda (stream &aux (cursor (multiple-value-list (stream-cursor-position stream))))
     (is (= 30 (climi::parse-space stream #'draw-gap :horizontal)))
     (is (= 20 (climi::parse-space stream #'draw-gap :vertical)))
     (is (= (text-size stream "some")
            (climi::parse-space stream (lambda (s) (write-string "some" s)) :horizontal)))
     (is (equal cursor (multiple-value-list (stream-cursor-position stream))))
     (is (zerop (output-record-count (stream-output-history stream)))))))

(test parse-space.function-in-tables-lists-and-graphs
  "A function gives the picture that its size gives as numbers."
  (flet ((table (x-spacing y-spacing)
           (lambda (stream)
             (formatting-table (stream :x-spacing x-spacing :y-spacing y-spacing)
               (dotimes (row 2)
                 (formatting-row (stream)
                   (dotimes (column 2)
                     (formatting-cell (stream) (draw-rectangle* stream 0 0 10 10))))))))
         (columns (spacing)
           (lambda (stream)
             (formatting-table (stream :x-spacing 5 :y-spacing 5 :multiple-columns 2
                                       :multiple-columns-x-spacing spacing)
               (dotimes (row 4)
                 (formatting-row (stream)
                   (formatting-cell (stream) (draw-rectangle* stream 0 0 10 10)))))))
         (items (x-spacing y-spacing)
           (lambda (stream)
             (formatting-item-list (stream :x-spacing x-spacing :y-spacing y-spacing
                                           :n-columns 2)
               (dotimes (item 4)
                 (formatting-cell (stream) (draw-rectangle* stream 0 0 10 10))))))
         (graph (generation within)
           (lambda (stream)
             (format-graph-from-roots
              '(:a) (lambda (node stream)
                      (declare (ignore node))
                      (draw-rectangle* stream 0 0 10 10))
              (lambda (node) (and (eq node :a) '(:b :c)))
              :stream stream :generation-separation generation
              :within-generation-separation within))))
    (call-with-spacing-pane
     (lambda (stream)
       (loop for (by-function by-number)
               in (list (list (table #'draw-gap #'draw-gap) (table 30 20))
                        (list (columns #'draw-gap) (columns 30))
                        (list (items #'draw-gap #'draw-gap) (items 30 20))
                        (list (graph #'draw-gap #'draw-gap) (graph 30 20)))
             do (is (equal (output-size stream by-number)
                           (output-size stream by-function))))
       (is (equal '(50 40) (output-size stream (table #'draw-gap #'draw-gap))))))))
