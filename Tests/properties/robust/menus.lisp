;;; Menus that a program opens

(in-package #:clim-properties)

;;; A menu is a list of items: :LEAF, :OFF for one that is not active, :LABEL, :DIVIDER,
;;; (:BRANCH items), or (:SHUT items) for a branch that is not active. A path is a list of
;;; indices, the innermost first.

(defun gen-menu-item (depth)
  (if (zerop depth)
      (gen-member :leaf :leaf :leaf :off :divider :label)
      (generator (frequency
                  (6 (gen-menu-item 0))
                  (4 (tuple :branch (gen-menu-items (1- depth))))
                  (1 (tuple :shut (gen-menu-items (1- depth))))))))

(defun gen-menu-items (depth)
  (generator (list (gen-menu-item depth) :min-length 1 :max-length 5)))

(defun gen-menu-step ()
  (generator
   (frequency
    (8 (tuple :hover (gen-integer-in 0 3) (gen-integer-in 0 4)))
    (8 (tuple :click (gen-integer-in 0 3) (gen-integer-in 0 4)))
    (2 (tuple :release (gen-integer-in 0 3) (gen-integer-in 0 4)))
    (2 (tuple :leave))
    (2 (tuple :press))
    (8 (tuple :key (gen-member :down :down :up :left :right :home :end :return)))
    (1 (tuple (gen-member :escape :abort :beside :error :exit :destroy))))))

(defun menu-label (path)
  (format nil "Item~{ ~D~}" (reverse path)))

(defun menu-arguments (items &optional path)
  "ITEMS as MENU-CHOOSE takes them. The value of an item is its path."
  (loop for item in items
        for index from 0
        for here = (cons index path)
        collect (list* (menu-label here)
                       (ecase (if (consp item) (first item) item)
                         (:leaf (list :value here))
                         (:off (list :value here :active nil))
                         (:label (list :type :label))
                         (:divider (list :type :divider))
                         (:branch (list :items (menu-arguments (second item) here)))
                         (:shut (list :items (menu-arguments (second item) here)
                                      :active nil))))))

(defun menu-items-at (items path)
  (reduce (lambda (items index) (second (nth index items))) (reverse path) :initial-value items))

;;; OPEN has the paths of the open menus, the first menu first.

(defstruct (menu-model (:copier nil))
  items
  hierarchical
  (open (list '()))
  (hovered :unknown)
  (pointed nil)
  (outcome nil))

(define-application-frame menu-model-frame () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (out :application :width 300 :height 240 :scroll-bars nil))
  (:layouts (default out))
  (:top-level (menu-model-top-level)))

(defvar *menu-model-body*)

(defun menu-model-top-level (frame)
  (funcall *menu-model-body* (find-pane-named frame 'out)))

(defun open-menu-windows (port)
  "The windows of the open menus, the first one first."
  (reverse (remove-if-not (lambda (window)
                            (and (sheets-window-mapped window)
                                 (typep (sheets-window-sheet window)
                                        'climi::menu-unmanaged-top-level-sheet-pane)))
                          (sheets-port-live-windows port))))

(defun menu-window-pane (window)
  (climi::map-over-sheets (lambda (sheet)
                            (when (typep sheet 'climi::menu-pane)
                              (return-from menu-window-pane sheet)))
                          (sheets-window-sheet window)))

(defun menu-item-record (pane items path)
  "What the menu in PANE shows for the item of ITEMS at PATH."
  (let ((dividers (count :divider items :end (first path)))
        (divider (eq :divider (nth (first path) items)))
        (label (menu-label path)))
    (labels ((visit (record)
               (typecase record
                 (climi::draw-text-output-record
                  (when (and (not divider) (equal label (slot-value record 'climi::string)))
                    (return-from menu-item-record record)))
                 (climi::draw-line-output-record
                  (when (and divider (minusp (decf dividers)))
                    (return-from menu-item-record record)))
                 (t (map-over-output-records #'visit record)))))
      (visit (stream-output-history pane)))))

(defun window-position-at (port sheet x y)
  "The position on the screen of X and Y in SHEET, or NIL if something covers it."
  (multiple-value-bind (x y) (transform-position (sheet-native-transformation sheet) x y)
    (multiple-value-bind (origin-x origin-y) (sheets-window-origin (sheet-mirror sheet))
      (let ((x (floor (+ origin-x x))) (y (floor (+ origin-y y))))
        (when (eq (sheet-mirror sheet) (sheets-window-at (sheets-port-root port) x y))
          (list x y))))))

(defun uncovered-position (port sheet)
  "A position on the screen where SHEET is not covered, or NIL."
  (with-bounding-rectangle* (x1 y1 x2 y2) sheet
    (loop for y from (+ y1 4) below y2 by 10
          do (loop for x from (+ x1 4) below x2 by 10
                   do (alexandria:when-let ((position (window-position-at port sheet x y)))
                        (return-from uncovered-position position))))))

(defun move-to-menu-item (port model level index)
  "Move the pointer to an item and return its path and kind, or NIL if it is covered."
  (let* ((level (mod level (length (menu-model-open model))))
         (menu (nth level (menu-model-open model)))
         (items (menu-items-at (menu-model-items model) menu))
         (path (cons (mod index (length items)) menu))
         (kind (alexandria:ensure-car (nth (first path) items)))
         (pane (menu-window-pane (nth level (open-menu-windows port))))
         (record (menu-item-record pane items path)))
    (holds record "the menu does not show ~S" path)
    (alexandria:when-let ((position (multiple-value-call #'window-position-at port pane
                                      (fault-center record))))
      (when (move-pointer-to port position)
        (setf (menu-model-hovered model) (hovered-label path kind)))
      (setf (menu-model-pointed model) (list path kind level))
      (values path kind level))))

(defun hovered-label (path kind)
  (when (member kind '(:leaf :branch))
    (menu-label path)))

(defun move-pointer-to (port position)
  "Move the pointer to POSITION. Return NIL if it is there already."
  (let ((pointer (climi::port-pointer port)))
    (unless (equal position (list (sheets-pointer-x pointer) (sheets-pointer-y pointer)))
      (apply #'sheets-server-move-pointer port position)
      t)))

(defun click-in-menu-model (port model level index)
  (if (move-to-menu-item port model level index)
      (press-in-menu-model port model)
      (classify :covered)))

(defun press-in-menu-model (port model)
  "Click where the pointer is."
  (destructuring-bind (path kind level) (menu-model-pointed model)
    (sheets-server-press port +pointer-left-button+)
    (sheets-server-release port +pointer-left-button+)
    (setf (menu-model-hovered model) (hovered-label path kind))
    (choose-in-menu-model model path kind level)))

(defun choose-in-menu-model (model path kind level)
  (case kind
    (:leaf (setf (menu-model-outcome model) (list :value path)))
    (:branch
     (unless (menu-model-hierarchical model)
       (setf (menu-model-hovered model) nil))
     (setf (menu-model-pointed model) nil
           (menu-model-open model) (append (when (menu-model-hierarchical model)
                                             (subseq (menu-model-open model) 0 (1+ level)))
                                           (list path))))))

(defun menu-model-choices (model)
  "The path, kind and level of each item that can be chosen in an open menu."
  (loop for menu in (menu-model-open model)
        for level from 0
        append (loop for item in (menu-items-at (menu-model-items model) menu)
                     for index from 0
                     for kind = (alexandria:ensure-car item)
                     when (member kind '(:leaf :branch))
                       collect (list (cons index menu) kind level))))

(defun press-key-in-menu-model (model key)
  "The menus of the model have one column."
  (let* ((choices (menu-model-choices model))
         (last-level (1- (length (menu-model-open model))))
         (own (remove last-level choices :key #'third :test-not #'eql))
         (here (find (menu-model-hovered model) choices
                     :key (lambda (choice) (menu-label (first choice))) :test #'equal))
         (position (position here own))
         (chain (menu-model-hierarchical model)))
    (cond
      ((or (eq key :return)
           (and chain (eq key :right) position (eq :branch (second here))))
       (when here
         (apply #'choose-in-menu-model model here)
         (when (and chain (eq :branch (second here)))
           (let ((first (find (first here) (menu-model-choices model)
                              :key (lambda (choice) (rest (first choice))) :test #'equal)))
             (when first
               (setf (menu-model-hovered model) (menu-label (first first))))))))
      ((and chain (eq key :left) (plusp last-level))
       (setf (menu-model-hovered model) (menu-label (alexandria:lastcar (menu-model-open model)))
             (menu-model-open model) (butlast (menu-model-open model)))
       (when (eql last-level (third (menu-model-pointed model)))
         (setf (menu-model-pointed model) nil)))
      (own
          (setf (menu-model-hovered model)
                (menu-label
                 (first (cond ((eq key :home) (first own))
                              ((eq key :end) (alexandria:lastcar own))
                              ((null position)
                               (if (member key '(:down :right))
                                   (first own)
                                   (alexandria:lastcar own)))
                              (t
                               (nth (mod (+ position (ecase key (:down 1) (:up -1) ((:left :right) 0)))
                                         (length own))
                                    own))))))))))

(defun perform-menu-step (port model step)
  (let* ((frame *application-frame*)
         (sheet (frame-top-level-sheet frame)))
    (classify (first step))
    (ecase (first step)
      (:hover (move-to-menu-item port model (second step) (third step)))
      (:click (click-in-menu-model port model (second step) (third step)))
      (:release
       (when (move-to-menu-item port model (second step) (third step))
         (sheets-server-release port +pointer-left-button+)))
      (:leave
       ;; A menu does not see the motion of a pointer that was not in it.
       (when (and (move-pointer-to port '(990 990))
                  (menu-model-hovered model))
         (setf (menu-model-hovered model) (if (menu-model-pointed model) nil :unknown)))
       (setf (menu-model-pointed model) nil))
      (:press
       (when (menu-model-pointed model)
         (press-in-menu-model port model)))
      (:key
       (let ((key (if (eq :unknown (menu-model-hovered model))
                      :home
                      (second step))))
         (robust-send-key port (sheet-mirror sheet) key)
         (press-key-in-menu-model model key)))
      ((:escape :abort)
       (robust-send-key port (sheet-mirror sheet)
                        (if (eq :escape (first step)) :escape :control-c))
       (setf (menu-model-outcome model) '(:value nil)))
      (:beside
       (alexandria:when-let ((position (uncovered-position port sheet)))
         (apply #'sheets-server-move-pointer port position)
         (sheets-server-press port +pointer-left-button+)
         (sheets-server-release port +pointer-left-button+)
         (setf (menu-model-outcome model) '(:value nil))))
      (:error
       (queue-in-pane sheet (lambda () (error 'client-failure)))
       (setf (menu-model-outcome model) '(:error)))
      ((:exit :destroy)
       (let ((frame (menu-model-main-frame port))
             (end (if (eq :exit (first step)) #'frame-exit #'destroy-frame)))
         (queue-in-pane sheet (lambda () (funcall end frame))))
       (setf (menu-model-outcome model) '(:exit))))))

(defun menu-model-main-frame (port)
  (find-if (lambda (frame) (typep frame 'menu-model-frame))
           (alexandria:mappend #'frame-manager-frames (climi::frame-managers port))))

(defun shown-highlight (frame)
  "The label of the item that is highlighted in a menu, or NIL."
  (let ((highlighted (first (climi::frame-highlited-presentation frame))))
    (when highlighted
      (alexandria:ensure-car (presentation-object highlighted)))))

(defun whole-window-p (window)
  "Whether the place and the size of WINDOW are whole numbers of pixels for the sheet too."
  (let ((sheet (sheets-window-sheet window)))
    (every (lambda (coordinate) (= coordinate (round coordinate)))
           (multiple-value-list
            (bounding-rectangle* (transform-region (sheet-transformation sheet)
                                                   (sheet-region sheet)))))))

(defun check-on-screen (window)
  (holds (and (<= 0 (sheets-window-x window)) (<= 0 (sheets-window-y window))
              (<= (+ (sheets-window-x window) (sheets-window-width window)) 1000)
              (<= (+ (sheets-window-y window) (sheets-window-height window)) 1000))
         "a menu is not on the screen"))

(defun check-menu-model (port model)
  "The windows and the highlighted item are those of MODEL."
  (setf (robust-port-calls port) 0)
  (holds (null (menu-model-outcome model)) "the menu is still open after ~S"
         (menu-model-outcome model))
  (let ((windows (open-menu-windows port)))
    (holds (= (length (menu-model-open model)) (length windows)))
    (mapc #'check-on-screen windows)
    (loop for (window next) on windows
          while next
          do (holds (or (<= (abs (- (sheets-window-x next)
                                    (+ (sheets-window-x window) (sheets-window-width window))))
                            1)
                        (<= (abs (- (sheets-window-x window)
                                    (+ (sheets-window-x next) (sheets-window-width next))))
                            1))
                    "a menu is not beside the one before")))
  (unless (eq :unknown (menu-model-hovered model))
    (holds (equal (menu-model-hovered model) (shown-highlight *application-frame*)))))

(defun menu-surroundings (port)
  (list :windows (remove-if-not #'sheets-window-mapped (sheets-port-live-windows port))
        :grab (climi::port-grabbed-sheet port)
        :pressed (climi::port-pressed-sheet port)
        :focus (port-keyboard-input-focus port)
        :frames (alexandria:mappend (lambda (manager) (copy-list (frame-manager-frames manager)))
                                    (climi::frame-managers port))
        :highlighted (climi::frame-highlited-presentation *application-frame*)
        :beside climi::*press-beside-menu*
        :contexts (length *input-context*)
        :abort *abort-gestures*))

(defun run-menu-model (port pane model steps)
  "Open the menu of MODEL for PANE and perform STEPS. The last way out is the key Escape. The
button that opened the menu is still down."
  (let ((before (menu-surroundings port)))
    (setf (sheets-port-held-buttons port) +pointer-left-button+
          (sheets-port-button-window port) (sheet-mirror pane))
    (setf (sheets-port-script port)
          (loop for step in (append steps '((:escape)))
                collect (let ((step step))
                          (list :paced (lambda ()
                                         (check-menu-model port model)
                                         (perform-menu-step port model step))))))
    (let ((result (handler-case
                      (list :value (funcall (if (menu-model-hierarchical model)
                                                #'hierarchical-menu-choose
                                                #'menu-choose)
                                            (menu-arguments (menu-model-items model))
                                            :associated-window pane))
                    (client-failure () '(:error)))))
      (setf (sheets-port-script port) '())
      (holds (equal (menu-model-outcome model) result)
             "~S and not ~S is the result" result (menu-model-outcome model))
      (holds (equal '() (fault-state-changes before (menu-surroundings port)))))))

(defun run-menu-in (context port pane model steps)
  (if (eq context :command)
      (run-menu-model port pane model steps)
      (let ((asked nil))
        (accepting-values (pane :own-window (eq context :own-window))
          (unless asked
            (setf asked t)
            (queue-in-pane pane (lambda ()
                                  (run-menu-model port pane model steps)
                                  (climi::av-macro-submit))))
          (accept 'integer :stream pane :prompt "Number" :default 1)))))

(defproperty robust.null.menus-follow-the-model
    ((items (gen-menu-items 2)) (hierarchical (gen-boolean))
     (context (gen-member :command :dialog :own-window))
     (x (gen-integer-in 0 999)) (y (gen-integer-in 0 999))
     (steps (list (gen-menu-step) :max-length 8)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "The highlighted item is the one that a click chooses. A click on something else in a menu, or
the release of the button that opened it, does nothing. Every way out leaves no window, no grab
and the keyboard where it was."
  (classify context)
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((model (make-menu-model :items items :hierarchical hierarchical))
            (frame (make-application-frame 'menu-model-frame
                                           :frame-manager (find-frame-manager :port port)))
            (ended nil)
            (*menu-model-body* (lambda (pane)
                                 (sheets-server-move-pointer port x y)
                                 (run-menu-in context port pane model steps)
                                 (setf ended t))))
       (holds (not (eq :exhausted (catch 'sheets-script-exhausted
                                    (run-frame-top-level frame))))
              "the program waits after the menu")
       (holds (eq ended (not (equal '(:exit) (menu-model-outcome model)))))
       (layout-disown frame)
       (holds (null (sheets-port-live-windows port)))
       (holds (null (climi::port-grabbed-sheet port)))
       (holds (null (sheets-port-faults port)))))))

(define-regression robust.null.menus-follow-the-model.press-on-no-item
  robust.null.menus-follow-the-model (:off :label :divider (:shut (:leaf)) :leaf) nil :command
  400 400 ((:click 0 0) (:click 0 1) (:click 0 2) (:click 0 3) (:click 0 4)))

(define-regression robust.null.menus-follow-the-model.release-on-no-item
  robust.null.menus-follow-the-model (:off :label :divider :leaf) nil :command
  400 400 ((:release 0 0) (:release 0 1) (:release 0 2) (:click 0 3)))

(define-regression robust.null.menus-follow-the-model.press-on-no-item-of-the-first-menu
  robust.null.menus-follow-the-model ((:branch (:off :leaf)) :divider :leaf) t :command
  400 400 ((:click 0 0) (:click 0 1) (:click 1 0) (:click 1 1)))

(define-regression robust.null.menus-follow-the-model.press-beside-the-chain
  robust.null.menus-follow-the-model ((:branch (:off :leaf)) :leaf) t :command
  400 400 ((:click 0 0) (:beside)))

(define-regression robust.null.menus-follow-the-model.escape-after-presses
  robust.null.menus-follow-the-model (:off) nil :command 400 400 ((:click 0 0) (:escape)))

(define-regression robust.null.menus-follow-the-model.abort-after-presses
  robust.null.menus-follow-the-model (:off) nil :dialog 400 400 ((:click 0 0) (:abort)))

;;; A menu that is higher than the screen

(defun reach-menu-item (port index chosen)
  "The input that scrolls the last menu down to the item at INDEX and clicks on it."
  (let ((turns 0))
    (labels ((find-item ()
               (setf (robust-port-calls port) 0)
               (let* ((pane (menu-window-pane (alexandria:lastcar (open-menu-windows port))))
                      (record (fault-find-presentation
                               pane (lambda (record)
                                      (equal (menu-label (list index))
                                             (first (presentation-object record)))))))
                 (holds record)
                 (multiple-value-bind (x y) (fault-center record)
                   (cond ((region-contains-position-p (pane-viewport-region pane) x y)
                          (apply #'sheets-server-move-pointer port
                                 (window-position-at port pane x y))
                          (sheets-server-press port +pointer-left-button+)
                          (sheets-server-release port +pointer-left-button+)
                          (funcall chosen))
                         (t
                          (holds (< (incf turns) 500) "the item cannot be scrolled to")
                          (multiple-value-call #'sheets-server-move-pointer port
                            (multiple-value-bind (x y)
                                (bounding-rectangle-center* (pane-viewport-region pane))
                              (values-list (window-position-at port pane x y))))
                          (robust-send-scroll port +pointer-wheel-down+)
                          (push (list :paced #'find-item) (sheets-port-script port))))))))
      (list :paced #'find-item))))

(defproperty robust.null.long-menus-reach-every-item
    ((count (gen-integer-in 1 150)) (index (gen-integer-in 0 149)) (below (gen-boolean))
     (x (gen-integer-in 0 999)) (y (gen-integer-in 0 999)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "A menu is on the screen, however long it is, and each of its items can be chosen."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((index (mod index count))
            (frame (make-application-frame 'menu-model-frame
                                           :frame-manager (find-frame-manager :port port)))
            (items (loop for index below count
                         collect (list (menu-label (list index)) :value index)))
            (clicked nil)
            (*menu-model-body*
              (lambda (pane)
                (sheets-server-move-pointer port x y)
                (setf (sheets-port-script port)
                      (append (when below
                                (list (reach-menu-item port 1000 (constantly nil))))
                              (list (list :paced (lambda ()
                                                   (dolist (window (open-menu-windows port))
                                                     (check-on-screen window))))
                                    (reach-menu-item port index
                                                     (lambda () (setf clicked t))))))
                (holds (eql index (hierarchical-menu-choose
                                   (if below
                                       `((,(menu-label '(1000)) :items ,items))
                                       items)
                                   :associated-window pane))))))
       (holds (not (eq :exhausted (catch 'sheets-script-exhausted
                                    (run-frame-top-level frame)))))
       (holds clicked)
       (layout-disown frame)
       (holds (null (sheets-port-live-windows port)))))))

;;; The keys in a menu of several columns

(defun menu-choice-label (index)
  (format nil "~C ~D" (char "aq" (mod index 2)) index))

(defun menu-choice-places (pane count off)
  "The index, left and top edge of each item that can be chosen."
  (loop for index below count
        unless (member index off)
          collect (let ((record (fault-find-presentation
                                 pane (lambda (record)
                                        (equal (menu-choice-label index)
                                               (first (presentation-object record)))))))
                    (holds record)
                    (multiple-value-bind (left top) (bounding-rectangle* record)
                      (list index left top)))))

(defun menu-choice-after (places index key)
  "The index of the item that KEY leads to from the one at INDEX, which can be NIL."
  (let ((here (assoc index places)))
    (flet ((after (places)
             (first (or (second (member here places)) (first places))))
           (in-line (same along)
             (sort (remove (funcall same here) places :key same :test-not #'=) #'< :key along))
           (from-here ()
             (append (when here (rest (member here places)))
                     (if here (ldiff places (rest (member here places))) places))))
      (cond ((null places) nil)
            ((eq key :home) (first (first places)))
            ((eq key :end) (first (alexandria:lastcar places)))
            ((member key '(:a :q))
             (or (first (find-if (lambda (place)
                                   (char-equal (char (string key) 0)
                                               (char (menu-choice-label (first place)) 0)))
                                 (from-here)))
                 index))
            ((null here)
             (first (if (member key '(:down :right)) (first places) (alexandria:lastcar places))))
            (t
             (ecase key
               (:down (after (in-line #'second #'third)))
               (:up (after (reverse (in-line #'second #'third))))
               (:right (after (in-line #'third #'second)))
               (:left (after (reverse (in-line #'third #'second))))))))))

(defproperty robust.null.menu-keys-go-by-place
    ((count (gen-integer-in 1 120)) (columns (gen-integer-in 1 5)) (row-wise (gen-boolean))
     (off (list (gen-integer-in 0 119) :max-length 12))
     (x (gen-integer-in 0 999)) (y (gen-integer-in 0 999))
     (keys (list (gen-member :down :up :left :right :home :end :a :q) :min-length 1
                                                                       :max-length 12)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "The keys pass inactive items, show the item that they reach and leave the pointer alone. Return
chooses the highlighted item, also with the pointer resting on another one."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((frame (make-application-frame 'menu-model-frame
                                           :frame-manager (find-frame-manager :port port)))
            (index nil)
            (items (loop for index below count
                         collect (list (menu-choice-label index)
                                       :value index :active (not (member index off)))))
            (*menu-model-body*
              (lambda (pane)
                (sheets-server-move-pointer port x y)
                (labels ((send (key)
                           (robust-send-key port (sheet-mirror (frame-top-level-sheet frame)) key))
                         (menu ()
                           (menu-window-pane (first (open-menu-windows port))))
                         (check ()
                           (setf (robust-port-calls port) 0)
                           (holds (equal (when index (menu-choice-label index))
                                         (shown-highlight frame)))
                           (when index
                             (with-bounding-rectangle* (:y1 top :y2 bottom)
                                 (pane-viewport-region (menu))
                               (holds (< top
                                         (nth-value 1 (fault-center
                                                       (first (climi::frame-highlited-presentation
                                                               frame))))
                                         bottom))))))
                  (setf (sheets-port-script port)
                        (append (loop for key in keys
                                      collect (let ((key key))
                                                (list :paced
                                                      (lambda ()
                                                        (check)
                                                        (setf index (menu-choice-after
                                                                     (menu-choice-places
                                                                      (menu) count off)
                                                                     index key))
                                                        (send key)))))
                                (list (list :paced (lambda ()
                                                     (check)
                                                     (send (if index :return :escape)))))))
                  (holds (eql (menu-choose items :associated-window pane :n-columns columns
                                                 :row-wise row-wise)
                              index))))))
       (holds (not (eq :exhausted (catch 'sheets-script-exhausted
                                    (run-frame-top-level frame)))))
       (layout-disown frame)
       (holds (null (sheets-port-live-windows port)))))))

(defproperty robust.null.side-keys-go-between-columns-first
    ((count (gen-integer-in 1 12)) (columns (gen-integer-in 1 4)) (start (gen-integer-in 0 11)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "Right goes to the next column, and opens the menu of the item only in the last one. Left closes
that menu and goes back to its item."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((frame (make-application-frame 'menu-model-frame
                                           :frame-manager (find-frame-manager :port port)))
            (start (mod start count))
            (last nil)
            (*menu-model-body*
              (lambda (pane)
                (labels ((send (key)
                           (setf (robust-port-calls port) 0)
                           (robust-send-key port (sheet-mirror (frame-top-level-sheet frame)) key))
                         (then (function)
                           (push (list :paced function) (sheets-port-script port)))
                         (shows (label menus)
                           (holds (equal label (shown-highlight frame)))
                           (holds (= menus (length (open-menu-windows port)))))
                         (go-right (row)
                           (shows (menu-choice-label (first row)) 1)
                           (send :right)
                           (cond ((rest row)
                                  (then (lambda () (go-right (rest row)))))
                                 (t
                                  (setf last (first row))
                                  (then #'go-back))))
                         (go-back ()
                           (shows "below" 2)
                           (send :left)
                           (then (lambda ()
                                   (shows (menu-choice-label last) 1)
                                   (send :return)
                                   (then (lambda ()
                                           (shows "below" 2)
                                           (send :return))))))
                         (start ()
                           (let* ((pane (menu-window-pane (first (open-menu-windows port))))
                                  (places (menu-choice-places pane count '()))
                                  (here (assoc start places)))
                             (climi::set-highlighted-presentation
                              pane (fault-find-presentation
                                    pane (lambda (record)
                                           (equal (menu-choice-label start)
                                                  (first (presentation-object record))))))
                             (go-right
                              (mapcar #'first
                                      (sort (remove-if-not (lambda (place)
                                                             (and (= (third place) (third here))
                                                                  (<= (second here)
                                                                      (second place))))
                                                           places)
                                            #'< :key #'second))))))
                  (setf (sheets-port-script port) (list (list :paced #'start)))
                  (holds (eql (hierarchical-menu-choose
                               (loop for index below count
                                     collect (list (menu-choice-label index)
                                                   :items (list (list "below" :value index))))
                               :associated-window pane :n-columns columns)
                              last))))))
       (holds (not (eq :exhausted (catch 'sheets-script-exhausted
                                    (run-frame-top-level frame)))))
       (layout-disown frame)
       (holds (null (sheets-port-live-windows port)))))))

(define-regression robust.null.side-keys-go-between-columns-first.columns
  robust.null.side-keys-go-between-columns-first 6 3 0)

(define-regression robust.null.side-keys-go-between-columns-first.one-column
  robust.null.side-keys-go-between-columns-first 3 1 1)

(define-regression robust.null.menus-follow-the-model.right-and-left
  robust.null.menus-follow-the-model
  ((:branch (:off (:branch (:leaf :leaf)) :leaf))) t :command 400 400
  ((:key :down) (:key :right) (:key :right) (:key :left) (:key :down) (:key :left) (:key :right)
   (:key :end) (:key :return)))

(define-regression robust.null.menus-follow-the-model.left-after-a-click
  robust.null.menus-follow-the-model
  (:leaf (:branch (:leaf))) t :command 400 400
  ((:click 0 1) (:key :left) (:press) (:key :right) (:key :return)))

(define-regression robust.null.menu-keys-go-by-place.long
  robust.null.menu-keys-go-by-place 120 1 nil (119) 500 500 (:up :home :a :q :end))

(define-regression robust.null.menu-keys-go-by-place.around
  robust.null.menu-keys-go-by-place 3 1 nil nil 0 0 (:end :down :up :up))

(define-regression robust.null.menu-keys-go-by-place.columns
  robust.null.menu-keys-go-by-place 11 3 nil (5) 500 500 (:down :right :right :right :left :up))

(define-regression robust.null.menu-keys-go-by-place.rows
  robust.null.menu-keys-go-by-place 11 3 t (4) 0 0 (:down :right :down :left :up))

(define-regression robust.null.menus-follow-the-model.key-then-press
  robust.null.menus-follow-the-model
  (:leaf :leaf :leaf) nil :command 400 400 ((:hover 0 0) (:key :end) (:press)))

(define-regression robust.null.menus-follow-the-model.keys-in-a-chain
  robust.null.menus-follow-the-model
  (:off (:branch (:leaf :leaf))) t :command 400 400
  ((:key :down) (:key :return) (:key :down) (:key :down) (:key :return)))

;;; The shape of a menu

(defun menu-grid (pane count)
  "The number of columns and of rows in which the menu in PANE shows its COUNT items."
  (let ((places (loop for index below count
                      for record = (menu-item-record pane (make-list count :initial-element :leaf)
                                                     (list index))
                      collect (multiple-value-list (bounding-rectangle* record)))))
    (flet ((different (key)
             (length (remove-duplicates (mapcar key places) :test #'=))))
      (list (different #'first) (different #'second)))))

(defun menu-grid-asked-for (count n-rows n-columns row-wise)
  (let* ((columns (or n-columns (ceiling count n-rows)))
         (rows (if n-columns (ceiling count n-columns) n-rows)))
    (if row-wise
        (list (min count columns) (ceiling count columns))
        (list (ceiling count rows) (min count rows)))))

(defun menu-scroll-bar-fits-p (pane)
  "Whether the menu in PANE has a vertical scroll bar if and only if it is higher than what shows."
  (eq (null (climi::scroller-pane-vertical-scroll-bar (climi::pane-scroller pane)))
      (<= (bounding-rectangle-max-y (stream-output-history pane))
          (bounding-rectangle-height (pane-viewport pane)))))

(defproperty robust.null.menus-have-a-scroll-bar-when-it-scrolls
    ((counts (list (gen-integer-in 1 100) :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "Also when a program draws several menus into the same window."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((seen '())
            (frame (make-application-frame 'menu-model-frame
                                           :frame-manager (find-frame-manager :port port)))
            (*menu-model-body*
              (lambda (pane)
                (sheets-server-move-pointer port 990 990)
                (setf (sheets-port-script port)
                      (loop repeat (length counts)
                            collect (list :paced
                                          (lambda ()
                                            (setf (robust-port-calls port) 0)
                                            (push (menu-scroll-bar-fits-p
                                                   (menu-window-pane
                                                    (first (open-menu-windows port))))
                                                  seen)
                                            (robust-send-key
                                             port (sheet-mirror (frame-top-level-sheet frame))
                                             :escape)))))
                (with-menu (menu pane :scroll-bars :vertical)
                  (dolist (count counts)
                    (window-clear menu)
                    (menu-choose-from-drawer
                     menu 'menu-item
                     (lambda (stream type)
                       (climi::draw-standard-menu
                        stream type
                        (loop for index below count collect (menu-label (list index)))
                        nil :n-columns 1))))))))
       (holds (not (eq :exhausted (catch 'sheets-script-exhausted
                                    (run-frame-top-level frame)))))
       (holds (= (length counts) (length seen)))
       (holds (every #'identity seen))
       (layout-disown frame)))))

(define-regression robust.null.menus-have-a-scroll-bar-when-it-scrolls.short
  robust.null.menus-have-a-scroll-bar-when-it-scrolls (2))

(define-regression robust.null.menus-have-a-scroll-bar-when-it-scrolls.long-after-short
  robust.null.menus-have-a-scroll-bar-when-it-scrolls (2 100 2))

(defproperty robust.null.menus-have-the-shape-asked-for
    ((count (gen-integer-in 1 40))
     (n-rows (gen-member nil nil 1 2 3 7)) (n-columns (gen-member nil nil 1 2 3 7))
     (max-width (gen-member nil nil 120 200 400)) (max-height (gen-member nil nil 100 150 300))
     (row-wise (gen-boolean)) (label (gen-member nil "Title")))
    (:suite :mcclim.properties.robust :cost :stateful)
  "The numbers of rows and columns go before the greatest size, which holds for the whole window.
A menu can not be lower than its scroll bar and its label need, which is less than 100."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((grid nil) (size nil) (bar-fits nil)
            (frame (make-application-frame 'menu-model-frame
                                           :frame-manager (find-frame-manager :port port)))
            (*menu-model-body*
              (lambda (pane)
                (sheets-server-move-pointer port 990 990)
                (setf (sheets-port-script port)
                      (list (list :paced
                                  (lambda ()
                                    (setf (robust-port-calls port) 0)
                                    (let ((window (first (open-menu-windows port))))
                                      (setf grid (menu-grid (menu-window-pane window) count)
                                            bar-fits (menu-scroll-bar-fits-p
                                                      (menu-window-pane window))
                                            size (list (sheets-window-width window)
                                                       (sheets-window-height window))))))
                            (list :paced
                                  (lambda ()
                                    (robust-send-key
                                     port (sheet-mirror (frame-top-level-sheet frame))
                                     :escape)))))
                (menu-choose (loop for index below count
                                   collect (list (menu-label (list index)) :value index))
                             :associated-window pane :label label :row-wise row-wise
                             :n-rows n-rows :n-columns n-columns
                             :max-width max-width :max-height max-height))))
       (holds (not (eq :exhausted (catch 'sheets-script-exhausted
                                    (run-frame-top-level frame)))))
       (cond ((or n-rows n-columns)
              (holds (equal (menu-grid-asked-for count n-rows n-columns row-wise) grid)))
             ((not max-height)
              (holds (equal (list 1 count) grid))))
       (holds bar-fits)
       (when max-width
         (holds (<= (first size) max-width)))
       (when max-height
         (holds (<= (second size) max-height)))
       (layout-disown frame)))))

(define-regression robust.null.menus-have-the-shape-asked-for.no-columns-given
  robust.null.menus-have-the-shape-asked-for 2 nil nil nil nil t nil)

(define-regression robust.null.menus-have-the-shape-asked-for.rows
  robust.null.menus-have-the-shape-asked-for 7 2 nil nil nil t nil)

(define-regression robust.null.menus-have-the-shape-asked-for.greatest-width
  robust.null.menus-have-the-shape-asked-for 7 nil nil 120 nil t "Title")

(define-regression robust.null.menus-have-the-shape-asked-for.greatest-height
  robust.null.menus-have-the-shape-asked-for 40 nil nil nil 100 t "Title")

(define-regression robust.null.menus-have-the-shape-asked-for.columns-before-height
  robust.null.menus-have-the-shape-asked-for 40 nil 1 nil 100 nil "Title")

(define-planted-defect robust.menu-limits-without-its-border
    (:suite :mcclim.properties.robust :function climi::size-inside-menu)
  (lambda (menu)
    (climi::menu-greatest-size menu)))

(define-planted-defect robust.menus-always-have-a-scroll-bar
    (:suite :mcclim.properties.robust :function climi::fit-scroll-bars)
  (lambda (menu)
    (declare (ignore menu))))

(define-planted-defect robust.scroll-bars-of-menus-do-not-come-back
    (:suite :mcclim.properties.robust :function climi::fit-scroll-bars)
  (lambda (menu)
    (setf (climi::menu-idle-scroll-bars menu) '())
    (call-original menu)))

;;; A menu is painted once

(defun point-at-menu-item (port index)
  "Move the pointer to the item at INDEX of the last menu, which shows it."
  (setf (robust-port-calls port) 0)
  (let* ((pane (menu-window-pane (alexandria:lastcar (open-menu-windows port))))
         (record (fault-find-presentation
                  pane (lambda (record)
                         (equal (menu-label (list index))
                                (first (presentation-object record)))))))
    (holds record)
    (multiple-value-bind (x y) (fault-center record)
      (apply #'sheets-server-move-pointer port (window-position-at port pane x y)))))

(defvar *menu-paintings*)

(defmethod handle-repaint :before ((pane climi::menu-pane) region)
  (declare (ignore region))
  (when (boundp '*menu-paintings*)
    (incf (getf *menu-paintings* pane 0))))

(defproperty robust.null.menus-are-painted-once
    ((count (gen-integer-in 1 60)) (below (gen-boolean)) (spacing (gen-member 0 5/2 1/3))
     (x (gen-integer-in 0 900)) (y (gen-integer-in 0 900)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "A menu and the one below it are painted once each until they wait for input, whatever the size.
The item under the pointer is painted once more, and so it is each time the pointer leaves it or comes back."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((items (loop for index below count
                         collect (list (menu-label (list index)) :value index)))
            (*menu-paintings* '())
            (seen '())
            (frame (make-application-frame 'menu-model-frame
                                           :frame-manager (find-frame-manager :port port)))
            (*menu-model-body*
              (lambda (pane)
                (sheets-server-move-pointer port 990 990)
                (flet ((look ()
                         (setf (robust-port-calls port) 0)
                         (let ((window (alexandria:lastcar (open-menu-windows port))))
                           (push (getf *menu-paintings* (menu-window-pane window) 0) seen))))
                  (setf (sheets-port-script port)
                        (append (when below
                                  (list (list :paced #'look)
                                        (reach-menu-item port 1000 (constantly nil))))
                                (list (list :paced #'look))
                                (unless below
                                  (list (list :paced (lambda () (point-at-menu-item port 0)))
                                        (list :paced #'look)
                                        (list :paced
                                              (lambda ()
                                                (setf (robust-port-calls port) 0)
                                                (sheets-server-move-pointer port 990 990)))
                                        (list :paced #'look)
                                        (list :paced (lambda () (point-at-menu-item port 0)))
                                        (list :paced #'look)))
                                (list
                                      (list :paced
                                            (lambda ()
                                              (robust-send-key
                                               port (sheet-mirror (frame-top-level-sheet frame))
                                               :escape)))))))
                (hierarchical-menu-choose
                 (if below `((,(menu-label '(1000)) :items ,items)) items)
                 :associated-window pane :y-spacing spacing :x-position x :y-position y))))
       (holds (not (eq :exhausted (catch 'sheets-script-exhausted
                                    (run-frame-top-level frame)))))
       (holds (equal (if below '(1 1) '(1 2 3 4)) (reverse seen)))
       (layout-disown frame)))))

(define-regression robust.null.menus-are-painted-once.short
  robust.null.menus-are-painted-once 5 nil 0 100 100)

(define-regression robust.null.menus-are-painted-once.fractional-size
  robust.null.menus-are-painted-once 5 nil 1/3 100 100)

(define-regression robust.null.menus-are-painted-once.below
  robust.null.menus-are-painted-once 5 t 5/2 100 100)

;;; A window is asked for several geometries, and the reports of the first ones can come after the
;;; last request.

(defproperty robust.null.menus-pass-over-older-reports
    ((places (list (tuple (gen-integer-in 0 400) (gen-integer-in 0 400)
                          (gen-integer-in 50 300) (gen-integer-in 50 300))
                   :min-length 2 :max-length 5)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "A report of an older request does not move a menu, a report of a foreign change does."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let ((seen '()))
       (flet ((window () (alexandria:lastcar (open-menu-windows port)))
              (paced (function)
                (list :paced (lambda ()
                               (setf (robust-port-calls port) 0)
                               (funcall function)))))
         (flet ((report (x y width height)
                  (sheets-send-server-event port :configure (window)
                                            :x x :y y :width width :height height))
                (look ()
                  (let ((sheet (sheets-window-sheet (window))))
                    (multiple-value-bind (x y)
                        (transform-position (sheet-transformation sheet) 0 0)
                      (push (list* x y (multiple-value-list (bounding-rectangle-size sheet)))
                            seen)))))
           (let* ((frame (make-application-frame 'menu-model-frame
                                                 :frame-manager (find-frame-manager :port port)))
                  (*menu-model-body*
                    (lambda (pane)
                      (sheets-server-move-pointer port 990 990)
                      (setf (sheets-port-script port)
                            (list (paced
                                   (lambda ()
                                     (setf (sheets-port-echo-p port) nil)
                                     (loop for place in places
                                           do (apply #'move-and-resize-sheet
                                                     (sheets-window-sheet (window)) place))
                                     (apply #'report (first places))))
                                  (paced #'look)
                                  (paced (lambda ()
                                           (apply #'report (alexandria:lastcar places))
                                           (report 7 9 77 99)))
                                  (paced #'look)
                                  (paced
                                   (lambda ()
                                     (setf (sheets-port-echo-p port) t)
                                     (robust-send-key
                                      port (sheet-mirror (frame-top-level-sheet frame))
                                      :escape)))))
                      (menu-choose '("one" "two") :associated-window pane))))
             (holds (not (eq :exhausted (catch 'sheets-script-exhausted
                                          (run-frame-top-level frame)))))
             (holds (every (lambda (place other) (every #'= place other))
                           (list (alexandria:lastcar places) '(7 9 77 99))
                           (reverse seen)))
             (holds (= 2 (length seen)))
             (layout-disown frame))))))))

(define-regression robust.null.menus-pass-over-older-reports.moved
  robust.null.menus-pass-over-older-reports ((100 100 80 80) (50 40 80 80)))

(define-regression robust.null.menus-pass-over-older-reports.sized
  robust.null.menus-pass-over-older-reports ((100 100 200 200) (100 100 80 80) (50 40 80 80)))

(define-planted-defect robust.older-reports-move-a-menu
    (:suite :mcclim.properties.robust :function climi::%report-of-older-request-p)
  (lambda (sheet region)
    (and (not (typep sheet 'climi::unmanaged-sheet-mixin))
         (call-original sheet region))))

(define-planted-defect robust.enabled-menu-paints-itself
    (:suite :mcclim.properties.robust
     :method (climi::repaint-after-visibility-change (climi::menu-unmanaged-top-level-sheet-pane)))
  (lambda (sheet)
    (dispatch-repaint sheet (sheet-region sheet))))

;;; Menu bars

(defvar *bar-choices*)

(define-application-frame bar-model-frame () ()
  (:pointer-documentation nil)
  (:panes (out :application :width 300 :height 120 :scroll-bars nil))
  (:layouts (default out)))

(define-bar-model-frame-command com-bar-choose ((path 't))
  (push path *bar-choices*))

(define-bar-model-frame-command com-bar-off ()
  (push :off *bar-choices*))

(defun bar-model-table (items shut &optional path)
  "A command table with ITEMS. SHUT is called with the table of each branch that is not active."
  (make-command-table
   nil :menu (loop for item in items
                   for index from 0
                   for here = (cons index path)
                   collect (ecase (alexandria:ensure-car item)
                             (:leaf `(,(menu-label here) :command (com-bar-choose ,here)))
                             (:off `(,(menu-label here) :command (com-bar-off)))
                             (:label `(,(menu-label here) :divider nil))
                             (:divider '(nil :divider nil))
                             ((:branch :shut)
                              (let ((table (bar-model-table (second item) shut here)))
                                (when (eq (first item) :shut)
                                  (funcall shut table))
                                `(,(menu-label here) :menu ,table)))))))

(defun rack-buttons (rack)
  (remove-if-not (lambda (sheet)
                   (typep sheet '(or climi::menu-button-pane climi::menu-divider-leaf-pane)))
                 (reverse (sheet-children rack))))

(defun armed-buttons (rack)
  "All buttons in RACK and the menus below it that are armed, the outermost first."
  (loop for button in (rack-buttons rack)
        when (climi::gadget-armed-p button)
          collect button
        when (typep button 'climi::menu-button-submenu-pane)
          append (armed-buttons (climi::submenu-pane button))))

(defun open-racks (frame)
  (let ((bar (climi::frame-menu-bar-pane frame)))
    (cons bar (loop for button in (armed-buttons bar)
                    when (typep button 'climi::menu-button-submenu-pane)
                      collect (climi::submenu-pane button)))))

(defun highlighted-leaf (frame)
  (let ((button (alexandria:lastcar (armed-buttons (climi::frame-menu-bar-pane frame)))))
    (and (typep button 'climi::menu-button-leaf-pane) button)))

(defun button-kind (button)
  (cond ((typep button 'climi::menu-divider-leaf-pane) :inert)
        ((not (gadget-active-p button)) :inert)
        ((typep button 'climi::menu-button-leaf-pane) :leaf)
        (t :branch)))

(defun move-to-bar-item (port frame level index)
  "Move the pointer to a button and return it, or NIL if it is covered."
  (let* ((racks (open-racks frame))
         (buttons (rack-buttons (nth (mod level (length racks)) racks)))
         (button (nth (mod index (length buttons)) buttons)))
    (alexandria:when-let ((position (multiple-value-call #'window-position-at port button
                                      (fault-center button))))
      (apply #'sheets-server-move-pointer port position)
      button)))

;;; HIGHLIGHTED is the leaf that must be highlighted, NIL or :UNKNOWN. CLOSED is true if the
;;; menus must be closed, DISABLED if a menu has been disabled while it was open.

(defstruct (bar-model (:copier nil))
  (choices '())
  (highlighted :unknown)
  (closed nil)
  (disabled nil))

(defun tracking-menus-p (port)
  (and (climi::port-grabbed-sheet port) t))

(defun check-bar-model (port frame model)
  (setf (robust-port-calls port) 0)
  (let ((armed (armed-buttons (climi::frame-menu-bar-pane frame)))
        (windows (open-menu-windows port)))
    (holds (equal (bar-model-choices model) *bar-choices*))
    (when (bar-model-closed model)
      (holds (not (tracking-menus-p port)) "the menus are still open"))
    (cond ((tracking-menus-p port)
           (holds (or (bar-model-disabled model) (every #'gadget-active-p armed)))
           (loop for (button next) on armed
                 while next
                 do (holds (eq (sheet-parent next)
                               (and (typep button 'climi::menu-button-submenu-pane)
                                    (climi::submenu-pane button)))
                           "two items of one menu are highlighted"))
           (holds (= (length windows)
                     (count-if (lambda (button)
                                 (typep button 'climi::menu-button-submenu-pane))
                               armed)))
           (mapc #'check-on-screen windows)
           (unless (eq :unknown (bar-model-highlighted model))
             (holds (eq (bar-model-highlighted model) (highlighted-leaf frame)))))
          (t
           (holds (null armed) "an item is highlighted in a closed menu")
           (holds (null windows) "a closed menu leaves a window")))))

(defun gen-bar-step ()
  (generator
   (frequency
    (10 (tuple :hover (gen-integer-in 0 3) (gen-integer-in 0 4)))
    (5 (tuple :click (gen-integer-in 0 3) (gen-integer-in 0 4)))
    (10 (tuple :key (gen-member :left :right :up :down :return :space)))
    (2 (tuple :leave))
    (1 (tuple :disable))
    (1 (tuple (gen-member :escape :beside :error :exit :destroy))))))

(defun button-path (button)
  "The choice that a leaf stands for."
  (nreverse (rest (mapcar (lambda (word) (parse-integer word :junk-allowed t))
                          (uiop:split-string (gadget-label button))))))

(defun perform-bar-step (port frame model step)
  (let ((sheet (frame-top-level-sheet frame))
        (tracking (tracking-menus-p port)))
    (classify (list (first step) (if tracking :open :closed)))
    (setf (bar-model-highlighted model) :unknown
          (bar-model-closed model) nil)
    (flet ((choose (button)
             (push (button-path button) (bar-model-choices model))
             (setf (bar-model-closed model) t)))
      (ecase (first step)
        (:hover
         (alexandria:when-let ((button (move-to-bar-item port frame (second step) (third step))))
           (setf (bar-model-highlighted model) (and (eq :leaf (button-kind button)) button))))
        (:click
         (alexandria:when-let ((button (move-to-bar-item port frame (second step) (third step))))
           (sheets-server-press port +pointer-left-button+)
           (sheets-server-release port +pointer-left-button+)
           (when (eq :leaf (button-kind button))
             (choose button))))
        (:key
         (alexandria:when-let ((leaf (and tracking (member (second step) '(:return :space))
                                          (highlighted-leaf frame))))
           (choose leaf))
         (when tracking
           (robust-send-key port (sheet-mirror sheet) (second step))))
        (:leave
         (sheets-server-move-pointer port 999 999)
         ;; The window with the grab gets the motion outside of all windows.
         (when tracking
           (sheets-send-pointer-event port :motion (sheet-mirror sheet)))
         (setf (bar-model-highlighted model) nil))
        (:escape
         (robust-send-key port (sheet-mirror sheet) :escape)
         (setf (bar-model-closed model) t))
        (:beside
         (alexandria:when-let ((position (uncovered-position port (find-pane-named frame 'out))))
           (apply #'sheets-server-move-pointer port position)
           (sheets-server-press port +pointer-left-button+)
           (sheets-server-release port +pointer-left-button+)
           (setf (bar-model-closed model) t)))
        (:disable
         (alexandria:when-let ((rack (first (last (rest (open-racks frame))))))
           (setf (command-menu-enabled (climi::menu-bar-command-table rack) frame) nil
                 (bar-model-disabled model) t)))
        (:error (queue-in-pane sheet (lambda () (error 'client-failure))))
        (:exit (queue-in-pane sheet (lambda () (frame-exit frame))))
        (:destroy (queue-in-pane sheet (lambda () (destroy-frame frame))))))))

(defproperty robust.null.menu-bars-follow-the-model
    ((items (gen-menu-items 2))
     (left (gen-integer-in 0 690)) (top (gen-integer-in 0 980))
     (steps (list (gen-bar-step) :max-length 10)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "The highlighted item is the one that a release or a key chooses, one path of items is
highlighted and open, all of it on the screen, and every way out leaves no window and no grab."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((*bar-choices* '())
            (shut '())
            (table (bar-model-table items (lambda (table) (push table shut))))
            (frame (make-application-frame 'bar-model-frame
                                           :frame-manager (find-frame-manager :port port)
                                           :menu-bar table :left left :top top))
            (model (make-bar-model)))
       (setf (command-enabled 'com-bar-off frame) nil)
       (dolist (table shut)
         (setf (command-menu-enabled table frame) nil))
       (setf (sheets-port-script port)
             (loop for step in (append '((:click 0 0)) steps '((:escape) (:leave)))
                   collect (let ((step step))
                             (list :paced (lambda ()
                                            (check-bar-model port frame model)
                                            (perform-bar-step port frame model step))))))
       (handler-case (catch 'sheets-script-exhausted
                       (run-frame-top-level frame))
         (client-failure () nil))
       (holds (null (climi::port-grabbed-sheet port)))
       (holds (null (open-menu-windows port)))
       (layout-disown frame)
       (holds (null (sheets-port-live-windows port)))
       (holds (null (sheets-port-faults port)))))))

(define-regression robust.null.menu-bars-follow-the-model.inactive-submenu
  robust.null.menu-bars-follow-the-model ((:branch ((:shut (:leaf))))) 0 0
  ((:hover 1 0) (:leave) (:hover 1 0)))

(define-regression robust.null.menu-bars-follow-the-model.pointer-leaves-the-heading
  robust.null.menu-bars-follow-the-model ((:branch ((:shut (:leaf)))) (:branch (:leaf))) 0 0
  ((:key :left) (:click 1 0)))

(define-regression robust.null.menu-bars-follow-the-model.right-edge
  robust.null.menu-bars-follow-the-model
  (:leaf :leaf :leaf :leaf (:branch (:leaf (:branch (:leaf))))) 690 0
  ((:click 0 4) (:hover 1 1) (:click 2 0)))

(define-regression robust.null.menu-bars-follow-the-model.bottom-edge
  robust.null.menu-bars-follow-the-model
  ((:branch (:leaf :leaf :leaf :leaf :leaf))) 0 960 ((:click 1 3)))

(define-regression robust.null.menu-bars-follow-the-model.divider
  robust.null.menu-bars-follow-the-model ((:branch (:leaf :divider))) 0 0
  ((:hover 1 0) (:hover 1 1) (:key :return)))

(define-regression robust.null.menu-bars-follow-the-model.pointer-away
  robust.null.menu-bars-follow-the-model ((:branch (:leaf))) 0 0 ((:hover 1 0) (:leave)))

(define-regression robust.null.menu-bars-follow-the-model.key-after-inactive-item
  robust.null.menu-bars-follow-the-model ((:branch (:leaf :off :leaf))) 0 0
  ((:click 1 1) (:key :return) (:key :down) (:key :return)))

(define-regression robust.null.menu-bars-follow-the-model.disabled-while-open
  robust.null.menu-bars-follow-the-model ((:branch (:leaf))) 0 0 ((:disable)))

(define-regression robust.null.menu-bars-follow-the-model.disabled-submenu-closes
  robust.null.menu-bars-follow-the-model ((:branch ((:branch (:leaf))))) 0 0
  ((:key :down) (:disable) (:key :return) (:hover 3 0)))

(define-regression robust.null.menu-bars-follow-the-model.destroyed-while-open
  robust.null.menu-bars-follow-the-model ((:branch (:leaf (:branch (:leaf))))) 0 0
  ((:hover 1 1) (:destroy)))

(define-regression robust.null.long-menus-reach-every-item.last-of-many
  robust.null.long-menus-reach-every-item 150 149 nil 500 500)

(define-regression robust.null.long-menus-reach-every-item.last-of-many-below
  robust.null.long-menus-reach-every-item 150 149 t 990 990)

(defproperty robust.null.menu-keys-pass-inactive-items
    ((items (list (gen-member :leaf :off :label :divider) :min-length 1 :max-length 6))
     (start (gen-integer-in 0 5)) (key (gen-member :down :up)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "From any item the arrow keys go to the next active one, and round at the ends."
  (let* ((start (mod start (length items)))
         (after (loop for step from 1 to (length items)
                      for index = (mod (if (eq key :down) (+ start step) (- start step))
                                       (length items))
                      when (eq :leaf (nth index items))
                        return index))
         (checked nil))
    (when (member (nth start items) '(:label :divider))
      (discard))
    (robust-call-with-port
     '(:robust-null)
     (lambda (port)
       (let* ((*bar-choices* '())
              (frame (make-application-frame
                      'bar-model-frame
                      :frame-manager (find-frame-manager :port port)
                      :menu-bar (bar-model-table `((:branch ,items)) (constantly nil)))))
         (setf (command-enabled 'com-bar-off frame) nil)
         (flet ((paced (function)
                  (list :paced (lambda ()
                                 (setf (robust-port-calls port) 0)
                                 (funcall function)))))
           (setf (sheets-port-script port)
                 (list (paced (lambda ()
                                (move-to-bar-item port frame 0 0)
                                (sheets-server-press port +pointer-left-button+)
                                (sheets-server-release port +pointer-left-button+)))
                       (paced (lambda () (move-to-bar-item port frame 1 start)))
                       (paced (lambda ()
                                (robust-send-key port (sheet-mirror (frame-top-level-sheet frame))
                                                 key)))
                       (paced (lambda ()
                                (let ((leaf (highlighted-leaf frame)))
                                  (holds (equal (and after (list after 0))
                                                (and leaf (button-path leaf)))))
                                (setf checked t))))))
         (catch 'sheets-script-exhausted
           (run-frame-top-level frame))
         (holds checked)
         (layout-disown frame))))))

(define-regression robust.null.menu-keys-pass-inactive-items.down
  robust.null.menu-keys-pass-inactive-items (:leaf :off :divider :leaf) 1 :down)

(define-regression robust.null.menu-keys-pass-inactive-items.up
  robust.null.menu-keys-pass-inactive-items (:leaf :off :divider :leaf) 1 :up)

;;; Menus of a menu bar that are higher than the screen

(defun button-shown-p (button)
  "Whether the middle of BUTTON is in the part of its menu that shows."
  (multiple-value-bind (top bottom) (climi::shown-menu-lines (sheet-parent button))
    (multiple-value-bind (y1 y2) (climi::menu-line-edges button)
      (< top (/ (+ y1 y2) 2) bottom))))

(defun button-under-pointer (port rack)
  "The button of RACK that shows where the pointer is, or NIL."
  (let ((pointer (climi::port-pointer port)))
    (find-if (lambda (button)
               (multiple-value-bind (origin-x origin-y)
                   (sheets-window-origin (sheet-mirror button))
                 (region-contains-position-p
                  (transform-region (sheet-native-transformation button) (sheet-region button))
                  (- (sheets-pointer-x pointer) origin-x)
                  (- (sheets-pointer-y pointer) origin-y))))
             (remove-if-not #'button-shown-p (rack-buttons rack)))))

(defun check-menu-arrows (pane)
  "An arrow is there if and only if items are hidden somewhere."
  (when pane
    (let ((hidden (or (climi::menu-items-hidden-p pane :up)
                      (climi::menu-items-hidden-p pane :down))))
      (holds (eq hidden (every #'sheet-enabled-p (climi::menu-scroll-pane-arrows pane)))))))

(defun point-at-sheet (port sheet)
  (let ((position (multiple-value-call #'window-position-at port sheet
                    (bounding-rectangle-center* (sheet-region sheet)))))
    (holds position)
    (apply #'sheets-server-move-pointer port position)))

(defun click-at-pointer (port)
  (sheets-server-press port +pointer-left-button+)
  (sheets-server-release port +pointer-left-button+))

(defun call-with-long-bar-menu (function items top)
  "Call FUNCTION with a port and a frame whose menu bar has ITEMS. It returns the script."
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let ((frame (make-application-frame
                   'bar-model-frame
                   :frame-manager (find-frame-manager :port port)
                   :menu-bar (bar-model-table items (constantly nil)) :left 0 :top top)))
       (setf (sheets-port-script port) (funcall function port frame))
       (catch 'sheets-script-exhausted
         (run-frame-top-level frame))
       (layout-disown frame)
       (holds (null (sheets-port-live-windows port)))))))

(defun paced-step (port function)
  (list :paced (lambda ()
                 (setf (robust-port-calls port) 0)
                 (funcall function))))

(defproperty robust.null.long-bar-menus-reach-every-item
    ((count (gen-integer-in 1 120)) (index (gen-integer-in 0 119)) (below (gen-boolean))
     (top (gen-integer-in 0 900)) (way (gen-member :wheel :arrow :keys)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "A menu of a menu bar is on the screen, however long it is, and each of its items can be
chosen. After the wheel the item under the pointer is highlighted."
  (let* ((*bar-choices* '())
         (index (mod index count))
         (leaves (make-list count :initial-element :leaf))
         (path (if below (list index 0 0) (list index 0)))
         (clicked nil))
    (call-with-long-bar-menu
     (lambda (port frame)
       (labels ((last-rack () (alexandria:lastcar (open-racks frame)))
                (send (key)
                  (robust-send-key port (sheet-mirror (frame-top-level-sheet frame)) key))
                (again ()
                  (push (paced-step port #'reach) (sheets-port-script port)))
                (reach ()
                  (let* ((rack (last-rack))
                         (button (nth index (rack-buttons rack)))
                         (pane (climi::menu-scroll-pane-of rack)))
                    (mapc #'check-on-screen (open-menu-windows port))
                    (holds (every #'whole-window-p (open-menu-windows port)))
                    (check-menu-arrows pane)
                    (cond ((eq way :keys)
                           (cond ((eq button (highlighted-leaf frame))
                                  (holds (button-shown-p button))
                                  (setf clicked t)
                                  (send :return))
                                 (t
                                  (send :down)
                                  (again))))
                          ((button-shown-p button)
                           (setf clicked t)
                           (point-at-sheet port button)
                           (click-at-pointer port))
                          ((eq way :arrow)
                           (point-at-sheet port (second (climi::menu-scroll-pane-arrows pane)))
                           (click-at-pointer port)
                           (again))
                          (t
                           (unless (button-under-pointer port rack)
                             (point-at-sheet port (find-if #'button-shown-p (rack-buttons rack))))
                           (robust-send-scroll port +pointer-wheel-down+)
                           (push (paced-step port
                                             (lambda ()
                                               (holds (eq (button-under-pointer port rack)
                                                          (highlighted-leaf frame)))
                                               (reach)))
                                 (sheets-port-script port)))))))
         (append (list (paced-step port (lambda ()
                                          (move-to-bar-item port frame 0 0)
                                          (click-at-pointer port))))
                 (cond ((not below) '())
                       ((eq way :keys)
                        (list (paced-step port (lambda () (send :down)))
                              (paced-step port (lambda () (send :right)))))
                       (t
                        (list (paced-step port (lambda () (move-to-bar-item port frame 1 0))))))
                 (list (paced-step port #'reach)))))
     (if below `((:branch ((:branch ,leaves)))) `((:branch ,leaves)))
     top)
    (holds clicked)
    (holds (equal (list path) *bar-choices*))))

(defproperty robust.null.bar-menu-follows-its-height
    ((count (gen-integer-in 1 40)) (heights (list (gen-integer-in 80 900) :min-length 1 :max-length 5)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "Whatever heights a menu gets one after the other, its first and last item can be shown, and
nothing scrolls it before it is too high for the first time."
  (let ((*bar-choices* '()) (checked nil))
    (call-with-long-bar-menu
     (lambda (port frame)
       (list (paced-step port (lambda ()
                                (move-to-bar-item port frame 0 0)
                                (click-at-pointer port)))
             (paced-step port (lambda ()
                                (let* ((rack (second (open-racks frame)))
                                       (needed (bounding-rectangle-height rack))
                                       (window (sheet-mirrored-ancestor rack))
                                       (border (- (bounding-rectangle-height window) needed))
                                       (width (bounding-rectangle-width window))
                                       (small nil))
                                  (holds (null (climi::menu-scroll-pane-of rack)))
                                  (dolist (height heights)
                                    (climi::place-menu-window window 0 0 width height)
                                    (when (< height (+ needed border))
                                      (setf small t))
                                    (classify (if small :scrolls :fits))
                                    (let ((pane (climi::menu-scroll-pane-of rack))
                                          (buttons (rack-buttons rack)))
                                      (holds (eq small (and pane t)))
                                      (check-menu-arrows pane)
                                      (dolist (button (list (alexandria:lastcar buttons)
                                                            (first buttons)))
                                        (climi::show-menu-button button)
                                        (holds (button-shown-p button)))))
                                  (setf checked t)
                                  (robust-send-key
                                   port (sheet-mirror (frame-top-level-sheet frame)) :escape))))))
     `((:branch ,(make-list count :initial-element :leaf)))
     0)
    (holds checked)))

(defproperty robust.null.wheel-over-a-closed-menu
    ((count (gen-integer-in 60 120)) (index (gen-integer-in 0 59))
     (turned-before (gen-integer-in 0 3)) (delta (gen-member -1 1)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "The wheel can turn just before a menu that does not fit closes. Its event then comes to an item
that is in no window any more, and nothing happens."
  (let ((*bar-choices* '()) (checked nil) (rack nil) (pane nil))
    (call-with-long-bar-menu
     (lambda (port frame)
       (list (paced-step port (lambda ()
                                (move-to-bar-item port frame 0 0)
                                (click-at-pointer port)))
             (paced-step port (lambda ()
                                (setf rack (second (open-racks frame))
                                      pane (climi::menu-scroll-pane-of rack))
                                (holds pane)
                                (climi::scroll-menu pane :down turned-before)
                                (robust-send-key
                                 port (sheet-mirror (frame-top-level-sheet frame)) :escape)))
             (paced-step port (lambda ()
                                (holds (null (port pane)))
                                (let ((button (nth index (rack-buttons rack)))
                                      (transformation (sheet-transformation rack)))
                                  (handle-event
                                   button (make-instance 'pointer-scroll-event
                                                         :sheet button :pointer (port-pointer port)
                                                         :x 1 :y 1 :delta-x 0 :delta-y delta
                                                         :modifier-state 0))
                                  (holds (eq transformation (sheet-transformation rack))))
                                (setf checked t)))))
     `((:branch ,(make-list count :initial-element :leaf)))
     0)
    (holds checked)
    (holds (null *bar-choices*))))

(define-regression robust.null.wheel-over-a-closed-menu.pin
  robust.null.wheel-over-a-closed-menu 100 0 1 1)

(define-regression robust.null.bar-menu-follows-its-height.lower-and-higher
  robust.null.bar-menu-follows-its-height 20 (900 100 900 100))

(define-planted-defect robust.menus-always-fit
    (:suite :mcclim.properties.robust :function climi::menu-fits-p)
  (constantly t))

(define-regression robust.null.long-bar-menus-reach-every-item.wheel
  robust.null.long-bar-menus-reach-every-item 100 99 nil 0 :wheel)

(define-regression robust.null.long-bar-menus-reach-every-item.arrow
  robust.null.long-bar-menus-reach-every-item 100 99 nil 0 :arrow)

(define-regression robust.null.long-bar-menus-reach-every-item.keys
  robust.null.long-bar-menus-reach-every-item 100 99 nil 0 :keys)

(define-regression robust.null.long-bar-menus-reach-every-item.wheel-below
  robust.null.long-bar-menus-reach-every-item 100 99 t 500 :wheel)

(define-regression robust.null.long-bar-menus-reach-every-item.keys-below
  robust.null.long-bar-menus-reach-every-item 100 99 t 500 :keys)

(defproperty robust.null.open-submenus-follow-their-item
    ((place (gen-integer-in 0 20)) (clicks (gen-integer-in 1 40)) (key (gen-member :up :down)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "A submenu is open only while its item shows, and a key after it closed is not lost in it."
  (let ((*bar-choices* '())
        (checked nil))
    (call-with-long-bar-menu
     (lambda (port frame)
       (labels ((rack () (second (open-racks frame)))
                (branch () (nth place (rack-buttons (rack))))
                (arrow ()
                  (second (climi::menu-scroll-pane-arrows (climi::menu-scroll-pane-of (rack)))))
                (check ()
                  (when (climi::gadget-armed-p (branch))
                    (holds (button-shown-p (branch))))
                  (holds (= (length (open-menu-windows port)) (1- (length (open-racks frame)))))
                  (mapc #'check-on-screen (open-menu-windows port))))
         (append (list (paced-step port (lambda ()
                                          (move-to-bar-item port frame 0 0)
                                          (click-at-pointer port)))
                       (paced-step port (lambda () (move-to-bar-item port frame 1 place)))
                       (paced-step port (lambda ()
                                          (holds (climi::gadget-armed-p (branch)))
                                          (move-to-bar-item port frame 2 0)))
                       (paced-step port (lambda () (point-at-sheet port (arrow)))))
                 (loop repeat clicks
                       collect (paced-step port (lambda () (check) (click-at-pointer port))))
                 (list (paced-step port (lambda ()
                                          (check)
                                          (robust-send-key
                                           port (sheet-mirror (frame-top-level-sheet frame)) key)))
                       (paced-step port (lambda ()
                                          (let ((armed (alexandria:lastcar
                                                        (armed-buttons
                                                         (climi::frame-menu-bar-pane frame)))))
                                            (holds armed)
                                            (when (climi::menu-scroll-pane-of armed)
                                              (holds (button-shown-p armed))))
                                          (setf checked t)
                                          (robust-send-key
                                           port (sheet-mirror (frame-top-level-sheet frame))
                                           :escape)))))))
     `((:branch ,(loop for index below 100
                       collect (if (= index place) '(:branch (:leaf :leaf)) :leaf))))
     0)
    (holds checked)))

(define-regression robust.null.open-submenus-follow-their-item.gone
  robust.null.open-submenus-follow-their-item 0 5 :down)

(define-regression robust.null.open-submenus-follow-their-item.still-there
  robust.null.open-submenus-follow-their-item 20 3 :up)

(define-planted-defect robust.keys-stop-at-the-end-of-a-column
    (:suite :mcclim.properties.robust :function climi::choice-beside)
  (lambda (choice choices direction)
    (let ((next (call-original choice choices direction)))
      (if (and (eq :down direction) (not (member next (member choice choices))))
          choice
          next))))

(define-planted-defect robust.highlight-returns-to-a-resting-pointer
    (:suite :mcclim.properties.robust :function climi::pointer-place)
  (lambda (event)
    (list event)))

(define-planted-defect robust.side-keys-stay-in-their-menu
    (:suite :mcclim.properties.robust :function climi::key-along-chain)
  (lambda (menu gesture)
    (declare (ignore menu gesture))
    nil))

(define-planted-defect robust.side-keys-pass-over-the-columns
    (:suite :mcclim.properties.robust :function climi::choice-beside)
  (lambda (choice choices direction)
    (values (call-original choice choices direction) t)))

(define-planted-defect robust.keys-do-not-scroll-a-menu
    (:suite :mcclim.properties.robust :function climi::scroll-extent*)
  (lambda (pane thing)
    (declare (ignore pane thing))))

(define-planted-defect robust.wheel-leaves-the-highlight
    (:suite :mcclim.properties.robust :function climi::point-at-moved-items)
  (lambda (pane)
    (declare (ignore pane))))

(define-planted-defect robust.keys-leave-the-shown-items
    (:suite :mcclim.properties.robust :function climi::show-menu-button)
  (lambda (button)
    (declare (ignore button))))

(define-planted-defect robust.submenu-stays-without-its-item
    (:suite :mcclim.properties.robust :function climi::follow-open-submenus)
  (lambda (rack)
    (declare (ignore rack))))

(define-planted-defect robust.keys-stop-at-inactive-items
    (:suite :mcclim.properties.robust :function climi::next-menu-button)
  (lambda (button &rest options)
    (and (gadget-active-p button)
         (apply #'call-original button options))))

(define-planted-defect robust.press-anywhere-closes-a-menu
    (:suite :mcclim.properties.robust :function climi::beside-menu-p)
  (lambda (sheet)
    (declare (ignore sheet))
    (and climi::*press-beside-menu* t)))

(define-planted-defect robust.next-menu-covers-the-first
    (:suite :mcclim.properties.robust :function climi::place-beside-open-menu)
  (lambda (width max-left)
    (declare (ignore width max-left))
    (values 0 0)))

(define-planted-defect robust.long-menu-leaves-the-screen
    (:suite :mcclim.properties.robust :function climi::menu-size)
  (lambda (menu frame)
    (declare (ignore frame))
    (with-bounding-rectangle* (:x2 x2 :y2 y2) menu
      (values x2 y2))))

(define-planted-defect robust.submenu-leaves-the-screen
    (:suite :mcclim.properties.robust :function climi::place-submenu)
  (lambda (button window)
    (with-bounding-rectangle* (x1 y1 x2 y2)
        (transform-region (sheet-delta-transformation button nil) (sheet-region button))
      (if (typep (sheet-parent button) 'hrack-pane)
          (move-sheet window x1 y2)
          (move-sheet window x2 y1)))))

(define-planted-defect robust.disabled-menu-stays-open
    (:suite :mcclim.properties.robust :method (climi::disarm-gadget (climi::basic-gadget)))
  (lambda (gadget)
    (when (gadget-active-p gadget)
      (call-original gadget))))
