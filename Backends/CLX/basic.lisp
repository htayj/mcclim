;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2000 Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2000,2001 Iban Hatchondo <hatchond@emi.u-bordeaux.fr>
;;;  (c) copyright 2000,2001 Julien Boninfante <boninfan@emi.u-bordeaux.fr>
;;;  (c) copyright 2000,2001,2014,2016 Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2019 Jan Moringen <jmoringe@techfak.uni-bielefeld.de>
;;;  (c) copyright 2016-2021 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-clx)

(defclass clx-basic-port (basic-port)
  ((display :initform nil
            :accessor clx-port-display)
   (screen :initform nil
           :accessor clx-port-screen)
   (window :initform nil
           :accessor clx-port-window)
   (font-families :initform nil :accessor font-families)
   (cursor-table :initform (make-hash-table :test #'eq)
                 :accessor clx-port-cursor-table)
   ;; This slot is updated by the event handler after each event.
   (timestamp :initform nil
              :accessor clx-port-timestamp)
   (last-wait :initform (get-internal-real-time)
              :accessor clx-port-last-wait
              :documentation "When the server last had handled all output.")
   (wake-window :initform nil
                :accessor clx-port-wake-window
                :documentation "Gets an event when the event process has to leave.")))

(defun locked-table (table)
  (let ((locked (make-hash-table :test (hash-table-test table) :size (hash-table-size table)
                                 :synchronized t)))
    (maphash (lambda (key value) (setf (gethash key locked) value)) table)
    locked))

(defun lock-atom-tables (display)
  "CLX changes the tables of the atoms without the lock of DISPLAY, which many processes use."
  (setf (xlib::display-atom-cache display) (locked-table (xlib::display-atom-cache display))
        (xlib::display-atom-id-map display) (locked-table (xlib::display-atom-id-map display))))

(defmethod initialize-instance :after ((port clx-basic-port) &rest args)
  (declare (ignore args))
  (let ((options (cdr (port-server-path port))))
    (setf (clx-port-display port)
          (xlib:open-display (getf options :host)
                             :display (getf options :display-id)
                             :protocol (getf options :protocol)))
    (lock-atom-tables (clx-port-display port))
    (setf (xlib:display-error-handler (clx-port-display port))
          #'clx-error-handler)
    ;; Uncomment this when debugging CLX backend if asynchronous errors become
    ;; troublesome.
    #+ (or)
    (setf (xlib:display-after-function (clx-port-display port))
          #'xlib:display-finish-output)
    (setf (clx-port-screen port)
          (nth (getf options :screen-id)
               (xlib:display-roots (clx-port-display port))))
    (setf (clx-port-window port) (xlib:screen-root (clx-port-screen port)))
    (setf (clx-port-wake-window port)
          (xlib:create-window :parent (clx-port-window port) :class :input-only
                              :x 0 :y 0 :width 1 :height 1))
    (make-cursor-table port)
    (make-graft port)
    (setf (slot-value port 'pointer)
          (climi::make-instance-for-setup 'clx-basic-pointer :port port))
    (unless (typep port 'ttf-port-mixin)
      (clime:port-all-font-families port))
    (restart-port port)))

(defclass clx-basic-pointer (standard-pointer)
  ())

(defvar *window-may-be-gone* nil
  "True while a request is made for a window that another process may destroy.")

(defun clx-error-handler (display error-name
                          &rest args
                          &key major asynchronous &allow-other-keys)
  (unless (and *window-may-be-gone* (not asynchronous) (eq error-name 'xlib:window-error))
    (warn "Received CLX ~A (~A) in process ~W for display ~W."
          error-name major (clim-sys:process-name (clim-sys:current-process)) display))
  ;; We ignore all asynchronous errors to keep the connection.
  ;; 42 is SetInputFocus, we ignore match-errors from that.
  (unless (or asynchronous
              (and (eql major 42)
                   (eq error-name 'xlib:match-error)))
    (apply #'xlib:default-error-handler display error-name args)))

(defmethod climi::port-connection-lost-p ((port clx-basic-port) (condition xlib:closed-display))
  (eq (xlib::closed-display-display condition) (clx-port-display port)))

(defmethod climi::port-connection-lost-p ((port clx-basic-port) (condition stream-error))
  (when-let ((display (clx-port-display port))
             (stream (stream-error-stream condition)))
    (or (eq stream (xlib::display-input-stream display))
        (eq stream (xlib::display-output-stream display)))))

(defun shut-down-socket (stream)
  (sb-alien:alien-funcall
   (sb-alien:extern-alien "shutdown" (function sb-alien:int sb-alien:int sb-alien:int))
   (sb-sys:fd-stream-fd stream) 2))

(defun close-connection (display)
  "Close DISPLAY. A process that waits for a reply would read from a closed stream, so it finds the
end of the connection first, as when the server is lost."
  (let ((stream (xlib::display-output-stream display)))
    (flet ((close-stream ()
             (handler-case (close stream)
               (stream-error ()
                 (close stream :abort t)))))
      (when (and stream (open-stream-p stream))
        (handler-case (xlib:display-force-output display)
          ((or stream-error xlib:closed-display) ()))
        (shut-down-socket stream)
        (setf (xlib::buffer-dead display) t)
        (loop repeat 200
              while (xlib::display-pending-commands display)
              do (sleep 1/100))
        (or (sb-thread:with-recursive-lock ((xlib::buffer-lock display) :timeout 1)
              (close-stream)
              t)
            (close-stream))))))

(defmethod climi::wake-event-process ((port clx-basic-port))
  (let ((window (clx-port-wake-window port)))
    (handler-case
        (progn
          ;; The type is a predefined atom: a new one would need an answer of the server.
          (xlib:send-event window :client-message nil
                           :window window :type :string :format 32 :data '(0 0 0 0 0))
          (xlib:display-force-output (clx-port-display port))
          t)
      ((or stream-error xlib:closed-display) () nil))))

;;; When the Lisp exits, SBCL terminates the other threads wherever they are. One that is in the
;;; middle of a request or an answer breaks the connection for the rest, whose cleanup can then
;;; wait for an answer without end. So the requests end before that.
(defun wait-for-pending-requests (display)
  (loop repeat 100
        while (or (xlib::display-pending-commands display)
                  (xlib::display-input-in-progress display))
        do (sleep 1/100))
  ;; A request without an answer is only known by the lock.
  (xlib:with-display (display)))

(defvar *exit-seconds* 2
  "How long the ports together may delay the exit.")

;;; Another process can keep a lock that this needs. The exit goes on without the port then. SBCL
;;; calls this in the process that exits and again in the main one. A process that is made in the
;;; second call holds up the exit until its time limit, so this makes none. DEADLINE-TIMEOUT is no
;;; ERROR.
(defun quiet-ports-at-exit ()
  (let ((ports (remove-if-not (lambda (port) (typep port 'clx-basic-port)) climi::*all-ports*)))
    (dolist (port ports)
      (handler-case
          (sb-sys:with-deadline (:seconds (/ *exit-seconds* (length ports)))
            (climi::quiet-port port)
            (wait-for-pending-requests (clx-port-display port)))
        ((or error sb-sys:deadline-timeout) ())))))

(pushnew 'quiet-ports-at-exit sb-ext:*exit-hooks*)

(defmethod destroy-port :before ((port clx-basic-port))
  (when-let ((display (clx-port-display port)))
    (close-connection display)))

(defun pointer-root-window (pointer)
  (window (sheet-mirror (find-graft :port (port pointer)))))

(defmethod pointer-screen-position ((pointer clx-basic-pointer))
  (climi::when-port-alive ((port pointer))
    (multiple-value-bind (x y same-screen-p)
        (xlib:query-pointer (pointer-root-window pointer))
      (when same-screen-p
        (values x y)))))

(clim-sys:defmethod* (setf pointer-screen-position) (x y (pointer clx-basic-pointer))
  (xlib:warp-pointer (pointer-root-window pointer) (round-coordinate x) (round-coordinate y)))

(defmethod set-sheet-pointer-cursor
    ((port clx-basic-port) (sheet mirrored-sheet-mixin) cursor)
  (let* ((cursor (gethash (known-pointer-cursor cursor) (clx-port-cursor-table port)))
         (mirror (sheet-direct-mirror sheet)))
    (when mirror
      (setf (xlib:window-cursor (window mirror)) cursor))))

;;; Graft

(defmethod make-graft ((port clx-basic-port) &key (orientation :default)
                                                  (units       :device))
  (let* ((screen (clx-port-screen port))
         (root   (clx-port-window port))
         (width  (xlib:screen-width screen))
         (height (xlib:screen-height screen))
         (region (make-bounding-rectangle 0 0 width height))
         (graft  (climi::make-instance-for-setup 'clx-graft
                                                 :port port :region region :mirror nil
                                                 :orientation orientation :units units))
         (mirror (climi::make-instance-for-setup 'clx-window :mirror root :sheet graft)))
    (setf (sheet-direct-mirror graft) mirror
          (xlib:window-event-mask root) (logior (xlib:window-event-mask root)
                                                (xlib:make-event-mask :structure-notify)))
    graft))
