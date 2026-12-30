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
;;; A large text comes in pieces (INCR). The owner announces it with a property of the type INCR.
;;; Each time the requestor deletes the property (<- :PROPERTY-NOTIFY :DELETED), the owner writes
;;; the next piece (<- :PROPERTY-NOTIFY :NEW-VALUE). An empty one is the end.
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
   (window    :initarg :window    :reader   %selection-token-window)
   (target    :initform nil       :accessor %selection-token-target
              :documentation "The format of the pieces that are arriving, or NIL.")
   (pieces    :initform '()       :accessor %selection-token-pieces)
   (deadline  :initform (selection-deadline) :accessor %selection-token-deadline))
  (:default-initargs :timestamp nil :remaining nil :property nil))

(defvar *selection-property-count* 0)

(defun new-selection-property ()
  "A name that no other request has. An answer finds its request by it, and GENSYM gives two
processes the same name if they call it at the same time."
  (format nil "CLX~D" (clim-sys:atomic-incf *selection-property-count*)))

(defun make-selection-token (timestamp window)
  (make-instance 'selection-token
                 :timestamp timestamp
                 :window window
                 :property (new-selection-property)))

(defmacro selection-token-timestamp (action)
  `(%selection-token-timestamp (sel:selection-token ,action)))

(defmacro selection-token-remaining (action)
  `(%selection-token-remaining (sel:selection-token ,action)))

(defun selection-token-property (action)
  (%selection-token-property (sel:selection-token action)))

(defun selection-token-window (action)
  (%selection-token-window (sel:selection-token action)))

(defvar *selection-patience* 10
  "After so many seconds without an answer or a further piece a transfer is given up.")

(defun selection-deadline ()
  (climi::clock-deadline *selection-patience*))

(defun postpone-deadline (action)
  (setf (%selection-token-deadline (sel:selection-token action)) (selection-deadline)))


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


;;; Sending in pieces. Only the event process does this.

(defstruct (outgoing-transfer (:copier nil))
  requestor property target payload event-mask
  (start 0)
  (deadline (selection-deadline)))

