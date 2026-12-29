(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.franz-suite
  :in :mcclim.ledger)

(define-application-frame listed-style-frame () ()
  (:menu-bar nil)
  (:panes (notes :application :text-style '(:serif :italic 18) :scroll-bars nil)
          (title :label-pane :label "title" :text-style '(:sans-serif :bold 14))
          (apply-button :push-button :label "apply" :text-style '(:fix nil 12)))
  (:layouts (default (vertically () notes title apply-button))))

(test ledger.pane-text-style-as-a-list
  "The panes of clim-tests in test-suite.lisp of Franz give their text style as a list."
  (with-ledger-frame (frame 'listed-style-frame)
    (flet ((style (name) (pane-text-style (find-pane-named frame name))))
      (is (eq (make-text-style :serif :italic 18) (style 'notes)))
      (is (eq (make-text-style :sans-serif :bold 14) (style 'title)))
      (is (eq (make-text-style :fix nil 12) (style 'apply-button))))
    (is (eq (make-text-style :serif :italic 18)
            (medium-text-style (find-pane-named frame 'notes)))))
  (signals error (make-pane 'label-pane :label "title" :text-style '(:serif :italic)))
  (signals error (make-pane 'label-pane :label "title" :text-style :serif)))

(define-command-table shared-by-name)

(define-command (com-shared-by-name :command-table shared-by-name) () 'shared)

(define-application-frame named-table-frame () ()
  (:command-table shared-by-name)
  (:pane (make-pane 'label-pane :label "")))

(define-application-frame listed-table-frame () ()
  (:command-table (shared-by-name))
  (:pane (make-pane 'label-pane :label "")))

(test ledger.command-table-by-name
  "Most frames in test.lisp of Franz name the command table of another frame without a list."
  (dolist (name '(named-table-frame listed-table-frame))
    (with-ledger-frame (frame name)
      (is (eq (find-command-table 'shared-by-name) (frame-command-table frame)))
      (is (eq 'shared (execute-frame-command frame '(com-shared-by-name)))))))

(defvar *graft-of-new-panes*)

(define-application-frame graft-asking-frame () ()
  (:pane (progn (setf *graft-of-new-panes* (graft *application-frame*))
                (make-pane 'label-pane :label ""))))

(test ledger.graft-while-panes-are-made
  "The first frame in test.lisp of Franz draws a label for the graft of the frame it is in."
  (let ((*graft-of-new-panes* nil))
    (with-ledger-frame (frame 'graft-asking-frame)
      (is (not (null *graft-of-new-panes*)))
      (is (eq (find-graft :port (port frame)) *graft-of-new-panes*))
      (is (eq (graft frame) *graft-of-new-panes*))
      (disown-frame (frame-manager frame) frame)
      (is (null (graft frame))))))

(test ledger.pixmap-for-a-graft
  "MAKE-GRAPHICAL-LABEL in test.lisp of Franz draws a label on a pixmap for the graft."
  (let ((image (with-output-to-drawing-stream (stream :raster :pattern :width 60 :height 40)
                 (draw-rectangle* stream 0 0 60 40 :ink +white+)
                 (let ((pixmap (with-output-to-pixmap (medium (graft stream) :width 30 :height 20)
                                 (draw-rectangle* medium 0 0 30 20 :ink +blue+))))
                   (is (= 30 (pixmap-width pixmap)))
                   (is (= 20 (pixmap-height pixmap)))
                   (draw-pixmap stream pixmap (make-point 10 10))))))
    (flet ((colors (x y)
             (mapcar #'round (multiple-value-list (color-rgb (climi::design-ink image x y))))))
      (is (equal '(0 0 1) (colors 25 20)))
      (is (equal '(1 1 1) (colors 50 35)))))
  (with-ledger-frame (frame 'graft-asking-frame)
    (let ((graft (graft frame)))
      (is (= 30 (pixmap-width (allocate-pixmap graft 30 20))))
      (with-sheet-medium (medium graft)
        (is (eq graft (medium-sheet medium)))))))

(test ledger.menu-for-a-graft
  "The frame tf107 in test.lisp of Franz makes a menu for the graft while its panes are made."
  (with-ledger-frame (frame 'graft-asking-frame)
    (with-menu (menu (graft frame))
      (is (eq (port frame) (port menu)))
      (is (eq (graft frame) (graft menu))))))

(define-application-frame sized-layouts-frame () ()
  (:panes (a :push-button :label "a" :height 100)
          (b :application :height 90)
          (c :application))
  (:layouts (first-sizes (vertically () a b c))
            (other-sizes (vertically () a b c)
                         (a :height (* 2 20)) (b :height 120) (c :height 70))))

(test ledger.sizes-behind-a-layout
  "The frame tf101 in test.lisp of Franz gives panes other heights in its second layout."
  (with-ledger-frame (frame 'sized-layouts-frame)
    (flet ((space (name)
             (compose-space (cdr (assoc name (climi::frame-panes-for-layout frame))))))
      (loop for (layout a b) in '((first-sizes 100 90) (other-sizes 40 120) (first-sizes 100 90))
            do (setf (frame-current-layout frame) layout)
               (is (eq layout (frame-current-layout frame)))
               (is (= a (space-requirement-height (space 'a))))
               (is (= b (space-requirement-height (space 'b))))
               (is (= a (bounding-rectangle-height (find-pane-named frame 'a))))
               (when (eq layout 'other-sizes)
                 (is (= 70 (space-requirement-height (space 'c))))
                 (is (< (space-requirement-min-height (space 'c)) 70)))))))

(define-application-frame labelled-frame () ()
  (:panes (choice :option-pane :items '("a" "b") :value "a" :test 'string= :label "moo")
          (button :push-button
                  :label (with-output-to-pixmap (medium (graft *application-frame*)
                                                 :width 90 :height 70)
                           (draw-rectangle* medium 10 10 80 60 :ink +red+)))
          (title :label-pane :label (make-pattern (make-array '(60 80) :initial-element 0)
                                                  (list +blue+))))
  (:layouts (default (vertically () choice button title))))

(test ledger.labels-of-gadgets
  "The frames tf97, tf107 and tf112 in test.lisp of Franz: the label of an option pane, and pixmaps."
  (with-ledger-frame (frame 'labelled-frame)
    (is (equal "moo" (gadget-label (find-pane-named frame 'choice))))
    (is (equal "a" (gadget-value (find-pane-named frame 'choice))))
    (loop for (name width height) in '((button 90 70) (title 80 60))
          for pane = (find-pane-named frame name)
          for space = (compose-space pane)
          do (is (<= width (space-requirement-min-width space)))
             (is (<= height (space-requirement-min-height space)))
             (finishes (handle-repaint pane +everywhere+)))))

(test ledger.label-of-another-kind
  "What is neither a text nor a picture is no label, and the condition says so."
  (with-ledger-frame (frame 'labelled-frame)
    (let ((button (find-pane-named frame 'button)))
      (signals type-error
        (setf (gadget-label button) 5)
        (compose-space button)))))

(test ledger.picture-as-window-label
  "A pixmap is shown as the label of a window. The title of the window stays a text."
  (let ((port (find-port :server-path '(:null)))
        (clim-sys:*multiprocessing-p* nil))
    (unwind-protect
         (let ((picture (allocate-pixmap (find-graft :port port) 30 20)))
           (loop for (label title) in `(("before" "before") (,picture "McCLIM Window"))
                 for window = (open-window-stream :port port :label label)
                 for frame = (pane-frame window)
                 do (is (eq picture (setf (window-label window) picture)))
                    (is (eq picture (window-label window)))
                    (is (equal title (frame-pretty-name frame)))
                    (is (equal title (sheet-pretty-name (frame-top-level-sheet frame))))
                    (setf (window-label window) "after")
                    (is (equal "after" (frame-pretty-name frame)))
                    (destroy-frame frame)))
      (destroy-port port))))

(define-application-frame empty-choice-frame () ()
  (:pane (make-pane 'option-pane)))

(test ledger.option-pane-without-items
  "The option pane in the frame tf112 in test.lisp of Franz has a label and no items."
  (with-ledger-frame (frame 'empty-choice-frame)
    (let ((pane (find-pane-named frame 'climi::single-pane)))
      (is (< 0 (bounding-rectangle-width pane)))
      (finishes (handle-repaint pane +everywhere+)))))

(define-application-frame plain-slider-frame () ()
  (:panes (low :slider)
          (high :slider :min-value 50 :max-value 60 :show-value-p t)
          (below :slider :min-value -60 :max-value -50)
          (around :slider :min-value -10 :max-value 10)
          (set :slider :min-value 50 :max-value 60 :value 57))
  (:layouts (default (vertically () low high below around set))))

(test ledger.slider-without-a-value
  "The sliders in test.lisp of Franz have a range and no value."
  (with-ledger-frame (frame 'plain-slider-frame)
    (loop for (name value) in '((low 0) (high 50) (below -50) (around 0) (set 57))
          for pane = (find-pane-named frame name)
          do (is (eql value (gadget-value pane)))
             (finishes (handle-repaint pane +everywhere+)))))

(defmacro with-raster-record ((record stream) form &body body)
  "Evaluate BODY with what FORM records on STREAM, a raster image."
  `(with-output-to-drawing-stream (,stream :raster :pattern :width 400 :height 400)
     (let ((,record (with-output-to-output-record (,stream) ,form)))
       ,@body)))

(defun leaf-rectangles (record)
  "The edges of what is drawn in RECORD, without the unseen point that every cell has."
  (let ((leaves '()))
    (labels ((visit (child)
               (cond ((not (displayed-output-record-p child))
                      (map-over-output-records #'visit child))
                     ((< 1 (max (bounding-rectangle-width child)
                                (bounding-rectangle-height child)))
                      (push (map 'list #'rational
                                 (multiple-value-list (bounding-rectangle* child)))
                            leaves)))))
      (visit record))
    (sort leaves (lambda (one other)
                   (loop for a in one for b in other
                         do (cond ((< a b) (return t)) ((> a b) (return nil))))))))

(test ledger.single-box-decides-where-a-presentation-is
  "The highlighting tests in test-suite.lisp of Franz: two marks with a gap between them."
  (loop for (single-box gap-p) in '((nil nil) (t t) (:position t) (:highlighting nil))
        do (with-raster-record (root stream)
               (with-output-as-presentation (stream :marks 'symbol :single-box single-box)
                 (draw-rectangle* stream 20 20 40 40)
                 (draw-rectangle* stream 90 50 110 70 :filled nil))
             (flet ((there-p (x y) (and (climi::sensitive-presentations root x y) t)))
               (is (there-p 30 30) "On the first mark, ~S" single-box)
               (is (there-p 91 51) "On the second mark, ~S" single-box)
               (is (eq gap-p (there-p 65 45)) "Between the marks, ~S" single-box)
               (is (not (there-p 130 45)) "Beside the marks, ~S" single-box)))))

(defun measured-frame (stream writer)
  (let ((record (with-new-output-record (stream) (funcall writer stream))))
    (with-bounding-rectangle* (left top right bottom) record
      (multiple-value-bind (x y)
          (convert-from-absolute-to-relative-coordinates stream (output-record-parent record))
        (draw-rectangle* stream (- left x) (- top y) (- right x) (- bottom y) :filled nil)))))

(defparameter *cell-writers*
  (list :square (lambda (s) (draw-rectangle* s 0 0 24 18))
        :overlap (lambda (s) (draw-rectangle* s 0 0 24 18) (draw-circle* s 24 18 9))
        :negative (lambda (s) (draw-rectangle* s -15 -7 12 11))
        :text-and-square (lambda (s) (write-string "ab" s) (draw-rectangle* s 30 22 44 31))
        :border (lambda (s) (surrounding-output-with-border (s) (write-string "inside" s)))
        :cursor (lambda (s)
                  (multiple-value-bind (x y) (stream-cursor-position s)
                    (draw-rectangle* s x y (+ x 13) (+ y 17))))
        :framed-text (lambda (s) (measured-frame s (lambda (s) (write-string "words" s))))
        :framed-circle (lambda (s) (measured-frame s (lambda (s) (draw-circle* s 14 14 14))))
        :moved-cursor (lambda (s)
                        (setf (stream-cursor-position s) (values 35 41))
                        (write-string "low" s))))

(defun write-cell-around (stream writer row column)
  (formatting-cell (stream :align-y (case column (0 :bottom) (2 :top)))
    (if (= 1 row column)
        (funcall writer stream)
        (format stream "~D-~D" row column))))

(test ledger.cells-alike-by-rows-and-by-columns
  "The table tests in test-suite.lisp of Franz: nine kinds of contents in the middle cell."
  (loop for (name writer) on *cell-writers* by #'cddr
        do (with-output-to-drawing-stream (stream :raster :pattern :width 400 :height 400)
             (setf (stream-cursor-position stream) (values 30 30))
             (let ((by-rows (with-output-to-output-record (stream)
                              (formatting-table (stream)
                                (dotimes (row 3)
                                  (formatting-row (stream)
                                    (dotimes (column 3)
                                      (write-cell-around stream writer row column)))))))
                   (by-columns (with-output-to-output-record (stream)
                                 (formatting-table (stream)
                                   (dotimes (column 3)
                                     (formatting-column (stream)
                                       (dotimes (row 3)
                                         (write-cell-around stream writer row column))))))))
               (is (<= 9 (length (leaf-rectangles by-rows))) "~A" name)
               (is (equal (leaf-rectangles by-rows) (leaf-rectangles by-columns)) "~A" name)))))

(test ledger.checkerboard-of-empty-cells
  "The checkerboard in test-suite.lisp of Franz: no spacing, and every other cell is empty."
  (with-raster-record (root stream)
      (formatting-table (stream :x-spacing 0 :y-spacing 0)
        (dotimes (row 4)
          (formatting-row (stream)
            (dotimes (column 4)
              (formatting-cell (stream)
                (when (oddp (+ row column))
                  (draw-rectangle* stream -15 -15 15 15)))))))
    (is (equal (loop for column below 4
                     nconc (loop for row below 4
                                 when (oddp (+ row column))
                                   collect (list (* 30 column) (* 30 row)
                                                 (* 30 (1+ column)) (* 30 (1+ row)))))
               (leaf-rectangles root)))))

(defun raster-extent (drawer)
  "The edges of the record of what DRAWER draws on a raster image."
  (let ((edges '()))
    (with-raster-record (record stream) (funcall drawer stream)
      (setf edges (multiple-value-list (bounding-rectangle* record))))
    edges))

(test ledger.extent-of-the-thinnest-line
  "The graphic redisplay benchmark of Franz draws lines of thickness 0. They are one pixel wide, and
a record that ends before that leaves pixels behind when it is erased."
  (loop for (name function) in `((line ,(lambda (stream thickness)
                                          (draw-line* stream 10 10 30 40 :line-thickness thickness)))
                                 (rectangle ,(lambda (stream thickness)
                                               (draw-rectangle* stream 10 10 30 40 :filled nil
                                                                :line-thickness thickness)))
                                 (polygon ,(lambda (stream thickness)
                                             (draw-polygon* stream '(10 10 30 10 20 40) :filled nil
                                                            :line-thickness thickness)))
                                 (circle ,(lambda (stream thickness)
                                            (draw-circle* stream 30 30 10 :filled nil
                                                          :line-thickness thickness)))
                                 (point ,(lambda (stream thickness)
                                           (draw-point* stream 30 30 :line-thickness thickness))))
        do (flet ((extent (thickness)
                    (raster-extent (lambda (stream) (funcall function stream thickness)))))
             (is (equalp (extent 1) (extent 0)) "~A" name)
             (is (equalp (extent 1) (extent 1/2)) "~A" name))))

(test ledger.text-of-one-character
  "The tests of text in postscript-tests.lisp of Franz give DRAW-TEXT* a character."
  (flet ((extent (text &rest options)
           (raster-extent (lambda (stream) (apply #'draw-text* stream text 50 50 options)))))
    (loop for options in '(() (:align-x :right :align-y :top) (:align-x :center :align-y :center))
          do (is (equal (extent "A") (extent #\A)))
             (is (equal (apply #'extent "A" options) (apply #'extent #\A options)))))
  (with-output-to-drawing-stream (stream :raster :pattern :width 100 :height 100)
    (with-sheet-medium (medium stream)
      (finishes (draw-text* medium #\A 50 50 :align-x :center))
      (finishes (draw-text medium #\A (make-point 50 50)))))
  (with-ledger-frame (frame 'labelled-frame)
    (with-sheet-medium (medium (frame-top-level-sheet frame))
      (finishes (draw-text* medium #\A 50 50 :align-y :top)))))

(test ledger.picked-cell-is-updated
  "The first redisplay test in test-suite.lisp of Franz: pick a cell, count it up, repeat."
  (with-output-to-drawing-stream (stream :raster :pattern :width 400 :height 100)
    (let* ((counts (vector 0 0 0 0))
           (written '())
           (record (updating-output (stream)
                     (formatting-table (stream :x-spacing 12)
                       (formatting-row (stream)
                         (dotimes (index 4)
                           (formatting-cell (stream)
                             (updating-output (stream :unique-id index
                                                      :cache-value (aref counts index))
                               (push index written)
                               (with-output-as-presentation (stream index 'integer
                                                                    :single-box t)
                                 (format stream "~D:~D" index (aref counts index)))))))))))
      (flet ((presentation-of (index)
               (let ((found '()))
                 (labels ((visit (child)
                            (cond ((not (presentationp child))
                                   (map-over-output-records #'visit child))
                                  ((eql index (presentation-object child))
                                   (push child found)))))
                   (visit record))
                 (is (= 1 (length found)))
                 (first found))))
        (dolist (index '(2 0 2 3 2))
          (multiple-value-bind (x y) (bounding-rectangle-center* (presentation-of index))
            (let ((picked (first (climi::sensitive-presentations record x y))))
              (is (eql index (presentation-object picked)))
              (incf (aref counts (presentation-object picked)))))
          (setf written '())
          (redisplay record stream)
          (is (equal (list index) written))))
      (is (equalp #(1 0 3 1) counts)))))

(define-application-frame history-frame ()
  ((history :initarg :history :reader history-frame-history))
  (:menu-bar nil)
  (:panes (pane :application :scroll-bars nil
                             :output-record (history-frame-history *application-frame*)))
  (:layouts (default pane)))

(test ledger.output-record-of-a-pane
  "The output record of a pane is given by its class or as an object, and gets the stream."
  (dolist (history (list 'standard-sequence-output-history
                         (find-class 'standard-tree-output-history)
                         (make-instance 'standard-sequence-output-history)
                         (make-instance 'standard-tree-output-history)))
    (with-ledger-frame (frame 'history-frame :history history)
      (let* ((pane (find-pane-named frame 'pane))
             (record (stream-output-history pane)))
        (cond ((symbolp history) (is (typep record history)))
              ((typep history 'class) (is (eq history (class-of record))))
              (t (is (eq history record))))
        (is (eq pane (climi::output-history-stream record)))
        (window-clear pane)
        (draw-rectangle* pane 0 0 10 10)
        (is (= 1 (output-record-count record)))
        (window-clear pane)
        (is (= 0 (output-record-count record)))))))

(define-application-frame drawn-menu-frame () ()
  (:menu-bar nil)
  (:panes (pane :application :scroll-bars nil))
  (:layouts (default pane)))

(defun drawn-menu-extent (pane drawer)
  "The right and the lower edge of what a menu with the output of DRAWER contains when it opens."
  (block opened
    (with-menu (menu pane :scroll-bars nil)
      (let ((*genera-menu* menu))
        (menu-choose-from-drawer menu 'menu-item
                                 (lambda (menu type)
                                   (declare (ignore type))
                                   (funcall drawer menu))
                                 :default-presentation
                                 (lambda ()
                                   (with-bounding-rectangle* (:x2 x2 :y2 y2)
                                       (stream-output-history menu)
                                     (return-from opened (list x2 y2)))))))))

(test ledger.menu-choose-from-drawer.unfinished-line
  "A menu has the output that does not end its line, as Franz's menu of the compass."
  (with-ledger-frame (frame 'drawn-menu-frame)
    (let ((pane (find-pane-named frame 'pane)))
      (is (< 0 (first (drawn-menu-extent pane (lambda (menu) (write-string "a menu" menu))))))
      (destructuring-bind (right bottom)
          (drawn-menu-extent pane (lambda (menu)
                                    (with-room-for-graphics (menu :first-quadrant nil)
                                      (draw-rectangle* menu -30 -40 30 40))))
        (is (<= 60 right))
        (is (<= 80 bottom))))))

(test ledger.text-style-of-a-menu
  "The text style of a menu can be a list, and it is the style of the items."
  (with-ledger-frame (frame 'drawn-menu-frame)
    (flet ((style (&rest options)
             (block printed
               (apply #'menu-choose '("item")
                      :associated-window (find-pane-named frame 'pane)
                      :printer (lambda (item stream)
                                 (declare (ignore item))
                                 (return-from printed
                                   (multiple-value-list
                                    (text-style-components (medium-merged-text-style stream)))))
                      options))))
      (is (eq :sans-serif (first (style))))
      (is (equal '(:fix :bold :huge) (style :text-style '(:fix :bold :huge))))
      (is (equal '(:fix :bold :huge) (style :text-style (make-text-style :fix :bold :huge))))
      (is (equal '(:sans-serif :bold) (subseq (style :text-style '(nil :bold nil)) 0 2))))))

(test ledger.label-of-a-menu
  "The label of a menu can be a list of the text and its text style, as in Franz."
  (with-ledger-frame (frame 'drawn-menu-frame)
    (flet ((label (label)
             (with-menu (menu (find-pane-named frame 'pane) :label label)
               (let ((pane (loop for sheet = menu then (sheet-parent sheet)
                               when (typep sheet 'climi::label-pane)
                                 return sheet)))
                 (list (clime:label-pane-label pane)
                       (multiple-value-list (text-style-components (pane-text-style pane))))))))
      (is (equal '("Foo" (:serif :bold :huge))
                 (label '("Foo" :text-style (:serif :bold :huge)))))
      (is (equal (label "Foo") (label '("Foo")))))))

(test ledger.present-with-a-listed-view
  "PRESENT takes the same views as ACCEPT: the name of a class, or a list with its options."
  (dolist (view (list 'climi::text-editor-view '(climi::text-editor-view :nlines 5)
                      climi::+text-editor-view+))
    (is (string= "text" (with-output-to-string (stream)
                          (present "text" 'string :stream stream :view view))))))
