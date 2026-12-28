(in-package "CLIM-CLX")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; CLX implementation of clipboard management
;;;
;;; The clipboard managament on X11 is as follows:
;;;
;;; Publication:
;;;   xlib:set-selection-owner - notify x11 that we own the selection
;;;   <- :SELECTION-REQUEST - someone asks us for the selection
;;;   <- :SELECTION-CLEAR   - someone overwrites our selection
;;;
;;; Requests:
;;;   xlib:convert-selection :targets   - ask peer about available types
;;;   xlib:convert-selection final-type - ask peer to transmit data
;;;   <- :SELECTION-NOTIFY - peer answers
;;;   xlib:get-property - get whatever peer sent us
;;;
;;; Protocol description: https://tronche.com/gui/x/icccm/sec-2.html
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defmacro define-selection-method (name (port box (action action-type))
                                   &body body)
  (let ((%name (climi::symbol-concat '%clx- name)))
    `(progn
       (defun ,%name (,port ,box ,action)
         (block ,name ,@body))
       ,@(loop for box-name in '(:primary :secondary :clipboard)
               collect `(defmethod ,name ((,port clx-basic-port)
                                          (,box (eql ,box-name))
                                          (,action ,action-type))
                          (,%name ,port ,box ,action))))))

(defclass selection-token ()
  ((timestamp :initarg :timestamp :accessor %selection-token-timestamp)
   (remaining :initarg :remaining :accessor %selection-token-remaining)
   (property  :initarg :property  :accessor %selection-token-property)
   (window    :initarg :window    :reader   %selection-token-window))
  (:default-initargs :timestamp nil :remaining nil :property nil))

(defun make-selection-token (timestamp window)
  (make-instance 'selection-token
                 :timestamp timestamp
                 :window window
                 :property (string (gensym "CLX"))))

(defmacro selection-token-timestamp (action)
  `(%selection-token-timestamp (sel:selection-token ,action)))

(defmacro selection-token-remaining (action)
  `(%selection-token-remaining (sel:selection-token ,action)))

(defun selection-token-property (action)
  (%selection-token-property (sel:selection-token action)))

(defun selection-token-window (action)
  (%selection-token-window (sel:selection-token action)))


;;; Formats

;;; While we process wire formats as keywords (clx quirk), other clients seem to
;;; be inconsistent about the character case, so internally we compare strings
;;; with EQUALP. See PORT-MATERIALIZE-SELECTION.