(defmacro outgoing-transfers (port)
  `(climi::ref-property ,port 'outgoing-transfers))

(defun find-outgoing-transfer (port window property)
  (find-if (lambda (transfer)
             (and (xlib:window-equal window (outgoing-transfer-requestor transfer))
                  (eq property (outgoing-transfer-property transfer))))
           (outgoing-transfers port)))

(defun forget-outgoing-transfer (port transfer)
  (setf (outgoing-transfers port) (remove transfer (outgoing-transfers port))))

(defun piece-size (display)
  "The octets that fit into one request to change a property."
  (* 4 (- (min 65535 (xlib:display-max-request-length display)) 8)))

(defun announce-pieces (port requestor property target payload)
  (when-let ((old (find-outgoing-transfer port requestor property)))
    (forget-outgoing-transfer port old))
  (let ((event-mask (xlib:window-event-mask requestor)))
    (setf (xlib:window-event-mask requestor)
          (logior event-mask (xlib:make-event-mask :property-change)))
    (push (make-outgoing-transfer :requestor requestor :property property :target target
                                  :payload payload :event-mask event-mask)
          (outgoing-transfers port))
    (xlib:change-property requestor property (list (length payload)) :incr 32)))

(defun send-payload (port requestor property target payload)
  "Return NIL if REQUESTOR does not exist any more."
  (handler-case
      (progn
        (if (<= (length payload) (piece-size (clx-port-display port)))
            (xlib:change-property requestor property payload target 8)
            (announce-pieces port requestor property target payload))
        t)
    (xlib:window-error () nil)))

(defun send-next-piece (port transfer)
  (let* ((requestor (outgoing-transfer-requestor transfer))
         (payload (outgoing-transfer-payload transfer))
         (start (outgoing-transfer-start transfer))
         (end (min (length payload) (+ start (piece-size (clx-port-display port))))))
    (xlib:change-property requestor (outgoing-transfer-property transfer) payload
                          (outgoing-transfer-target transfer) 8 :start start :end end)
    (cond ((= start end)
           (setf (xlib:window-event-mask requestor) (outgoing-transfer-event-mask transfer))
           (forget-outgoing-transfer port transfer))
          (t
           (setf (outgoing-transfer-start transfer) end
                 (outgoing-transfer-deadline transfer) (selection-deadline))))))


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
                           (when (send-payload port requestor property target payload)
                             (xlib:send-event requestor :selection-notify nil
                                                        :event-window requestor
                                                        :selection box
                                                        :target target
                                                        :property property
                                                        :time time))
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
  (xlib:display-force-output (clx-port-display port))
  ;; The event process waits without a limit and does not know the deadline yet.
  (climi::wake-event-process port))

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

(defun abort-outstanding-request (port box action failure)
  (kill-outstanding-request port box action
                            (make-instance 'sel:selection-abort-event
                                           :sheet (sel:selection-sheet action)
                                           :action action
                                           :failure failure)))

(defun request-next-target (port window box action)
  (postpone-deadline action)
  (if-let ((format (pop (selection-token-remaining action))))
    (xlib:convert-selection box format window
                            (selection-token-property action)
                            (selection-token-timestamp action))
    (abort-outstanding-request port box action :unavailable)))

(defun negotiate-targets (port window property box action)
  (let ((targets (mapcar (climi::curry #'xlib:atom-name (xlib:window-display window))
                         (xlib:get-property window property))))
    (setf (selection-token-remaining action)
          (sel:compute-requested-wire-formats port box (sel:selection-sheet action)
                                              (sel:selection-formats action) targets))
    (request-next-target port window box action)))

(defun internalize-octets (port window target box action octets)
  (loop with sheet = (sel:selection-sheet action)
        for format in (sel:selection-formats action)
        for value = (sel:port-internalize-selection port box sheet octets target format)
        when value
          do (kill-outstanding-request port box action
                                       (make-instance 'sel:selection-paste-event
                                                      :sheet sheet
                                                      :action action
                                                      :value value
                                                      :format format))
             (return)
        finally (request-next-target port window box action)))

(defun join-octets (parts)
  (let ((octets (make-array (reduce #'+ parts :key #'length) :element-type '(unsigned-byte 8))))
    (loop for part in parts
          for start = 0 then end
          for end = (+ start (length part))
          do (replace octets part :start1 start))
    octets))

(defun property-type (window property)
  (nth-value 1 (xlib:get-property window property :end 0)))

(defun property-octets (window property &key delete-p)
  "All octets of PROPERTY, which one answer of the server does not hold if there are many."
  (loop with step = 64000
        with after = nil
        for start from 0 by step
        collect (multiple-value-bind (octets type format rest)
                    (xlib:get-property window property :start start :end (+ start step)
                                                       :delete-p delete-p
                                                       :result-type '(vector (unsigned-byte 8)))
                  (declare (ignore type format))
                  (setf after rest)
                  octets)
          into parts
        until (zerop after)
        finally (return (join-octets parts))))

(defun internalize-target (port window target property box action)
  (case (property-type window property)
    ((nil) (request-next-target port window box action))
    (:incr
     (let ((token (sel:selection-token action)))
       (setf (%selection-token-target token) target
             (%selection-token-pieces token) '()))
     (postpone-deadline action)
     (xlib:delete-property window property))
    (t
     (internalize-octets port window target box action (property-octets window property)))))

(defun receive-piece (port window property action)
  "The value is complete only with the empty piece at the end."
  (when (property-type window property)
    (let ((token (sel:selection-token action))
          (octets (property-octets window property :delete-p t)))
      (cond ((plusp (length octets))
             (push octets (%selection-token-pieces token))
             (postpone-deadline action))
            (t
             (let ((pieces (nreverse (shiftf (%selection-token-pieces token) '())))
                   (target (shiftf (%selection-token-target token) nil)))
               (internalize-octets port window target (sel:selection-box action) action
                                   (join-octets pieces))))))))

;;; NEGOTIATE-TARGETS and INTERNALIZE-TARGET both end with REQUEST-NEXT-TARGET. If these are local
;;; functions here, SBCL 2.6.8 removes the binding of the handlers twice, and the event process ends
;;; in a memory fault when it leaves its loop.
(defun process-selection-notify (port window target property box time)
  (let ((refusedp (member property '(nil :none))))
    (when-let ((action (if refusedp
                           (find-oldest-refused-request port box time)
                           (find-outstanding-request port property))))
      (handler-case
          (cond (refusedp
                 ;; This means that the peer can't return a requested type. This
                 ;; should not happen when we negotiate types. -- jd 2019-06-05
                 (abort-outstanding-request port box action :unavailable))
                ((eql target :targets)
                 (negotiate-targets port window property box action))
                (t
                 (internalize-target port window target property box action)))
        (xlib:window-error ()
          (abort-outstanding-request port box action :degrafted))))))

(defun process-property-notify (port window property state)
  (if (eq state :deleted)
      (when-let ((transfer (find-outgoing-transfer port window property)))
        (send-next-piece port transfer))
      (when-let ((action (find-outstanding-request port property)))
        (when (%selection-token-target (sel:selection-token action))
          (handler-case (receive-piece port window property action)
            (xlib:window-error ()
              (abort-outstanding-request port (sel:selection-box action) action :degrafted)))))))


;;; Giving up

(defun next-selection-deadline (port)
  "When the event process has to look for transfers without progress, or NIL."
  (let ((deadlines (nconc (mapcar #'outgoing-transfer-deadline (outgoing-transfers port))
                          (loop for action in (outstanding-requests port)
                                collect (%selection-token-deadline (sel:selection-token action))))))
    (and deadlines (reduce #'min deadlines))))

(defun give-up-selections (port)
  (let ((now (climi::clock-time)))
    (dolist (transfer (outgoing-transfers port))
      (when (<= (outgoing-transfer-deadline transfer) now)
        (forget-outgoing-transfer port transfer)))
    (dolist (action (outstanding-requests port))
      (when (<= (%selection-token-deadline (sel:selection-token action)) now)
        (abort-outstanding-request port (sel:selection-box action) action :timeout)))))
