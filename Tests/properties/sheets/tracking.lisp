(cl:in-package #:clim-properties)

;;; Real frames on the scripted port. The menu frame has the structure of
;;; Tests/gui/replays/menu-crossing/app.lisp.

(define-application-frame sheets-menu-frame () ()
  (:pretty-name "Menus")
  (:pane :application))

(define-command-table sheets-first-menu
  :menu (("First Action" :command com-sheets-first-action)
         ("Quit" :command com-sheets-quit)))

(define-command-table sheets-second-menu
  :menu (("Second Action" :command com-sheets-second-action)))

(make-command-table 'sheets-menu-frame
                    :inherit-from '(global-command-table)
                    :menu '(("First" :menu sheets-first-menu)
                            ("Second" :menu sheets-second-menu))
                    :errorp nil)

(define-sheets-menu-frame-command com-sheets-first-action ())
(define-sheets-menu-frame-command com-sheets-second-action ())
(define-sheets-menu-frame-command com-sheets-quit ())

(defun sheets-make-frame (port)
  "A frame that is adopted if there is a PORT."
  (make-application-frame 'sheets-menu-frame
                          :frame-manager (and port (find-frame-manager :port port))
                          :width 600 :height 400))

(defun sheets-frame-queue (frame)
  (sheet-event-queue (frame-top-level-sheet frame)))

;;; Places

(defun sheets-sheet-center (sheet)
  (with-bounding-rectangle* (x1 y1 x2 y2) sheet
    (multiple-value-bind (x y)
        (transform-position (sheet-delta-transformation sheet (graft sheet))
                            (/ (+ x1 x2) 2) (/ (+ y1 y2) 2))
      (list (floor x) (floor y)))))

