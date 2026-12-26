(take-results)

(defun signals-p (function)
  (handler-case (progn (funcall function) nil)
    (error () t)))

(defmacro on-stream ((stream) &body body)
  `(call-with-parity-stream #'(lambda (,stream) ,@body)))

(defmacro in-window ((window) &body body)
  `(call-with-parity-window #'(lambda (,window) ,@body)))

(defun top-of (window) (frame-top-level-sheet (pane-frame window)))

(probe "window.windowp"
  (in-window (window)
    (mapcar #'(lambda (object) (truth (windowp object)))
            (list nil 1 "a" window (top-of window) (graft window) (sheet-medium window)
                  (pane-frame window)))))
(probe "window.stream-p"
  (in-window (window)
    (mapcar #'(lambda (object) (truth (window-stream-p object)))
            (list nil 1 "a" window (top-of window) (graft window) (sheet-medium window)
                  (pane-frame window)))))
(probe "window.tree"
  (in-window (window)
    (list (truth (eq (window-parent window) (sheet-parent window)))
          (truth (equal (window-children (top-of window)) (sheet-children (top-of window))))
          (truth (eq (window-root window) (graft window)))
          (truth (eq (window-top-level-window window) (top-of window)))
          (truth (eq (window-top-level-window (top-of window)) (top-of window)))
          (window-top-level-window (graft window)))))
(probe "window.classes"
  (in-window (window)
    (mapcar #'(lambda (class)
                (list (truth (typep window class)) (truth (typep (top-of window) class))))
            '(clim-stream-sheet top-level-sheet viewport))))
(probe "window.inside"
  (in-window (window)
    (let ((region (multiple-value-list (bounding-rectangle* (sheet-region window)))))
      (list (truth (equal region (list (window-inside-left window) (window-inside-top window)
                                       (window-inside-right window)
                                       (window-inside-bottom window))))
            (truth (equal (cddr region) (list (window-inside-width window)
                                              (window-inside-height window))))
            (multiple-value-list (window-margins window))))))
(probe "window.set-viewport-position"
  (in-window (window)
    (window-set-viewport-position window 30 40)
    (multiple-value-list (window-viewport-position window))))

(defun nested-records (window function)
  (let (outer inner leaf)
    (setq outer
          (with-new-output-record (window)
            (draw-rectangle* window 20 30 40 50)
            (setq inner
                  (with-new-output-record (window)
                    (setq leaf
                          (with-new-output-record (window)
                            (draw-rectangle* window 100 120 150 170)))))))
    (funcall function outer inner leaf)))

(defun absolute-edges (window record)
  (multiple-value-bind (dx dy)
      (convert-from-relative-to-absolute-coordinates window (output-record-parent record))
    (multiple-value-bind (left top right bottom) (bounding-rectangle* record)
      (list (+ left dx) (+ top dy) (+ right dx) (+ bottom dy)))))

(probe "record.absolute-edges"
  (on-stream (window)
    (nested-records window #'(lambda (outer inner leaf)
                               (list (absolute-edges window outer) (absolute-edges window inner)
                                     (absolute-edges window leaf))))))
(probe "record.offsets-cancel"
  (on-stream (window)
    (nested-records
     window
     #'(lambda (outer inner leaf)
         (output-record-set-position inner 60 70)
         (flet ((sums (there back)
                  (multiple-value-bind (x y) (funcall there)
                    (multiple-value-bind (u v) (funcall back)
                      (list (+ x u) (+ y v))))))
           (list (sums #'(lambda () (convert-from-relative-to-absolute-coordinates window leaf))
                       #'(lambda () (convert-from-absolute-to-relative-coordinates window leaf)))
                 (sums #'(lambda () (convert-from-ancestor-to-descendant-coordinates outer leaf))
                       #'(lambda ()
                           (convert-from-descendant-to-ancestor-coordinates leaf outer)))))))))
(probe "record.not-ancestor"
  (on-stream (window)
    (nested-records
     window
     #'(lambda (outer inner leaf)
         (declare (ignore inner))
         (list (signals-p #'(lambda ()
                              (convert-from-ancestor-to-descendant-coordinates leaf outer)))
               (signals-p #'(lambda ()
                              (convert-from-descendant-to-ancestor-coordinates outer leaf))))))))
(probe "record.set-position"
  (on-stream (window)
    (nested-records window #'(lambda (outer inner leaf)
                               (declare (ignore inner leaf))
                               (output-record-set-position outer 7 9)
                               (absolute-edges window outer)))))
(probe "record.bounding-rectangle-set-position"
  (on-stream (window)
    (nested-records window #'(lambda (outer inner leaf)
                               (declare (ignore inner leaf))
                               (bounding-rectangle-set-position outer 7 9)
                               (absolute-edges window outer)))))
(probe "record.set-start-cursor-position"
  (on-stream (window)
    (nested-records window #'(lambda (outer inner leaf)
                               (declare (ignore inner leaf))
                               (output-record-set-start-cursor-position outer 7 9)
                               (absolute-edges window outer)))))
