(in-package #:mcclim-sdl2)

(defun native-selection-p (box)
  (or (eq box :clipboard)
      (and (eq box :primary)
           (cffi:foreign-symbol-pointer "SDL_SetPrimarySelectionText")
           (cffi:foreign-symbol-pointer "SDL_GetPrimarySelectionText"))))

(defstruct snapshot text owner)

(defun x11-selection-atom (box)
  (cffi:with-foreign-string (name (symbol-name box))
    (call-x11 "XInternAtom" *x11-display* name)))

(defun x11-selection-owner (box)
  (when *x11-display*
    (cffi:pointer-address
     (call-x11 "XGetSelectionOwner" *x11-display* (x11-selection-atom box)))))

(defun call-with-x11-server (function)
  "Call FUNCTION while the server does nothing for other programs."
  (call-x11 "XGrabServer" *x11-display*)
  (unwind-protect (funcall function)
    (call-x11 "XUngrabServer" *x11-display*)
    (call-x11 "XFlush" *x11-display*)))

(define-sdl2-request sdl2-withdraw-text (box)
  (alx:when-let ((owner (and *x11-display* (getf *text-owners* box))))
    (call-with-x11-server
     (lambda ()
       (when (eql owner (x11-selection-owner box))
         (call-x11 "XSetSelectionOwner" *x11-display* (x11-selection-atom box)))))
    (remf *text-owners* box)))

(defun published-snapshot (port box)
  (with-box-locked (port box)
    (alx:when-let ((action (stored-object port box)))
      (when (selection-token action)
        action))))

(defun check-selection-owner (port box)
  (alx:when-let ((action (published-snapshot port box)))
    (alx:when-let ((owner (x11-selection-owner box)))
      (let ((snapshot (selection-token action)))
        (cond ((and (plusp owner) (eql owner (snapshot-owner snapshot))) snapshot)
              (t (port-release-selection port box action) nil))))))

;;; SDL_CLIPBOARDUPDATE names neither the box nor the owner and also follows
;;; our own writes. Never fetch text here: a foreign owner may not answer.
(define-sdl2-handler (event :clipboardupdate) ()
  (when *x11-display*
    (dolist (port (sdl2-clients *sdl2-port*))
      (dolist (box '(:clipboard :primary))
        (check-selection-owner port box)))))

(defun set-native-text (box action text)
  (let ((status (ecase box
                  (:clipboard (cffi:foreign-funcall "SDL_SetClipboardText"
                                                    (:string :encoding :utf-8) text :int))
                  (:primary (cffi:foreign-funcall "SDL_SetPrimarySelectionText"
                                                  (:string :encoding :utf-8) text :int)))))
    (unless (zerop status)
      (error 'selection-publish-error :publish action :failure :denied
                                      :cause (cffi:foreign-funcall "SDL_GetError" :string)))))

(define-sdl2-request sdl2-publish-text (port box action text)
  (let ((event (climi::%publish-selection port box action)))
    (unwind-protect
         (progn
           (when event (distribute-event port event))
           (set-native-text box action text)
           (let ((owner (x11-selection-owner box)))
             (setf (getf *text-owners* box) owner
                   (selection-token action) (make-snapshot :text text :owner owner))))
      (unless (selection-token action)
        (port-release-selection port box action))))
  (dolist (other (sdl2-clients port))
    (unless (eq other port)
      (alx:when-let ((old (published-snapshot other box)))
        (port-release-selection other box old))))
  action)

(defun skip-publication (port box action)
  (with-box-locked (port box)
    (when (selection-state action)
      (error 'selection-publish-error :publish action :failure :naughty :cause "Reused publish."))
    (setf (selection-box action) box
          (selection-event action) (make-instance 'selection-abort-event
                                                 :sheet (selection-sheet action)
                                                 :action action :failure :unsupported)
          (selection-state action) :terminated))
  (distribute-event port (selection-event action))
  action)

(defmethod port-publish-selection ((port sdl2-port) (box symbol) (action selection-publish))
  (unless (and (native-selection-p box) (member 'string (selection-formats action)))
    (return-from port-publish-selection
      (prog1 (call-next-method)
        (when (native-selection-p box)
          (sdl2-withdraw-text box :synchronize t)))))
  (let* ((value (selection-value action))
         (text (if (stringp value) (copy-seq value) (princ-to-string value))))
    (if (or (zerop (length text)) (find #\Nul text))
        (skip-publication port box action)
        (sdl2-publish-text port box action text :synchronize t))))

(defun sdl2-paste-text (box)
  ;; On timeout SDL can return the previous X property along with an error.
  (cffi:foreign-funcall "SDL_ClearError" :void)
  (let ((data (ecase box
                (:clipboard (cffi:foreign-funcall "SDL_GetClipboardText" :pointer))
                (:primary (cffi:foreign-funcall "SDL_GetPrimarySelectionText" :pointer)))))
    (unless (cffi:null-pointer-p data)
      (unwind-protect
           (unless (or (zerop (cffi:mem-ref data :uint8))
                       (plusp (length (cffi:foreign-funcall "SDL_GetError" :string))))
             (handler-case (cffi:foreign-string-to-lisp data :encoding :utf-8)
               (babel:character-decoding-error () nil)))
        (cffi:foreign-funcall "SDL_free" :pointer data :void)))))

(define-sdl2-request sdl2-read-selection (port box)
  (alx:if-let ((snapshot (check-selection-owner port box)))
    (copy-seq (snapshot-text snapshot))
    (sdl2-paste-text box)))

(defun paste-selection (port box publish request)
  (let* ((text (sdl2-read-selection port box :synchronize t))
         (snapshot (and publish (selection-token publish))))
    (when (and text snapshot (not (equal text (snapshot-text snapshot))))
      (port-release-selection port box publish))
    (when (and publish (eq (selection-state publish) :published)
               (not (eq (first (selection-formats request)) 'string)))
      (multiple-value-bind (value format) (climi::%fulfill-selection port box publish request)
        (when (and format (not (eq format 'string)))
          (return-from paste-selection (values value format)))))
    (when text
      (let ((source (make-selection-publish (selection-sheet request) text '(string))))
        (climi::%fulfill-selection port box source request)))))

(defmethod port-request-selection ((port sdl2-port) (box symbol) (request selection-request))
  (unless (and (native-selection-p box)
               (or (member 'string (selection-formats request))
                   (member t (selection-formats request))
                   (published-snapshot port box)))
    (return-from port-request-selection (call-next-method)))
  (let ((publish (climi::%request-selection port box request)))
    (unwind-protect
         (multiple-value-bind (value format) (paste-selection port box publish request)
           (when format
             (climi::distribute-terminal-selection-event port box request 'selection-paste-event
                                                        :value value :format format)))
      (port-cancel-selection-request port box request :failure :unavailable))))
