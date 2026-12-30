;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2003 by Tim Moore <moore@bricoworks.com>
;;;  (c) Copyright 2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) Copyright 2021 by Daniel Kochmański <daniel.turtlewareeu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; notify-user
;;;
;;; See http://openmap.bbn.com/hypermail/clim/0028.html for example usage.
;;;
;;; TODO:
;;;   - Reimplement using accepting-values, if accepting-values is ever
;;;     improved to produce comparable dialogs.
;;;   - Should the user really be able to close the window from the WM?
;;;
(in-package #:clim-internals)

(defmethod notify-user (frame message &rest args)
  (apply-with-keywords 'frame-manager-notify-user
                       (list (if frame (frame-manager frame) (find-frame-manager)) message)
                       (list* :frame frame args)))

(define-application-frame generic-notify-user-frame ()
  ((message-string :initarg :message-string)
   (exit-boxes :initarg :exit-boxes)
   (associated-window :initarg :associated-window :initform nil)
   (title :initarg :title)
   (style :initarg :style)
   (message-text-style :initarg :message-text-style)
   (notice-pane :initform nil)
   (return-value :initform :abort))
  (:pane (generate-notify-user-dialog *application-frame*))
  (:top-level (simple-event-loop)))

(defclass notice-pane (vrack-pane) ()
  (:documentation "The contents of a notice. It has the keyboard while the notice is open."))

(defmethod frame-query-io ((frame generic-notify-user-frame))
  (slot-value frame 'notice-pane))

(defmethod handle-event ((pane notice-pane) (event key-press-event))
  (let* ((frame (pane-frame pane))
         (action (dialog-exit-box-for-gesture event (slot-value frame 'exit-boxes))))
    (if action
        (choose-exit-box frame action)
        (call-next-method))))

(defun choose-exit-box (frame action)
  ;; This is fboundp business is weird, and only implied by a random message on
  ;; the old CLIM list. Does the user function take arguments?
  (when (or (functionp action) (and (symbolp action) (fboundp action)))
    (funcall action))
  (setf (slot-value frame 'return-value) action)
  (frame-exit frame))

(defun generate-notify-user-dialog (frame)
  (with-slots (message-string exit-boxes message-text-style notice-pane) frame
    (setf notice-pane
          (make-pane 'notice-pane
                     :contents
                     (list (spacing (:thickness 6)
                             (make-pane 'label-pane :label (or message-string "I'm speechless.")
                                                    :text-style message-text-style))
                           (spacing (:thickness 4)
                             (make-pane 'hbox-pane
                                        :contents (cons '+fill+ (generate-exit-box-buttons
                                                                 frame exit-boxes)))))))))

(defun generate-exit-box-buttons (frame specs)
  (mapcar
   (lambda (spec)
     (destructuring-bind (action string &rest args) spec
       (spacing (:thickness 2)
         (apply #'make-pane
                'push-button
                :label string
                :text-style (make-text-style :sans-serif :roman :small) ; XXX
                :activate-callback
                (lambda (gadget)
                  (declare (ignore gadget))
                  (choose-exit-box frame action))
                args))))
   specs))

(defun notice-exit-boxes (frame-manager frame exit-boxes)
  "EXIT-BOXES as lists of a name, a label and arguments for the button. As in ACCEPTING-VALUES a
box may be only a name, and NIL is none. There is no help to a notice, so that :HELP is none."
  (loop with labels = (frame-manager-exit-box-labels frame-manager frame
                                                     (frame-manager-dialog-view frame-manager))
        for (name label . arguments) in (mapcar #'ensure-list exit-boxes)
        unless (member name '(nil :help))
          collect (list* name
                         (or label
                             (second (assoc name labels))
                             (string-capitalize (princ-to-string name)))
                         arguments)))

(defmethod frame-owner-window ((frame generic-notify-user-frame))
  "The window that holds the associated window, if that is on the display of FRAME. The screen as
associated window is no owner."
  (let* ((associated (slot-value frame 'associated-window))
         (window (and (sheetp associated) (get-top-level-sheet associated))))
    (cond ((and window (sheet-grafted-p window)
                (eq (port window) (port (frame-manager frame))))
           window)
          ((not (graftp associated))
           (call-next-method)))))

(defun place-notice (frame)
  "Put the window of the notice FRAME over the middle of its owner, or of the screen."
  (let ((owner (frame-owner-window frame)))
    (center-dialog-window frame (if (and owner (window-beside-dialog-p owner frame))
                                    owner
                                    (graft (frame-top-level-sheet frame))))))

(defmethod open-frame :before ((frame generic-notify-user-frame))
  (place-notice frame))

(defmethod frame-manager-notify-user
    (frame-manager message-string &key frame associated-window
                   (title "")
                   documentation
                   (exit-boxes '((:exit "OK")))
                   ; The 'name' arg is in the spec but absent from the Lispworks
                   ; manual, and I can't imagine what it would do differently
                   ; than 'title'.
                   name
                   style
                   (text-style (make-text-style :sans-serif :roman :small)))
  (declare (ignore documentation))
  (let ((frame (make-application-frame 'generic-notify-user-frame
                                       :calling-frame frame
                                       :pretty-name title
                                       :message-string message-string
                                       :frame-manager frame-manager
                                       :exit-boxes (notice-exit-boxes frame-manager frame
                                                                      exit-boxes)
                                       :associated-window associated-window
                                       :title (or name title)
                                       :style style
                                       :message-text-style text-style)))
    (run-own-frame frame)
    (slot-value frame 'return-value)))

(defmethod frame-manager-select-file
    ((fm standard-frame-manager)
     &key (default nil defaultp) frame
       (associated-window (and frame (frame-top-level-sheet frame)))
       (title "Select a file") documentation
       (exit-boxes '(:exit :abort)) name
     &allow-other-keys)
  (declare (ignore documentation name))
  (let ((stream associated-window)
        (default-arguments (if defaultp
                               (list :default default)
                               (list :provide-default t))))
    (accepting-values (stream :own-window t :frame-manager fm
                              :label title
                              :exit-boxes (mapcar #'ensure-list (remove :help exit-boxes)))
      (nth-value 0 (apply #'accept 'pathname :stream stream :prompt "Pathname"
                          default-arguments)))))
