;;; The class of a frame is defined again while its window is open

(cl:in-package #:clim-properties)

(defparameter *redefined-outputs*
  '((:first :application :width 200 :height 60 :display-time nil :end-of-line-action :allow)
    (:wider :application :width 260 :height 60 :display-time nil :end-of-line-action :allow)
    (:no-width :application :height 60 :display-time nil :end-of-line-action :allow)
    (:bare :application :width 200 :height 60 :display-time nil :end-of-line-action :allow
                        :scroll-bars nil :borders nil)
    (:coloured :application :width 200 :height 60 :display-time nil :end-of-line-action :allow
                            :background +yellow+)
    (:other-option :application :width 200 :height 60 :display-time nil
                                :end-of-line-action :wrap)
    (:one-less :application :width 200 :height 60 :display-time nil)
    (:other-type :interactor :width 200 :height 60)))

(defparameter *redefined-fields*
  '((:first :text-field :value "first")
    (:coloured :text-field :value "first" :background +yellow+)
    (:other-value :text-field :value "second")
    (:no-value :text-field)
    (:form (make-pane 'text-field :value "first"))))

(defvar *redefined-options* '((:menu-bar nil))
  "More options of the definition.")

(defun redefined-form (output field error)
  (let ((panes (append '((talk :interactor :width 200 :height 60))
                       (when output `((out ,@(rest (assoc output *redefined-outputs*)))))
                       (when field `((field ,@(rest (assoc field *redefined-fields*))))))))
    `(define-application-frame redefined-frame ()
       ()
       ,@*redefined-options*
       (:pointer-documentation nil)
       (:reinitialize-frames t)
       (:panes ,@panes
               ,@(ecase error
                   ((nil :layout) '())
                   (:pane '((bad (error "This pane cannot be made"))))
                   (:option '((bad :application :display-after-commands 1)))))
       (:layouts (all (vertically ()
                        ,@(mapcar #'first panes)
                        ,@(when (eq error :layout)
                            '((error "This layout cannot be made")))))
                 (few (vertically () talk))))))

(define-application-frame redefined-frame ()
  ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (talk :interactor :width 200 :height 60)))

(defvar *redefined-script* '()
  "Functions that a running frame calls one after the other as its commands.")

(defmethod read-frame-command ((frame redefined-frame) &key stream)
  (declare (ignore stream))
  (alexandria:if-let ((step (pop *redefined-script*)))
    (progn (funcall step frame) nil)
    (frame-exit frame)))

(defun redefine-frame (output field &optional error)
  (let ((sb-ext:*evaluator-mode* :interpret))
    (handler-bind ((warning #'muffle-warning))
      (eval (redefined-form output field error)))))

(defun redefined-pane (frame name)
  (alexandria:when-let ((pane (alexandria:assoc-value (climi::frame-panes-for-layout frame) name)))
    (climi::find-pane-of-type pane '(or clim-stream-pane text-field))))

(defun redefined-options (name definitions)
  (rest (assoc name definitions)))

(defun redefinition-keeps-p (old new definitions)
  "Whether the pane of the definition OLD fits the definition NEW. Only a new pane takes another
:END-OF-LINE-ACTION."
  (destructuring-bind (&optional old-type &rest old-options) (redefined-options old definitions)
    (destructuring-bind (&optional new-type &rest new-options)
        (redefined-options new definitions)
      (and old new
           (or (eq old new)
               (and (symbolp new-type)
                    (eq old-type new-type)
                    (eq (getf old-options :end-of-line-action)
                        (getf new-options :end-of-line-action))
                    (loop for key in old-options by #'cddr
                          always (or (member key '(:width :scroll-bars :borders))
                                     (not (eq (getf new-options key 'gone) 'gone))))))))))

(defun redefined-value (old new keepsp value)
  "The value of the field after a change of its definition from OLD to NEW."
  (flet ((given (name)
           (destructuring-bind (type &key (value "") &allow-other-keys)
               (redefined-options name *redefined-fields*)
             (if (consp type) "first" value))))
    (if (and keepsp (equal (given old) (given new)))
        value
        (given new))))

(define-generator gen-redefinition () (constantly t)
  (frequency
   (6 (tuple (gen-member nil :first :wider :no-width :bare :coloured :other-option :one-less
                         :other-type)
             (gen-member nil :first :coloured :other-value :no-value :form)
             (gen-member nil)
             (gen-boolean)))
   (2 (tuple (gen-member :first :wider :other-option :other-type)
             (gen-member :first :coloured :other-value)
             (gen-member :pane :option :layout)
             (gen-boolean)))))

(defproperty layout.redefinition.panes-that-fit-are-kept
    ((redefinitions (list (gen-redefinition) :min-length 1 :max-length 5)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "Each redefinition has names of definitions of the two panes, an error in it, and whether the
layout shows only the interactor when it comes. An error in a layout that is not shown comes
when the layout changes to it."
  (redefine-frame :first :first)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((frame (make-application-frame 'redefined-frame
                                           :frame-manager (find-frame-manager :port port)))
            (*application-frame* frame)
            (output :first) (field :first) (count 0))
       (enable-frame frame)
       (unwind-protect
            (loop for (new-output new-field error hiddenp) in redefinitions
                  for old-talk = (redefined-pane frame 'talk)
                  for old-out = (redefined-pane frame 'out)
                  for old-field = (redefined-pane frame 'field)
                  for text = (format nil "typed ~D" (incf count))
                  do (classify (or error :fine))
                     (setf (frame-current-layout frame)
                           (if (and hiddenp (not (eq error :layout))) 'few 'all))
                     (when old-out
                       (format old-out "line ~D~%" count)
                       (force-output old-out))
                     (when old-field
                       (setf (gadget-value old-field) text))
                     (let ((records (and old-out (second (kept-records old-out))))
                           (failedp (handler-case (progn (redefine-frame new-output new-field
                                                                         error)
                                                         (frame-name frame)
                                                         nil)
                                      (error () t))))
                       (holds (eq failedp (and error t)))
                       (setf (frame-current-layout frame) 'all)
                       (holds (eq old-talk (redefined-pane frame 'talk)))
                       (if failedp
                           (progn
                             (holds (eq old-out (redefined-pane frame 'out)))
                             (holds (eq old-field (redefined-pane frame 'field)))
                             (when old-field
                               (holds (equal text (gadget-value old-field)))))
                           (let ((out (redefined-pane frame 'out))
                                 (keeps-out-p (redefinition-keeps-p output new-output
                                                                    *redefined-outputs*))
                                 (keeps-field-p (redefinition-keeps-p field new-field
                                                                      *redefined-fields*)))
                             (holds (eq (and new-output t) (and out t)))
                             (dolist (pane (remove nil (list out (redefined-pane frame 'field))))
                               (holds (eq (pane-background pane)
                                          (medium-background (climi::%sheet-medium pane)))))
                             (when new-output
                               (holds (eq keeps-out-p (eq old-out out)))
                               (holds (equalp (and keeps-out-p records)
                                              (second (kept-records out)))))
                             (when new-field
                               (holds (eq keeps-field-p
                                          (eq old-field (redefined-pane frame 'field))))
                               (holds (equal (redefined-value field new-field keeps-field-p text)
                                             (gadget-value (redefined-pane frame 'field)))))
                             (setf output new-output
                                   field new-field)))
                       (when (and failedp old-out)
                         (holds (equalp records (second (kept-records old-out)))))
                       (let ((window (sheet-mirror (frame-top-level-sheet frame))))
                         (robust-check-differences window (robust-repaint-differences window)))))
         (layout-disown frame))))))

(defun redefine-from-another-process (output field error)
  "Return NIL, or the report of an error in the process that evaluates the definition."
  (let ((ports climi::*all-ports*))
    (sb-thread:join-thread
     (sb-thread:make-thread
      (lambda ()
        (let ((climi::*all-ports* ports))
          (handler-case (progn (redefine-frame output field error) nil)
            (error (condition) (princ-to-string condition))))))
     :timeout 60 :default "It waits")))

(defun redefined-handle-events (frame)
  (loop for event = (event-read-no-hang (frame-top-level-sheet frame))
        while event do (handle-event (event-sheet event) event)))

(defproperty layout.redefinition.running-frame-goes-on
    ((redefinitions (list (tuple (gen-member :first :wider :coloured :other-option :one-less)
                                 (gen-member :first :coloured :other-value)
                                 (gen-member nil nil :pane :layout))
                          :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "Another process evaluates the definition. The frame changes its panes in its own process,
after an error it can be left to the command level, and it runs the commands that follow."
  (redefine-frame :first :first)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((frame (make-application-frame 'redefined-frame
                                           :frame-manager (find-frame-manager :port port)))
            (process (clim-sys:current-process))
            (output :first) (finished 0) (errors 0)
            (*redefined-script*
              (loop for (new-output new-field error) in redefinitions
                    collect (let ((new-output new-output) (new-field new-field) (error error)
                                  (old-out nil))
                              (lambda (frame)
                                (setf old-out (redefined-pane frame 'out))
                                (format old-out "a line~%")
                                (force-output old-out)
                                (holds (null (redefine-from-another-process new-output new-field
                                                                            error)))
                                (push (lambda (frame)
                                        (let ((keepsp (redefinition-keeps-p
                                                       output new-output *redefined-outputs*))
                                              (out (redefined-pane frame 'out)))
                                          (holds (eq (and (or error keepsp) t) (eq old-out out)))
                                          (holds (sheet-grafted-p out))
                                          (unless error
                                            (setf output new-output))
                                          (incf finished)))
                                      *redefined-script*)
                                (redefined-handle-events frame))))))
       (handler-bind ((error (lambda (condition)
                               (when (search "cannot be made" (princ-to-string condition))
                                 (holds (eq process (clim-sys:current-process)))
                                 (incf errors)
                                 (abort condition)))))
         (run-frame-top-level frame))
       (holds (= finished (length redefinitions)))
       (holds (= errors (count-if #'third redefinitions)))
       (layout-disown frame)))))

(define-regression layout.redefinition.running-frame-goes-on.pin-1
  layout.redefinition.running-frame-goes-on
  ((:coloured :other-value nil) (:other-option :coloured :layout) (:one-less :first nil)))

(define-regression layout.redefinition.panes-that-fit-are-kept.wrappers-gone
  layout.redefinition.panes-that-fit-are-kept ((:bare nil nil nil) (:first nil nil nil)))

(define-regression layout.redefinition.panes-that-fit-are-kept.same
  layout.redefinition.panes-that-fit-are-kept ((:first :first nil nil)))

(define-regression layout.redefinition.panes-that-fit-are-kept.changed
  layout.redefinition.panes-that-fit-are-kept
  ((:wider :coloured nil nil) (:bare :other-value nil t) (:coloured nil nil nil)))

(define-regression layout.redefinition.panes-that-fit-are-kept.option-gone
  layout.redefinition.panes-that-fit-are-kept ((:one-less :no-value nil nil)))

(define-regression layout.redefinition.panes-that-fit-are-kept.option-only-for-a-new-pane
  layout.redefinition.panes-that-fit-are-kept ((:other-option :first nil nil)))

(define-regression layout.redefinition.panes-that-fit-are-kept.other-type
  layout.redefinition.panes-that-fit-are-kept ((:other-type :form nil nil) (nil nil nil nil)))

(define-regression layout.redefinition.panes-that-fit-are-kept.error-in-a-pane
  layout.redefinition.panes-that-fit-are-kept
  ((:wider :other-value :pane nil) (:wider :other-value :option t)))

(define-regression layout.redefinition.panes-that-fit-are-kept.error-in-the-layout
  layout.redefinition.panes-that-fit-are-kept
  ((:wider :other-value :layout nil) (:wider :coloured nil nil)))

(defproperty layout.redefinition.options-follow-the-definition
    ((menu-bar (gen-member nil t)) (name (gen-member "One" "Other"))
     (error (gen-member nil :pane :option :layout)))
    (:suite :mcclim.properties.layout :cost :heavy)
  "The frame takes the menu bar, the title and the layout of a new definition, and after an
error in that it has its own ones."
  (redefine-frame :first :first)
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let ((frame (make-application-frame 'redefined-frame :pretty-name "First"
                                          :frame-manager (find-frame-manager :port port))))
       (flet ((options ()
                (list (and (slot-value frame 'climi::menu-bar) t)
                      (frame-pretty-name frame)
                      (frame-current-layout frame))))
         (enable-frame frame)
         (unwind-protect
              (progn
                (let ((*application-frame* frame))
                  (setf (frame-current-layout frame) 'few))
                (let ((failedp (handler-case
                                   (let ((*redefined-options* `((:menu-bar ,menu-bar)
                                                                (:pretty-name ,name)
                                                                (:current-layout all))))
                                     (redefine-frame :first :first error)
                                     nil)
                                 (error () t))))
                  (holds (eq failedp (and error t)))
                  (holds (equal (if failedp '(nil "First" few) (list menu-bar name 'all))
                                (options)))
                  (holds (sheet-grafted-p (redefined-pane frame 'talk)))
                  (holds (eq (not failedp)
                             (sheet-grafted-p (redefined-pane frame 'out))))))
           (layout-disown frame)))))))

(define-regression layout.redefinition.options-follow-the-definition.error-in-the-layout
  layout.redefinition.options-follow-the-definition t "One" :layout)

(define-regression layout.redefinition.options-follow-the-definition.error-in-a-pane
  layout.redefinition.options-follow-the-definition t "Other" :pane)

(define-regression layout.redefinition.options-follow-the-definition.no-error
  layout.redefinition.options-follow-the-definition t "One" nil)

(define-planted-defect layout.redefinition-makes-new-panes
    (:suite :mcclim.properties.layout :function climi::plan-named-pane)
  (lambda (new old pane)
    (declare (ignore old pane))
    (values (climi::make-named-pane new) nil)))

(define-planted-defect layout.redefinition-gives-all-options-again
    (:suite :mcclim.properties.layout :function climi::changed-pane-options)
  (lambda (old new)
    (values (loop for (key nil value) in (climi::pane-definition-options new)
                  when (member key '(:value :background))
                    collect key and collect (funcall value))
            (nth-value 1 (call-original old new)))))

(define-planted-defect layout.redefinition-keeps-options-that-are-gone
    (:suite :mcclim.properties.layout :function climi::changed-pane-options)
  (lambda (old new)
    (values (call-original old new)
            (and (climi::pane-definition-type new)
                 (eq (climi::pane-definition-type old) (climi::pane-definition-type new))))))

(define-planted-defect layout.redefinition-runs-while-the-frame-is-converted
    (:suite :mcclim.properties.layout :function climi::note-redefined-frame)
  (lambda (function)
    (funcall function)))

(define-planted-defect layout.redefinition-gives-options-too-early
    (:suite :mcclim.properties.layout :function climi::lay-out-again)
  (lambda (frame &optional functions)
    (mapc #'funcall functions)
    (call-original frame '())))

(define-planted-defect layout.redefinition-keeps-options-after-an-error
    (:suite :mcclim.properties.layout :function climi::frame-options-keeper)
  (lambda (frame initargs)
    (declare (ignore frame initargs))
    (constantly nil)))
