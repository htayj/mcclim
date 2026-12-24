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

;;; Known defects. A trial that runs into one ends there and counts as passed, so
;;; that the others are still found. Each has a property of its own that fails.

(defstruct (robust-defect (:copier nil))
  (name (error "required") :read-only t)
  (matcher (error "required") :read-only t))

(defvar *robust-defects* '())

(defvar *robust-judged* nil
  "The known defect that counts as a failure now, if any.")

(defun robust-function-names ()
  "The names of the functions on the stack as strings, innermost first."
  (let ((names '()))
    (sb-debug:map-backtrace
     (lambda (frame)
       (push (with-standard-io-syntax
               (let ((*print-readably* nil))
                 (prin1-to-string (sb-di:debug-fun-name (sb-di:frame-debug-fun frame)))))
             names)))
    (nreverse names)))

(defun robust-called-p (name functions)
  (some (lambda (function) (search name function)) functions))

(defmacro define-robust-defect (name symptom (condition functions) matcher
                                &rest descriptors)
  "Register a defect that MATCHER recognizes from a condition and the names on the
stack, a property that fails because of it, and the script DESCRIPTORS that shows it."
  (let ((property (alexandria:symbolicate 'robust.known. name)))
    `(progn
       (alexandria:removef *robust-defects* ',name :key #'robust-defect-name)
       (push (make-robust-defect :name ',name
                                 :matcher (lambda (,condition ,functions)
                                            (declare (ignorable ,condition ,functions))
                                            ,matcher))
             *robust-defects*)
       (defproperty ,property ((kind (gen-robust-frame)) (steps (gen-robust-script)))
           (:suite :mcclim.properties.robust :cost :stateful :known-failure ,symptom)
         (let ((*robust-judged* ',name))
           (robust-run '(:robust-null) kind steps)))
       (define-regression ,(alexandria:symbolicate property '.pin-1) ,property
         ,@descriptors))))

(defun robust-end-at-known-defect (condition)
  (unless (typep condition 'property-violation)
    (let* ((functions (robust-function-names))
           (defect (find-if (lambda (defect)
                              (funcall (robust-defect-matcher defect) condition functions))
                            *robust-defects*)))
      (when (and defect (not (eq (robust-defect-name defect) *robust-judged*)))
        (classify (robust-defect-name defect))
        (throw 'robust-known-defect :known-defect)))))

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
         (classify (catch 'robust-known-defect
                     (catch 'sheets-script-exhausted
                       (handler-bind ((trapped-condition #'robust-end-at-known-defect))
                         (let ((climi::*catch-presentation-translator-errors-p* nil))
                           (run-frame-top-level frame)))
                       :exited))))))))

;;; Pixels

(defun robust-seam-p (differences x y)
  "Is the difference at X Y less than two pixels thick in one direction?"
  (flet ((different-p (x y)
           (and (array-in-bounds-p differences y x)
                (plusp (aref differences y x)))))
    (notany (lambda (corner)
              (destructuring-bind (dx dy) corner
                (and (different-p (+ x dx) y) (different-p x (+ y dy))
                     (different-p (+ x dx) (+ y dy)))))
            '((-1 -1) (-1 1) (1 -1) (1 1)))))

(defun robust-check-differences (window differences seams)
  (let ((count 0) (rectangle nil))
    (when differences
      (dotimes (y (array-dimension differences 0))
        (dotimes (x (array-dimension differences 1))
          (when (and (plusp (aref differences y x))
                     (or seams (not (robust-seam-p differences x y))))
            (incf count)
            (setf rectangle
                  (if rectangle
                      (destructuring-bind (x1 y1 x2 y2) rectangle
                        (list (min x x1) (min y y1) (max (1+ x) x2) (max (1+ y) y2)))
                      (list x y (1+ x) (1+ y))))))))
    (holds (zerop count) "pixels in ~S of ~S change" rectangle
           (type-of (sheets-window-sheet window)))))

(defun robust-check-pixels (session &key (seams nil))
  "Every window shows what repainting it shows. Unless SEAMS is true, a difference
that is one pixel thick is accepted."
  (dolist (window (sheets-port-live-windows (robust-port session)))
    (when (sheets-window-mapped window)
      (robust-check-differences window (robust-repaint-differences window) seams))))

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
                               (climi::force-frame-output frame)))
         nil)))))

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
    (:suite :mcclim.properties.robust :cost :heavy
     :known-failure "a pane that changes while its window is hidden keeps its old output")
  (robust-run '(:robust-raster) :document
              `(((:unmap) t) ((:command ,command) t) ((:map) t))
              :finish #'robust-check-fresh-display))

(defproperty robust.null.highlighting-ends-outside ((row (gen-integer-in 0 1)))
    (:suite :mcclim.properties.robust :cost :stateful
     :known-failure "a presentation stays highlighted when the pointer leaves the window")
  (robust-run '(:robust-null) :document `(((:move (4 10 ,(+ 5 (* 7 row)))) t))
              :finish (lambda (session)
                        (holds (null (climi::frame-highlited-presentation
                                      (robust-frame session)))))))

(defproperty robust.null.cursor-follows-text
    ((text (gen-member "a" "abc " "Row 1: 1 ")))
    (:suite :mcclim.properties.robust :cost :stateful
     :known-failure "the cursor position is stale after text until the output is finished")
  (robust-run '(:robust-null) :document '()
              :finish (lambda (session)
                        (let ((pane (find-pane-named (robust-frame session) 'document)))
                          (setf (stream-cursor-position pane) (values 0 0))
                          (write-string text pane)
                          (holds (= (stream-cursor-position pane)
                                    (stream-string-width pane text)))))))

(defproperty robust.raster.window-equals-repaint-exactly
    ((kind (gen-robust-frame)) (steps (gen-robust-script)))
    (:suite :mcclim.properties.robust :cost :heavy
     :known-failure "a row of pixels at a fractional coordinate depends on what was drawn first")
  (robust-run '(:robust-raster) kind steps
              :check (lambda (session) (robust-check-pixels session :seams t))))
