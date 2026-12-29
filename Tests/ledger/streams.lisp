(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.streams
  :in :mcclim.ledger)

(defclass proxy-stream ()
  ())

(defmethod streamp ((object proxy-stream))
  t)

(test ledger.streamp
  "STREAMP can be specialized, and agrees with Common Lisp on other objects."
  (is (typep #'streamp 'generic-function))
  (is-true (streamp (make-instance 'proxy-stream)))
  (is-true (streamp *standard-output*))
  (is-false (streamp 5))
  (is-false (streamp nil))
  (is (eq 'clim:streamp 'clim-lisp:streamp))
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((pane (find-pane-named frame 'plain)))
      (is-true (streamp pane))
      (is-true (streamp (make-instance 'standard-encapsulating-stream
                                       :stream pane))))))

(test ledger.stream-names
  "The names of the stream chapter are external in CLIM-LISP."
  (dolist (name '("STREAMP" "STREAM-PATHNAME" "STREAM-TRUENAME"))
    (multiple-value-bind (in-clim-lisp status) (find-symbol name :clim-lisp)
      (is (eq :external status))
      (is (eq in-clim-lisp (find-symbol name :clim))))))

(defclass focus-port (clim-null::null-port) ())
(defmethod port-keyboard-input-focus ((port focus-port)) (climi::port-focused-sheet port))

(defclass focus-stream (clim-stream-pane) ((focus-port :initarg :focus-port :reader port)))

(test ledger.stream-restore-input-focus
  "The focus goes back to the sheet that had it; NIL leaves it where it is."
  (let* ((port (make-instance 'focus-port))
         (first (make-instance 'focus-stream :focus-port port))
         (second (make-instance 'focus-stream :focus-port port)))
    (stream-set-input-focus first)
    (let ((old (stream-set-input-focus second)))
      (is (eq second (port-keyboard-input-focus port)))
      (clim:stream-restore-input-focus second old)
      (is (eq first (port-keyboard-input-focus port)))
      (clim:stream-restore-input-focus second nil)
      (is (eq first (port-keyboard-input-focus port))))))

(test ledger.stream-string-output-size
  "The end of the text comes before its extent, unlike in TEXT-SIZE."
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (dolist (arguments `(("hello") (,(format nil "hello~%hi")) ("hello" :start 1 :end 3) (#\h)))
        (destructuring-bind (width height x y baseline)
            (multiple-value-list (apply #'text-size stream arguments))
          (is (equal (list x width y height baseline)
                     (multiple-value-list
                      (apply #'clim:stream-string-output-size stream arguments))))))))
  (with-output-to-drawing-stream (stream :raster :pattern :width 100 :height 100)
    (multiple-value-bind (x width y height)
        (clim:stream-string-output-size stream (format nil "hello~%hi"))
      (is (< 0 x width))
      (is (< 0 y height)))))

(defclass noting-cursor (standard-text-cursor)
  ((notes :initform '() :accessor cursor-notes)))
(defmethod clim:note-cursor-change ((cursor noting-cursor) type old new)
  (push (list type old new) (cursor-notes cursor)))

(test ledger.note-cursor-change
  "Each part of the cursor that changes is noted once, a part that stays is not."
  (let ((cursor (make-instance 'noting-cursor :visibility nil)))
    (setf (cursor-active cursor) t
          (cursor-state cursor) t
          (cursor-state cursor) t
          (cursor-visibility cursor) :off
          (cursor-visibility cursor) nil)
    (setf (cursor-position cursor) (values 4 5))
    (is (equal '((cursor-active nil t) (cursor-state nil t) (cursor-state t nil)
                 (cursor-active t nil))
               (reverse (cursor-notes cursor))))
    (let ((stream (make-instance 'clim-stream-pane)))
      (setf (stream-text-cursor stream) cursor
            (cursor-notes cursor) '())
      (note-input-focus-changed stream t)
      (note-input-focus-changed stream nil)
      (is (equal '((cursor-focus nil t) (cursor-focus t nil)) (reverse (cursor-notes cursor)))))))

(defclass cursor-with-focus (standard-text-cursor)
  ((focus :initform t :accessor cursor-focus)))

(test ledger.cursor-shown
  "Only a cursor that is on shows, in another color without the keyboard focus."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (cursor (make-instance 'cursor-with-focus :sheet stream)))
      (setf (climi::cursor-extent cursor) (values 0 10))
      (flet ((inks (visibility focus)
               (setf (cursor-visibility cursor) visibility
                     (cursor-focus cursor) focus)
               (let ((record (with-output-to-output-record (stream)
                               (draw-design stream cursor)))
                     (inks '()))
                 (map-over-output-records (lambda (drawn)
                                            (push (indirect-ink-ink
                                                   (displayed-output-record-ink drawn))
                                                  inks))
                                          record)
                 inks)))
        (dolist (focus '(t nil))
          (is (null (inks :off focus)))
          (is (null (inks nil focus))))
        (is (equal (list +red+) (inks :on t)))
        (is (equal (list +blue+) (inks :on nil)))))))

(test ledger.cursor-drawn-again
  "Each drawing of a cursor has the same ink, and another cursor has another one."
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (flet ((cursor ()
               (let ((cursor (make-instance 'standard-text-cursor :sheet stream)))
                 (setf (climi::cursor-extent cursor) (values 0 10))
                 cursor))
             (ink (cursor)
               (let ((ink nil))
                 (map-over-output-records
                  (lambda (drawn) (setf ink (displayed-output-record-ink drawn)))
                  (with-output-to-output-record (stream)
                    (draw-design stream cursor)))
                 ink)))
        (let ((cursor (cursor)))
          (is (climi::design-equalp (ink cursor) (ink cursor)))
          (is (not (climi::design-equalp (ink cursor) (ink (cursor))))))))))

(test ledger.cursor-without-extent
  "A cursor without an extent is a point at its position."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (cursor (make-instance 'standard-text-cursor :sheet stream :visibility :on)))
      (setf (cursor-position cursor) (values 30 50))
      (with-bounding-rectangle* (x1 y1 x2 y2)
          (with-output-to-output-record (stream)
            (draw-design stream cursor))
        (is (= 30 (/ (+ x1 x2) 2)))
        (is (= 50 (/ (+ y1 y2) 2)))))))

(test ledger.text-style-mapping-exists-p
  (let ((port (find-port :server-path '(:raster))))
    (flet ((exists (&rest style) (clim:text-style-mapping-exists-p port style)))
      (is (eq t (exists :fix :roman :normal)))
      (is (eq t (exists :fix :roman 12)))
      (is (eq t (exists :serif '(:bold :italic) :large)))
      (is (null (exists :no-such :roman :normal)))
      (signals error (exists nil nil nil))
      (signals error (exists :fix :roman nil))
      (is (eq t (clim:text-style-mapping-exists-p
                 port (make-text-style :fix :roman :normal) nil t))))))

(test ledger.bold-italic
  "As on Genera, all ways to write the face give the same text style."
  (let ((style (make-text-style :fix '(:bold :italic) 12))
        (port (find-port :server-path '(:raster))))
    (dolist (face '((:bold :italic) (:italic :bold) :bold-italic (:bold-italic)))
      (is (eq style (make-text-style :fix face 12)))
      (is (eq style (clim:parse-text-style (list :fix face 12))))
      (is (eq style (merge-text-styles (list nil face nil) '(:fix :roman 12))))
      (is (equal '(:bold :italic) (nth-value 1 (text-style-components (make-text-style nil face nil)))))
      (is (eq (make-text-style "Some Family" '(:bold :italic) 12)
              (make-text-style "Some Family" face 12)))
      (is (eq t (clim:text-style-mapping-exists-p port (list :fix face 12))))
      (with-ledger-frame (frame 'stream-options-frame)
        (let ((stream (find-pane-named frame 'plain)))
          (with-drawing-options (stream :text-face face)
            (is (equal '(:bold :italic)
                       (nth-value 1 (text-style-components (medium-text-style stream)))))))))
    (let ((mapped (make-text-style :fix :mapped-to-bold-italic 12)))
      (setf (text-style-mapping port mapped) '(:style :fix :bold-italic 12))
      (is (eq (text-style-mapping port style) (text-style-mapping port mapped))))
    (is (eq style (merge-text-styles '(nil :bold nil) '(:fix :italic 12))))))

(test ledger.graph-separation
  "The defaults are read when the graph is made, and an argument wins over them."
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (flet ((size (&rest arguments)
               (multiple-value-list
                (bounding-rectangle-size
                 (with-output-to-output-record (stream)
                   (apply #'format-graph-from-roots '(a) #'princ
                          (lambda (object) (when (eq object 'a) '(b c)))
                          :stream stream arguments))))))
        (is (equal '(20 10) (list clim:*default-generation-separation*
                                  clim:*default-within-generation-separation*)))
        (destructuring-bind (width height) (size)
          (is (equalp (list (+ width 80) height)
                      (let ((clim:*default-generation-separation* 100)) (size))))
          (is (equalp (list width (+ height 90))
                      (let ((clim:*default-within-generation-separation* 100)) (size))))
          (is (equalp (list width height)
                      (let ((clim:*default-generation-separation* 100))
                        (size :generation-separation 20)))))))))

(define-application-frame page-action-frame ()
  ()
  (:menu-bar nil)
  (:panes (lines :application :scroll-bars :vertical :width 300 :height 120))
  (:layouts (default lines)))

(test ledger.end-of-page-action
  "At the end of the page :WRAP scrolls like :SCROLL, as on Genera, and :ALLOW does not."
  (flet ((positions (action)
           (with-ledger-frame (frame 'page-action-frame)
             (let ((pane (find-pane-named frame 'lines)))
               (draw-rectangle* pane 0 0 100 1000)
               (finish-output pane)
               (with-end-of-page-action (pane action)
                 (loop for number below 100
                       do (format pane "line ~D~%" number)
                          (finish-output pane)
                       collect (list (nth-value 1 (stream-cursor-position pane))
                                     (nth-value 1 (window-viewport-position pane)))))))))
    (let ((scrolled (positions :scroll))
          (allowed (positions :allow)))
      (is (equal scrolled (positions :wrap)))
      (is (apply #'< (mapcar #'first scrolled)))
      (is (plusp (second (first (last scrolled)))))
      (is (every #'zerop (mapcar #'second allowed))))))