(defun sheets-place (frame place)
  "The pointer position that PLACE stands for now. An item of a menu that is not
open is taken to be below its heading."
  (destructuring-bind (first second)
      (climi::menu-children frame)
    (flet ((item (heading index)
             (let ((item (nth index (remove-if-not
                                     (lambda (child) (typep child 'climi::menu-button-pane))
                                     (reverse (sheet-children
                                               (climi::submenu-pane heading)))))))
               (if (sheet-grafted-p item)
                   (sheets-sheet-center item)
                   (destructuring-bind (x y) (sheets-sheet-center heading)
                     (list x (+ y (* 20 (1+ index)))))))))
      (ecase place
        (:first (sheets-sheet-center first))
        (:second (sheets-sheet-center second))
        (:first-action (item first 0))
        (:quit (item first 1))
        (:second-action (item second 0))
        (:application (list 300 300))
        (:outside (list 900 900))))))

(defun sheets-input-thunk (port frame action)
  (lambda ()
    (case action
      (:press (sheets-server-press port +pointer-left-button+))
      (:release (when (sheets-port-button-window port)
                  (sheets-server-release port +pointer-left-button+)))
      (t (apply #'sheets-server-move-pointer port (sheets-place frame action))))))

(define-generator gen-sheets-menu-script ()
    (lambda (value)
      (every (lambda (step) (and (= (length step) 2) (keywordp (first step))
                                 (typep (second step) 'boolean)))
             value))
  (list (tuple (frequency
                (8 (gen-member :first :second :first-action :quit :second-action
                               :application :outside))
                (1 (gen-member :press :release)))
               (gen-boolean))))

(defun sheets-run-menu-script (port frame script)
  "Click on the first heading and feed SCRIPT, a list of (action paced), to the
event loop of FRAME. A step that is not paced arrives together with the steps
before it, faster than the application reads."
  (setf (sheets-port-script port)
        (loop for (action paced) in (append '((:first t) (:press t) (:release t)) script)
              for thunk = (sheets-input-thunk port frame action)
              collect (if paced (list :paced thunk) thunk)))
  (let ((*application-frame* frame))
    (catch 'sheets-script-exhausted
      (climi::simple-event-loop frame))))

(defmacro with-sheets-frame ((port frame) &body body)
  `(with-sheets-port (,port)
     (setf (sheets-port-echo-p ,port) t
           (sheets-port-burst-p ,port) t)
     (let ((,frame (sheets-make-frame ,port)))
       (enable-frame ,frame)
       ,@body)))

(defproperty sheets.tracking.menu-crossing
    ((script (gen-sheets-menu-script)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-frame (port frame)
    (sheets-run-menu-script port frame script)
    (holds (null (sheets-port-faults port)))
    (holds (equal (mapcar #'sheets-window-sheet (sheets-port-live-windows port))
                  (list (frame-top-level-sheet frame))))))

(defproperty sheets.tracking.menus-open
    ((heading (gen-member :first :second)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-frame (port frame)
    (let ((opened nil))
      (sheets-run-menu-script
       port frame (list (list heading t)))
      (setf (sheets-port-script port)
            (loop for thunk in (list (sheets-input-thunk port frame heading)
                                     (sheets-input-thunk port frame :press)
                                     (lambda ()
                                       (setf opened (sheets-port-live-windows port))))
                  collect (list :paced thunk)))
      (let ((*application-frame* frame))
        (catch 'sheets-script-exhausted
          (climi::simple-event-loop frame)))
      (holds (= (length opened) 2))
      (holds (typep (sheets-window-sheet (first opened))
                    'climi::menu-unmanaged-top-level-sheet-pane)))))

(defproperty sheets.tracking.pointer-elsewhere
    ((x (gen-integer-in 50 500)) (y (gen-integer-in 100 300)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-frame (port frame)
    (let* ((pointer (port-pointer port))
           (pane (frame-standard-output frame))
           (*application-frame* frame)
           (motions 0))
      (sheets-server-move-pointer port x y)
      (sheets-drain-frame port frame)
      (holds (pointer-position pointer))
      (setf (sheets-pointer-elsewhere-p pointer) t)
      (holds (null (pointer-position pointer)))
      (holds (null (pointer-native-position pointer)))
      (holds (null (stream-pointer-position pane)))
      (holds (null (climb:synthesize-pointer-motion-event port pointer)))
      (climi::port-refresh-current-pointer-cursor port pointer)
      (climi::input-context-wait-handler pane)
      (highlight-applicable-presentation frame pane '())
      (setf (sheets-port-script port)
            (list (list :paced (lambda ()
                                 (setf (sheets-pointer-elsewhere-p pointer) nil)
                                 (sheets-server-press port +pointer-left-button+)))))
      (holds (block tracking
               (tracking-pointer (pane)
                 (:pointer-motion () (incf motions))
                 (:pointer-button-press () (return-from tracking t)))))
      (holds (zerop motions)))))

;;; Frame life cycle

(define-generator gen-sheets-frame-operations () #'sheets-operations-p
  (list (frequency
         (3 (tuple :adopt-frame (gen-integer-in 0 1)))
         (3 (tuple :enable-frame (gen-integer-in 0 1)))
         (2 (tuple :disable-frame (gen-integer-in 0 1)))
         (1 (tuple :disown-frame (gen-integer-in 0 1)))
         (3 (tuple :point (gen-sheets-odd 0 150) (gen-sheets-odd 0 100)))
         (3 (tuple :read (gen-integer-in 0 1))))))

(defstruct (sheets-frame-model (:copier nil))
  "A frame that is adopted again after it was disowned."
  (frame nil)
  (state :disowned))

(defun sheets-drain-frame (port frame &optional (limit 100))
  "Handle events until none are left. Return true if that took at most LIMIT."
  (loop with queue = (sheets-frame-queue frame)
        repeat limit
        for event = (progn (sheets-pump-port port)
                           (climi::queue-read-no-hang queue))
        when (null event)
          return t
        do (handle-event (event-sheet event) event)))

(defun sheets-frame-step (port models operation)
  (destructuring-bind (kind argument &optional y) operation
    (if (eq kind :point)
        (sheets-server-move-pointer port argument y)
        (let* ((model (nth argument models))
               (frame (sheets-frame-model-frame model))
               (state (sheets-frame-model-state model))
               (manager (find-frame-manager :port port)))
          (flet ((become (new) (setf (sheets-frame-model-state model) new)))
            (ecase kind
              (:adopt-frame
               (when (eq state :disowned)
                 (unless frame
                   (setf frame (sheets-make-frame nil)
                         (sheets-frame-model-frame model) frame))
                 (adopt-frame manager frame)
                 (become :disabled)))
              (:enable-frame
               (unless (eq state :disowned)
                 (enable-frame frame)
                 (become :enabled)))
              (:disable-frame
               (unless (eq state :disowned)
                 (disable-frame frame)
                 (become :disabled)))
              (:disown-frame
               (unless (eq state :disowned)
                 (disown-frame manager frame)
                 (become :disowned)))
              (:read
               (unless (eq state :disowned)
                 (let ((event (climi::queue-read-no-hang (sheets-frame-queue frame))))
                   (when event
                     (handle-event (event-sheet event) event)))))))))))

(defun sheets-check-frame (model)
  (let ((frame (sheets-frame-model-frame model))
        (state (sheets-frame-model-state model)))
    (when frame
      (let ((top (frame-top-level-sheet frame)))
        (holds (eq (frame-state frame) state))
        (holds (eq (and (sheet-grafted-p top) t) (not (eq state :disowned))))
        (unless (eq state :disowned)
          (holds (eq (sheet-enabled-p top) (eq state :enabled)))
          (holds (eq (sheets-window-mapped (sheet-direct-mirror top))
                     (eq state :enabled))))))))

(defproperty sheets.frames.life-cycle
    ((operations (gen-sheets-frame-operations)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-port (port)
    (setf (sheets-port-echo-p port) t)
    (let ((models (loop repeat 2 collect (make-sheets-frame-model))))
      (dolist (operation operations)
        (sheets-frame-step port models operation)
        (mapc #'sheets-check-frame models)
        (holds (= (length (sheets-port-live-windows port))
                  (count :disowned models :key #'sheets-frame-model-state :test-not #'eq)))
        (holds (null (sheets-port-faults port)))))))

(defproperty sheets.frames.adopt-again
    ((enabled (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-port (port)
    (let ((manager (find-frame-manager :port port))
          (frame (sheets-make-frame port)))
      (when enabled
        (enable-frame frame))
      (disown-frame manager frame)
      (adopt-frame manager frame)
      (enable-frame frame)
      (sheets-server-move-pointer port 300 300)
      (holds (event-read-no-hang (frame-top-level-sheet frame))))))

(defproperty sheets.frames.disable-settles
    ((toggles (gen-integer-in 0 5)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-port (port)
    (setf (sheets-port-echo-p port) t)
    (let ((frame (sheets-make-frame port)))
      (loop repeat toggles
            for enabled = t then (not enabled)
            do (if enabled (enable-frame frame) (disable-frame frame)))
      (holds (sheets-drain-frame port frame))
      (holds (eq (sheet-enabled-p (frame-top-level-sheet frame)) (oddp toggles))))))

(defproperty sheets.frames.window-manager-visibility
    ((reports (list (gen-boolean) :max-length 6)) (toggles (gen-integer-in 0 3)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-port (port)
    (setf (sheets-port-echo-p port) t)
    (let* ((frame (sheets-make-frame port))
           (sheet (frame-top-level-sheet frame))
           (window (sheet-direct-mirror sheet)))
      (enable-frame frame)
      (loop repeat toggles
            do (disable-frame frame)
               (enable-frame frame))
      (holds (sheets-drain-frame port frame))
      (dolist (mapped reports)
        (unless (eq mapped (sheets-window-mapped window))
          (setf (sheets-window-mapped window) mapped)
          (sheets-send-server-event port (if mapped :map :unmap) window)))
      (holds (sheets-drain-frame port frame))
      (holds (eq (sheet-enabled-p sheet) (sheets-window-mapped window)))
      (holds (eq (sheets-window-mapped window)
                 (if reports (alexandria:lastcar reports) t))))))
