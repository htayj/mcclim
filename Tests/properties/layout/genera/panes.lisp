(defmacro lay-make (class &rest options)
  `(with-look-and-feel-realization ((find-frame-manager) nil)
     (apply #'make-pane ,class ,@options)))

(defclass lay-leaf (clim-silica::space-requirement-mixin sheet-permanently-enabled-mixin
                    basic-pane)
  ())

(defun refusal (condition)
  "The reason of CONDITION as keywords, without the text of the message."
  (let ((text (substitute #\Space #\Newline (princ-to-string condition))))
    (labels ((after (mark)
               (let ((place (search mark text)))
                 (and place (+ place (length mark)))))
             (key (thing)
               (if (and thing (symbolp thing)) (intern (symbol-name thing) :keyword) thing))
             (word (mark)
               (key (read-from-string text t nil :start (after mark))))
             (all (mark)
               (mapcar #'key (read-from-string text t nil :start (after mark)))))
      (cond ((after "No applicable method for ")
             (list* :no-method (word "No applicable method for ") (all "with arguments ")))
            ((after "to be too small ")
             (let ((size (substitute #\Space #\x (subseq text (after "to be too small ")))))
               (cons :too-small (read-from-string size))))
            ((after "Invalid box child") (list :invalid-box-child))
            ((after "The class ") (list :undefined-class (word "The class ")))
            (t (list (type-of condition)))))))

(defmacro lay-probe (&rest cases)
  `(list ,@(loop for (name form) in cases
                 collect `(list ,name
                                (handler-case (with-look-and-feel-realization
                                                  ((find-frame-manager) nil)
                                                ,form)
                                  (error (condition)
                                    (cons :error (refusal condition))))))))

(defun lay-pane (min-width width max-width min-height height max-height)
  (lay-make 'lay-leaf :min-width min-width :width width :max-width max-width
            :min-height min-height :height height :max-height max-height '()))

(defun lay-requirement (pane)
  (multiple-value-list (space-requirement-components (compose-space pane))))

(defun lay-rectangle (pane)
  (multiple-value-bind (x1 y1 x2 y2) (bounding-rectangle* pane)
    (multiple-value-bind (x y) (transform-position (sheet-transformation pane) x1 y1)
      (list x y (- x2 x1) (- y2 y1)))))

(defun lay-allocated (width height pane &rest leaves)
  (clim-silica::resize-sheet pane width height)
  (allocate-space pane width height)
  (list (lay-requirement pane) (mapcar #'lay-rectangle leaves)))

(defun lay-box (class options width height contents)
  "CONTENTS are numbers, :FILL, leaves or (n leaf)."
  (let ((pane (lay-make class :contents contents options)))
    (apply #'lay-allocated width height pane
           (loop for content in contents
                 for leaf = (if (consp content) (second content) content)
                 when (typep leaf 'lay-leaf) collect leaf))))

(defun lay-table (options width height rows)
  (let ((pane (lay-make 'table-pane :contents rows options)))
    (apply #'lay-allocated width height pane (remove nil (apply #'append rows)))))

(lay-probe
 ("0 leaf" (lay-requirement (lay-pane 1 2 3 4 5 6)))
 ("1 fill in a deficit"
  (lay-box 'vbox-pane '() 5 25
           (list (lay-pane 5 5 5 20 20 20) :fill (lay-pane 5 5 5 5 20 30))))
 ("1 fill in a surplus"
  (lay-box 'vbox-pane '() 5 60
           (list (lay-pane 5 5 5 20 20 20) :fill (lay-pane 5 5 5 5 20 30))))
 ("1 pane in fill in a deficit"
  (lay-box 'vbox-pane '() 5 25
           (list (lay-pane 5 5 5 5 20 30) (list :fill (lay-pane 5 5 5 5 20 30)))))
 ("2 table of widths (9 1) (1 9)"
  (lay-table '() 18 2 (list (list (lay-pane 9 9 9 1 1 1) (lay-pane 1 1 1 1 1 1))
                            (list (lay-pane 1 1 1 1 1 1) (lay-pane 9 9 9 1 1 1)))))
 ("3 table with spacing"
  (lay-table '(:x-spacing 2 :y-spacing 3) 20 20
             (list (list (lay-pane 0 5 9 0 5 9) (lay-pane 0 5 9 0 5 9))
                   (list (lay-pane 0 5 9 0 5 9) (lay-pane 0 5 9 0 5 9)))))
 ("6 fixed content smaller than its pane"
  (lay-box 'hbox-pane '() 5 5 (list (list 5 (lay-pane 9 9 9 5 5 5)))))
 ("6 fixed content larger than its pane"
  (lay-box 'hbox-pane '() 20 5 (list (list 20 (lay-pane 9 9 9 5 5 5)))))
 ("6 fixed content of one unit"
  (lay-box 'hbox-pane '() 1 5 (list (list 1 (lay-pane 2 2 2 5 5 5)))))
 ("7 gap and minor maximum"
  (lay-box 'hbox-pane '() 5 5 (list (lay-pane 1 2 3 1 2 9) 5)))
 ("7 fill and minor maximum"
  (lay-box 'hbox-pane '() 5 5 (list (lay-pane 1 2 3 1 2 9) :fill)))
 ("8 box of a gap with spacing"
  (lay-box 'hbox-pane '(:x-spacing 4) 10 5 (list 10)))
 ("8 box of a fill with spacing"
  (lay-box 'hbox-pane '(:x-spacing 4) 10 5 (list :fill)))
 ("8 box with spacing and one gap"
  (lay-box 'hbox-pane '(:x-spacing 4) 30 5
           (list (lay-pane 5 5 5 5 5 5) 10 (lay-pane 5 5 5 5 5 5))))
 ("8 the same with :spacing"
  (lay-box 'hbox-pane '(:spacing 4) 30 5
           (list (lay-pane 5 5 5 5 5 5) 10 (lay-pane 5 5 5 5 5 5))))
 ("12 unsupplied limits of a leaf" (lay-requirement (make-pane 'lay-leaf :width 7 :height 5)))
 ("12 no options" (lay-requirement (make-pane 'lay-leaf)))
 ("12 unsupplied limits of a box"
  (lay-requirement (make-pane 'hbox-pane :width 7 :contents (list (lay-pane 1 2 30 1 2 30)))))
 ("12 supplied maximum of a box"
  (lay-requirement (make-pane 'hbox-pane :max-width 50 :contents (list (lay-pane 1 2 30 1 2 30)))))
 ("13 relative limits"
  (lay-requirement (make-pane 'lay-leaf :width 7 :min-width '(3 :relative)
                                        :max-width '(4 :relative) :height 5)))
 ("13 relative first"
  (lay-requirement (make-pane 'lay-leaf :width 7 :min-width '(:relative 3) :height 5)))
 ("13 relative beyond zero"
  (lay-requirement (make-pane 'lay-leaf :width 7 :min-width '(9 :relative) :height 5)))
 ("14 change :spacing"
  (let ((box (make-pane 'hbox-pane :contents (list (lay-pane 5 5 5 5 5 5) (lay-pane 5 5 5 5 5 5)))))
    (list (lay-requirement box)
          (progn (change-space-requirements box :spacing 4) (lay-requirement box)))))
 ("14 change :x-spacing"
  (let ((box (make-pane 'hbox-pane :contents (list (lay-pane 5 5 5 5 5 5) (lay-pane 5 5 5 5 5 5)))))
    (list (lay-requirement box)
          (progn (change-space-requirements box :x-spacing 4) (lay-requirement box)))))
 ("10 change inside a restraining pane"
  (let* ((leaf (lay-pane 5 5 5 5 5 5))
         (after (lay-pane 5 5 5 5 5 5))
         (box (make-pane 'hbox-pane :contents (list leaf after)))
         (pane (make-pane 'restraining-pane :contents box)))
    (lay-allocated 10 5 pane)
    (list (lay-rectangle box) (lay-rectangle leaf) (lay-rectangle after)
          (progn (change-space-requirements leaf :width 2 :min-width 2 :max-width 2)
                 (list (lay-rectangle box) (lay-rectangle leaf) (lay-rectangle after)
                       (lay-requirement pane)))))))
