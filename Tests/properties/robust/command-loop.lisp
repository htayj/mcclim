(cl:in-package #:clim-properties)

;;; After each command the window shows what a full repaint shows

(defclass loop-own-pane (application-pane) ())

(defmethod handle-repaint :after ((pane loop-own-pane) region)
  "A bar that no output record holds and that depends on the state of the frame."
  (declare (ignore region))
  (with-output-recording-options (pane :record nil :draw t)
    (draw-rectangle* pane 60 0 (+ 62 (* 2 (length (loop-rows (pane-frame pane))))) 100
                     :ink +dark-green+)))

(define-application-frame loop-frame ()
  ((rows :initform (list 1 2 3) :accessor loop-rows)
   (note :initform 0 :accessor loop-note)
   (cached :initform t :accessor loop-cached-p)
   (progress :initform '() :accessor loop-progress)
   (jump :initform nil :accessor loop-jump))
  (:menu-bar nil)
  (:panes (incremental :application :display-function 'loop-display :display-time :command-loop
                                    :incremental-redisplay t :scroll-bars nil
                                    :end-of-line-action :allow :end-of-page-action :allow)
          (plain :application :display-function 'loop-display :display-time :command-loop
                              :scroll-bars nil
                              :end-of-line-action :allow :end-of-page-action :allow)
          (kept :application :display-function 'loop-display-more :display-time :no-clear
                             :scroll-bars nil
                             :end-of-line-action :allow :end-of-page-action :scroll)
          (own (make-pane 'loop-own-pane :name 'own :display-function 'loop-display
                                         :display-time :command-loop :incremental-redisplay t
                                         :end-of-line-action :allow
                                         :end-of-page-action :allow)))
  (:layouts (default (horizontally (:width 440 :height 120)
                       (110 (scrolling (:scroll-bars :vertical) incremental))
                       (110 (scrolling (:scroll-bars :both) plain))
                       (110 (scrolling (:scroll-bars :vertical) kept))
                       (110 (scrolling (:scroll-bars :vertical) own))))))

(defun loop-display (frame pane)
  "A row for each number, and a note that no UPDATING-OUTPUT surrounds. The pane is scrolled
between the two, and shows its progress before the rows whose indices are in LOOP-PROGRESS."
  (loop for number in (loop-rows frame)
        for index from 0
        for y from 0 by 17.5
        when (member index (loop-progress frame))
          do (finish-output pane)
        do (updating-output (pane :unique-id y :id-test #'eql
                                  :cache-value (if (loop-cached-p frame) number (gensym)))
             (draw-rectangle* pane 4 (+ y 2) (+ 10 (* 9 number)) (+ y 15)
                              :ink (redisplay-ink (mod number *redisplay-values*)))
             (draw-ellipse* pane 30 (+ y 8) 20 0 0 12
                            :ink (compose-in +blue+ (make-opacity 1/2)))))
  (when (loop-jump frame)
    (let ((x (bounding-rectangle-min-x (pane-viewport-region pane))))
      (with-output-recording-options (pane :draw t)
        (scroll-extent pane x (loop-jump frame)))
      (classify (if (plusp (bounding-rectangle-min-y (pane-viewport-region pane)))
                    :display-scrolls
                    :display-stays))))
  (draw-text* pane (format nil "note ~D" (loop-note frame)) 40 12))

(defun loop-display-more (frame pane)
  (format pane "~D rows~%" (length (loop-rows frame))))

(define-generator gen-loop-command () (constantly t)
  (frequency
   (6 (tuple :change (gen-integer-in 0 20) (gen-integer-in 0 12)))
   (4 (tuple :resize (gen-integer-in 0 20)))
   (2 (tuple :note (gen-integer-in 0 3)))
   (2 (tuple :scroll (gen-member :incremental :plain) (gen-integer-in 0 200)))
   (2 (tuple :progress (list (gen-integer-in 0 12) :max-length 3)
             (list (gen-integer-in 0 6) :max-length 12)))
   (2 (tuple :jump (gen-integer-in 0 200) (gen-integer-in 0 12)))
   (1 (tuple :erase (gen-member :incremental :plain :kept)))
   (1 (tuple :draw (gen-member :incremental :plain :kept)
             (gen-integer-in 0 60) (gen-integer-in 0 90)))
   (1 (tuple :clear (gen-member :incremental :plain :kept)))
   (1 (tuple :force))
   (1 (tuple :cache))
   (1 (tuple :background (gen-member :incremental :plain) (gen-integer-in 0 3)))
   (1 (tuple :nothing))))

(defun loop-perform (frame command)
  (flet ((pane (name) (find-pane-named frame (find-symbol (string name) '#:clim-properties))))
    (destructuring-bind (kind . arguments) command
      (classify kind)
      (ecase kind
        (:change
         (destructuring-bind (index number) arguments
           (when (loop-rows frame)
             (setf (loop-rows frame) (copy-list (loop-rows frame))
                   (nth (mod index (length (loop-rows frame))) (loop-rows frame)) number))))
        (:resize
         (setf (loop-rows frame)
               (loop for index below (first arguments)
                     collect (or (nth index (loop-rows frame)) (mod index 7)))))
        (:note (setf (loop-note frame) (first arguments)))
        (:scroll (scroll-extent (pane (first arguments)) 0 (second arguments)))
        (:progress
         (destructuring-bind (indices rows) arguments
           (setf (loop-progress frame) indices
                 (loop-rows frame) rows)))
        (:jump
         (destructuring-bind (y number) arguments
           (setf (loop-jump frame) y
                 (loop-rows frame) (append (loop-rows frame) (list number)))))
        (:erase
         (let* ((pane (pane (first arguments)))
                (records (output-record-children (stream-output-history pane))))
           (when (plusp (length records))
             (erase-output-record (elt records (1- (length records))) pane))))
        (:draw
         (destructuring-bind (name x y) arguments
           (draw-rectangle* (pane name) x y (+ x 20) (+ y 10) :ink +orange+)))
        (:clear (window-clear (pane (first arguments))))
        (:cache (setf (loop-cached-p frame) (not (loop-cached-p frame))))
        (:background
         (setf (pane-background (pane (first arguments)))
               (elt (list +white+ +pink+ +light-blue+ +khaki+) (second arguments))))
        (:force
         (let ((pane (pane :incremental)))
           (with-output-recording-options (pane :record nil :draw t)
             (draw-rectangle* pane 70 90 90 110 :ink +brown+))))
        (:nothing))
      (redisplay-frame-panes frame :force-p (eq kind :force))
      (setf (loop-jump frame) nil
            (loop-progress frame) '())
      (dolist (name '(:incremental :plain :kept :own))
        (finish-output (pane name))))))

(defun loop-run (commands)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'loop-frame :frame-manager manager))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (let ((window (sheet-mirror (frame-top-level-sheet frame))))
              (redisplay-frame-panes frame :force-p t)
              (robust-check-differences window (robust-repaint-differences window))
              (dolist (command commands)
                (loop-perform frame command)
                (robust-check-differences window (robust-repaint-differences window))))
         (disown-frame manager frame))))))

(defvar *loop-paints* '())

(defclass loop-pane (application-pane) ())

;;; A method on LOOP-PANE would make it a pane that paints itself, which is painted in full.
(defmethod handle-repaint :before ((pane climi::clim-stream-pane) region)
  (when (typep pane 'loop-pane)
    (push region *loop-paints*)))

(define-application-frame loop-single-frame ()
  ((rows :initform (list 1 2 3) :accessor loop-rows)
   (note :initform 0 :accessor loop-note)
   (cached :initform t :accessor loop-cached-p)
   (progress :initform '() :accessor loop-progress)
   (jump :initform nil :accessor loop-jump)
   (incremental :initarg :incremental :reader loop-incremental-p))
  (:menu-bar nil)
  (:panes (single (make-pane 'loop-pane :name 'single :display-function 'loop-display
                                        :display-time :command-loop
                                        :incremental-redisplay (loop-incremental-p
                                                                *application-frame*)
                                        :end-of-line-action :allow
                                        :end-of-page-action :allow)))
  (:layouts (default (horizontally (:width 110 :height 120)
                       (scrolling (:scroll-bars :vertical) single)))))

(defproperty repaint.a-command-paints-a-pane-once
    ((incremental (gen-boolean)) (rows (list (gen-integer-in 0 6) :max-length 12))
     (jump (gen-member nil 0 30 100))
     (progress (list (gen-integer-in 0 12) :max-length 3)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "Neither clearing nor a new size nor scrolling in the display function is seen by itself.
Each FINISH-OUTPUT of the display function of a normal pane paints once more, if a row that came
since the last one is in the viewport. The display
function of an incremental pane runs in an UPDATING-OUTPUT, so nothing is shown before its end."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'loop-single-frame :incremental incremental
                                                              :frame-manager manager))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (progn
              (redisplay-frame-panes frame :force-p t)
              (setf (loop-rows frame) rows
                    (loop-note frame) 1
                    (loop-jump frame) jump
                    (loop-progress frame) progress
                    *loop-paints* '())
              (let* ((bottom (bounding-rectangle-max-y
                              (pane-viewport-region (find-pane-named frame 'single))))
                     (calls (if incremental
                               0
                               (loop for (index next)
                                       on (cons nil (sort (remove-if-not
                                                           (lambda (index) (< index (length rows)))
                                                           (remove-duplicates progress))
                                                          #'<))
                                     count (and next
                                                (or (null index)
                                                    (< (- (* index 17.5) 4) bottom)))))))
                (redisplay-frame-panes frame)
                (classify (if (plusp calls) :progress :no-progress))
                (holds (= (1+ calls) (length *loop-paints*))
                       "~D calls, painted ~S" calls *loop-paints*)))
         (disown-frame manager frame))))))

(define-application-frame loop-log-frame ()
  ((lines :initform 0 :accessor loop-lines)
   (shown :initform 0 :accessor loop-shown))
  (:menu-bar nil)
  (:panes (log (make-pane 'loop-pane :name 'log :display-function 'loop-display-log
                                     :display-time :no-clear :end-of-line-action :allow
                                     :end-of-page-action :scroll)))
  (:layouts (default (horizontally (:width 110 :height 120)
                       (scrolling (:scroll-bars :vertical) log)))))

(defun loop-display-log (frame pane)
  (loop repeat (loop-lines frame)
        do (format pane "line ~D~%" (incf (loop-shown frame)))))

(defproperty repaint.new-lines-paint-a-pane-once
    ((commands (list (gen-integer-in 1 12) :min-length 1 :max-length 10)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "Each command adds lines at the end. The pane scrolls when they do not fit."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'loop-log-frame :frame-manager manager))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (let ((window (sheet-mirror (frame-top-level-sheet frame)))
                  (viewport (pane-viewport (find-pane-named frame 'log))))
              (redisplay-frame-panes frame :force-p t)
              (dolist (lines commands)
                (setf (loop-lines frame) lines
                      *loop-paints* '())
                (let ((top (bounding-rectangle-min-y (pane-viewport-region
                                                      (find-pane-named frame 'log)))))
                  (redisplay-frame-panes frame)
                  (classify (if (= top (bounding-rectangle-min-y
                                        (pane-viewport-region (find-pane-named frame 'log))))
                                :stays
                                :scrolls)))
                (holds (= 1 (length *loop-paints*)) "painted ~S in ~S" *loop-paints* viewport)
                (robust-check-differences window (robust-repaint-differences window))))
         (disown-frame manager frame))))))

(defvar *loop-requests* :not-counted)

(defmethod dispatch-repaint :before ((sheet climi::basic-pane) region)
  (when (listp *loop-requests*)
    (push (cons sheet region) *loop-requests*)))

(defproperty repaint.a-new-line-paints-the-scroll-bar-once
    ((lines (gen-integer-in 1 40)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "Laying out and scrolling both move the thumb."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'loop-log-frame :frame-manager manager))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (let ((window (sheet-mirror (frame-top-level-sheet frame)))
                  (pane (find-pane-named frame 'log)))
              (redisplay-frame-panes frame :force-p t)
              (dotimes (line lines)
                (let ((*loop-requests* '()))
                  (format pane "line ~D~%" line)
                  (force-output pane)
                  (let ((bars (count-if (lambda (sheet) (typep sheet 'climi::scroll-bar-pane))
                                        *loop-requests* :key #'car))
                        (empty (count +nowhere+ *loop-requests* :key #'cdr :test #'region-equal)))
                    (classify (if (zerop bars) :the-bar-stays :the-bar-changes))
                    (holds (<= bars 1) "line ~D paints the scroll bar ~D times" line bars)
                    (holds (zerop empty) "line ~D asks ~D times to paint nothing" line empty)))
                (robust-check-differences window (robust-repaint-differences window))))
         (disown-frame manager frame))))))

(defproperty repaint.a-moved-thumb-is-painted-once
    ((steps (list (tuple (gen-integer-in 0 400) (gen-boolean)) :min-length 1 :max-length 6)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "A step is a value in thirds of a pixel and whether the thumb is dragged there."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'loop-log-frame :frame-manager manager))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (let* ((window (sheet-mirror (frame-top-level-sheet frame)))
                   (pane (find-pane-named frame 'log))
                   (bar (climi::scroller-pane-vertical-scroll-bar (climi::pane-scroller pane))))
              (setf (loop-lines frame) 30)
              (redisplay-frame-panes frame :force-p t)
              (loop for (thirds dragged) in steps
                    for value = (min (/ thirds 3) (gadget-max-value bar))
                    do (let ((*loop-requests* '()))
                         (cond (dragged
                                (setf (gadget-value bar) value)
                                (climi::drag-callback bar (gadget-client bar) (gadget-id bar) value))
                               (t
                                (setf (gadget-value bar :invoke-callback t) value)))
                         (holds (= 1 (count bar *loop-requests* :key #'car))
                                "the bar is painted ~D times for ~A"
                                (count bar *loop-requests* :key #'car) value))
                       (holds (< (abs (- (gadget-value bar)
                                         (bounding-rectangle-min-y (pane-viewport-region pane))))
                                 1/1000))
                       (robust-check-differences window (robust-repaint-differences window))))
         (disown-frame manager frame))))))

(defproperty repaint.command-loop-shows-what-a-repaint-shows
    ((commands (list (gen-loop-command) :min-length 1 :max-length 14)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  (loop-run commands))

(define-planted-defect repaint.display-is-painted-in-steps
    (:suite :mcclim.properties.repaint :function climi::painted-later-p)
  (constantly nil))

(define-planted-defect repaint.progress-is-not-painted
    (:suite :mcclim.properties.repaint :function climi::seos-paint-now)
  (lambda (stream)
    (if (climi::painted-later-p stream)
        (climi::seos-finish-output stream)
        (call-original stream))))

(define-planted-defect repaint.redisplay-ignores-own-drawing
    (:suite :mcclim.properties.repaint :function climi::painted-by-stream-methods-p)
  (constantly t))

(define-planted-defect repaint.redisplay-never-paints-in-full
    (:suite :mcclim.properties.repaint :function climi::stream-add-dirty-region)
  (lambda (stream region)
    (unless (eq region +everywhere+)
      (call-original stream region))))

(define-planted-defect repaint.new-background-is-not-shown
    (:suite :mcclim.properties.repaint :method ((setf pane-background) (t climi::basic-pane)))
  (lambda (ink pane)
    (setf (slot-value pane 'climi::pane-background) ink)
    (when (sheet-grafted-p pane)
      (setf (medium-background pane) ink))
    ink))

(define-regression repaint.a-command-paints-a-pane-once.plain
  repaint.a-command-paints-a-pane-once nil (1 2) nil ())

(define-regression repaint.a-command-paints-a-pane-once.scrolled
  repaint.a-command-paints-a-pane-once t (1 2 3 4 5 6 1 2 3 4 5 6) 100 ())

(define-regression repaint.a-command-paints-a-pane-once.progress
  repaint.a-command-paints-a-pane-once nil (1 2 3 4 5 6 1 2 3 4 5 6) nil (0 5 9))

(define-regression repaint.a-command-paints-a-pane-once.rows-below-the-viewport
  repaint.a-command-paints-a-pane-once nil (0 0 0 0 0 0 0 0 0) nil (7 8))

(define-regression repaint.a-command-paints-a-pane-once.scrolled-to-the-row-below
  repaint.a-command-paints-a-pane-once nil (0 0 0 0 0 0 0 0 0) 0 (7 8))

(define-regression repaint.command-loop-shows-what-a-repaint-shows.background
  repaint.command-loop-shows-what-a-repaint-shows ((:background :incremental 1)))

(define-regression repaint.command-loop-shows-what-a-repaint-shows.forced
  repaint.command-loop-shows-what-a-repaint-shows ((:force)))

(define-regression repaint.command-loop-shows-what-a-repaint-shows.emptied
  repaint.command-loop-shows-what-a-repaint-shows ((:resize 0)))

(define-regression repaint.command-loop-shows-what-a-repaint-shows.own-drawing
  repaint.command-loop-shows-what-a-repaint-shows ((:resize 9)))

(define-regression repaint.command-loop-shows-what-a-repaint-shows.scrolled
  repaint.command-loop-shows-what-a-repaint-shows ((:resize 15) (:jump 100 3) (:jump 40 5)))

(define-regression repaint.new-lines-paint-a-pane-once.scrolled
  repaint.new-lines-paint-a-pane-once (3 5 1 1 12))

(define-regression repaint.a-new-line-paints-the-scroll-bar-once.pin-1
  repaint.a-new-line-paints-the-scroll-bar-once 14)

(define-planted-defect repaint.scroll-bar-is-painted-for-each-change
    (:suite :mcclim.properties.repaint :function climi::invoke-with-scroll-bars-painted-once)
  (lambda (continuation)
    (funcall continuation)))

(define-planted-defect repaint.changed-scroll-bar-is-forgotten
    (:suite :mcclim.properties.repaint :function climi::scroll-bar/update-display)
  (constantly nil))

(define-planted-defect repaint.nothing-is-painted-too
    (:suite :mcclim.properties.repaint :function climi::repaint-from-mirror-now)
  (lambda (sheet region)
    (let ((mirrored (sheet-mirrored-ancestor sheet)))
      (when (and mirrored (not (eq mirrored sheet))
                 (region-equal (climi::sheet-repaint-region sheet region) +nowhere+))
        (dispatch-repaint mirrored +nowhere+)))
    (call-original sheet region)))

(define-regression repaint.a-moved-thumb-is-painted-once.dragged
  repaint.a-moved-thumb-is-painted-once ((100 t) (61 t)))
(define-regression repaint.a-moved-thumb-is-painted-once.set
  repaint.a-moved-thumb-is-painted-once ((100 nil)))

(define-planted-defect repaint.thumb-is-painted-before-it-is-rounded
    (:suite :mcclim.properties.repaint :function climi::scroll-bar-place)
  (lambda (bar value)
    (declare (ignore bar))
    value))
