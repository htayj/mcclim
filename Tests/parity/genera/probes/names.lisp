(take-results)

(probe "name.presentation-typep-method"
  (list (presentation-typep-method (type-key 'integer) '(1 5) 3 '(integer 1 5))
        (presentation-typep-method (type-key 'integer) '(1 5) 9 '(integer 1 5))
        (presentation-typep-method (type-key 'integer) '(1 5) 9 'integer)
        (presentation-typep-method (type-key 'integer) nil 9 '(integer 1 5))
        (presentation-typep-method (type-key 'integer) nil "a" 'integer)))
(probe "name.presentation-type-specifier-p-method"
  (truth (presentation-type-specifier-p-method (type-key 'integer) '(1 5) nil '(integer 1 5))))
(probe "name.presentation-subtypep-method.inside"
  (multiple-value-list
   (presentation-subtypep-method (type-key 'integer) '(integer 1 5) '(integer 0 9))))
(probe "name.presentation-subtypep-method.outside"
  (multiple-value-list
   (presentation-subtypep-method (type-key 'integer) '(integer 1 5) '(integer 2 9))))
(probe "name.describe-presentation-type-method.parameters"
  (with-output-to-string (stream)
    (describe-presentation-type-method (type-key 'integer) '(1 5) nil 'integer stream 1)))
(probe "name.describe-presentation-type-method.sequence"
  (with-output-to-string (stream)
    (describe-presentation-type-method (type-key 'sequence) '(integer) nil '(sequence integer)
                                       stream nil)))
(probe "name.present-method"
  (with-output-to-string (stream)
    (present-method (type-key 'integer) nil nil 10 'integer stream +textual-view+)))
(probe "name.present-method.options"
  (with-output-to-string (stream)
    (present-method (type-key 'integer) nil '(:base 2) 10 'integer stream +textual-view+)))
(probe "name.present-method.options-of-type"
  (with-output-to-string (stream)
    (present-method (type-key 'integer) nil nil 10 '((integer) :base 2) stream
                    +textual-view+)))
(probe "name.accept-method"
  (with-input-from-string (stream "42 ")
    (multiple-value-list
     (accept-method (type-key 'integer) nil nil 'integer stream +textual-view+))))
(probe "name.map-over-presentation-type-supertypes-method"
  (let ((names '()))
    (map-over-presentation-type-supertypes-method
     (type-key 'integer) '(1 5) nil '(integer 1 5)
     #'(lambda (name type) (declare (ignore type)) (push name names)))
    (subseq (reverse names) 0 4)))

(define-presentation-type name-base (&optional (count 1)) :inherit-from t
  :options ((tag :none)))
(define-presentation-type name-derived (&optional (count 5))
  :inherit-from `((name-base ,count) :tag :derived))
(define-presentation-method present (object (type name-base) stream (view t) &key)
  (format stream "~A ~A ~A" object count tag))
(probe "name.defining.exact"
  (with-output-to-string (stream)
    (present-method (type-key 'name-base) '(7) '(:tag :x) 'a 'name-base stream
                    +textual-view+)))
(probe "name.defining.inherited"
  (present-to-string 'a '(name-derived 3)))
(define-presentation-method present (object (type name-derived) stream (view t) &key)
  (format stream "derived ~A ~A" object count))
(probe "name.defining.redefined"
  (list (present-to-string 'a '(name-derived 3))
        (with-output-to-string (stream)
          (present-method (type-key 'name-derived) '(4) nil 'a 'name-derived stream
                          +textual-view+))))
(defmethod present-method :before
    ((type-key t) parameters options (object (eql 'marked)) type stream (view t) &key)
  (declare (ignore options type))
  (format stream "[~A]" parameters))
(probe "name.defining.defmethod"
  (present-to-string 'marked '(name-derived 3)))

(probe "name.catch-abort-gestures.values"
  (multiple-value-list (catch-abort-gestures ("Leave ~A" 1) (values 2 3))))
(probe "name.catch-abort-gestures.abort"
  (multiple-value-list
   (catch-abort-gestures ("Leave ~A" 1) (signal 'abort-gesture :event 1) 5)))
(probe "name.catch-abort-gestures.restart"
  (catch-abort-gestures ("Leave ~A" 1)
    (let ((restart (find-restart 'abort)))
      (list (restart-name restart) (princ-to-string restart)))))
(probe "name.asynchronous-abort-gestures" *asynchronous-abort-gestures*)

(define-command-table name-table)
(define-command-table name-submenu)
(define-frame-command name-table (com-name-one :name t) ((number 'integer)) (list number))
(probe "name.define-frame-command"
  (list (com-name-one 4)
        (truth (command-accessible-in-command-table-p 'com-name-one 'name-table))
        (command-line-name-for-command 'com-name-one 'name-table)))
(probe "name.command-menu-enabled"
  (let ((frame (parity-application-frame)))
    (list (truth (command-menu-enabled 'name-table frame))
          (setf (command-menu-enabled 'name-table frame) nil)
          (truth (command-menu-enabled 'name-table frame))
          (truth (command-menu-enabled (find-command-table 'name-table) frame))
          (truth (command-menu-enabled 'name-submenu frame))
          (setf (command-menu-enabled 'name-table frame) 7)
          (truth (command-menu-enabled 'name-table frame)))))

(defun name-gadget (type &rest options)
  (let ((frame (parity-application-frame)))
    (with-look-and-feel-realization ((frame-manager frame) frame)
      (apply #'make-pane type options))))

(probe "name.gadget-indicator-type"
  (list (gadget-indicator-type (name-gadget 'toggle-button :label "x" :indicator-type :one-of))
        (gadget-indicator-type (name-gadget 'toggle-button :label "x" :indicator-type :some-of))
        (gadget-indicator-type (make-instance 'menu-button))))
(probe "name.gadget-indicator-type.default"
  (gadget-indicator-type (name-gadget 'toggle-button :label "x")))
(probe "name.slider-decimal-places"
  (list (slider-decimal-places (name-gadget 'slider))
        (slider-decimal-places (name-gadget 'slider :decimal-places 2))
        (slider-decimal-places (make-instance 'slider-view :decimal-places 3))
        (slider-decimal-places +slider-view+)))
(probe "name.list-pane-mode"
  (let ((pane (name-gadget 'list-pane :items '(1 2) :mode :some-of :value '(1 2))))
    (list (list-pane-mode (name-gadget 'list-pane :items '(1 2)))
          (list-pane-mode pane)
          (setf (list-pane-mode pane) :one-of)
          (list-pane-mode pane)
          (gadget-value pane))))
(probe "name.set-gadget-items"
  (let ((pane (name-gadget 'list-pane :items '(1 2 3) :value 2)))
    (list (set-gadget-items pane)
          (setf (set-gadget-items pane) '(4 5))
          (set-gadget-items pane)
          (gadget-value pane))))
(probe "name.set-gadget-keys"
  (let ((pane (name-gadget 'list-pane :items '(1 2 3) :value 2)))
    (setf (set-gadget-name-key pane) #'list
          (set-gadget-value-key pane) #'list
          (set-gadget-test pane) #'equal)
    (list (funcall (set-gadget-name-key pane) 1)
          (funcall (set-gadget-value-key pane) 1)
          (truth (funcall (set-gadget-test pane) "a" "a")))))
(probe "name.scroll-bar-current"
  (let ((pane (name-gadget 'scroll-bar :min-value 0 :max-value 10)))
    (list (setf (scroll-bar-current-value pane) 1/2)
          (scroll-bar-current-value pane)
          (setf (scroll-bar-current-size pane) 1/4)
          (scroll-bar-current-size pane))))
(probe "name.menu-bar"
  (let ((pane (make-instance 'menu-bar :command-table 'name-table
                                       :text-style (make-text-style :fix :bold :large))))
    (list (menu-bar-command-table pane)
          (truth (eq (menu-bar-text-style pane) (make-text-style :fix :bold :large)))
          (truth (typep pane 'pane))
          (setf (menu-bar-command-table pane) 'name-submenu)
          (menu-bar-command-table pane)
          (menu-bar-text-style (make-instance 'menu-bar)))))

(probe "name.frame-manager-default-exit-boxes"
  (sort (mapcar #'first (frame-manager-default-exit-boxes
                         (frame-manager (parity-application-frame))))
        #'string<))
(probe "name.frame-manager-display-help"
  (call-with-parity-stream
   #'(lambda (stream)
       (frame-manager-display-help
        (frame-manager (parity-application-frame)) (parity-application-frame) stream
        #'(lambda (given) (list (truth (eq given stream)) 5))))))
(probe "name.notifications"
  (let ((frame (parity-application-frame)))
    (list (note-frame-layout-changed (frame-manager frame) frame)
          (note-viewport-position-changed frame (parity-window) 0 0))))
(defun name-view (type view &rest options)
  (class-name (class-of (apply #'decode-indirect-view type view
                               (frame-manager (parity-application-frame)) options))))
(probe "name.decode-indirect-view"
  (list (name-view 'boolean +gadget-dialog-view+)
        (name-view 'boolean +gadget-dialog-view+ :read-only t)
        (name-view 'string +gadget-dialog-view+)
        (name-view 'string +gadget-dialog-view+ :read-only t)
        (name-view 'integer +gadget-dialog-view+)
        (name-view 'boolean +textual-dialog-view+)
        (name-view 'boolean +list-pane-view+)))
(probe "name.decode-indirect-view.choices"
  (list (name-view '(subset-completion (a b)) +gadget-dialog-view+)
        (name-view '(completion (a b)) +gadget-dialog-view+)
        (name-view '(real 1 5) +gadget-dialog-view+)))

(probe "name.size-frame-from-contents"
  (call-with-parity-window
   #'(lambda (window)
       (window-clear window)
       (draw-rectangle* window 20 30 120 80)
       (let ((sizes '()))
         (flet ((setter (stream width height)
                  (push (list (truth (eq stream window)) width height) sizes)))
           (size-frame-from-contents window :size-setter #'setter)
           (size-frame-from-contents window :width 50 :height 60 :size-setter #'setter)
           (size-frame-from-contents window :right-margin 0 :bottom-margin 3
                                            :size-setter #'setter))
         (reverse sizes)))))
(probe "name.with-aligned-prompts"
  (call-with-parity-stream
   #'(lambda (stream)
       (multiple-value-list
        (with-aligned-prompts (stream :align-prompts :right) (values 2 3))))))
(probe "name.input-editor-buffer"
  (call-with-parity-window
   #'(lambda (window)
       (window-clear window)
       (block editing
         (with-input-editing (window :initial-contents "xy")
           (return-from editing (coerce (input-editor-buffer window) 'list)))))))
(probe "name.presentation-event"
  (let ((event (make-instance 'presentation-event :value '(a) :sheet (parity-window)
                                                  :frame (parity-application-frame))))
    (list (truth (typep event 'event)) (truth (eq (event-sheet event) (parity-window))))))

(take-results)