(probe "record.set-end-cursor-position"
  (on-stream (window)
    (nested-records window #'(lambda (outer inner leaf)
                               (declare (ignore inner leaf))
                               (output-record-set-end-cursor-position outer 7 9)
                               (absolute-edges window outer)))))
(probe "record.r-tree"
  (on-stream (window)
    (let ((record nil) (found 0))
      (with-new-output-record (window 'r-tree-output-record new)
        (dotimes (i 12) (draw-point* window (* 10 i) 5))
        (setq record new))
      (map-over-output-records-overlapping-region
       #'(lambda (child) (declare (ignore child)) (incf found))
       record (make-bounding-rectangle 0 0 35 10))
      (list (output-record-count record) found
            (truth (typep record 'r-tree-output-record))
            (truth (typep (make-instance 'r-tree-output-history) 'r-tree-output-record))))))

(probe "draw.triangle"
  (on-stream (window)
    (absolute-edges window (with-new-output-record (window)
                             (draw-triangle* window 1 2 30 4 5 60)))))
(probe "draw.triangle.points"
  (on-stream (window)
    (absolute-edges window (with-new-output-record (window)
                             (draw-triangle window (make-point 1 2) (make-point 30 4)
                                            (make-point 5 60))))))
(probe "draw.contrasting-dash-patterns-limit"
  (on-stream (window)
    (let ((limit (contrasting-dash-patterns-limit (port window))))
      (list (truth (<= 8 limit)) (= limit (length (make-contrasting-dash-patterns limit)))
            (signals-p #'(lambda () (make-contrasting-dash-patterns (1+ limit))))))))
(probe "draw.medium-string"
  (in-window (window)
    (with-sheet-medium (medium window)
      (list (signals-p #'(lambda () (medium-draw-string* medium "hello" 50 60 1 3 :left :baseline
                                                         nil nil nil)))
            (signals-p #'(lambda () (medium-draw-character* medium #\h 50 60 :left :baseline
                                                            nil nil nil)))))))
(probe "draw.with-medium-state-cached"
  (on-stream (window)
    (with-sheet-medium (medium window)
      (list (multiple-value-list (with-medium-state-cached (medium) (values 1 2)))
            (signals-p #'(lambda ()
                           (with-medium-state-cached (medium)
                             (with-medium-state-cached (medium) t))))
            (progn (catch 'out (with-medium-state-cached (medium) (throw 'out nil)))
                   (with-medium-state-cached (medium) :again))))))

(probe "text.string-output-size"
  (on-stream (window)
    (mapcar #'(lambda (string)
                (multiple-value-bind (width height x y baseline) (text-size window string)
                  (truth (equal (list x width y height baseline)
                                (multiple-value-list
                                 (stream-string-output-size window string))))))
            (list "hello" (format nil "hello~%hi") #\h))))
(probe "text.style-mapping-exists-p"
  (on-stream (window)
    (flet ((exists (&rest style) (text-style-mapping-exists-p (port window) style)))
      (list (exists :fix :roman :normal) (exists :fix :roman 12)
            (exists :serif '(:bold :italic) :large) (exists :no-such :roman :normal)
            (signals-p #'(lambda () (exists nil nil nil)))
            (signals-p #'(lambda () (exists :fix :roman nil)))))))
(probe "text.style-mapping-exists-p.size"
  (on-stream (window)
    (text-style-mapping-exists-p (port window) '(:fix :roman 13))))

(defvar *cursor-notes* '())
(defclass noting-cursor (standard-text-cursor) ())
(defmethod note-cursor-change ((cursor noting-cursor) type old new)
  (push (list type old new) *cursor-notes*))
(probe "cursor.note-change"
  (let ((cursor (make-instance 'noting-cursor)))
    (setf (cursor-visibility cursor) nil)
    (setq *cursor-notes* '())
    (setf (cursor-active cursor) t)
    (setf (cursor-state cursor) t)
    (setf (cursor-state cursor) t)
    (setf (cursor-visibility cursor) :off)
    (setf (cursor-visibility cursor) nil)
    (cursor-set-position cursor 4 5)
    (reverse *cursor-notes*)))

(defun page-positions (action)
  (let ((window (open-window-stream :port (port (frame-manager (parity-application-frame)))
                                    :left 50 :top 50 :width 400 :height 200
                                    :scroll-bars :vertical :end-of-page-action action))
        (positions '()))
    (window-expose window)
    (draw-rectangle* window 0 0 100 1000)
    (dotimes (i 100)
      (format window "line ~D~%" i)
      (force-output window)
      (push (list (nth-value 1 (stream-cursor-position window))
                  (nth-value 1 (window-viewport-position window)))
            positions))
    (setf (window-visibility window) nil)
    positions))

(probe "window.end-of-page-action"
  (let ((scroll (page-positions :scroll))
        (allow (page-positions :allow)))
    (list (truth (equal scroll (page-positions :wrap)))
          (truth (plusp (second (first scroll))))
          (truth (zerop (second (first allow))))
          (truth (apply #'> (mapcar #'first scroll))))))

(probe "graph.default-separations"
  (list *default-generation-separation* *default-within-generation-separation*))
(take-results)
