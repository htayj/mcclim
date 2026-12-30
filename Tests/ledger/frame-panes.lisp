(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.frame-panes
  :in :mcclim.ledger)

(test ledger.frame-panes-initarg
  "A frame has the panes it was made with until its own layout replaces them."
  (let* ((pane (make-instance 'climi::basic-pane))
         (frame (make-application-frame 'stream-options-frame :panes pane)))
    (is (eq pane (frame-panes frame)))
    (is (null (frame-panes (make-application-frame 'stream-options-frame)))))
  (with-ledger-frame (frame 'stream-options-frame
                            :panes (make-instance 'climi::basic-pane))
    (is (not (null (find-pane-named frame 'plain))))
    (is (sheet-ancestor-p (find-pane-named frame 'plain) (frame-panes frame)))))

(define-application-frame fractional-frame () ()
  (:menu-bar nil)
  (:panes (main :application :scroll-bars nil :borders nil :display-function nil
                             :width 200.25 :height 79.4))
  (:layouts (default main)))

(test ledger.window-of-its-own-size-has-whole-pixels
  "The panes of a window may ask for a fraction of a pixel, which no window system can give."
  (with-ledger-frame (frame 'fractional-frame)
    (multiple-value-bind (width height)
        (bounding-rectangle-size (frame-top-level-sheet frame))
      (is (= 201 width))
      (is (= 80 height)))))

(define-application-frame viewport-frame ()
  ()
  (:menu-bar nil)
  (:panes (scrolled :application :scroll-bars :both)
          (fixed :application :scroll-bars nil))
  (:layouts (default (vertically () (1/2 scrolled) (1/2 fixed)))))

(test ledger.window-viewport-position
  "The viewport is where the pane was scrolled to."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (flet ((viewport-position ()
               (mapcar #'round (multiple-value-list (window-viewport-position pane)))))
        (is (equal '(0 0) (viewport-position)))
        (draw-rectangle* pane 0 0 1500 2010)
        (finish-output pane)
        (is (equal '(0 0) (viewport-position)))
        (setf (window-viewport-position pane) (values 40 300))
        (is (equal '(40 300) (viewport-position)))
        (scroll-extent pane 0 0)
        (is (equal '(0 0) (viewport-position)))))
    (let ((pane (find-pane-named frame 'fixed)))
      (draw-rectangle* pane 0 0 1500 2010)
      (finish-output pane)
      (setf (window-viewport-position pane) (values 40 300))
      (is (equal '(0 0) (multiple-value-list (window-viewport-position pane)))))))

(defun call-with-scrolled-pane (continuation)
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (draw-rectangle* pane 0 0 1500 2010)
      (finish-output pane)
      (setf (window-viewport-position pane) (values 40 300))
      (funcall continuation pane))))

(defmacro with-scrolled-pane ((pane) &body body)
  "Run BODY with a pane that shows its contents from 40 300."
  `(call-with-scrolled-pane (lambda (,pane) ,@body)))

(test ledger.wheel-over-a-viewport
  "A viewport that gets the event itself scrolls what it shows, unless a modifier is held."
  (with-scrolled-pane (pane)
    (let ((viewport (pane-viewport pane)))
      (flet ((turn (x y modifiers)
               (handle-event viewport
                             (make-instance 'climi::pointer-scroll-event
                                            :sheet viewport :x 10 :y 10 :pointer nil :button 0
                                            :delta-x x :delta-y y :modifier-state modifiers))
               (mapcar #'round (multiple-value-list (window-viewport-position pane)))))
        (destructuring-bind (x y) (turn 0 1 0)
          (is (= 40 x))
          (is (< 300 y))
          (is (equal (list x y) (turn 0 1 +control-key+)))
          (is (equal '(40 300) (turn 0 -1 0)))
          (is (< 40 (first (turn 1 0 0)))))))))

(defun rounded-edges (region)
  (mapcar #'round (multiple-value-list (bounding-rectangle* region))))

(defun visible-edges (pane)
  (multiple-value-bind (width height)
      (bounding-rectangle-size (sheet-region (pane-viewport pane)))
    (mapcar #'round (list 40 300 (+ 40 width) (+ 300 height)))))

(test ledger.window-viewport
  "The viewport of a pane is the part of the pane that it shows."
  (with-scrolled-pane (pane)
    (is (equal (visible-edges pane) (rounded-edges (window-viewport pane)))))
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'fixed)))
      (is (region-equal (sheet-region pane) (window-viewport pane))))))

(defvar *filled-areas* nil)

(defmethod medium-draw-rectangle* :after
    ((medium clim-null:null-medium) left top right bottom filled)
  (when (and *filled-areas* filled)
    (vector-push-extend (list (mapcar #'round (list left top right bottom))
                              (medium-ink medium)
                              (medium-transformation medium)
                              (medium-clipping-region medium))
                        *filled-areas*)))

(test ledger.window-erase-viewport
  "Erasing the viewport fills the part of the pane that it shows, and nothing else."
  (with-scrolled-pane (pane)
    (let ((*filled-areas* (make-array 0 :adjustable t :fill-pointer t)))
      (with-drawing-options (pane :transformation (make-translation-transformation 7 9)
                                  :clipping-region (make-rectangle* 0 0 5 5))
        (let ((records (output-record-count (stream-output-history pane))))
          (window-erase-viewport pane)
          (is (= records (output-record-count (stream-output-history pane))))))
      (is (= 1 (length *filled-areas*)))
      (loop for (edges ink transformation clip) across *filled-areas*
            do (is (equal (visible-edges pane) edges))
               (is (eq (pane-background pane) ink))
               (is (identity-transformation-p transformation))
               (is (region-equal +everywhere+ clip))))
    (let ((*filled-areas* (make-array 0 :adjustable t :fill-pointer t)))
      (with-output-recording-options (pane :draw nil)
        (window-erase-viewport pane))
      (is (= 0 (length *filled-areas*))))))

(test ledger.scrolled-text-margins
  "The margins of the text stay where they are when the pane is scrolled."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (draw-rectangle* pane 0 0 1500 2010)
      (finish-output pane)
      (let ((page (rounded-edges (stream-page-region pane)))
            (margin (stream-text-margin pane)))
        (setf (window-viewport-position pane) (values 40 300))
        (is (equal page (rounded-edges (stream-page-region pane))))
        (is (= margin (stream-text-margin pane)))
        (setf (stream-cursor-position pane) (values 80 320))
        (terpri pane)
        (is (= (first page) (round (stream-cursor-position pane))))))))

(defvar *flushes* nil)

(defmethod medium-force-output :after ((medium clim-null:null-medium))
  (push :force *flushes*))

(defmethod medium-finish-output :after ((medium clim-null:null-medium))
  (push :finish *flushes*))

(test ledger.recording-pane-flushes-output
  "Forcing and finishing the output of a pane that records reaches the medium that draws."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (is (stream-recording-p pane))
      (let ((*flushes* '()))
        (force-output pane)
        (is (equal '(:force) *flushes*)))
      (let ((*flushes* '()))
        (finish-output pane)
        (is (equal '(:finish) *flushes*))))))

(test ledger.recording-pane-flush-only-flushes
  "Flushing the medium of a pane neither records nor draws, and leaves open text open."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (finish-output pane)
      (draw-rectangle* pane 10 10 50 50)
      (write-string "open" pane)
      (flet ((state ()
               (list (output-record-count (stream-output-history pane))
                     (stream-current-output-record pane)
                     (climi::stream-current-text-output-record pane)
                     (climi::stream-dirty-region pane)
                     (stream-recording-p pane)
                     (stream-drawing-p pane)
                     (multiple-value-list (stream-cursor-position pane)))))
        (let ((before (state))
              (*filled-areas* (make-array 0 :adjustable t :fill-pointer t))
              (*flushes* '()))
          (is (not (null (third before))))
          (medium-force-output pane)
          (medium-finish-output pane)
          (is (equal '(:finish :force) *flushes*))
          (is (equal before (state)))
          (is (= 0 (length *filled-areas*))))))))

(test ledger.closed-recording-pane-flushes-nothing
  "A pane that records can still be flushed after its frame has closed."
  (let ((pane nil))
    (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
      (setf pane (find-pane-named frame 'scrolled))
      (finish-output pane))
    (is (null (port pane)))
    (is (stream-recording-p pane))
    (let ((*flushes* '()))
      (finishes (force-output pane))
      (finishes (finish-output pane))
      (is (equal '() *flushes*)))))

(test ledger.make-application-frame.state
  "A frame can be made in each state of the specification, without a warning."
  (with-ledger-frame (frame 'ledger-command-frame)
    (let ((manager (frame-manager frame)))
      (dolist (state '(:enabled :disabled :shrunk :disowned))
        (let ((other nil))
          (handler-bind ((warning (lambda (condition)
                                    (fail "~S: ~A" state condition))))
            (setf other (make-application-frame 'ledger-command-frame
                                                :frame-manager manager :state state)))
          (is (eq state (frame-state other)))
          (unless (eq state :disowned)
            (disown-frame manager other))))
      (signals error (make-application-frame 'ledger-command-frame
                                             :frame-manager manager :state :other)))))

(define-application-frame displayed-lines-frame ()
  ((chosen-place :initform nil :accessor frame-chosen-place))
  (:menu-bar nil)
  (:panes (plain :application :display-function 'display-hundred-lines)
          (incremental :application :display-function 'display-hundred-lines
                                    :incremental-redisplay t)
          (plain-allow :application :display-function 'display-hundred-lines
                                    :end-of-page-action :allow)
          (incremental-allow :application :display-function 'display-hundred-lines
                                          :incremental-redisplay t :end-of-page-action :allow)
          (added :application :display-function 'display-hundred-lines
                              :display-time :no-clear))
  (:layouts (default (vertically () (1/5 plain) (1/5 incremental)
                       (1/5 plain-allow) (1/5 incremental-allow) (1/5 added)))))

(defun display-hundred-lines (frame pane)
  (dotimes (line 100)
    (updating-output (pane :unique-id line :cache-value (gensym))
      (format pane "line ~D~%" line)))
  (when (frame-chosen-place frame)
    (finish-output pane)
    (with-output-recording-options (pane :draw t)
      (scroll-extent pane 0 (frame-chosen-place frame)))))

(defun shown-place (pane)
  "The top of the viewport of PANE, or :END if the viewport shows the end of the output."
  (let ((top (round (nth-value 1 (window-viewport-position pane)))))
    (if (> (+ top (bounding-rectangle-height (window-viewport pane)))
           (- (bounding-rectangle-max-y (stream-output-history pane)) 1))
        :end
        top)))

(defun places-of-displays (frame name)
  "Where the pane is after its first display, and scrolled to 200 after an ordinary and a forced one."
  (let ((pane (find-pane-named frame name)))
    (flet ((display (&rest arguments)
             (apply #'redisplay-frame-pane frame pane arguments)
             (shown-place pane)))
      (list (display)
            (progn (scroll-extent pane 0 200) (display))
            (progn (scroll-extent pane 0 200) (display :force-p t))))))

(test ledger.display-function.place
  "The places that CLIM on Genera gives."
  (with-ledger-frame (frame 'displayed-lines-frame :width 300 :height 1000)
    (loop for (name . places) in '((plain :end :end :end)
                                   (incremental :end 200 :end)
                                   (plain-allow 0 0 0)
                                   (incremental-allow 0 200 0)
                                   (added :end :end :end))
          do (is (equal places (places-of-displays frame name))
                 "~S is at ~S" name (places-of-displays frame name)))))

(test ledger.display-function.scrolls-itself
  "A display function can say which part of the pane is shown."
  (with-ledger-frame (frame 'displayed-lines-frame :width 300 :height 1000)
    (setf (frame-chosen-place frame) 100)
    (is (equal '(100 100 100) (places-of-displays frame 'plain)))
    (is (= 100 (second (places-of-displays frame 'incremental))))))

(test ledger.written-output.scrolls-to-end
  "Output that waits when an incremental redisplay begins is still followed to its end."
  (with-ledger-frame (frame 'displayed-lines-frame :width 300 :height 1000)
    (let ((pane (find-pane-named frame 'incremental)))
      (redisplay-frame-pane frame pane)
      (scroll-extent pane 0 200)
      (format pane "written by a command~%")
      (redisplay-frame-pane frame pane)
      (is (eq :end (shown-place pane))))))

(define-application-frame kept-output-frame ()
  ()
  (:menu-bar nil)
  (:panes (plain :application :scroll-bars nil)
          (each-time :application :scroll-bars nil :display-time :command-loop)
          (once :application :scroll-bars nil :display-time t)
          (incremental :application :scroll-bars nil :incremental-redisplay t)
          (shown :application :scroll-bars nil :display-function 'display-one-shape)
          (shown-each-time :application :scroll-bars nil :display-function 'display-one-shape
                                        :display-time :command-loop)
          (by-method (make-pane 'pane-with-display-method)))
  (:layouts (default (vertically () plain each-time once incremental shown shown-each-time
                       by-method))))

(defun display-one-shape (frame stream)
  (declare (ignore frame))
  (draw-rectangle* stream 0 0 5 5))

(defclass pane-with-display-method (application-pane) ())

(defmethod redisplay-frame-pane
    ((frame kept-output-frame) (pane pane-with-display-method) &key force-p)
  (declare (ignore force-p))
  (display-one-shape frame pane))

(defun records-after-displays (frame pane)
  "The number of records after two shapes, after a redisplay, the same again, and after two shapes
and a forced redisplay."
  (flet ((records ()
           (finish-output pane)
           (output-record-count (stream-output-history pane)))
         (draw-two ()
           (with-output-recording-options (pane :draw nil :record t)
             (draw-rectangle* pane 10 10 20 20)
             (draw-rectangle* pane 30 30 40 40))))
    (append (loop repeat 2
                  do (draw-two)
                  collect (records)
                  do (redisplay-frame-pane frame pane)
                  collect (records))
            (progn (draw-two) (list (records)))
            (progn (redisplay-frame-pane frame pane :force-p t) (list (records))))))

(test ledger.redisplay-without-display-function
  "A pane keeps its output if nothing displays it. The numbers are those of CLIM on Genera."
  (with-ledger-frame (frame 'kept-output-frame :width 300 :height 700)
    (loop for (name . records) in '((plain 2 2 4 4 6 6) (each-time 2 2 4 4 6 6) (once 2 2 4 4 6 6)
                                    (incremental 2 2 4 4 6 6)
                                    (shown 2 1 3 1 3 1) (shown-each-time 2 1 3 1 3 1)
                                    (by-method 2 1 3 1 3 1))
          do (is (equal records (records-after-displays frame (find-pane-named frame name)))
                 "~S" name))))

(test ledger.redisplay-without-display-function.place
  "Such a pane also stays where the user has scrolled it."
  (with-scrolled-pane (pane)
    (redisplay-frame-panes (pane-frame pane))
    (is (equal '(40 300) (mapcar #'round (multiple-value-list (window-viewport-position pane)))))
    (is (= 1 (output-record-count (stream-output-history pane))))))

(defvar *replayed-regions* '())

(defclass region-noting-record (standard-sequence-output-record) ())

(defmethod replay-output-record ((record region-noting-record) stream
                                 &optional region x-offset y-offset)
  (declare (ignore stream x-offset y-offset))
  (push region *replayed-regions*))

(test ledger.frame-replay
  "Without a region it is the visible part of the stream that is replayed."
  (with-ledger-frame (frame 'genera-scrolling-frame)
    (let ((canvas (find-pane-named frame 'canvas))
          (part (make-rectangle* 10 1010 60 1040))
          (record (make-instance 'region-noting-record)))
      (draw-line* canvas 0 0 0 3000)
      (change-space-requirements canvas :height 3000)
      (setf (rectangle-edges* record) (values 0 0 100 3000))
      (stream-add-output-record canvas record)
      (scroll-extent canvas 0 1000)
      (flet ((replayed (&rest region)
               (let ((*replayed-regions* '()))
                 (apply #'frame-replay frame canvas region)
                 (first *replayed-regions*))))
        (is (region-equal (climi::sheet-visible-region canvas) (replayed)))
        (is (region-equal part (replayed part)))))))

(define-application-frame resettable-frame () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :width 300 :height 200
                               :min-width 200 :max-width 600 :min-height 100 :max-height 400))
  (:layouts (default canvas)))

(test ledger.reset-frame
  "Title, width and height take effect at once, the others are only stored."
  (with-ledger-frame (frame 'resettable-frame :pretty-name "Before")
    (flet ((state ()
             (multiple-value-bind (width height)
                 (bounding-rectangle-size (frame-top-level-sheet frame))
               (list (frame-pretty-name frame) width height))))
      (destructuring-bind (title width height) (state)
        (reset-frame frame)
        (reset-frame frame :no-such-setting 7)
        (is (eql 7 (getf (climi::client-settings frame) :no-such-setting)))
        (is (equal (list title width height) (state)))
        (reset-frame frame :title "After")
        (is (equal (list "After" width height) (state)))
        (reset-frame frame :width (+ width 50))
        (is (equal (list "After" (+ width 50) height) (state)))
        (reset-frame frame :height (+ height 30))
        (is (equal (list "After" (+ width 50) (+ height 30)) (state)))
        (reset-frame frame :width 5000 :height 1)
        (is (equal (list "After" 600 100) (state)))))))

(defclass own-rack (vrack-pane) ())

(define-application-frame frame-of-racks () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars :vertical :width 200 :height 100))
  (:layouts (default (make-pane 'own-rack :contents (list (horizontally () canvas))))))

(defmacro with-method-for-now ((function (&rest specializers) &body method-body) &body body)
  "Run BODY while FUNCTION has a method with SPECIALIZERS, defined at that time."
  (let ((method (gensym "METHOD")))
    `(let ((,method (eval '(defmethod ,function ,specializers ,@method-body))))
       (unwind-protect (progn ,@body)
         (remove-method #',function ,method)))))

(defvar *redisplayed* '())

(defun redisplayed-sheets (frame &rest arguments)
  (let ((*redisplayed* '()))
    (apply #'redisplay-frame-panes frame arguments)
    (reverse *redisplayed*)))

(defun sheets-of (frame)
  (let ((sheets '()))
    (map-over-sheets (lambda (sheet) (push sheet sheets)) (frame-top-level-sheet frame))
    (reverse sheets)))

(test ledger.redisplay-asks-methods-of-the-program
  "A method for a rack counts, also one that is defined after the frame was shown."
  (with-ledger-frame (frame 'frame-of-racks)
    (let ((racks (remove-if-not (lambda (sheet) (typep sheet 'own-rack)) (sheets-of frame))))
      (is (= 1 (length racks)))
      (dolist (arguments '(() (:force-p t)))
        (is (null (apply #'redisplayed-sheets frame arguments)))
        (with-method-for-now (redisplay-frame-pane
                                 ((frame frame-of-racks) (pane own-rack) &key force-p)
                               (push (list pane force-p) *redisplayed*))
          (setf (pane-needs-redisplay (first racks)) :command-loop)
          (is (equal (list (list (first racks) (getf arguments :force-p)))
                     (apply #'redisplayed-sheets frame arguments)))
          (setf (pane-needs-redisplay (first racks)) nil))
        (with-method-for-now (redisplay-frame-pane :around
                                 ((frame application-frame) (pane own-rack) &key force-p)
                               (declare (ignore force-p))
                               (push pane *redisplayed*)
                               (call-next-method))
          (is (equal racks (apply #'redisplayed-sheets frame arguments))))
        (with-method-for-now (redisplay-frame-pane :around
                                 ((frame frame-of-racks) pane &key force-p)
                               (declare (ignore force-p))
                               (push pane *redisplayed*)
                               (call-next-method))
          (is (equal (sheets-of frame) (apply #'redisplayed-sheets frame arguments))))
        (is (null (apply #'redisplayed-sheets frame arguments)))))))

(test ledger.redisplay-of-panes-without-a-stream
  "A pane that is no stream is cleared if it needs a redisplay, and then needs none."
  (with-ledger-frame (frame 'frame-of-racks)
    (let ((rack (find-if (lambda (sheet) (typep sheet 'own-rack)) (sheets-of frame))))
      (with-method-for-now (window-clear ((pane own-rack)) (push pane *redisplayed*))
        (dolist (arguments '(() (:force-p t)))
          (setf (pane-needs-redisplay rack) t)
          (is (equal (list rack) (apply #'redisplayed-sheets frame arguments)))
          (is (null (pane-needs-redisplay rack)))
          (is (null (apply #'redisplayed-sheets frame arguments))))))))