(defvar *utf8-string-formats* '(:|UTF8_STRING| :|text/plain;charset=utf-8|))
(defvar *base-string-formats* '(:|STRING| :|text/plain|))

(defmethod sel:port-selection-format-equal-p ((port clx-basic-port)
                                              (box symbol)
                                              sheet format-1 format-2)
  (climi::equals (string format-1) (string format-2)))

(defmethod sel:port-list-selection-wire-formats ((port clx-basic-port) (box symbol)
                                                 sheet lisp-format)
  (declare (ignore sheet))
  (unless (member box '(:primary :secondary :clipboard))
    (return-from sel:port-list-selection-wire-formats
      (call-next-method)))
  (case lisp-format
    ;; Encodings :UTF-8 and :ISO-8859-1.
    (string (append *utf8-string-formats* *base-string-formats*))
    (otherwise nil)))

(defmethod sel:port-list-selection-lisp-formats ((port clx-basic-port) (box symbol)
                                                 sheet wire-format)
  (declare (ignore sheet))
  (unless (member box '(:primary :secondary :clipboard))
    (return-from sel:port-list-selection-lisp-formats
      (call-next-method)))
  (if (or (member wire-format *utf8-string-formats*)
          (member wire-format *base-string-formats*))
      (list 'string)
      '()))

(defun selection-text (object)
  (if (stringp object) object (princ-to-string object)))

(defun latin-1-text-p (text)
  (every (lambda (character) (< (char-code character) 256)) text))

(defmethod sel:port-materialize-selection ((port clx-basic-port) (box symbol)
                                           sheet lisp-object lisp-format wire-format)
  (unless (member box '(:primary :secondary :clipboard))
    (return-from sel:port-materialize-selection
      (call-next-method)))
  (unless (eql lisp-format 'string)
    (return-from sel:port-materialize-selection
      (values nil nil)))
  (setf lisp-object (selection-text lisp-object))
  (flet ((cmp (format-1 format-2)
           (sel:port-selection-format-equal-p port box sheet format-1 format-2)))
    (cond
      ((member wire-format *utf8-string-formats* :test #'cmp)
       (if-let ((value (babel:string-to-octets lisp-object :errorp nil :encoding :utf-8)))
         (values value wire-format)
         (values nil nil)))
      ((and (member wire-format *base-string-formats* :test #'cmp)
            (latin-1-text-p lisp-object))
       (values (babel:string-to-octets lisp-object :encoding :iso-8859-1) wire-format))
      (t
       (values nil nil)))))

(defmethod sel:port-internalize-selection ((port clx-basic-port) (box symbol)
                                           sheet wire-object wire-format lisp-format)
  (unless (member box '(:primary :secondary :clipboard))
    (return-from sel:port-internalize-selection
      (call-next-method)))
  ;; Extra-sophisticated coercion technique(!).
  (unless (eql lisp-format 'string)
    (return-from sel:port-internalize-selection
      (values nil nil)))
  (setf wire-object (coerce wire-object '(vector (unsigned-byte 8))))
  (flet ((cmp (format-1 format-2)
           (sel:port-selection-format-equal-p port box sheet format-1 format-2)))
    (cond
      ((member wire-format *utf8-string-formats* :test #'cmp)
       (if-let ((value (babel:octets-to-string wire-object :errorp nil :encoding :utf-8)))
         (values value lisp-format)
         (values nil nil)))
      ((member wire-format *base-string-formats* :test #'cmp)
       (if-let ((value (babel:octets-to-string wire-object :errorp nil :encoding :iso-8859-1)))
         (values value lisp-format)
         (values nil nil)))
      (t
       (values nil nil)))))


;;; Publishing and serving requests.

(define-selection-method sel:port-publish-selection
    (port box (action sel:selection-publish))
  (let* ((sheet (sel:selection-sheet action))
         (mirror (sheet-mirror sheet))
         (window (window mirror))
         (display (xlib:window-display window))
         (timestamp (clx-port-timestamp port))
         (clear-event nil)
         (abort-event nil))
    (sel:with-box-locked (port box)
      (when-let ((old-action (sel:stored-object port box)))
        (let ((old-sheet (sel:selection-sheet old-action)))
          (setf clear-event (make-instance 'sel:selection-clear-event
                                           :sheet old-sheet
                                           :action old-action)
                (sel:selection-event old-action) clear-event
                (sel:selection-state old-action) :terminated)))
      (setf (sel:stored-object port box) action)
      (setf (sel:selection-box action) box)
      (setf (sel:selection-state action) :published)
      (setf (sel:selection-token action) (make-selection-token timestamp window))
      (xlib:set-selection-owner display box window timestamp)
      (unless (eq (xlib:selection-owner display box) window)
        (setf abort-event (make-instance 'sel:selection-abort-event
                                         :sheet sheet
                                         :action action
                                         :failure :denied)
              (sel:stored-object port box) nil
              (sel:selection-event action) abort-event
              (sel:selection-state action) :terminated)))
    (when clear-event
      (distribute-event port clear-event))
    (when abort-event
      (distribute-event port abort-event))))

(defun selection-targets (port box item)
  (let* ((formats (sel:selection-formats item))
         (targets (sel:compute-published-wire-formats port box (sel:selection-sheet item) formats)))
    (if (and (member 'string formats)
             (not (latin-1-text-p (selection-text (sel:selection-value item)))))
        (remove-if (lambda (target) (member target *base-string-formats*)) targets)
        targets)))

(defun process-selection-request (port window sheet target property
                                  requestor box time)
  (declare (ignorable sheet))
  (let ((item (sel:stored-object port box)))
    ;; Compatibility with obsolete peers. -- jd 2019-06-04
    (when (member property '(nil :none))
      (setf property target))
    (when (null item)
      (xlib:send-event requestor :selection-notify nil
                                 :event-window requestor
                                 :selection box
                                 :target target
                                 :property :none
                                 :time time)
      (return-from process-selection-request))
    (flet ((clx-advertise-targets ()
             (let* ((display (xlib:window-display window))
                    (targets (selection-targets port box item))
                    (results (mapcar (climi::curry #'xlib:intern-atom display)
                                     (list* :targets targets))))
               (xlib:change-property requestor property results :atom 32)
               (xlib:send-event requestor :selection-notify nil
                                          :event-window requestor
                                          :selection box
                                          :target target
                                          :property property
                                          :time time)))
           (clx-advertise-timestamp ()
             (let ((timestamp (selection-token-timestamp item)))
               (xlib:change-property requestor property (list timestamp) :integer 32)
               (xlib:send-event requestor :selection-notify nil
                                          :event-window requestor
                                          :selection box
                                          :target target
                                          :property property
                                          :time time)))
           (clx-selection-request ()
             (let* ((value (sel:selection-value item))
                    (sheet (sel:selection-sheet item)))
               (flet ((cmp (format-1 format-2)
                        (sel:port-selection-format-equal-p port box sheet format-1 format-2)))
                 (loop for lisp-format in (sel:selection-formats item)
                       for wire-formats = (sel:port-list-selection-wire-formats port box sheet lisp-format)
                       when (member target wire-formats :test #'cmp) do
                         (when-let ((payload (sel:port-materialize-selection
                                              port box sheet
                                              value lisp-format target)))
                           (xlib:change-property requestor property payload target 8)
                           (xlib:send-event requestor :selection-notify nil
                                                      :event-window requestor
                                                      :selection box
                                                      :target target
                                                      :property property
                                                      :time time)
                           (return-from clx-selection-request)))
                 (xlib:send-event requestor :selection-notify nil
                                            :event-window requestor
                                            :selection box
                                            :target target
                                            :property nil
                                            :time time)))))
      (case target
        (:targets   (clx-advertise-targets))
        (:timestamp (clx-advertise-timestamp))
        (otherwise  (clx-selection-request))))))

(define-selection-method sel:port-release-selection
    (port box (action sel:selection-publish))
  (let ((sheet (sel:selection-sheet action))
        (display (clx-port-display port))
        (event nil))
    (sel:with-box-locked (port box)
      (when (eql action (sel:stored-object port box))
        (xlib:set-selection-owner display box nil (selection-token-timestamp action))
        (xlib:display-force-output display)
        (setf event (make-instance 'sel:selection-clear-event
                                   :sheet sheet
                                   :action action)
              (sel:stored-object port box) nil
              (sel:selection-event action) event
              (sel:selection-state action) :terminated)))
    (when event
      (distribute-event port event))))

(defun process-selection-clear (port window target property box time)
  (declare (ignore window target property time))
  (let ((event nil))
    (sel:with-box-locked (port box)
      (when-let ((action (sel:stored-object port box)))
        (setf event (make-instance 'sel:selection-clear-event
                                   :sheet (sel:selection-sheet action)
                                   :action action)
              (sel:stored-object port box) nil
              (sel:selection-event action) event
              (sel:selection-state action) :terminated)))
    (when event
      (distribute-event port event))))


;;; Requesting data.

(defmacro outstanding-requests (port)
  `(climi::ref-property ,port 'outstanding-requests))

(defun find-outstanding-request (port property)
  (find (string property) (outstanding-requests port)
        :key #'selection-token-property
        :test #'string=))

(defun find-oldest-refused-request (port box time)
  (find-if (lambda (action)
             (and (eql box (sel:selection-box action))
                  (eql time (selection-token-timestamp action))))
           (outstanding-requests port)
           :from-end t))

(defun push-outstanding-request (port box action)
  (declare (ignore box))
  (with-port-locked (port)
    (push action (outstanding-requests port))
    (climi::port-add-selection-action port action))
  (call-outstanding-request port action))

(defun kill-outstanding-request (port box action event)
  (declare (ignore box))
  (with-port-locked (port)
    (setf (outstanding-requests port)
          (remove action (outstanding-requests port)))
    (climi::port-del-selection-action port action)
    (when (eql (sel:selection-state action) :terminated)
      (return-from kill-outstanding-request nil))
    (setf (sel:selection-event action) event
          (sel:selection-state action) :terminated))
  (let ((window (selection-token-window action)))
    (when (getf (xlib:window-plist window) 'sheet)
      (xlib:delete-property window (selection-token-property action))))
  (distribute-event port event)
  t)

(defun call-outstanding-request (port action)
  (xlib:convert-selection (sel:selection-box action)
                          :targets
                          (selection-token-window action)
                          (selection-token-property action)
                          (selection-token-timestamp action))
  (xlib:display-force-output (clx-port-display port)))

(defmethod sel:port-cancel-selection-request ((port clx-basic-port)
                                              (box symbol)
                                              (action sel:selection-request)
                                              &key (failure :aborted)
                                                cause)
  (unless (member box '(:primary :secondary :clipboard))
    (return-from sel:port-cancel-selection-request
      (call-next-method)))
  (let ((event (make-instance 'sel:selection-abort-event
                              :sheet (sel:selection-sheet action)
                              :action action
                              :failure failure
                              :cause cause)))
    (kill-outstanding-request port box action event)))

(define-selection-method sel:port-request-selection
    (port box (action sel:selection-request))
  (when-let ((object (sel:stored-object port box)))
    (let ((sheet (sel:selection-sheet action)))
      (when (eql sheet (sel:selection-sheet object))
        ;; We are in possession of the selection, so we don't need to do the
        ;; roundtrip to the display server.
        (let ((event (if-let ((format
                               (find-if (lambda (fmt)
                                          (member fmt (sel:selection-formats object)
                                                  :test (climi::curry
                                                         #'sel:port-selection-format-equal-p
                                                         port box sheet)))
                                        (sel:selection-formats action))))
                       (make-instance 'sel:selection-paste-event
                                      :sheet sheet
                                      :action action
                                      :format format
                                      :value (sel:selection-value object))
                       (make-instance 'sel:selection-abort-event
                                      :sheet sheet
                                      :action action
                                      :failure :unavailable))))
          (setf (sel:selection-box action) box
                (sel:selection-event action) event
                (sel:selection-state action) :terminated)
          (distribute-event port event))
        (return-from sel:port-request-selection))))
  ;; We request a selection from the display server. This goes in two
  ;; asynchronous passes (request followed by an event from the server):
  ;;
  ;; 1. request targets (available formats) -> notify -> process-targets
  ;; 2. request selection (the final value) -> notify -> process-convert
  (let* ((sheet (sel:selection-sheet action))
         (window (window (sheet-mirror sheet))))
    (setf (sel:selection-box action) box
          (sel:selection-state action) :requested
          (sel:selection-token action) (make-selection-token (clx-port-timestamp port) window))
    (push-outstanding-request port box action)
    (unless (sheet-grafted-p sheet)
      (sel:port-cancel-selection-request port box action :failure :degrafted))
    t))

(defun process-selection-notify (port window target property box time)
  (when-let ((action (if (member property '(nil :none))
                         (find-oldest-refused-request port box time)
                         (find-outstanding-request port property))))
    (labels ((clx-request-none-selection-target (&optional (failure :unavailable))
               (let ((event (make-instance 'sel:selection-abort-event
                                           :sheet (sel:selection-sheet action)
                                           :action action
                                           :failure failure)))
                 (kill-outstanding-request port box action event)
                 (return-from process-selection-notify)))
             (clx-request-done-selection-target (value format)
               (let ((event (make-instance 'sel:selection-paste-event
                                           :sheet (sel:selection-sheet action)
                                           :action action
                                           :value value
                                           :format format)))
                 (kill-outstanding-request port box action event)
                 (return-from process-selection-notify)))
             (clx-request-next-selection-target ()
               (if-let ((format (pop (selection-token-remaining action))))
                 (xlib:convert-selection box format window
                                         (selection-token-property action)
                                         (selection-token-timestamp action))
                 (clx-request-none-selection-target)))
             (clx-selection-targets ()
               (let* ((display (xlib:window-display window))
                      (sheet (sel:selection-sheet action))
                      (formats (sel:selection-formats action))
                      (targets (mapcar (climi::curry #'xlib:atom-name display)
                                       (xlib:get-property window property)))
                      (negotiated (sel:compute-requested-wire-formats port box sheet formats targets)))
                 (setf (selection-token-remaining action) negotiated)
                 (clx-request-next-selection-target)))
             (clx-selection-convert ()
               (let ((wire-object (xlib:get-property window property))
                     (wire-format target)
                     (lisp-formats (sel:selection-formats action))
                     (sheet (sel:selection-sheet action)))
                 (dolist (format lisp-formats)
                   (when-let ((value (sel:port-internalize-selection
                                      port box sheet
                                      wire-object wire-format format)))
                     (clx-request-done-selection-target value format)))
                 (clx-request-next-selection-target))))
      (when (member property '(nil :none))
        ;; This means that the peer can't return a requested type. This
        ;; should not happen when we negotiate types. -- jd 2019-06-05
        (clx-request-none-selection-target))
      (handler-case (if (eql target :targets)
                        (clx-selection-targets)
                        (clx-selection-convert))
        (xlib:window-error ()
          (clx-request-none-selection-target :degrafted)))
      t)))
