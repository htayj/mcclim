;;; A sheet can change without being painted, and then its pixels must not be copied

(cl:in-package #:clim-properties)

(define-application-frame shown-frame ()
  ()
  (:menu-bar nil)
  (:panes (board (make-pane 'climi::bboard-pane :background +light-blue+))
          (beside (make-pane 'climi::label-pane :label "" :background +khaki+)))
  (:layouts (default (horizontally (:width 300 :height 200) (300 board)))
            (other (horizontally (:width 300 :height 200) (60 beside) (240 board)))))

(defstruct (shown-session (:copier nil))
  frame window board sheets)

(defun shown-sheet (session name)
  (first (getf (shown-session-sheets session) name)))

(defun shown-parent (session name)
  (second (getf (shown-session-sheets session) name)))

(defun shown-make-sheets (session)
  "PANE is in SCROLLER, which COVER covers in part. CHILD is a tree of sheets in PANE."
  (let ((frame (shown-session-frame session))
        (board (shown-session-board session)))
    (with-look-and-feel-realization ((frame-manager frame) frame)
      (let* ((pane (make-pane 'application-pane :background +white+
                                                :end-of-line-action :allow
                                                :end-of-page-action :allow))
             (scroller (scrolling (:scroll-bars :vertical) pane))
             (cover (make-pane 'climi::label-pane :label "" :background +pink+))
             (child (outlining (:thickness 3)
                      (make-pane 'climi::label-pane :label "" :background +orange+))))
        (sheet-adopt-child board scroller)
        (move-and-resize-sheet scroller 20 10 150 160)
        (sheet-adopt-child board cover)
        (move-and-resize-sheet cover 90 60 50 40)
        (dotimes (index 60)
          (format pane "line ~D of the pane~%" index))
        (force-output pane)
        (sheet-adopt-child pane child)
        (move-and-resize-sheet child 30 200 40 50)
        (setf (shown-session-sheets session)
              (list :pane (list pane (sheet-parent pane))
                    :scroller (list scroller board)
                    :cover (list cover board)
                    :child (list child pane)))))))

(defun shown-put (session name)
  (unless (sheet-parent (shown-sheet session name))
    (sheet-adopt-child (shown-parent session name) (shown-sheet session name))))

(defun shown-perform (session operation)
  (destructuring-bind (kind &optional name dx dy) operation
    (classify kind)
    (let ((sheet (and name (shown-sheet session name))))
      (ecase kind
        (:swap (if (sheet-parent sheet)
                   (sheet-disown-child (sheet-parent sheet) sheet)
                   (shown-put session name)))
        (:toggle (setf (sheet-enabled-p sheet) (not (sheet-enabled-p sheet))))
        (:raise (raise-sheet sheet))
        (:bury (bury-sheet sheet))
        (:move (setf (sheet-transformation sheet)
                     (compose-transformations (sheet-transformation sheet)
                                              (make-translation-transformation dx dy))))
        (:layout
         (let ((frame (shown-session-frame session)))
           (setf (frame-current-layout frame)
                 (if (eq (frame-current-layout frame) 'default) 'other 'default))))
        (:scroll (shown-scroll session dx))))))

(defun shown-scroll (session amount)
  "Scroll the pane if it is shown. The viewport shows what a full repaint shows."
  (let ((pane (shown-sheet session :pane)))
    (when (climi::sheet-viewable-p pane)
      (let ((top (bounding-rectangle-min-y (pane-viewport-region pane))))
        (growth-scroll pane amount)
        (unless (= top (bounding-rectangle-min-y (pane-viewport-region pane)))
          (shown-check session (pane-viewport pane)))))))

(defun shown-check (session viewport)
  (let* ((window (shown-session-window session))
         (image (robust-window-image window))
         (before (alexandria:copy-array (climi::pattern-array image)))
         (visible (climi::sheet-native-visible-region viewport))
         (count 0))
    (robust-repaint-differences window)
    (unless (region-equal visible +nowhere+)
      (with-bounding-rectangle* (x1 y1 x2 y2) visible
        (let ((after (climi::pattern-array image)))
          (loop for y from (ceiling y1) below (floor y2)
                do (loop for x from (ceiling x1) below (floor x2)
                         unless (= (ldb (byte 24 0) (aref before y x))
                                   (ldb (byte 24 0) (aref after y x)))
                           do (incf count))))))
    (holds (zerop count) "~D pixels of the viewport differ" count)))

(define-generator gen-shown-name () #'symbolp
  (gen-member :pane :scroller :cover :child))

(define-generator gen-shown-distance () #'realp
  (gen-member -100 -30 -7 7 30 100))

(define-generator gen-shown-operation () (constantly t)
  (frequency
   (4 (tuple :swap (gen-shown-name)))
   (3 (tuple :toggle (gen-shown-name)))
   (2 (tuple :raise (gen-shown-name)))
   (2 (tuple :bury (gen-shown-name)))
   (2 (tuple :move (gen-member :scroller :cover :child)
             (gen-shown-distance) (gen-shown-distance)))
   (1 (tuple :layout))
   (4 (tuple :scroll (gen-member nil) (gen-shown-distance)))))

(defproperty repaint.scrolling-shows-sheets-that-were-not-painted
    ((kind (gen-member :bare :covered))
     (operations (list (gen-shown-operation) :min-length 1 :max-length 12))
     (distance (gen-shown-distance)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "Sheets come, go and change their places. After a scroll the viewport equals a full repaint.
In a :BARE trial nothing covers the pane, so that more of the scrolls copy."
  (classify kind)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frame (make-application-frame 'shown-frame :frame-manager manager))
            (*application-frame* frame)
            (session (make-shown-session :frame frame)))
       (enable-frame frame)
       (unwind-protect
            (progn
              (setf (shown-session-board session) (find-pane-named frame 'board)
                    (shown-session-window session)
                    (sheet-mirror (frame-top-level-sheet frame)))
              (shown-make-sheets session)
              (when (eq kind :bare)
                (shown-perform session '(:swap :cover))
                (shown-perform session '(:swap :child)))
              (shown-scroll session 150)
              (dolist (operation operations)
                (unless (and (eq kind :bare) (member (second operation) '(:cover :child)))
                  (shown-perform session operation)))
              (shown-put session :scroller)
              (shown-put session :pane)
              (dolist (name '(:scroller :pane))
                (setf (sheet-enabled-p (shown-sheet session name)) t))
              (shown-scroll session distance)
              (shown-scroll session (- distance)))
         (disown-frame manager frame))))))

(define-regression repaint.scrolling-shows-sheets-that-were-not-painted.pane
  repaint.scrolling-shows-sheets-that-were-not-painted :covered
  ((:swap :child) (:scroll nil 30) (:swap :pane)) 30)

(define-regression repaint.scrolling-shows-sheets-that-were-not-painted.child
  repaint.scrolling-shows-sheets-that-were-not-painted :covered
  ((:scroll nil 30) (:swap :child)) 30)

(define-regression repaint.scrolling-shows-sheets-that-were-not-painted.cover
  repaint.scrolling-shows-sheets-that-were-not-painted :covered
  ((:swap :child) (:scroll nil 30) (:swap :cover)) 30)

(define-regression repaint.scrolling-shows-sheets-that-were-not-painted.buried
  repaint.scrolling-shows-sheets-that-were-not-painted :covered
  ((:swap :child) (:scroll nil 30) (:bury :cover)) 30)

(define-planted-defect repaint.changed-children-are-taken-for-shown
    (:suite :mcclim.properties.repaint :function climi::note-children-not-shown)
  (constantly nil))

;;; A pane that is smaller than the border around it

(define-application-frame ground-frame ()
  ((maker :initarg :maker :reader ground-frame-maker))
  (:menu-bar nil)
  (:panes (box (funcall (ground-frame-maker *application-frame*))))
  (:layouts (default (vertically (:background +light-blue+) box))))

(defun border-pane-in (kind pane)
  (flet ((outlined (pane &rest options)
           (apply #'make-pane 'climi::outlined-pane :contents (list pane) :thickness 4
                  :width 200 :max-width 200 :height 120 :max-height 120 options))
         (bordered (class)
           (make-pane class :contents (list pane) :border-width 4
                            :width 200 :max-width 200 :height 120 :max-height 120)))
    (ecase kind
      (:outlining (outlined pane))
      (:colored (outlined pane :background +red+))
      (:nested (outlined (outlined pane)))
      (:raising (bordered 'climi::raised-pane))
      (:lowering (bordered 'climi::lowered-pane)))))

(defun check-ground (frame inner outline)
  "The points of a grid within the border show INNER or the background around the border."
  (let* ((top (frame-top-level-sheet frame))
         (window (sheet-mirror top))
         (place (transform-region (sheet-delta-transformation inner top) (sheet-region inner)))
         (in-pane 0)
         (beside 0))
    (robust-repaint-differences window)
    (flet ((shown-p (ink x y)
             (= (ldb (byte 24 0) (climi::%rgba-value ink))
                (ldb (byte 24 0)
                     (aref (climi::pattern-array (robust-window-image window)) y x)))))
      (loop for y from 12 to 108 by 8
            do (loop for x from 12 to 188 by 8
                     do (if (region-contains-position-p place x y)
                            (progn (incf in-pane)
                                   (holds (shown-p +orange+ x y) "~D ~D is not the pane" x y))
                            (progn (incf beside)
                                   (holds (shown-p +light-blue+ x y)
                                          "~D ~D is not the ground" x y)))))
      (holds (plusp in-pane) "the pane is not in the window")
      (holds (plusp beside) "the pane fills the border")
      (when outline
        (holds (shown-p outline 1 60) "the outline is gone")))))

(defproperty repaint.border-leaves-the-ground
    ((kind (gen-member :outlining :colored :nested :raising :lowering)))
    (:suite :mcclim.properties.repaint :cost :heavy)
  "Between a border and a smaller pane in it is the background of what is around the border."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (inner nil)
            (frame (make-application-frame
                    'ground-frame
                    :frame-manager manager
                    :maker (lambda ()
                             (setf inner (make-pane 'climi::label-pane
                                                    :label "" :background +orange+
                                                    :width 60 :max-width 60
                                                    :height 40 :max-height 40))
                             (border-pane-in kind inner))))
            (*application-frame* frame))
       (enable-frame frame)
       (unwind-protect
            (check-ground frame inner (case kind
                                        ((:outlining :nested) +black+)
                                        (:colored +red+)))
         (disown-frame manager frame))))))

(define-regression repaint.border-leaves-the-ground.outlining
  repaint.border-leaves-the-ground :outlining)
(define-regression repaint.border-leaves-the-ground.colored
  repaint.border-leaves-the-ground :colored)
(define-regression repaint.border-leaves-the-ground.nested
  repaint.border-leaves-the-ground :nested)
(define-regression repaint.border-leaves-the-ground.raising
  repaint.border-leaves-the-ground :raising)
(define-regression repaint.border-leaves-the-ground.lowering
  repaint.border-leaves-the-ground :lowering)
