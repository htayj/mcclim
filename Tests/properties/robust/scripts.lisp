(cl:in-package #:clim-properties)

;;; Input scripts. A step is (operation paced). A paced step waits until the
;;; application blocks; the others arrive together with the step before them. A
;;; place is (pane x y): an index into the panes on the screen and a position in
;;; percent of the pane's size, which may be just outside of it.

(defun robust-place-p (place)
  (and (typep place '(cons unsigned-byte (cons integer (cons integer null))))
       (<= -5 (second place) 105)
       (<= -5 (third place) 105)))

(defun gen-robust-percent ()
  (generator (frequency (3 (gen-integer-in 5 95)) (1 (gen-member -2 0 99 102)))))

(defun gen-robust-place ()
  (generator (tuple (gen-integer-in 0 30) (gen-robust-percent) (gen-robust-percent))))

(defparameter *robust-buttons*
  (list :left +pointer-left-button+ :middle +pointer-middle-button+
        :right +pointer-right-button+))

(defparameter *robust-texts* '("Add" "Remove" "Swap" "Print 3 x" "row 1" "12" "zz" "Help"))

(defun robust-operation-p (operation)
  (and (consp operation)
       (destructuring-bind (kind &rest arguments) operation
         (ecase kind
           (:move (robust-place-p (first arguments)))
           ((:click :press) (and (robust-place-p (first arguments))
                                 (getf *robust-buttons* (second arguments))))
           (:release (getf *robust-buttons* (first arguments)))
           (:scroll (member (first arguments) '(:up :down)))
           (:key (assoc (first arguments) *robust-keys*))
           (:type (typep (first arguments) `(integer 0 (,(length *robust-texts*)))))
           (:command (typep (first arguments) 'unsigned-byte))
           (:resize (every (lambda (size) (typep size '(integer 1 400))) arguments))
           (:expose (every (lambda (value) (typep value '(integer 0 400))) arguments))
           ((:unmap :map :close) (null arguments))))))

(defun gen-robust-operation ()
  (generator
   (frequency
    (12 (tuple :move (gen-robust-place)))
    (16 (tuple :click (gen-robust-place) (gen-member :left :left :left :middle :right)))
    (4 (tuple :press (gen-robust-place) (gen-member :left :middle :right)))
    (4 (tuple :release (gen-member :left :middle :right)))
    (4 (tuple :scroll (gen-member :up :down)))
    (12 (tuple :key (apply #'gen-member (mapcar #'first *robust-keys*))))
    (4 (tuple :type (gen-integer-in 0 (1- (length *robust-texts*)))))
    (10 (tuple :command (gen-integer-in 0 5)))
    (3 (tuple :resize (gen-integer-in 1 400) (gen-integer-in 1 400)))
    (2 (tuple :expose (gen-integer-in 0 300) (gen-integer-in 0 300)
              (gen-integer-in 1 300) (gen-integer-in 1 300)))
    (1 (tuple :unmap))
    (3 (tuple :map)))))

(define-generator gen-robust-script ()
    (lambda (value)
      (every (lambda (step)
               (and (= (length step) 2) (robust-operation-p (first step))
                    (typep (second step) 'boolean)))
             value))
  (list (tuple (gen-robust-operation) (gen-boolean))))

(define-generator gen-robust-frame () #'keywordp
  (apply #'gen-member (mapcar #'first *robust-frames*)))

;;; A session: a frame, its port and what the checks found

(defstruct (robust-session (:conc-name robust-) (:copier nil))
  (port (error "required") :read-only t)
  (frame (error "required") :read-only t)
  (commands '() :read-only t)
  (checker (constantly nil) :read-only t)
  (finisher (constantly nil) :read-only t)
  (answered t))

(defun robust-frame-window (session)
  (let ((sheet (frame-top-level-sheet (robust-frame session))))
    (and sheet (sheet-direct-mirror sheet))))

(defun robust-panes (session)
  "The visible sheets without children, those of the oldest window first."
  (let ((panes '()))
    (dolist (window (sheets-port-live-windows (robust-port session)) panes)
      (when (sheets-window-mapped window)
        (climi::map-over-sheets (lambda (sheet)
                                  (when (and (null (sheet-children sheet))
                                             (sheet-viewable-p sheet))
                                    (push sheet panes)))
                                (sheets-window-sheet window))))))

(defun robust-position (session place)
  "The position on the screen that PLACE means now."
  (destructuring-bind (index x-percent y-percent) place
    (let* ((panes (robust-panes session))
           (sheet (and panes (nth (mod index (length panes)) panes))))
      (if (null sheet)
          (values 900 900)
          (let ((window (sheet-mirror sheet)))
            (with-bounding-rectangle* (x1 y1 x2 y2)
                (region-intersection
                 (transform-region (sheet-native-transformation sheet) (sheet-region sheet))
                 (make-rectangle* 0 0 (sheets-window-width window)
                                  (sheets-window-height window)))
              (multiple-value-bind (origin-x origin-y) (sheets-window-origin window)
                (values (floor (+ origin-x x1 (* (- x2 x1) x-percent 1/100)))
                        (floor (+ origin-y y1 (* (- y2 y1) y-percent 1/100)))))))))))

(defun robust-move (session place)
  (multiple-value-bind (x y) (robust-position session place)
    (sheets-server-move-pointer (robust-port session) x y)))

(defun robust-send-command (session index)
  "Queue a command as another process would."
  (when (robust-commands session)
    (let ((sheet (frame-top-level-sheet (robust-frame session)))
          (commands (robust-commands session)))
      (queue-event sheet (make-instance 'climi::execute-command-event
                                        :sheet sheet :frame (robust-frame session)
                                        :command (nth (mod index (length commands))
                                                      commands))))))

(defun robust-perform (session operation)
  (let ((port (robust-port session))
        (window (robust-frame-window session)))
    (destructuring-bind (kind &rest arguments) operation
      (classify kind)
      (ecase kind
        (:move (robust-move session (first arguments)))
        ((:press :click)
         (robust-move session (first arguments))
         (let ((button (getf *robust-buttons* (second arguments))))
           (sheets-server-press port button)
           (when (eq kind :click)
             (sheets-server-release port button))))
        (:release
         (when (sheets-port-button-window port)
           (sheets-server-release port (getf *robust-buttons* (first arguments)))))
        (:scroll
         (robust-send-scroll port (if (eq (first arguments) :up)
                                      +pointer-wheel-up+ +pointer-wheel-down+)))
        (:key (robust-send-key port window (first arguments)))
        (:type
         (loop for character across (nth (first arguments) *robust-texts*)
               do (robust-send-character port window character))
         (robust-send-key port window :return))
        (:command (robust-send-command session (first arguments)))
        (:resize (robust-server-resize port window (first arguments) (second arguments)))
        (:expose (apply #'robust-server-expose port window arguments))
        (:unmap (robust-server-map port window nil))
        (:map (robust-server-map port window t))
        (:close (sheets-send-server-event port :delete window))))))

(defun robust-ask (session)
  "Queue a request that the application must have answered when it blocks again."
  (let ((sheet (frame-top-level-sheet (robust-frame session))))
    (setf (robust-answered session) nil)
    (queue-event sheet (make-instance 'climi::lambda-event
                                      :sheet sheet
                                      :thunk (lambda () (setf (robust-answered session) t))))))

(defun robust-check (session)
  (setf (robust-port-calls (robust-port session)) 0)
  (classify (case (count-if #'sheets-window-mapped
                            (sheets-port-live-windows (robust-port session)))
              (0 :hidden)
              (1 :one-window)
              (t :popup)))
  (holds (robust-answered session) "the application does not handle events")
  (holds (null (sheets-port-faults (robust-port session))))
  (funcall (robust-checker session) session))

(defun robust-script (session steps)
  "The thunks for STEPS. The application is checked each time it blocks."
  (append (loop for (operation paced) in steps
                for thunk = (let ((operation operation))
                              (lambda () (robust-perform session operation)))
                when paced
                  collect (list :paced (lambda () (robust-check session)))
                collect thunk)
          (list (list :paced (lambda ()
                               (robust-check session)
                               (robust-ask session)))
                (list :paced (lambda ()
                               (robust-check session)
                               (sheets-server-move-pointer (robust-port session) 900 900)))
                (list :paced (lambda ()
                               (funcall (robust-finisher session) session))))))

(defun robust-run (server-path kind steps &key (check (constantly nil))
                                            (finish (constantly nil)))
  "Run a frame of KIND from its creation to its end while STEPS arrive. CHECK is
called with the session each time the application blocks, and FINISH once at the end
when the pointer is outside of the window."
  (destructuring-bind (class &rest commands) (rest (assoc kind *robust-frames*))
    (robust-call-with-port
     server-path
     (lambda (port)
       (let* ((manager (find-frame-manager :port port))
              (frame (make-application-frame class :frame-manager manager))
              (session (make-robust-session :port port :frame frame :commands commands
                                            :checker check
                                            :finisher finish)))
         (setf (sheets-port-script port) (robust-script session steps))
         (classify kind)
         (classify (catch 'sheets-script-exhausted
                     (run-frame-top-level frame)
                     :exited)))))))

;;; Pixels

(defun robust-check-differences (window differences)
  (let ((count 0) (rectangle nil))
    (when differences
      (dotimes (y (array-dimension differences 0))
        (dotimes (x (array-dimension differences 1))
          (when (plusp (aref differences y x))
            (incf count)
            (setf rectangle
                  (if rectangle
                      (destructuring-bind (x1 y1 x2 y2) rectangle
                        (list (min x x1) (min y y1) (max (1+ x) x2) (max (1+ y) y2)))
                      (list x y (1+ x) (1+ y))))))))
    (holds (zerop count) "pixels in ~S of ~S change" rectangle
           (type-of (sheets-window-sheet window)))))

(defun robust-check-pixels (session)
  "Every window shows what repainting it shows."
  (dolist (window (sheets-port-live-windows (robust-port session)))
    (when (sheets-window-mapped window)
      (robust-check-differences window (robust-repaint-differences window)))))

(defun robust-check-fresh-display (session)
  "The document shows what displaying it from scratch shows."
  (let* ((window (robust-frame-window session))
         (frame (robust-frame session))
         (pane (find-pane-named frame 'document)))
    (when (and window (sheets-window-mapped window))
      (multiple-value-bind (x y)
          (bounding-rectangle-position (or (pane-viewport-region pane) (sheet-region pane)))
        (climi::unhighlight-highlighted-presentation pane)
        (robust-check-differences
         window
         (robust-differences window
                             (lambda ()
                               (redisplay-frame-pane frame pane :force-p t)
                               (scroll-extent pane x y)
                               (climi::force-frame-output frame))))))))

(defproperty robust.null.input-is-handled
    ((kind (gen-robust-frame)) (steps (gen-robust-script)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-run '(:robust-null) kind steps))

(defproperty robust.raster.window-equals-repaint
    ((kind (gen-robust-frame)) (steps (gen-robust-script)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (robust-run '(:robust-raster) kind steps :check #'robust-check-pixels))

(defproperty robust.raster.document-equals-fresh-display
    ((steps (gen-robust-script)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (robust-run '(:robust-raster) :document
              (remove '(:unmap) steps :key #'first :test #'equal)
              :finish #'robust-check-fresh-display))

(defproperty robust.raster.hidden-document-is-redisplayed ((command (gen-integer-in 0 1)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (robust-run '(:robust-raster) :document
              `(((:unmap) t) ((:command ,command) t) ((:map) t))
              :finish #'robust-check-fresh-display))

(defun robust-check-scroll-bars (session)
  "The scroll bars of the document say where it is."
  (let* ((pane (find-pane-named (robust-frame session) 'document))
         (scroller (climi::pane-scroller pane)))
    (multiple-value-bind (x y) (bounding-rectangle-position (pane-viewport-region pane))
      (loop for (reader position) in `((climi::scroller-pane-horizontal-scroll-bar ,x)
                                       (climi::scroller-pane-vertical-scroll-bar ,y))
            for value = (gadget-value (funcall reader scroller))
            do (holds (< (abs (- value position)) 1/1000)
                      "~A is at ~A, the pane at ~A" reader value position)))))

(defproperty robust.raster.scroll-bars-show-where-the-pane-is
    ((width (gen-integer-in 60 300)) (height (gen-integer-in 90 300)) (wide (gen-boolean))
     (vertical (gen-boolean)) (from (gen-integer-in 5 95)) (to (gen-robust-place))
     (release (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "A press on an arrow, the bed or the thumb of a scroll bar, a move and a release."
  (robust-run '(:robust-raster) :document
              `(((:resize ,width ,height) t)
                ,@(when wide '(((:click (2 50 50) :left) t)))
                ((:press ,(if vertical `(5 50 ,from) `(6 ,from 50)) :left) t)
                ((:move ,to) t)
                ,@(when release '(((:release :left) t))))
              :check #'robust-check-scroll-bars
              :finish #'robust-check-scroll-bars))

(defproperty robust.null.highlighting-ends-outside ((row (gen-integer-in 0 1)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-run '(:robust-null) :document `(((:move (4 10 ,(+ 5 (* 7 row)))) t))
              :finish (lambda (session)
                        (holds (null (climi::frame-highlited-presentation
                                      (robust-frame session)))))))

(defun robust-keys-after (pane keys function)
  "What can be read from PANE when KEYS were typed before the call of FUNCTION."
  (dolist (key keys)
    (climi::stream-append-gesture pane (if (characterp key)
                                           (input-character-event pane key)
                                           (input-command-event pane key))))
  (funcall function)
  (loop for gesture = (read-gesture :stream pane :timeout 0)
        while gesture
        collect (if (characterp gesture) gesture (keyboard-event-key-name gesture))))

(defproperty robust.null.dialog-fields-leave-typed-keys
    ((keys (list (gen-member :activate #\a #\1) :max-length 4)) (fields (gen-integer-in 1 3)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-run
   '(:robust-null) :dialogs '()
   :finish (lambda (session)
             (let ((pane (find-pane-named (robust-frame session) 'output)))
               (flet ((dialog ()
                        (block dialog
                          (accepting-values (pane)
                            (dotimes (field fields)
                              (holds (eql (accept 'integer :stream pane :default field
                                                           :prompt (format nil "Field ~D" field))
                                          field)))
                            (return-from dialog)))))
                 (let ((typed (robust-keys-after pane keys (constantly nil))))
                   (holds (= (length typed) (length keys)))
                   (holds (equal (robust-keys-after pane keys #'dialog) typed))))))))

(defun robust-marks-shown (pane)
  (let ((marks '()))
    (labels ((visit (record)
               (when (and (presentationp record)
                          (presentation-subtypep (presentation-type record) 'robust-mark))
                 (push record marks))
               (map-over-output-records #'visit record)))
      (visit (stream-output-history pane)))
    marks))

(defun robust-move-over (session pane record dx dy)
  "Move the pointer to the center of RECORD and then by DX and DY."
  (multiple-value-bind (x y)
      (multiple-value-call #'transform-position (sheet-native-transformation pane)
        (bounding-rectangle-center* record))
    (multiple-value-bind (origin-x origin-y) (sheets-window-origin (sheet-mirror pane))
      (sheets-server-move-pointer (robust-port session)
                                  (floor (+ origin-x x dx)) (floor (+ origin-y y dy))))))

(defun robust-highlighted-p (record)
  (or (climi::get-property record :highlight)
      (block search
        (map-over-output-records (lambda (child)
                                   (when (robust-highlighted-p child)
                                     (return-from search t)))
                                 record))))

(defun robust-count-highlighted (pane)
  (count-if #'robust-highlighted-p (robust-marks-shown pane)))

(defun robust-change-source (session pane mark change)
  (ecase change
    (:kept)
    (:redisplayed (redisplay-frame-pane (robust-frame session) pane :force-p t))
    (:erased (erase-output-record mark pane))))

(defun robust-drag-steps (session pane mark back ending)
  "Drag MARK, move BACK over it if asked, and end the drag. The highlight follows."
  (let ((port (robust-port session)))
    (flet ((over () (robust-move-over session pane mark 0 0))
           (away () (robust-move-over session pane mark 100 0))
           (step-to (count place next)
             (list :paced (lambda ()
                            (holds (= (robust-count-highlighted pane) count)
                                   "~D highlighted ~A" (robust-count-highlighted pane) place)
                            (funcall next)))))
      (append (list (list :paced #'over)
                    (step-to 1 "before the drag"
                             (lambda () (sheets-server-press port +pointer-left-button+)))
                    (list :paced #'away))
              (when back
                (list (step-to 0 "after the source was left" #'over)
                      (step-to 1 "over the source in the drag" #'away)))
              (list (step-to 0 "in the drag"
                             (lambda ()
                               (when (eq ending :abort)
                                 (queue-event pane (make-instance
                                                    'climi::lambda-event
                                                    :sheet pane :thunk (lambda () (abort)))))
                               (sheets-server-release port +pointer-left-button+))))))))

(defproperty robust.null.drag-unhighlights-its-source
    ((index (gen-integer-in 0 1)) (moved-on (gen-boolean))
     (change (gen-member :kept :redisplayed :erased))
     (back (gen-boolean)) (ending (gen-member :release :abort)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (let* ((*robust-drag-tester* *robust-drag-tester*)
         (started nil) (pressed nil) (checked nil)
         (kept (not (eq change :erased)))
         (back (and back kept))
         ;; The panes are displayed again after an aborted command, an erased mark too.
         (shown-at-last (or kept (eq ending :abort))))
    (robust-run
     '(:robust-null) :workbench '()
     :finish
     (lambda (session)
       (unless started
         (setf started t)
         (let* ((pane (find-pane-named (robust-frame session) 'nodes))
                (mark (nth index (robust-marks-shown pane))))
           (setf *robust-drag-tester*
                 (lambda (event)
                   (when (and (not pressed) (typep event 'pointer-button-press-event))
                     (setf pressed t)
                     (robust-change-source session pane mark change)
                     (when moved-on
                       (robust-move-over session pane mark 100 0)))))
           (setf (sheets-port-script (robust-port session))
                 (append (robust-drag-steps session pane mark back ending)
                         (list (list :paced
                                     (lambda ()
                                       (holds (zerop (robust-count-highlighted pane))
                                              "highlighted after the drag")
                                       (robust-move-over session pane mark 0 0)))
                               (list :paced
                                     (lambda ()
                                       (holds (= (robust-count-highlighted pane) (if shown-at-last 1 0))
                                              "wrong highlight when the pointer comes back")
                                       (setf checked t))))))))))
    (holds checked)))

(defproperty robust.null.drag-belongs-to-the-frame-of-its-window
    ((index (gen-integer-in 0 1)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-run
   '(:robust-null) :workbench '()
   :finish
   (lambda (session)
     (let* ((port (robust-port session))
            (frame (robust-frame session))
            (pane (find-pane-named frame 'nodes))
            (mark (nth index (robust-marks-shown pane)))
            (sheet (frame-top-level-sheet frame)))
       (climi::set-highlighted-presentation pane mark)
       (holds (= (robust-count-highlighted pane) 1))
       (setf (sheets-port-script port)
             (list (list :paced
                         (lambda ()
                           (queue-event sheet (make-instance
                                               'climi::lambda-event
                                               :sheet sheet
                                               :thunk (lambda () (throw 'drag-ends nil))))))))
       (catch 'drag-ends
         (let ((*application-frame* (make-application-frame
                                     'robust-dialogs :frame-manager (frame-manager frame))))
           (multiple-value-call #'climi::invoke-drag-and-drop
             'robust-drag-mark 'robust-workbench mark
             '(command :command-table robust-workbench) frame nil nil pane
             (bounding-rectangle-center* mark))))
       (holds (zerop (robust-count-highlighted pane)))))))

(defproperty robust.null.cursor-follows-text
    ((text (gen-member "a" "abc " "Row 1: 1 ")))
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-run '(:robust-null) :document '()
              :finish (lambda (session)
                        (let ((pane (find-pane-named (robust-frame session) 'document)))
                          (setf (stream-cursor-position pane) (values 0 0))
                          (write-string text pane)
                          (holds (= (stream-cursor-position pane)
                                    (stream-string-width pane text)))))))
